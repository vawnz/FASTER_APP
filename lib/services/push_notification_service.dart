import 'dart:async';
import 'dart:convert';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import '../models/student_profile.dart';
import '../modules/admin/models/distress_signal.dart';
import '../supabase_service.dart';

/// Immutable record of a push notification dispatched by [PushNotificationService].
/// Exposed for automated tests and diagnostic inspection.
class DispatchedPushNotification {
  final int id;
  final String title;
  final String body;
  final String target; // 'admin' or 'user'
  final String eventType; // 'distress', 'dispatched', 'resolved', 'fcm'
  final String? payload;
  final DateTime timestamp;

  const DispatchedPushNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.target,
    required this.eventType,
    this.payload,
    required this.timestamp,
  });
}

/// Top-level Firebase Cloud Messaging background message handler.
/// Must be a top-level function annotated with `@pragma('vm:entry-point')`.
@pragma('vm:entry-point')
Future<void> fasterFirebaseBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (_) {}
  debugPrint(
    '[FASTER Push] Background FCM received: ${message.notification?.title ?? message.data['title']}',
  );
}

/// Cross-platform native OS & Browser push notification service for FASTER.
///
/// Delivers native notifications with the FASTER logo icon across:
/// - Android APK (status bar monochrome cross + full-color FASTER badge largeIcon + FCM)
/// - Web / Vercel deployment (Browser Notification API via Service Worker + FCM Web Push)
/// - macOS desktop (Apple UNUserNotificationCenter with FASTER app icon)
/// - Windows desktop (Windows Toast Notifications with FASTER appLogoOverride icon)
/// - iOS (UNUserNotificationCenter + FCM)
class PushNotificationService {
  static const String _androidChannelId = 'faster_emergency_alerts_v2';
  static const String _androidChannelName = 'FASTER Emergency Alerts';
  static const String _androidChannelDescription =
      'Critical campus distress signals, responder dispatch updates, and resolution alerts.';

  static const String _windowsAppName = 'FASTER';
  static const String _windowsAppUserModelId = 'CvSU.FASTER.EmergencyResponse';
  static const String _windowsGuid = 'a8f3b210-4c9d-4e71-9b12-fa57e2002026';
  static const String _windowsIconAsset = 'assets/faster_notification_icon.png';
  static const String _webIconPath = '/icons/faster_notification_icon.png';

  /// Default Vercel serverless endpoint for remote FCM HTTP v1 delivery
  /// to backgrounded APKs and Web browsers. Can be overridden with
  /// `--dart-define=PUSH_API_URL=https://your-domain.vercel.app/api/send-push`.
  static const String _pushApiUrl = String.fromEnvironment(
    'PUSH_API_URL',
    defaultValue: 'https://fastersurvey.vercel.app/api/send-push',
  );

  /// Optional Web Push VAPID public key (from Firebase Console -> Cloud Messaging -> Web Push certificates).
  static const String _webVapidKey = String.fromEnvironment(
    'FIREBASE_WEB_VAPID_KEY',
    defaultValue: '',
  );

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static bool _isInitialized = false;
  static bool _fcmListenersBound = false;
  static String? _currentFcmToken;
  static final Set<String> _deliveredEventKeys = <String>{};
  static int _notificationCounter = 1000;

  /// Test-visible log of all push notifications dispatched during the session.
  @visibleForTesting
  static final List<DispatchedPushNotification> testNotificationLog =
      <DispatchedPushNotification>[];

  static bool get _isWidgetTest =>
      WidgetsBinding.instance.runtimeType.toString() ==
      'AutomatedTestWidgetsFlutterBinding';

  static bool get _supportsFcmPlatform {
    if (_isWidgetTest) return false;
    if (kIsWeb) return true;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS;
  }

  /// Clears delivered-event deduplication keys when switching accounts or logging in.
  static void resetSessionDedupe() {
    _deliveredEventKeys.clear();
  }

  /// Clears in-memory deduplication & test logs (used in automated tests and sign-out).
  @visibleForTesting
  static void resetForTest() {
    testNotificationLog.clear();
    _deliveredEventKeys.clear();
    _notificationCounter = 1000;
  }

