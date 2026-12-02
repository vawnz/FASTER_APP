import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'firebase_options.dart';
import 'supabase_service.dart';
import 'core/constants.dart';
import 'services/push_notification_service.dart';
import 'modules/auth/login_screen.dart';
import 'modules/home/home_screen.dart';
import 'modules/admin/services/distress_sync_service.dart';

// Calling Modules
export 'core/constants.dart';
export 'models/student_profile.dart';
export 'services/push_notification_service.dart';
export 'widgets/glass_widgets.dart';
export 'widgets/resq_logo.dart';
export 'modules/auth/login_screen.dart';
export 'modules/auth/terms_and_conditions_screen.dart';
export 'modules/home/home_screen.dart';
export 'modules/map/map_screen.dart';
export 'modules/map/base_map_painter.dart';
export 'modules/map/ground_floor.dart';
export 'modules/map/second_floor.dart';
export 'modules/map/map_search.dart';
export 'modules/contacts/contacts_screen.dart';
export 'modules/what_to_do/what_to_do_screen.dart';
export 'modules/profile/profile_screen.dart';
export 'modules/admin/admin_main_screen.dart';
export 'modules/admin/admin_home_tab.dart';
export 'modules/admin/admin_history_tab.dart';
export 'modules/admin/admin_profile_tab.dart';
export 'modules/admin/models/distress_signal.dart';
export 'modules/admin/services/distress_sync_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Mount UI immediately so slow network, Safari Service Workers, or third-party SDK
  // initialization can NEVER cause a blank white screen on Web, iOS, Android, or Desktop.
  runApp(const CardApp());

  unawaited(_bootstrapServices());
}

Future<void> _bootstrapServices() async {
  try {
    final firebaseOptions = DefaultFirebaseOptions.currentPlatformOrNull;
    if (firebaseOptions != null && Firebase.apps.isEmpty) {
      await Firebase.initializeApp(options: firebaseOptions)
          .timeout(const Duration(seconds: 6));
    }
    if (!kIsWeb && Firebase.apps.isNotEmpty) {
      FirebaseMessaging.onBackgroundMessage(fasterFirebaseBackgroundHandler);
    }
  } catch (e, stack) {
    debugPrint('Firebase initialization error: $e\n$stack');
  }

  try {
    await SupabaseService.initialize().timeout(const Duration(seconds: 6));
  } catch (e) {
    debugPrint('Supabase initialization notice: $e');
  }

  try {
    await PushNotificationService.initialize()
        .timeout(const Duration(seconds: 6));
  } catch (e) {
    debugPrint('PushNotificationService initialization notice: $e');
  }

  try {
    await DistressSyncService.initialize();
  } catch (e) {
    debugPrint('DistressSyncService initialization notice: $e');
  }
}

class CardApp extends StatelessWidget {
  const CardApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: appThemeMode,
      builder: (context, currentMode, _) {
        return MaterialApp(
          title: 'FASTER',
          debugShowCheckedModeBanner: false,
          themeMode: currentMode,
          theme: ThemeData(
            useMaterial3: true,
            brightness: Brightness.light,
            colorScheme: ColorScheme.fromSeed(
              seedColor: kGoogleRed,
              primary: kGoogleRed,
              brightness: Brightness.light,
            ),
            scaffoldBackgroundColor: const Color(0xFFF1F4F8),
          ),
          darkTheme: ThemeData(
            useMaterial3: true,
            brightness: Brightness.dark,
            colorScheme: ColorScheme.fromSeed(
              seedColor: kGoogleRed,
              primary: kGoogleRed,
              brightness: Brightness.dark,
            ),
            scaffoldBackgroundColor: const Color(0xFF0A0B0E),
          ),
          home: const AuthSplashScreen(),
        );
      },
    );
  }
}

typedef FASTER = CardApp;
typedef HomeScreen = HomePage;
typedef SplashScreen = AuthSplashScreen;
