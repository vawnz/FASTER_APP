// File generated from Firebase project `sample-be6aa` (Android, iOS, Web)
// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions? get currentPlatformOrNull {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
        return macos;
      case TargetPlatform.windows:
      case TargetPlatform.linux:
      default:
        return null;
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyCXNvWk2EI60YyxGxlvN8sLwxjGx3FdP_4',
    appId: '1:190190065204:web:ddfbac322e82682d839c61',
    messagingSenderId: '190190065204',
    projectId: 'sample-be6aa',
    authDomain: 'sample-be6aa.firebaseapp.com',
    storageBucket: 'sample-be6aa.firebasestorage.app',
    measurementId: 'G-VGPGG2YGHP',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyDXn-_E5H50PnAvz8PA9UtDA7Lv1oxYAhk',
    appId: '1:190190065204:android:0ffe71110e31ad4c839c61',
    messagingSenderId: '190190065204',
    projectId: 'sample-be6aa',
    authDomain: 'sample-be6aa.firebaseapp.com',
    storageBucket: 'sample-be6aa.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyC7RndLBKAoETk2XMRwNfnwmP-QXJglH5M',
    appId: '1:190190065204:ios:d152e055a7092398839c61',
    messagingSenderId: '190190065204',
    projectId: 'sample-be6aa',
    authDomain: 'sample-be6aa.firebaseapp.com',
    storageBucket: 'sample-be6aa.firebasestorage.app',
    iosBundleId: 'com.example.resqApp1',
  );

  static const FirebaseOptions macos = FirebaseOptions(
    apiKey: 'AIzaSyC7RndLBKAoETk2XMRwNfnwmP-QXJglH5M',
    appId: '1:190190065204:ios:d152e055a7092398839c61',
    messagingSenderId: '190190065204',
    projectId: 'sample-be6aa',
    authDomain: 'sample-be6aa.firebaseapp.com',
    storageBucket: 'sample-be6aa.firebasestorage.app',
    iosBundleId: 'com.example.resqApp1',
  );
}