  /// Initializes native notifications across Android, iOS, macOS, Windows, and Web,
  /// and binds Firebase Cloud Messaging foreground listeners when available.
  static Future<void> initialize() async {
    if (_isInitialized) return;
    _isInitialized = true;

    if (_isWidgetTest) return;

    try {
      const androidSettings = AndroidInitializationSettings(
        '@drawable/ic_faster_notification',
      );
      const darwinSettings = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
        defaultPresentAlert: true,
        defaultPresentBanner: true,
        defaultPresentList: true,
        defaultPresentSound: true,
      );
      const windowsSettings = WindowsInitializationSettings(
        appName: _windowsAppName,
        appUserModelId: _windowsAppUserModelId,
        guid: _windowsGuid,
        iconPath: _windowsIconAsset,
      );
      const linuxSettings = LinuxInitializationSettings(
        defaultActionName: 'Open FASTER',
      );
      const webSettings = WebInitializationSettings();

      const initSettings = InitializationSettings(
        android: androidSettings,
        iOS: darwinSettings,
        macOS: darwinSettings,
        windows: windowsSettings,
        linux: linuxSettings,
        web: webSettings,
      );

      final initFuture = _plugin.initialize(
        settings: initSettings,
        onDidReceiveNotificationResponse: (NotificationResponse response) {
          debugPrint('[FASTER Push] Notification tapped: ${response.payload}');
        },
      );
      if (kIsWeb) {
        await initFuture.timeout(const Duration(seconds: 4));
      } else {
        await initFuture;
      }

      // Create the high-importance Android notification channel upfront
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        final androidPlugin = _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        await androidPlugin?.createNotificationChannel(
          const AndroidNotificationChannel(
            _androidChannelId,
            _androidChannelName,
            description: _androidChannelDescription,
            importance: Importance.max,
            playSound: true,
            enableVibration: true,
            enableLights: true,
            ledColor: Color(0xFFDF0D18),
          ),
        );
      }

