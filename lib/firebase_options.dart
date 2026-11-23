// File generated from ios/Runner/GoogleService-Info.plist and android/app/google-services.json
// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions? get currentPlatformOrNull {
    if (kIsWeb) {
      return null;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
      case TargetPlatform.windows:
      case TargetPlatform.linux:
      default:
        return null;
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyDXn-_E5H50PnAvz8PA9UtDA7Lv1oxYAhk',
    appId: '1:190190065204:android:0ffe71110e31ad4c839c61',
    messagingSenderId: '190190065204',
    projectId: 'sample-be6aa',
    storageBucket: 'sample-be6aa.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyC7RndLBKAoETk2XMRwNfnwmP-QXJglH5M',
    appId: '1:190190065204:ios:d152e055a7092398839c61',
    messagingSenderId: '190190065204',
    projectId: 'sample-be6aa',
    storageBucket: 'sample-be6aa.firebasestorage.app',
    iosBundleId: 'com.example.resqApp1',
  );
}
