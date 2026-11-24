# Regras R8 / ProGuard — OUR SPACE (Release)
# Preserva classes nativas Flutter, Firebase e ML Kit OCR usadas pelo app.

-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-keep class br.com.ourspace.our_space.MainActivity { *; }

# ML Kit Text Recognition
-keep class com.google.mlkit.** { *; }
-dontwarn com.google.mlkit.**

# Firebase / Play Services / Flutter Deferred Components (não usados no app)
-dontwarn com.google.firebase.**
-dontwarn com.google.android.gms.**
-dontwarn com.google.android.play.core.**
-dontwarn javax.annotation.**