      // Request permissions on iOS/macOS immediately. On Android 13+, permissions are
      // requested post-frame once the Activity is attached (HomePage / AdminMainScreen / Login).
      // On Web, browsers require a user gesture, so we request inside login/tap flows too.
      if (!kIsWeb && defaultTargetPlatform != TargetPlatform.android) {
        await requestPermissions();
      }
    } catch (e) {
      debugPrint('[FASTER Push] Local notification init notice: $e');
    }

    await _initializeFcmListeners();
  }

  /// Requests OS / browser notification permission cleanly for the active platform.
  /// Safe to call from user gestures (Login, Sign Up, SOS tap, Dispatch tap).
  static Future<bool> requestPermissions() async {
    if (_isWidgetTest) return true;
    if (!_isInitialized) {
      await initialize();
    }

    try {
      if (kIsWeb) {
        final webPlugin = _plugin
            .resolvePlatformSpecificImplementation<
              WebFlutterLocalNotificationsPlugin
            >();
        final granted = await webPlugin?.requestNotificationsPermission();
        return granted ?? false;
      }

      if (defaultTargetPlatform == TargetPlatform.android) {
        final androidPlugin = _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        final granted = await androidPlugin?.requestNotificationsPermission();
        return granted ?? true;
      }

      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final iosPlugin = _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >();
        final granted = await iosPlugin?.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
        return granted ?? false;
      }

      if (defaultTargetPlatform == TargetPlatform.macOS) {
        final macPlugin = _plugin
            .resolvePlatformSpecificImplementation<
              MacOSFlutterLocalNotificationsPlugin
            >();
        final granted = await macPlugin?.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
        return granted ?? false;
      }

      // Windows & Linux desktop do not require an interactive permission dialog.
      return true;
    } catch (e) {
      debugPrint('[FASTER Push] Permission request notice: $e');
      return false;
    }
  }

  static Future<void> _initializeFcmListeners() async {
    if (_fcmListenersBound || !_supportsFcmPlatform) return;
    if (Firebase.apps.isEmpty) return;

    try {
      if (kIsWeb) {
        final supported = await FirebaseMessaging.instance
            .isSupported()
            .timeout(const Duration(seconds: 3), onTimeout: () => false);
        if (!supported) {
          debugPrint('[FASTER Push] Browser does not support FCM Push API (e.g. Safari tab); using Realtime notifications.');
          return;
        }
      }
      _fcmListenersBound = true;
      final messaging = FirebaseMessaging.instance;

      // Ensure iOS/macOS display foreground FCM alerts if ever triggered directly
      if (!kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.iOS ||
              defaultTargetPlatform == TargetPlatform.macOS)) {
        await messaging.setForegroundNotificationPresentationOptions(
          alert: true,
          badge: true,
          sound: true,
        );
      }

      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        final title =
            message.notification?.title ??
            message.data['title']?.toString() ??
            'FASTER Emergency Alert';
        final body =
            message.notification?.body ??
            message.data['body']?.toString() ??
            'Open FASTER for live emergency details.';
        final eventKey = message.data['event_key']?.toString();
        final target = message.data['target']?.toString() ?? 'user';

        unawaited(
          showNativeNotification(
            title: title,
            body: body,
            target: target,
            eventType: 'fcm',
            dedupeKey: eventKey,
            payload: jsonEncode(message.data),
            urgent: target == 'admin',
          ),
        );
      });

      messaging.onTokenRefresh.listen((newToken) {
        _currentFcmToken = newToken;
        if (currentStudent.studentId.isNotEmpty) {
          unawaited(
            SupabaseService.upsertDeviceToken(
              studentId: currentStudent.studentId,
              userRole: currentStudent.userRole,
              fcmToken: newToken,
              platform: _platformTag(),
            ),
          );
        }
      });
    } catch (e) {
      debugPrint('[FASTER Push] FCM listener setup notice: $e');
    }
  }

  /// Registers the current device's FCM token in Supabase for the signed-in user or admin
  /// and ensures OS/browser notification permissions are requested.
  static Future<void> registerDeviceForUser({
    required String studentId,
    required String userRole,
  }) async {
    if (_isWidgetTest) return;

    await requestPermissions();

    if (!_supportsFcmPlatform || Firebase.apps.isEmpty) return;

    try {
      if (kIsWeb) {
        final supported = await FirebaseMessaging.instance
            .isSupported()
            .timeout(const Duration(seconds: 3), onTimeout: () => false);
        if (!supported) return;
      }
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      String? token;
      if (kIsWeb) {
        token = _webVapidKey.isNotEmpty
            ? await messaging.getToken(vapidKey: _webVapidKey)
            : await messaging.getToken();
      } else {
        token = await messaging.getToken();
      }

      if (token != null && token.isNotEmpty) {
        _currentFcmToken = token;
        await SupabaseService.upsertDeviceToken(
          studentId: studentId,
          userRole: userRole,
          fcmToken: token,
          platform: _platformTag(),
        );
      }
    } catch (e) {
      // On Web without a VAPID key or on offline devices, local notifications
      // driven by Supabase Realtime/polling still work seamlessly.
      debugPrint('[FASTER Push] FCM token registration notice: $e');
    }
  }

  /// Removes this device's FCM token from Supabase on Sign Out and clears dedupe state.
  static Future<void> unregisterCurrentDevice() async {
    _deliveredEventKeys.clear();
    if (_isWidgetTest) return;

    final token = _currentFcmToken;
    _currentFcmToken = null;
    if (token != null && token.isNotEmpty) {
      try {
        await SupabaseService.deleteDeviceToken(token);
      } catch (e) {
        debugPrint('[FASTER Push] Device token cleanup notice: $e');
      }
    }
  }

  /// Fires a native push notification to a signed-in Admin (FAST Officer) when a
  /// new distress signal arrives.
  static Future<void> notifyAdminDistress(DistressSignal signal) async {
    final floorLabel = signal.floor == 0 ? 'Ground Floor' : 'Second Floor';
    final title = 'DISTRESS SIGNAL — $floorLabel';
    final body =
        '${signal.studentName} needs help at ${signal.roomName} (${signal.program}).';
    final normId =
        SupabaseService.toNumericDbId(signal.studentId)?.toString() ??
            signal.studentId.trim();
    final dedupeKey = 'admin:distress:$normId:${signal.reqTime}';

    await showNativeNotification(
      title: title,
      body: body,
      target: 'admin',
      eventType: 'distress',
      dedupeKey: dedupeKey,
      payload: jsonEncode({
        'type': 'distress',
        'signalId': signal.id,
        'studentId': signal.studentId,
        'roomName': signal.roomName,
        'floor': signal.floor,
      }),
      urgent: true,
    );
  }

  /// Fires a native push notification to the signed-in User (Student/Faculty/Staff)
  /// when an Admin taps DISPATCH TEAM.
  static Future<void> notifyUserDispatched({
    required String studentId,
    required String roomName,
    required int floor,
    required String reqTime,
  }) async {
    final floorLabel = floor == 0 ? 'Ground Floor' : 'Second Floor';
    const title = 'F.A.S.T. is on the way';
    final body =
        'Responders have been dispatched to $roomName ($floorLabel). Stay calm and remain in place.';
    final normId =
        SupabaseService.toNumericDbId(studentId)?.toString() ?? studentId.trim();
    final dedupeKey = 'user:dispatched:$normId:$reqTime';

    await showNativeNotification(
      title: title,
      body: body,
      target: 'user',
      eventType: 'dispatched',
      dedupeKey: dedupeKey,
      payload: jsonEncode({
        'type': 'dispatched',
        'studentId': studentId,
        'roomName': roomName,
        'floor': floor,
      }),
      urgent: true,
    );
  }

  /// Fires a native push notification to the signed-in User (Student/Faculty/Staff)
  /// when an Admin taps RESOLVE.
  static Future<void> notifyUserResolved({
    required String studentId,
    required String roomName,
    required int floor,
    required String reqTime,
  }) async {
    final floorLabel = floor == 0 ? 'Ground Floor' : 'Second Floor';
    const title = 'F.A.S.T. resolved the issue.';
    final body =
        'Your distress signal at $roomName ($floorLabel) has been marked as resolved by F.A.S.T. Officers. Open FASTER to confirm.';
    final normId =
        SupabaseService.toNumericDbId(studentId)?.toString() ?? studentId.trim();
    final dedupeKey = 'user:resolved:$normId:$reqTime';

    await showNativeNotification(
      title: title,
      body: body,
      target: 'user',
      eventType: 'resolved',
      dedupeKey: dedupeKey,
      payload: jsonEncode({
        'type': 'resolved',
        'studentId': studentId,
        'roomName': roomName,
        'floor': floor,
      }),
      urgent: true,
    );
  }

  /// Triggers the Vercel `/api/send-push` FCM HTTP v1 bridge so backgrounded
  /// Android APKs and Web browsers also receive the alert immediately.
  static Future<void> triggerRemotePush({
    required String title,
    required String body,
    required String target, // 'admin' or 'user'
    required String eventType,
    String? targetStudentId,
    String? eventKey,
    Map<String, dynamic>? extraData,
  }) async {
    if (_isWidgetTest) return;
    if (_pushApiUrl.isEmpty) return;

    try {
      final uri = Uri.parse(_pushApiUrl);
      await http
          .post(
            uri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'title': title,
              'body': body,
              'target': target,
              'eventType': eventType,
              if (targetStudentId != null && targetStudentId.isNotEmpty)
                'studentId': targetStudentId,
              if (eventKey != null && eventKey.isNotEmpty) 'eventKey': eventKey,
              'data': ?extraData,
            }),
          )
          .timeout(const Duration(seconds: 6));
    } catch (e) {
      // Never block UI or fail if offline or if remote push backend isn't configured yet.
      debugPrint('[FASTER Push] Remote push relay notice: $e');
    }
  }

  /// Displays a native OS / Browser notification configured with the FASTER logo icon
  /// for Android, iOS, macOS, Windows, Linux, and Web.
  static Future<void> showNativeNotification({
    required String title,
    required String body,
    required String target,
    required String eventType,
    String? dedupeKey,
    String? payload,
    bool urgent = true,
  }) async {
    if (dedupeKey != null && dedupeKey.isNotEmpty) {
      if (_deliveredEventKeys.contains(dedupeKey)) {
        return;
      }
      _deliveredEventKeys.add(dedupeKey);
    }

    final int id = _nextNotificationId();

    testNotificationLog.add(
      DispatchedPushNotification(
        id: id,
        title: title,
        body: body,
        target: target,
        eventType: eventType,
        payload: payload,
        timestamp: DateTime.now(),
      ),
    );

    if (_isWidgetTest) return;

    if (!_isInitialized) {
      await initialize();
    }

    try {
      // On Android 13+, ensure runtime notification permission is granted before showing
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        final androidPlugin = _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        final enabled = await androidPlugin?.areNotificationsEnabled();
        if (enabled == false) {
          await androidPlugin?.requestNotificationsPermission();
        }
      }

      // On Web, verify permission & gracefully ask if not yet granted
      if (kIsWeb) {
        final webPlugin = _plugin
            .resolvePlatformSpecificImplementation<
              WebFlutterLocalNotificationsPlugin
            >();
        if (webPlugin != null &&
            webPlugin.permissionStatus != WebNotificationPermission.granted) {
          final granted = await webPlugin.requestNotificationsPermission();
          if (granted != true) {
            debugPrint(
              '[FASTER Push] Web notification permission not granted yet.',
            );
            return;
          }
        }
      }

      final notificationDetails = _buildNotificationDetails(
        body: body,
        urgent: urgent,
      );

      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: notificationDetails,
        payload: payload,
      );
    } catch (e) {
      debugPrint('[FASTER Push] Primary display failed ($e); trying safe fallback');
      try {
        // Fallback without largeIcon in case an OEM Android build strips or rejects the large drawable
        final fallbackDetails = NotificationDetails(
          android: AndroidNotificationDetails(
            _androidChannelId,
            _androidChannelName,
            channelDescription: _androidChannelDescription,
            icon: '@drawable/ic_faster_notification',
            color: const Color(0xFFDF0D18),
            importance: Importance.max,
            priority: Priority.max,
            playSound: true,
            enableVibration: true,
          ),
          iOS: const DarwinNotificationDetails(
            presentAlert: true,
            presentBanner: true,
            presentList: true,
            presentSound: true,
          ),
          macOS: const DarwinNotificationDetails(
            presentAlert: true,
            presentBanner: true,
            presentList: true,
            presentSound: true,
          ),
        );
        await _plugin.show(
          id: id,
          title: title,
          body: body,
          notificationDetails: fallbackDetails,
          payload: payload,
        );
      } catch (fbErr) {
        debugPrint('[FASTER Push] Fallback notification display notice: $fbErr');
      }
    }
  }

  static NotificationDetails _buildNotificationDetails({
    required String body,
    required bool urgent,
  }) {
    final androidDetails = AndroidNotificationDetails(
      _androidChannelId,
      _androidChannelName,
      channelDescription: _androidChannelDescription,
      icon: '@drawable/ic_faster_notification',
      largeIcon: const DrawableResourceAndroidBitmap('ic_faster_logo'),
      color: const Color(0xFFDF0D18),
      importance: Importance.max,
      priority: Priority.max,
      playSound: true,
      enableVibration: true,
      enableLights: true,
      ledColor: const Color(0xFFDF0D18),
      ledOnMs: 700,
      ledOffMs: 500,
      styleInformation: BigTextStyleInformation(body),
      category: urgent
          ? AndroidNotificationCategory.alarm
          : AndroidNotificationCategory.status,
      visibility: NotificationVisibility.public,
      ticker: 'FASTER Alert',
    );

    final darwinDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBanner: true,
      presentList: true,
      presentSound: true,
      presentBadge: true,
      subtitle: 'FASTER Campus Emergency Response',
      interruptionLevel: urgent
          ? InterruptionLevel.timeSensitive
          : InterruptionLevel.active,
    );

    WindowsNotificationDetails? windowsDetails;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows) {
      windowsDetails = WindowsNotificationDetails(
        subtitle: 'FASTER Emergency Response',
        duration: urgent
            ? WindowsNotificationDuration.long
            : WindowsNotificationDuration.short,
        scenario: urgent ? WindowsNotificationScenario.urgent : null,
        images: <WindowsImage>[
          WindowsImage(
            WindowsImage.getAssetUri(_windowsIconAsset),
            altText: 'FASTER Logo',
            placement: WindowsImagePlacement.appLogoOverride,
          ),
        ],
      );
    }

    final webDetails = WebNotificationDetails(
      iconUrl: Uri.parse(_webIconPath),
      badgeUrl: Uri.parse(_webIconPath),
      requireInteraction: urgent,
      renotify: true,
      timestamp: DateTime.now(),
    );

    const linuxDetails = LinuxNotificationDetails(
      urgency: LinuxNotificationUrgency.critical,
    );

    return NotificationDetails(
      android: androidDetails,
      iOS: darwinDetails,
      macOS: darwinDetails,
      windows: windowsDetails,
      web: webDetails,
      linux: linuxDetails,
    );
  }

  static int _nextNotificationId() {
    _notificationCounter = (_notificationCounter + 1) % 2147483000;
    if (_notificationCounter < 1000) _notificationCounter = 1000;
    return _notificationCounter;
  }

  static String _platformTag() {
    if (kIsWeb) return 'web';
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'android';
      case TargetPlatform.iOS:
        return 'ios';
      case TargetPlatform.macOS:
        return 'macos';
      case TargetPlatform.windows:
        return 'windows';
      case TargetPlatform.linux:
        return 'linux';
      case TargetPlatform.fuchsia:
        return 'fuchsia';
    }
  }
}
