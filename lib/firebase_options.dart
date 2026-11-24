// File generated for FlutterFire configuration from android/app/google-services.json
// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Default [FirebaseOptions] for use with your Firebase apps.
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError(
        'DefaultFirebaseOptions have not been configured for web - '
        'OUR SPACE is an Android-only native application.',
      );
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are only configured for Android in OUR SPACE.',
        );
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyCCJRCwYt87rx4lQMEWe3pnW9Bj6kMAriM',
    appId: '1:1073744183431:android:903d0c50faec1c4b4b7822',
    messagingSenderId: '1073744183431',
    projectId: 'our-space-20d65',
    storageBucket: 'our-space-20d65.firebasestorage.app',
  );
}
