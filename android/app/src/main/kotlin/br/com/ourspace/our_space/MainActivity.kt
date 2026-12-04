package br.com.ourspace.our_space

import android.Manifest
import android.app.Activity
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.pdf.PdfRenderer
import android.media.AudioAttributes
import android.media.ExifInterface
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.util.Base64
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.Text
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import java.security.MessageDigest
import java.util.Locale
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL_NAME = "br.com.ourspace.our_space/planning_native"
        private const val REQ_PICK_GALLERY = 4101
        private const val REQ_CAPTURE_CAMERA = 4102
        private const val REQ_PICK_ATTACHMENT_GALLERY = 4103
        private const val REQ_CAPTURE_ATTACHMENT_CAMERA = 4104
        private const val REQ_PICK_ATTACHMENT_DOCUMENT = 4105
        private const val REQ_CAMERA_PERMISSION = 4190
        private const val REQ_NOTIFICATION_PERMISSION = 4191
        private const val NOTIF_CHANNEL_ID = "our_space_planning_channel"
        private const val CHAT_CHANNEL_ID = "our_space_chat_channel"
        private const val MESSAGES_CHANNEL_ID = "our_space_messages"
        private const val PLANNING_DEFAULT_CHANNEL_ID = "our_space_planning"
        private const val GOALS_CHANNEL_ID = "our_space_goals_channel"
        private const val DAILY_QUESTION_CHANNEL_ID = "our_space_daily_question_channel"
        private const val EXTRA_TARGET_ROUTE = "our_space_target_route"
        private const val EXTRA_TARGET_RECORD_ID = "our_space_target_record_id"
        private const val PREFS_NOTIFIED_IDS = "our_space_notified_ids"

        private const val ATTACHMENTS_ROOT_DIR = "our_ai_attachments"
        private const val CAMERA_CACHE_DIR = "camera_capture"
        private const val MAX_ATTACHMENT_BYTES = 10L * 1024L * 1024L // 10 MB
        private const val DEFAULT_MAX_PDF_PAGES = 6
        private const val MAX_OCR_IMAGE_DIMENSION = 2048
        private const val MAX_PDF_RENDER_DIMENSION = 1600
        private const val MAX_GATEWAY_BASE64_DEFAULT = 1_000_000
        private const val MAX_THUMBNAIL_BASE64_CHARS = 15_000
    }

    private var previewMediaPlayer: MediaPlayer? = null

    private val workerExecutor: ExecutorService = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    private var pendingActivityResult: MethodChannel.Result? = null
    private var pendingCameraFile: File? = null
    private var pendingStorageSubdir: String = "default"
    private var pendingCameraAction: (() -> Unit)? = null
    private var pendingPermissionErrorCallback: MethodChannel.Result? = null
    private var pendingNotificationPermissionResult: MethodChannel.Result? = null
    private var nativeChannel: MethodChannel? = null
    private var initialLaunchNotificationPayload: Map<String, String?>? = null

    override fun onDestroy() {
        workerExecutor.shutdown()
        super.onDestroy()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val route = intent.getStringExtra(EXTRA_TARGET_ROUTE)
        if (!route.isNullOrBlank()) {
            val payload = mapOf(
                "targetRoute" to route,
                "targetRecordId" to intent.getStringExtra(EXTRA_TARGET_RECORD_ID)
            )
            nativeChannel?.invokeMethod("onNotificationTapped", payload)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        ensureNotificationChannel()

        val initialRoute = intent?.getStringExtra(EXTRA_TARGET_ROUTE)
        if (!initialRoute.isNullOrBlank()) {
            initialLaunchNotificationPayload = mapOf(
                "targetRoute" to initialRoute,
                "targetRecordId" to intent?.getStringExtra(EXTRA_TARGET_RECORD_ID)
            )
        }

        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL_NAME)
        nativeChannel = channel
        channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "pickAndRecognizeScheduleImage" -> {
                        if (pendingActivityResult != null) {
                            result.error("BUSY", "Já existe uma seleção de imagem em andamento.", null)
                            return@setMethodCallHandler
                        }
                        val source = call.argument<String>("source") ?: "gallery"
                        if (source == "camera") {
                            ensureCameraPermissionAndRun(result) {
                                launchCameraCaptureIntent(REQ_CAPTURE_CAMERA, result)
                            }
                        } else {
                            launchGalleryPickerIntent(
                                requestCode = REQ_PICK_GALLERY,
                                title = "Selecionar foto da escala",
                                useOpenDocument = false,
                                result = result
                            )
                        }
                    }

                    "recognizeTextFromFilePath" -> {
                        val filePath = call.argument<String>("filePath")
                        if (filePath.isNullOrBlank()) {
                            result.error("INVALID_PATH", "Caminho de imagem inválido.", null)
                            return@setMethodCallHandler
                        }
                        processImageFileOcrAsync(File(filePath), deleteAfterOcr = false, result = result)
                    }

                    "pickAttachmentFile" -> {
                        if (pendingActivityResult != null) {
                            result.error("BUSY", "Já existe uma seleção de arquivo em andamento.", null)
                            return@setMethodCallHandler
                        }
                        val mode = call.argument<String>("mode") ?: "document"
                        pendingStorageSubdir = sanitizeSubdir(
                            call.argument<String>("storageSubdir") ?: "default"
                        )
                        when (mode) {
                            "camera" -> {
                                ensureCameraPermissionAndRun(result) {
                                    launchCameraCaptureIntent(REQ_CAPTURE_ATTACHMENT_CAMERA, result)
                                }
                            }
                            "gallery" -> {
                                launchGalleryPickerIntent(
                                    requestCode = REQ_PICK_ATTACHMENT_GALLERY,
                                    title = "Selecionar imagem",
                                    useOpenDocument = true,
                                    result = result
                                )
                            }
                            else -> {
                                val allowedMimes = call.argument<List<String>>("allowedMimeTypes")
                                    ?.toTypedArray()
                                    ?: arrayOf(
                                        "application/pdf",
                                        "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
                                        "application/vnd.oasis.opendocument.spreadsheet",
                                        "text/csv",
                                        "text/comma-separated-values",
                                        "text/tab-separated-values",
                                        "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
                                        "text/plain",
                                        "image/jpeg",
                                        "image/png",
                                        "image/webp"
                                    )
                                launchSafDocumentPickerIntent(allowedMimes, result)
                            }
                        }
                    }

                    "extractPdfWithOcr" -> {
                        val filePath = call.argument<String>("filePath")
                        val maxPages = (call.argument<Int>("maxPages") ?: DEFAULT_MAX_PDF_PAGES)
                            .coerceIn(1, DEFAULT_MAX_PDF_PAGES)
                        if (filePath.isNullOrBlank()) {
                            result.error("INVALID_PATH", "Caminho do PDF inválido.", null)
                            return@setMethodCallHandler
                        }
                        processPdfWithOcrAsync(File(filePath), maxPages, result)
                    }

                    "prepareImageForGateway" -> {
                        val filePath = call.argument<String>("filePath")
                        val maxDimension = (call.argument<Int>("maxDimension") ?: 1280).coerceIn(256, 2048)
                        val jpegQuality = (call.argument<Int>("jpegQuality") ?: 80).coerceIn(30, 95)
                        val maxBase64Chars = (call.argument<Int>("maxBase64Chars") ?: MAX_GATEWAY_BASE64_DEFAULT)
                            .coerceIn(50_000, 1_400_000)
                        val includeMicroThumbnail = call.argument<Boolean>("includeMicroThumbnail") ?: true
                        if (filePath.isNullOrBlank()) {
                            result.error("INVALID_PATH", "Caminho de imagem inválido.", null)
                            return@setMethodCallHandler
                        }
                        prepareImageForGatewayAsync(
                            file = File(filePath),
                            maxDimension = maxDimension,
                            jpegQuality = jpegQuality,
                            maxBase64Chars = maxBase64Chars,
                            includeMicroThumbnail = includeMicroThumbnail,
                            result = result
                        )
                    }

                    "listPrivateCachedAttachments" -> {
                        listPrivateCachedAttachmentsAsync(result)
                    }

                    "prunePrivateAttachmentCache" -> {
                        val keepList = call.argument<List<String>>("keepRelativePaths") ?: emptyList()
                        prunePrivateAttachmentCacheAsync(keepList.toSet(), result)
                    }

                    "deletePrivateCachedAttachment" -> {
                        val relPath = call.argument<String>("relativePath") ?: ""
                        deletePrivateCachedAttachmentAsync(relPath, result)
                    }

                    "showLocalNotification" -> {
                        val id = call.argument<Int>("id") ?: (System.currentTimeMillis() % 100000).toInt()
                        val uniqueKey = call.argument<String>("uniqueKey") ?: id.toString()
                        val title = call.argument<String>("title") ?: "OUR SPACE"
                        val body = call.argument<String>("body") ?: ""
                        val channelId = call.argument<String>("channelId") ?: NOTIF_CHANNEL_ID
                        val targetRoute = call.argument<String>("targetRoute")
                        val targetRecordId = call.argument<String>("targetRecordId")
                        val shown = dispatchAndroidNotification(
                            id = id,
                            uniqueKey = uniqueKey,
                            title = title,
                            body = body,
                            channelId = channelId,
                            targetRoute = targetRoute,
                            targetRecordId = targetRecordId
                        )
                        result.success(shown)
                    }

                    "requestNotificationPermission" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            val granted = ContextCompat.checkSelfPermission(
                                this,
                                Manifest.permission.POST_NOTIFICATIONS
                            ) == PackageManager.PERMISSION_GRANTED
                            if (granted) {
                                result.success(true)
                            } else {
                                pendingNotificationPermissionResult = result
                                ActivityCompat.requestPermissions(
                                    this,
                                    arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                    REQ_NOTIFICATION_PERMISSION
                                )
                            }
                        } else {
                            result.success(true)
                        }
                    }

                    "checkNotificationPermission" -> {
                        val enabled = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            ContextCompat.checkSelfPermission(
                                this,
                                Manifest.permission.POST_NOTIFICATIONS
                            ) == PackageManager.PERMISSION_GRANTED &&
                                NotificationManagerCompat.from(this).areNotificationsEnabled()
                        } else {
                            NotificationManagerCompat.from(this).areNotificationsEnabled()
                        }
                        result.success(enabled)
                    }

                    "createNotificationChannels" -> {
                        ensureNotificationChannel()
                        result.success(true)
                    }

                    "openNotificationSettings" -> {
                        try {
                            val intent = Intent().apply {
                                action = android.provider.Settings.ACTION_APP_NOTIFICATION_SETTINGS
                                putExtra(android.provider.Settings.EXTRA_APP_PACKAGE, packageName)
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }

                    "triggerHeartbeatVibration", "triggerPulseVibration" -> {
                        try {
                            val type = if (call.method == "triggerPulseVibration") {
                                call.argument<String>("type") ?: "heartbeat"
                            } else {
                                "heartbeat"
                            }
                            val pattern = when (type) {
                                // Morse: ... --- ...
                                "sos" -> longArrayOf(0, 80, 70, 80, 70, 80, 140, 220, 70, 220, 70, 220, 140, 80, 70, 80, 70, 80)
                                // 3 pulsos suaves (Beijo Triplo)
                                "triple_kiss" -> longArrayOf(0, 75, 95, 75, 95, 90)
                                // Batida dupla de coração
                                else -> longArrayOf(0, 120, 90, 220)
                            }
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                                val vm = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager
                                vm.defaultVibrator.vibrate(
                                    VibrationEffect.createWaveform(pattern, -1)
                                )
                            } else {
                                @Suppress("DEPRECATION")
                                val vibrator = getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
                                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                    vibrator.vibrate(
                                        VibrationEffect.createWaveform(pattern, -1)
                                    )
                                } else {
                                    @Suppress("DEPRECATION")
                                    vibrator.vibrate(pattern, -1)
                                }
                            }
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }

                    "consumeInitialNotificationLaunch" -> {
                        val payload = initialLaunchNotificationPayload
                        initialLaunchNotificationPayload = null
                        result.success(payload)
                    }

                    "playAudioPreview" -> {
                        val url = call.argument<String>("url")?.trim()
                        if (url.isNullOrEmpty()) {
                            result.success(false)
                        } else {
                            try {
                                previewMediaPlayer?.release()
                                val mp = MediaPlayer()
                                mp.setAudioAttributes(
                                    AudioAttributes.Builder()
                                        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                                        .setUsage(AudioAttributes.USAGE_MEDIA)
                                        .build()
                                )
                                mp.setDataSource(url)
                                mp.setOnPreparedListener { player ->
                                    player.start()
                                }
                                mp.setOnCompletionListener { player ->
                                    player.release()
                                    if (previewMediaPlayer == player) {
                                        previewMediaPlayer = null
                                    }
                                }
                                mp.setOnErrorListener { player, _, _ ->
                                    player.release()
                                    if (previewMediaPlayer == player) {
                                        previewMediaPlayer = null
                                    }
                                    true
                                }
                                mp.prepareAsync()
                                previewMediaPlayer = mp
                                result.success(true)
                            } catch (_: Exception) {
                                result.success(false)
                            }
                        }
                    }

                    "stopAudioPreview" -> {
                        try {
                            previewMediaPlayer?.stop()
                        } catch (_: Exception) {}
                        try {
                            previewMediaPlayer?.release()
                        } catch (_: Exception) {}
                        previewMediaPlayer = null
                        result.success(true)
                    }

                    "setBackgroundSyncServiceEnabled" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        val prefs = getSharedPreferences("our_space_device_prefs", Context.MODE_PRIVATE)
                        prefs.edit().putBoolean("bg_sync_enabled", enabled).apply()
                        try {
                            if (enabled) {
                                OurSpaceSyncForegroundService.start(this)
                            } else {
                                OurSpaceSyncForegroundService.stop(this)
                            }
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }

                    "readThemePreference" -> {
                        val prefs = getSharedPreferences("our_space_device_prefs", Context.MODE_PRIVATE)
                        result.success(prefs.getString("theme_mode", null))
                    }

                    "writeThemePreference" -> {
                        val mode = call.argument<String>("mode") ?: "light"
                        val prefs = getSharedPreferences("our_space_device_prefs", Context.MODE_PRIVATE)
                        prefs.edit().putString("theme_mode", mode).apply()
                        result.success(true)
                    }

                    "setAppIconVariant" -> {
                        val variant = call.argument<String>("variant") ?: "default"
                        val useChristmas = variant == "christmas"
                        val pm = applicationContext.packageManager
                        val defaultComp = android.content.ComponentName(
                            applicationContext,
                            "$packageName.MainActivity"
                        )
                        val christmasComp = android.content.ComponentName(
                            applicationContext,
                            "$packageName.MainActivityChristmas"
                        )
                        pm.setComponentEnabledSetting(
                            christmasComp,
                            if (useChristmas) PackageManager.COMPONENT_ENABLED_STATE_ENABLED
                            else PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                            PackageManager.DONT_KILL_APP
                        )
                        pm.setComponentEnabledSetting(
                            defaultComp,
                            if (useChristmas) PackageManager.COMPONENT_ENABLED_STATE_DISABLED
                            else PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
                            PackageManager.DONT_KILL_APP
                        )
                        result.success(true)
                    }

                    else -> result.notImplemented()
                }
            }
    }

    private fun ensureCameraPermissionAndRun(
        result: MethodChannel.Result,
        action: () -> Unit
    ) {
        val granted = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.CAMERA
        ) == PackageManager.PERMISSION_GRANTED
        if (granted) {
            action()
            return
        }
        pendingCameraAction = action
        pendingPermissionErrorCallback = result
        ActivityCompat.requestPermissions(
            this,
            arrayOf(Manifest.permission.CAMERA),
            REQ_CAMERA_PERMISSION
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_NOTIFICATION_PERMISSION) {
            val notifResult = pendingNotificationPermissionResult
            pendingNotificationPermissionResult = null
            val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
            notifResult?.success(granted)
            return
        }
        if (requestCode != REQ_CAMERA_PERMISSION) return

        val action = pendingCameraAction
        val errCallback = pendingPermissionErrorCallback
        pendingCameraAction = null
        pendingPermissionErrorCallback = null

        val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
        if (granted) {
            action?.invoke()
        } else {
            errCallback?.error(
                "CAMERA_PERMISSION_DENIED",
                "Permissão de câmera negada. Habilite o acesso à câmera nas configurações do Android para fotografar documentos.",
                null
            )
        }
    }

    private fun launchCameraCaptureIntent(requestCode: Int, result: MethodChannel.Result) {
        try {
            val cacheDirFolder = File(cacheDir, CAMERA_CACHE_DIR).apply { mkdirs() }
            val photoFile = File(cacheDirFolder, "cam_${System.currentTimeMillis()}.jpg")
            val authority = "${applicationContext.packageName}.fileprovider"
            val photoUri = FileProvider.getUriForFile(this, authority, photoFile)

            val intent = Intent(MediaStore.ACTION_IMAGE_CAPTURE).apply {
                putExtra(MediaStore.EXTRA_OUTPUT, photoUri)
                addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            pendingCameraFile = photoFile
            pendingActivityResult = result
            startActivityForResult(intent, requestCode)
        } catch (e: Exception) {
            pendingCameraFile?.delete()
            pendingCameraFile = null
            pendingActivityResult = null
            result.error(
                "CAMERA_UNAVAILABLE",
                e.localizedMessage ?: "Não foi possível abrir a câmera do dispositivo.",
                null
            )
        }
    }

    private fun launchGalleryPickerIntent(
        requestCode: Int,
        title: String,
        useOpenDocument: Boolean,
        result: MethodChannel.Result
    ) {
        try {
            val intent = if (useOpenDocument) {
                Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = "image/*"
                    putExtra(
                        Intent.EXTRA_MIME_TYPES,
                        arrayOf("image/jpeg", "image/png", "image/webp")
                    )
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
            } else {
                Intent(Intent.ACTION_GET_CONTENT).apply {
                    type = "image/*"
                    addCategory(Intent.CATEGORY_OPENABLE)
                }
            }
            pendingActivityResult = result
            startActivityForResult(
                if (useOpenDocument) intent else Intent.createChooser(intent, title),
                requestCode
            )
        } catch (e: Exception) {
            pendingActivityResult = null
            result.error(
                "INTENT_ERROR",
                e.localizedMessage ?: "Falha ao abrir a galeria de imagens.",
                null
            )
        }
    }

    private fun launchSafDocumentPickerIntent(
        allowedMimes: Array<String>,
        result: MethodChannel.Result
    ) {
        try {
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "*/*"
                putExtra(Intent.EXTRA_MIME_TYPES, allowedMimes)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            pendingActivityResult = result
            startActivityForResult(intent, REQ_PICK_ATTACHMENT_DOCUMENT)
        } catch (e: Exception) {
            pendingActivityResult = null
            result.error(
                "SAF_UNAVAILABLE",
                e.localizedMessage ?: "Não foi possível abrir o seletor de documentos.",
                null
            )
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)

        val validRequest = requestCode == REQ_PICK_GALLERY ||
            requestCode == REQ_CAPTURE_CAMERA ||
            requestCode == REQ_PICK_ATTACHMENT_GALLERY ||
            requestCode == REQ_CAPTURE_ATTACHMENT_CAMERA ||
            requestCode == REQ_PICK_ATTACHMENT_DOCUMENT
        if (!validRequest) return

        val callback = pendingActivityResult ?: return
        pendingActivityResult = null

        val capturedFile = pendingCameraFile
        pendingCameraFile = null

        if (resultCode != Activity.RESULT_OK) {
            capturedFile?.delete()
            callback.success(mapOf("cancelled" to true))
            return
        }

        when (requestCode) {
            REQ_CAPTURE_CAMERA -> {
                handleLegacyCameraOcrResult(capturedFile, data, callback)
            }
            REQ_PICK_GALLERY -> {
                val uri = data?.data
                if (uri == null) {
                    callback.error("NO_IMAGE", "Nenhuma imagem selecionada.", null)
                    return
                }
                handleLegacyGalleryOcrResult(uri, callback)
            }
            REQ_CAPTURE_ATTACHMENT_CAMERA -> {
                handleAttachmentCameraResult(capturedFile, data, pendingStorageSubdir, callback)
            }
            REQ_PICK_ATTACHMENT_GALLERY, REQ_PICK_ATTACHMENT_DOCUMENT -> {
                val uri = data?.data
                if (uri == null) {
                    callback.error("NO_FILE", "Nenhum arquivo selecionado.", null)
                    return
                }
                handleAttachmentSafUriResult(uri, pendingStorageSubdir, callback)
            }
        }
    }

    private fun handleLegacyCameraOcrResult(
        capturedFile: File?,
        data: Intent?,
        callback: MethodChannel.Result
    ) {
        workerExecutor.execute {
            try {
                val file = ensureCameraFilePopulated(capturedFile, data)
                if (file == null || !file.exists() || file.length() == 0L) {
                    postError(callback, "NO_IMAGE", "A câmera não retornou uma foto válida.")
                    return@execute
                }
                val bmp = decodeNormalizedBitmap(file, MAX_OCR_IMAGE_DIMENSION)
                try {
                    val inputImage = InputImage.fromBitmap(bmp, 0)
                    val visionText = Tasks.await(
                        TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
                            .process(inputImage)
                    )
                    val payload = serializeVisionText(
                        visionText = visionText,
                        imageWidth = bmp.width,
                        imageHeight = bmp.height,
                        imagePath = file.absolutePath
                    ).toMutableMap()
                    payload["cancelled"] = false
                    payload["imageSource"] = file.absolutePath
                    payload["engine"] = "google_mlkit_text_recognition_on_device"
                    postSuccess(callback, payload)
                } finally {
                    bmp.recycle()
                }
            } catch (e: Exception) {
                capturedFile?.delete()
                postError(
                    callback,
                    "OCR_PROCESS_ERROR",
                    e.localizedMessage ?: "Falha ao processar foto da câmera."
                )
            }
        }
    }

    private fun handleLegacyGalleryOcrResult(uri: Uri, callback: MethodChannel.Result) {
        workerExecutor.execute {
            var tempCopy: File? = null
            try {
                val cacheFolder = File(cacheDir, CAMERA_CACHE_DIR).apply { mkdirs() }
                val copied = copyUriStreamWithLimit(
                    uri = uri,
                    targetFile = File(cacheFolder, "gal_${System.currentTimeMillis()}.tmp"),
                    maxBytes = MAX_ATTACHMENT_BYTES
                )
                tempCopy = copied.file
                val bmp = decodeNormalizedBitmap(copied.file, MAX_OCR_IMAGE_DIMENSION)
                try {
                    val inputImage = InputImage.fromBitmap(bmp, 0)
                    val visionText = Tasks.await(
                        TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
                            .process(inputImage)
                    )
                    val payload = serializeVisionText(
                        visionText = visionText,
                        imageWidth = bmp.width,
                        imageHeight = bmp.height,
                        imagePath = uri.toString()
                    ).toMutableMap()
                    payload["cancelled"] = false
                    payload["imageSource"] = uri.toString()
                    payload["engine"] = "google_mlkit_text_recognition_on_device"
                    postSuccess(callback, payload)
                } finally {
                    bmp.recycle()
                }
            } catch (e: SizeLimitExceededException) {
                postError(callback, "FILE_TOO_LARGE", e.message ?: "Imagem excede 10 MB.")
            } catch (e: Exception) {
                postError(
                    callback,
                    "OCR_PROCESS_ERROR",
                    e.localizedMessage ?: "Falha ao reconhecer texto da imagem selecionada."
                )
            } finally {
                tempCopy?.delete()
            }
        }
    }

    private fun handleAttachmentCameraResult(
        capturedFile: File?,
        data: Intent?,
        subdir: String,
        callback: MethodChannel.Result
    ) {
        workerExecutor.execute {
            var rawFile: File? = null
            try {
                rawFile = ensureCameraFilePopulated(capturedFile, data)
                if (rawFile == null || !rawFile.exists() || rawFile.length() == 0L) {
                    postError(callback, "NO_IMAGE", "A câmera não retornou uma foto válida.")
                    return@execute
                }

                val normalizedBmp = decodeNormalizedBitmap(rawFile, MAX_OCR_IMAGE_DIMENSION)
                val tempOut = File(cacheDir, "norm_${System.currentTimeMillis()}.jpg")
                try {
                    FileOutputStream(tempOut).use { out ->
                        normalizedBmp.compress(Bitmap.CompressFormat.JPEG, 90, out)
                    }
                } finally {
                    normalizedBmp.recycle()
                }

                val saved = moveToPrivateAttachmentsStorage(
                    sourceFile = tempOut,
                    originalFileName = "foto_${System.currentTimeMillis()}.jpg",
                    mimeType = "image/jpeg",
                    subdir = subdir
                )
                postSuccess(
                    callback,
                    mapOf(
                        "cancelled" to false,
                        "filePath" to saved.file.absolutePath,
                        "relativePath" to saved.relativePath,
                        "fileName" to saved.displayName,
                        "mimeType" to "image/jpeg",
                        "byteSize" to saved.byteSize,
                        "sha256" to saved.sha256,
                        "kind" to "image"
                    )
                )
            } catch (e: SizeLimitExceededException) {
                postError(callback, "FILE_TOO_LARGE", e.message ?: "Foto excede 10 MB.")
            } catch (e: Exception) {
                postError(
                    callback,
                    "CAMERA_SAVE_ERROR",
                    e.localizedMessage ?: "Falha ao salvar fotografia em resolução completa."
                )
            } finally {
                rawFile?.delete()
            }
        }
    }

    private fun handleAttachmentSafUriResult(
        uri: Uri,
        subdir: String,
        callback: MethodChannel.Result
    ) {
        workerExecutor.execute {
            var stagingFile: File? = null
            try {
                val meta = queryUriMetadata(uri)
                if (meta.size != null && meta.size > MAX_ATTACHMENT_BYTES) {
                    postError(
                        callback,
                        "FILE_TOO_LARGE",
                        "O arquivo selecionado possui mais de 10 MB e ultrapassa o limite inicial."
                    )
                    return@execute
                }

                val cacheFolder = File(cacheDir, CAMERA_CACHE_DIR).apply { mkdirs() }
                stagingFile = File(cacheFolder, "saf_${System.currentTimeMillis()}.tmp")
                val copied = copyUriStreamWithLimit(
                    uri = uri,
                    targetFile = stagingFile,
                    maxBytes = MAX_ATTACHMENT_BYTES
                )

                val resolvedName = sanitizeFileName(meta.displayName ?: "anexo_${System.currentTimeMillis()}")
                val resolvedMime = resolveMimeType(
                    rawMime = meta.mimeType ?: contentResolver.getType(uri),
                    fileName = resolvedName
                )
                val kind = classifyKind(resolvedMime, resolvedName)
                if (kind == null) {
                    postError(
                        callback,
                        "UNSUPPORTED_FORMAT",
                        "Formato não suportado ($resolvedName). Use JPG, PNG, WebP, PDF, XLSX, ODS, CSV, TSV, DOCX ou TXT."
                    )
                    return@execute
                }

                val saved: StoredAttachmentResult = if (kind == "image") {
                    // Normaliza EXIF e dimensões em imagens selecionadas para proteger RAM e garantir orientação correta
                    val bmp = decodeNormalizedBitmap(copied.file, MAX_OCR_IMAGE_DIMENSION)
                    val normTmp = File(cacheFolder, "img_norm_${System.currentTimeMillis()}.jpg")
                    try {
                        FileOutputStream(normTmp).use { out ->
                            bmp.compress(Bitmap.CompressFormat.JPEG, 90, out)
                        }
                    } finally {
                        bmp.recycle()
                    }
                    val baseName = if (resolvedName.contains('.')) {
                        resolvedName.substringBeforeLast('.') + ".jpg"
                    } else {
                        "$resolvedName.jpg"
                    }
                    moveToPrivateAttachmentsStorage(
                        sourceFile = normTmp,
                        originalFileName = baseName,
                        mimeType = "image/jpeg",
                        subdir = subdir
                    )
                } else {
                    moveToPrivateAttachmentsStorage(
                        sourceFile = copied.file,
                        originalFileName = resolvedName,
                        mimeType = resolvedMime,
                        subdir = subdir,
                        precomputedSha256 = copied.sha256,
                        precomputedSize = copied.byteSize
                    )
                }

                postSuccess(
                    callback,
                    mapOf(
                        "cancelled" to false,
                        "filePath" to saved.file.absolutePath,
                        "relativePath" to saved.relativePath,
                        "fileName" to saved.displayName,
                        "mimeType" to saved.mimeType,
                        "byteSize" to saved.byteSize,
                        "sha256" to saved.sha256,
                        "kind" to kind
                    )
                )
            } catch (e: SizeLimitExceededException) {
                postError(callback, "FILE_TOO_LARGE", e.message ?: "Arquivo excede o limite de 10 MB.")
            } catch (e: CorruptedFileException) {
                postError(callback, "CORRUPTED_FILE", e.message ?: "Imagem ou documento corrompido.")
            } catch (e: Exception) {
                postError(
                    callback,
                    "SAF_READ_ERROR",
                    e.localizedMessage ?: "Não foi possível importar o arquivo selecionado."
                )
            } finally {
                stagingFile?.delete()
            }
        }
    }

    private fun processImageFileOcrAsync(
        file: File,
        deleteAfterOcr: Boolean,
        result: MethodChannel.Result
    ) {
        workerExecutor.execute {
            try {
                if (!file.exists() || !file.isFile) {
                    postError(result, "FILE_NOT_FOUND", "Arquivo de imagem não encontrado.")
                    return@execute
                }
                if (file.length() > MAX_ATTACHMENT_BYTES) {
                    postError(result, "FILE_TOO_LARGE", "Imagem excede o limite de 10 MB.")
                    return@execute
                }
                val bmp = decodeNormalizedBitmap(file, MAX_OCR_IMAGE_DIMENSION)
                try {
                    val inputImage = InputImage.fromBitmap(bmp, 0)
                    val visionText = Tasks.await(
                        TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
                            .process(inputImage)
                    )
                    val payload = serializeVisionText(
                        visionText = visionText,
                        imageWidth = bmp.width,
                        imageHeight = bmp.height,
                        imagePath = file.absolutePath
                    ).toMutableMap()
                    payload["cancelled"] = false
                    payload["imageSource"] = file.absolutePath
                    payload["engine"] = "google_mlkit_text_recognition_on_device"
                    postSuccess(result, payload)
                } finally {
                    bmp.recycle()
                }
            } catch (e: CorruptedFileException) {
                postError(result, "CORRUPTED_IMAGE", e.message ?: "Imagem inválida ou corrompida.")
            } catch (e: OutOfMemoryError) {
                postError(result, "OOM_IMAGE", "Memória insuficiente para processar a imagem.")
            } catch (e: Exception) {
                postError(
                    result,
                    "MLKIT_OCR_FAILED",
                    e.localizedMessage ?: "Não foi possível reconhecer texto na imagem."
                )
            } finally {
                if (deleteAfterOcr) file.delete()
            }
        }
    }

    private fun processPdfWithOcrAsync(
        file: File,
        maxPages: Int,
        result: MethodChannel.Result
    ) {
        workerExecutor.execute {
            var pfd: ParcelFileDescriptor? = null
            var renderer: PdfRenderer? = null
            try {
                if (!file.exists() || !file.isFile || file.length() == 0L) {
                    postError(result, "INVALID_OR_CORRUPTED_PDF", "Arquivo PDF vazio ou não encontrado.")
                    return@execute
                }
                if (file.length() > MAX_ATTACHMENT_BYTES) {
                    postError(result, "FILE_TOO_LARGE", "Arquivo PDF excede o limite de 10 MB.")
                    return@execute
                }

                pfd = ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
                renderer = PdfRenderer(pfd)
                val totalPages = renderer.pageCount
                if (totalPages <= 0) {
                    postError(result, "INVALID_OR_CORRUPTED_PDF", "PDF sem páginas válidas.")
                    return@execute
                }

                val pagesToProcess = min(totalPages, maxPages)
                val pagesPayload = mutableListOf<Map<String, Any>>()
                val recognizer = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)

                for (pageIndex in 0 until pagesToProcess) {
                    val page = renderer.openPage(pageIndex)
                    var pageBitmap: Bitmap? = null
                    try {
                        val longest = max(page.width, page.height).coerceAtLeast(1)
                        val scale = min(2.2f, MAX_PDF_RENDER_DIMENSION.toFloat() / longest.toFloat())
                            .coerceAtLeast(1.0f)
                        val bmpW = (page.width * scale).roundToInt().coerceAtLeast(1)
                        val bmpH = (page.height * scale).roundToInt().coerceAtLeast(1)

                        pageBitmap = Bitmap.createBitmap(bmpW, bmpH, Bitmap.Config.ARGB_8888)
                        pageBitmap.eraseColor(Color.WHITE)
                        page.render(pageBitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                    } finally {
                        page.close()
                    }

                    try {
                        val bmp = pageBitmap!!
                        val inputImage = InputImage.fromBitmap(bmp, 0)
                        val visionText = Tasks.await(recognizer.process(inputImage))
                        val serialized = serializeVisionText(
                            visionText = visionText,
                            imageWidth = bmp.width,
                            imageHeight = bmp.height,
                            imagePath = file.absolutePath
                        ).toMutableMap()
                        serialized["pageNumber"] = pageIndex + 1
                        pagesPayload.add(serialized)
                    } finally {
                        pageBitmap?.recycle()
                        pageBitmap = null
                    }
                }

                postSuccess(
                    result,
                    mapOf(
                        "totalPages" to totalPages,
                        "processedPages" to pagesToProcess,
                        "truncated" to (totalPages > pagesToProcess),
                        "pages" to pagesPayload,
                        "engine" to "android_pdf_renderer_mlkit"
                    )
                )
            } catch (_: SecurityException) {
                postError(
                    result,
                    "PDF_PASSWORD_PROTECTED",
                    "Este PDF está protegido por senha. Remova a proteção antes de enviar para leitura local."
                )
            } catch (_: OutOfMemoryError) {
                postError(
                    result,
                    "OOM_PDF",
                    "Memória insuficiente para renderizar páginas deste PDF."
                )
            } catch (e: Exception) {
                postError(
                    result,
                    "INVALID_OR_CORRUPTED_PDF",
                    "Não foi possível ler este PDF (arquivo corrompido ou formato inválido)."
                )
            } finally {
                try {
                    renderer?.close()
                } catch (_: Exception) {}
                try {
                    pfd?.close()
                } catch (_: Exception) {}
            }
        }
    }

    private fun prepareImageForGatewayAsync(
        file: File,
        maxDimension: Int,
        jpegQuality: Int,
        maxBase64Chars: Int,
        includeMicroThumbnail: Boolean,
        result: MethodChannel.Result
    ) {
        workerExecutor.execute {
            try {
                if (!file.exists() || !file.isFile) {
                    postError(result, "FILE_NOT_FOUND", "Imagem não encontrada em cache local.")
                    return@execute
                }
                val bmp = decodeNormalizedBitmap(file, maxDimension)
                var base64Data = ""
                var outQuality = jpegQuality
                val width = bmp.width
                val height = bmp.height
                try {
                    val qualities = listOf(jpegQuality, 68, 55, 42).distinct()
                    for (q in qualities) {
                        val baos = ByteArrayOutputStream()
                        bmp.compress(Bitmap.CompressFormat.JPEG, q, baos)
                        val encoded = Base64.encodeToString(baos.toByteArray(), Base64.NO_WRAP)
                        base64Data = encoded
                        outQuality = q
                        if (encoded.length <= maxBase64Chars) {
                            break
                        }
                    }

                    if (base64Data.length > maxBase64Chars) {
                        postError(
                            result,
                            "IMAGE_TOO_LARGE",
                            "Mesmo comprimida, a imagem excedeu o teto de envio do gateway."
                        )
                        return@execute
                    }

                    var microThumbnail: String? = null
                    if (includeMicroThumbnail) {
                        val thumbBmp = scaleBitmapIfNeeded(bmp, 220)
                        try {
                            val tBaos = ByteArrayOutputStream()
                            thumbBmp.compress(Bitmap.CompressFormat.JPEG, 42, tBaos)
                            val candidate = Base64.encodeToString(tBaos.toByteArray(), Base64.NO_WRAP)
                            if (candidate.length <= MAX_THUMBNAIL_BASE64_CHARS) {
                                microThumbnail = candidate
                            }
                        } finally {
                            if (thumbBmp !== bmp) {
                                thumbBmp.recycle()
                            }
                        }
                    }

                    val response = mutableMapOf<String, Any>(
                        "mimeType" to "image/jpeg",
                        "base64Data" to base64Data,
                        "width" to width,
                        "height" to height,
                        "jpegQuality" to outQuality
                    )
                    if (microThumbnail != null) {
                        response["microThumbnailBase64"] = microThumbnail
                    }
                    postSuccess(result, response)
                } finally {
                    bmp.recycle()
                }
            } catch (e: CorruptedFileException) {
                postError(result, "CORRUPTED_IMAGE", e.message ?: "Imagem inválida.")
            } catch (e: Exception) {
                postError(
                    result,
                    "IMAGE_PREP_FAILED",
                    e.localizedMessage ?: "Falha ao comprimir imagem."
                )
            }
        }
    }

    private fun listPrivateCachedAttachmentsAsync(result: MethodChannel.Result) {
        workerExecutor.execute {
            try {
                val root = attachmentsRootDir()
                val filesList = mutableListOf<Map<String, Any>>()
                if (root.exists()) {
                    val rootPrefix = root.canonicalPath + File.separator
                    root.walkTopDown().forEach { f ->
                        if (f.isFile) {
                            val canon = f.canonicalPath
                            if (canon.startsWith(rootPrefix)) {
                                val rel = canon.removePrefix(rootPrefix).replace('\\', '/')
                                filesList.add(
                                    mapOf(
                                        "relativePath" to rel,
                                        "filePath" to f.absolutePath,
                                        "byteSize" to f.length(),
                                        "lastModifiedMs" to f.lastModified()
                                    )
                                )
                            }
                        }
                    }
                }
                postSuccess(result, mapOf("files" to filesList))
            } catch (e: Exception) {
                postError(result, "CACHE_LIST_FAILED", e.localizedMessage ?: "Falha ao listar cache local.")
            }
        }
    }

    private fun prunePrivateAttachmentCacheAsync(
        keepRelativePaths: Set<String>,
        result: MethodChannel.Result
    ) {
        workerExecutor.execute {
            try {
                val normalizedKeep = keepRelativePaths
                    .map { it.trim().replace('\\', '/') }
                    .filter { it.isNotEmpty() }
                    .toSet()
                val root = attachmentsRootDir()
                var deletedCount = 0
                var freedBytes = 0L

                if (root.exists()) {
                    val rootPrefix = root.canonicalPath + File.separator
                    root.walkTopDown().forEach { f ->
                        if (f.isFile) {
                            val canon = f.canonicalPath
                            if (canon.startsWith(rootPrefix)) {
                                val rel = canon.removePrefix(rootPrefix).replace('\\', '/')
                                if (!normalizedKeep.contains(rel)) {
                                    val len = f.length()
                                    if (f.delete()) {
                                        deletedCount++
                                        freedBytes += len
                                    }
                                }
                            }
                        }
                    }
                }
                postSuccess(
                    result,
                    mapOf(
                        "deletedCount" to deletedCount,
                        "freedBytes" to freedBytes
                    )
                )
            } catch (e: Exception) {
                postError(result, "CACHE_PRUNE_FAILED", e.localizedMessage ?: "Falha ao limpar cache não referenciado.")
            }
        }
    }

    private fun deletePrivateCachedAttachmentAsync(
        relativePath: String,
        result: MethodChannel.Result
    ) {
        workerExecutor.execute {
            try {
                val root = attachmentsRootDir()
                val cleanRel = relativePath.trim().replace('\\', '/').trimStart('/')
                if (cleanRel.isEmpty() || cleanRel.contains("..")) {
                    postSuccess(result, false)
                    return@execute
                }
                val target = File(root, cleanRel)
                val rootPrefix = root.canonicalPath + File.separator
                if (!target.canonicalPath.startsWith(rootPrefix)) {
                    postSuccess(result, false)
                    return@execute
                }
                val deleted = if (target.exists() && target.isFile) target.delete() else false
                postSuccess(result, deleted)
            } catch (_: Exception) {
                postSuccess(result, false)
            }
        }
    }

    private fun attachmentsRootDir(): File =
        File(filesDir, ATTACHMENTS_ROOT_DIR).apply { mkdirs() }

    private fun ensureCameraFilePopulated(capturedFile: File?, data: Intent?): File? {
        if (capturedFile != null && capturedFile.exists() && capturedFile.length() > 0L) {
            return capturedFile
        }
        @Suppress("DEPRECATION")
        val fallbackBmp = data?.extras?.get("data") as? Bitmap
        if (fallbackBmp != null) {
            val target = capturedFile ?: File(File(cacheDir, CAMERA_CACHE_DIR).apply { mkdirs() }, "cam_fb_${System.currentTimeMillis()}.jpg")
            FileOutputStream(target).use { out ->
                fallbackBmp.compress(Bitmap.CompressFormat.JPEG, 92, out)
            }
            return target
        }
        return null
    }

    private fun decodeNormalizedBitmap(file: File, maxDimension: Int): Bitmap {
        val boundsOpts = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(file.absolutePath, boundsOpts)
        if (boundsOpts.outWidth <= 0 || boundsOpts.outHeight <= 0) {
            throw CorruptedFileException("Não foi possível decodificar a imagem (arquivo inválido ou corrompido).")
        }

        var sampleSize = 1
        val targetThreshold = (maxDimension * 1.4).roundToInt()
        while ((boundsOpts.outWidth / sampleSize) > targetThreshold ||
            (boundsOpts.outHeight / sampleSize) > targetThreshold
        ) {
            sampleSize *= 2
        }

        val decodeOpts = BitmapFactory.Options().apply {
            inSampleSize = sampleSize
            inPreferredConfig = Bitmap.Config.ARGB_8888
        }
        val decoded = BitmapFactory.decodeFile(file.absolutePath, decodeOpts)
            ?: throw CorruptedFileException("Falha ao carregar os pixels da imagem.")

        val orientation = try {
            ExifInterface(file.absolutePath).getAttributeInt(
                ExifInterface.TAG_ORIENTATION,
                ExifInterface.ORIENTATION_NORMAL
            )
        } catch (_: Exception) {
            ExifInterface.ORIENTATION_NORMAL
        }

        val matrix = Matrix()
        var needsTransform = false
        when (orientation) {
            ExifInterface.ORIENTATION_ROTATE_90 -> {
                matrix.postRotate(90f)
                needsTransform = true
            }
            ExifInterface.ORIENTATION_ROTATE_180 -> {
                matrix.postRotate(180f)
                needsTransform = true
            }
            ExifInterface.ORIENTATION_ROTATE_270 -> {
                matrix.postRotate(270f)
                needsTransform = true
            }
            ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> {
                matrix.postScale(-1f, 1f)
                needsTransform = true
            }
            ExifInterface.ORIENTATION_FLIP_VERTICAL -> {
                matrix.postScale(1f, -1f)
                needsTransform = true
            }
            ExifInterface.ORIENTATION_TRANSPOSE -> {
                matrix.postRotate(90f)
                matrix.postScale(-1f, 1f)
                needsTransform = true
            }
            ExifInterface.ORIENTATION_TRANSVERSE -> {
                matrix.postRotate(270f)
                matrix.postScale(-1f, 1f)
                needsTransform = true
            }
        }

        val oriented = if (needsTransform) {
            val rotated = Bitmap.createBitmap(
                decoded,
                0,
                0,
                decoded.width,
                decoded.height,
                matrix,
                true
            )
            if (rotated !== decoded) {
                decoded.recycle()
            }
            rotated
        } else {
            decoded
        }

        val scaled = scaleBitmapIfNeeded(oriented, maxDimension)
        if (scaled !== oriented) {
            oriented.recycle()
        }
        return scaled
    }

    private fun scaleBitmapIfNeeded(bitmap: Bitmap, maxDimension: Int): Bitmap {
        val longest = max(bitmap.width, bitmap.height)
        if (longest <= maxDimension || longest <= 0) return bitmap
        val ratio = maxDimension.toFloat() / longest.toFloat()
        val newW = (bitmap.width * ratio).roundToInt().coerceAtLeast(1)
        val newH = (bitmap.height * ratio).roundToInt().coerceAtLeast(1)
        return Bitmap.createScaledBitmap(bitmap, newW, newH, true)
    }

    private fun serializeVisionText(
        visionText: Text,
        imageWidth: Int,
        imageHeight: Int,
        imagePath: String
    ): Map<String, Any> {
        val plainLines = mutableListOf<String>()
        val structuredLines = mutableListOf<Map<String, Any>>()

        for (block in visionText.textBlocks) {
            for (line in block.lines) {
                plainLines.add(line.text)
                val lineBox = line.boundingBox
                val words = mutableListOf<Map<String, Any>>()
                for (el in line.elements) {
                    val elBox = el.boundingBox
                    words.add(
                        mapOf(
                            "text" to el.text,
                            "left" to (elBox?.left ?: 0),
                            "top" to (elBox?.top ?: 0),
                            "right" to (elBox?.right ?: 0),
                            "bottom" to (elBox?.bottom ?: 0)
                        )
                    )
                }
                structuredLines.add(
                    mapOf(
                        "text" to line.text,
                        "left" to (lineBox?.left ?: 0),
                        "top" to (lineBox?.top ?: 0),
                        "right" to (lineBox?.right ?: 0),
                        "bottom" to (lineBox?.bottom ?: 0),
                        "elements" to words
                    )
                )
            }
        }

        return mapOf(
            "rawText" to visionText.text,
            "lines" to plainLines,
            "structuredLines" to structuredLines,
            "imageWidth" to imageWidth,
            "imageHeight" to imageHeight,
            "imagePath" to imagePath
        )
    }

    private data class UriMetadata(
        val displayName: String?,
        val size: Long?,
        val mimeType: String?
    )

    private data class CopiedFileResult(
        val file: File,
        val byteSize: Long,
        val sha256: String
    )

    private data class StoredAttachmentResult(
        val file: File,
        val relativePath: String,
        val displayName: String,
        val mimeType: String,
        val byteSize: Long,
        val sha256: String
    )

    private class SizeLimitExceededException(message: String) : Exception(message)
    private class CorruptedFileException(message: String) : Exception(message)

    private fun queryUriMetadata(uri: Uri): UriMetadata {
        var displayName: String? = null
        var size: Long? = null
        val mime = contentResolver.getType(uri)
        try {
            contentResolver.query(
                uri,
                arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE),
                null,
                null,
                null
            )?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val nameIdx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (nameIdx >= 0 && !cursor.isNull(nameIdx)) {
                        displayName = cursor.getString(nameIdx)
                    }
                    val sizeIdx = cursor.getColumnIndex(OpenableColumns.SIZE)
                    if (sizeIdx >= 0 && !cursor.isNull(sizeIdx)) {
                        size = cursor.getLong(sizeIdx)
                    }
                }
            }
        } catch (_: Exception) {}
        return UriMetadata(displayName, size, mime)
    }

    private fun copyUriStreamWithLimit(
        uri: Uri,
        targetFile: File,
        maxBytes: Long
    ): CopiedFileResult {
        val digest = MessageDigest.getInstance("SHA-256")
        var totalBytes = 0L
        val buffer = ByteArray(16 * 1024)

        val stream = contentResolver.openInputStream(uri)
            ?: throw CorruptedFileException("Não foi possível abrir o arquivo selecionado.")

        stream.use { input ->
            FileOutputStream(targetFile).use { output ->
                while (true) {
                    val read = input.read(buffer)
                    if (read <= 0) break
                    totalBytes += read
                    if (totalBytes > maxBytes) {
                        output.flush()
                        targetFile.delete()
                        throw SizeLimitExceededException(
                            "O arquivo excede o limite inicial de ${(maxBytes / (1024 * 1024))} MB."
                        )
                    }
                    digest.update(buffer, 0, read)
                    output.write(buffer, 0, read)
                }
            }
        }

        if (totalBytes <= 0L) {
            targetFile.delete()
            throw CorruptedFileException("O arquivo selecionado está vazio.")
        }

        val shaHex = digest.digest().joinToString("") { "%02x".format(it) }
        return CopiedFileResult(targetFile, totalBytes, shaHex)
    }

    private fun moveToPrivateAttachmentsStorage(
        sourceFile: File,
        originalFileName: String,
        mimeType: String,
        subdir: String,
        precomputedSha256: String? = null,
        precomputedSize: Long? = null
    ): StoredAttachmentResult {
        val byteSize = precomputedSize ?: sourceFile.length()
        if (byteSize > MAX_ATTACHMENT_BYTES) {
            sourceFile.delete()
            throw SizeLimitExceededException("O arquivo excede o limite de 10 MB.")
        }
        val sha256 = precomputedSha256 ?: computeFileSha256(sourceFile)
        val safeName = sanitizeFileName(originalFileName)
        val safeSubdir = sanitizeSubdir(subdir)
        val dir = File(attachmentsRootDir(), safeSubdir).apply { mkdirs() }
        val finalName = "${sha256.take(12)}_$safeName"
        val destFile = File(dir, finalName)

        if (sourceFile.canonicalPath != destFile.canonicalPath) {
            sourceFile.inputStream().use { input ->
                FileOutputStream(destFile).use { output ->
                    input.copyTo(output)
                }
            }
            sourceFile.delete()
        }

        return StoredAttachmentResult(
            file = destFile,
            relativePath = "$safeSubdir/$finalName",
            displayName = safeName,
            mimeType = mimeType,
            byteSize = byteSize,
            sha256 = sha256
        )
    }

    private fun computeFileSha256(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        val buffer = ByteArray(16 * 1024)
        file.inputStream().use { input ->
            while (true) {
                val read = input.read(buffer)
                if (read <= 0) break
                digest.update(buffer, 0, read)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }

    private fun sanitizeSubdir(raw: String): String {
        val clean = raw.replace('\\', '/')
            .split('/')
            .filter { it.isNotBlank() && it != "." && it != ".." }
            .joinToString("/") { part ->
                part.replace(Regex("[^A-Za-z0-9_-]"), "_").take(40)
            }
        return clean.ifEmpty { "default" }
    }

    private fun sanitizeFileName(raw: String): String {
        val cleaned = raw.trim()
            .replace(Regex("[/\\\\:*?\"<>|]"), "_")
            .replace(Regex("\\s+"), " ")
        if (cleaned.isEmpty()) return "anexo_${System.currentTimeMillis()}"
        return if (cleaned.length > 96) cleaned.substring(0, 96) else cleaned
    }

    private fun resolveMimeType(rawMime: String?, fileName: String): String {
        val lowerName = fileName.lowercase(Locale.ROOT)
        if (lowerName.endsWith(".pdf")) return "application/pdf"
        if (lowerName.endsWith(".xlsx")) return "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
        if (lowerName.endsWith(".ods")) return "application/vnd.oasis.opendocument.spreadsheet"
        if (lowerName.endsWith(".csv")) return "text/csv"
        if (lowerName.endsWith(".tsv")) return "text/tab-separated-values"
        if (lowerName.endsWith(".docx")) return "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
        if (lowerName.endsWith(".txt")) return "text/plain"
        if (lowerName.endsWith(".png")) return "image/png"
        if (lowerName.endsWith(".webp")) return "image/webp"
        if (lowerName.endsWith(".jpg") || lowerName.endsWith(".jpeg")) return "image/jpeg"
        return rawMime ?: "application/octet-stream"
    }

    private fun classifyKind(mimeType: String, fileName: String): String? {
        val lower = fileName.lowercase(Locale.ROOT)
        if (mimeType.startsWith("image/") && !mimeType.contains("svg")) {
            return "image"
        }
        if (mimeType == "application/pdf" || lower.endsWith(".pdf")) {
            return "pdf"
        }
        if (mimeType.contains("spreadsheet") ||
            mimeType == "text/csv" ||
            mimeType == "text/comma-separated-values" ||
            mimeType == "text/tab-separated-values" ||
            lower.endsWith(".xlsx") ||
            lower.endsWith(".ods") ||
            lower.endsWith(".csv") ||
            lower.endsWith(".tsv")
        ) {
            return "spreadsheet"
        }
        if (mimeType == "application/vnd.openxmlformats-officedocument.wordprocessingml.document" ||
            mimeType == "text/plain" ||
            lower.endsWith(".docx") ||
            lower.endsWith(".txt")
        ) {
            return "document"
        }
        return null
    }

    private fun postSuccess(callback: MethodChannel.Result, value: Any?) {
        mainHandler.post { callback.success(value) }
    }

    private fun postError(callback: MethodChannel.Result, code: String, message: String) {
        mainHandler.post { callback.error(code, message, null) }
    }

    private fun ensureNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val defaultSound = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)

            fun highChannel(id: String, name: String, desc: String): NotificationChannel {
                return NotificationChannel(id, name, NotificationManager.IMPORTANCE_HIGH).apply {
                    description = desc
                    enableLights(true)
                    lightColor = Color.parseColor("#F078B5")
                    enableVibration(true)
                    vibrationPattern = longArrayOf(0, 180, 90, 180)
                    setSound(defaultSound, audioAttributes)
                }
            }

            manager.createNotificationChannel(
                highChannel(
                    MESSAGES_CHANNEL_ID,
                    "Mensagens e Carinho do Casal",
                    "Notificações instantâneas de mensagens e carinho do seu par"
                )
            )
            manager.createNotificationChannel(
                highChannel(
                    PLANNING_DEFAULT_CHANNEL_ID,
                    "Lembretes e Planejamento",
                    "Lembretes de compromissos, tarefas e datas especiais do casal"
                )
            )
            manager.createNotificationChannel(
                highChannel(
                    CHAT_CHANNEL_ID,
                    "Mensagens do Casal",
                    "Notificações instantâneas estilo WhatsApp para mensagens do seu par"
                )
            )
            manager.createNotificationChannel(
                highChannel(
                    GOALS_CHANNEL_ID,
                    "Metas do Casal",
                    "Alertas quando seu par cria ou atualiza metas compartilhadas"
                )
            )
            manager.createNotificationChannel(
                highChannel(
                    DAILY_QUESTION_CHANNEL_ID,
                    "Pergunta Diária do Casal",
                    "Aviso sigiloso quando seu par responder à Pergunta Diária"
                )
            )
            manager.createNotificationChannel(
                highChannel(
                    NOTIF_CHANNEL_ID,
                    "Planejamento & Rotina do Casal",
                    "Lembretes de compromissos, tarefas, aniversários e escalas do OUR SPACE"
                )
            )
            OurSpaceSyncForegroundService.ensureSyncChannel(this)
        }
    }

    private fun dispatchAndroidNotification(
        id: Int,
        uniqueKey: String,
        title: String,
        body: String,
        channelId: String,
        targetRoute: String?,
        targetRecordId: String?
    ): Boolean {
        return try {
            val dedupPrefs = getSharedPreferences(PREFS_NOTIFIED_IDS, Context.MODE_PRIVATE)
            if (dedupPrefs.getBoolean(uniqueKey, false)) {
                return false
            }

            val tapIntent = Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
                if (!targetRoute.isNullOrBlank()) {
                    putExtra(EXTRA_TARGET_ROUTE, targetRoute)
                }
                if (!targetRecordId.isNullOrBlank()) {
                    putExtra(EXTRA_TARGET_RECORD_ID, targetRecordId)
                }
            }
            val pendingTap = PendingIntent.getActivity(
                this,
                id,
                tapIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )

            val resolvedChannel = when (channelId) {
                MESSAGES_CHANNEL_ID, PLANNING_DEFAULT_CHANNEL_ID, CHAT_CHANNEL_ID, GOALS_CHANNEL_ID, DAILY_QUESTION_CHANNEL_ID, NOTIF_CHANNEL_ID -> channelId
                else -> MESSAGES_CHANNEL_ID
            }

            val builder = NotificationCompat.Builder(this, resolvedChannel)
                .setSmallIcon(R.mipmap.ic_launcher)
                .setContentTitle(title)
                .setContentText(body)
                .setStyle(NotificationCompat.BigTextStyle().bigText(body))
                .setCategory(NotificationCompat.CATEGORY_MESSAGE)
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setDefaults(NotificationCompat.DEFAULT_ALL)
                .setAutoCancel(true)
                .setContentIntent(pendingTap)

            NotificationManagerCompat.from(this).notify(id, builder.build())
            dedupPrefs.edit().putBoolean(uniqueKey, true).apply()
            true
        } catch (_: SecurityException) {
            false
        } catch (_: Exception) {
            false
        }
    }
}
