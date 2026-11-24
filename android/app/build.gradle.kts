import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    // END: FlutterFire Configuration
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "br.com.ourspace.our_space"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "br.com.ourspace.our_space"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    val keystorePropertiesFile = rootProject.file("key.properties")
    val keystoreProperties = Properties()
    if (keystorePropertiesFile.exists()) {
        FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
    }

    val releaseStoreFilePath =
        keystoreProperties.getProperty("storeFile")?.trim()
            ?: System.getenv("OURSPACE_KEYSTORE_PATH")?.trim()
    val releaseStorePassword =
        keystoreProperties.getProperty("storePassword")?.trim()
            ?: System.getenv("OURSPACE_KEYSTORE_PASSWORD")?.trim()
    val releaseKeyAlias =
        keystoreProperties.getProperty("keyAlias")?.trim()
            ?: System.getenv("OURSPACE_KEY_ALIAS")?.trim()
    val releaseKeyPassword =
        keystoreProperties.getProperty("keyPassword")?.trim()
            ?: System.getenv("OURSPACE_KEY_PASSWORD")?.trim()

    val resolvedStoreFile = releaseStoreFilePath?.takeIf { it.isNotEmpty() }?.let { file(it) }
    val hasReleaseSigning =
        resolvedStoreFile != null &&
            resolvedStoreFile.exists() &&
            !releaseStorePassword.isNullOrEmpty() &&
            !releaseKeyAlias.isNullOrEmpty() &&
            !releaseKeyPassword.isNullOrEmpty()

    if (hasReleaseSigning) {
        signingConfigs {
            create("release") {
                storeFile = resolvedStoreFile
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildTypes {
        release {
            // Otimização de tamanho e desempenho em Release (R8 + shrinkResources)
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )

            // Somente assina release quando android/key.properties (ou env vars) e o .jks real existirem.
            // Nunca reutiliza chave de debug como assinatura de producao.
            if (hasReleaseSigning) {
                signingConfig = signingConfigs.getByName("release")
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    implementation("com.google.mlkit:text-recognition:16.0.1")
}
