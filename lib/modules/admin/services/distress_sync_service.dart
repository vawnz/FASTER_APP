import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../models/student_profile.dart';
import '../../../services/push_notification_service.dart';
import '../../../supabase_service.dart';
import '../models/distress_signal.dart';

/// Represents the live emergency response feedback displayed to the user who
/// submitted a distress signal (Active -> Dispatched -> Resolved).
class UserDistressFeedback {
  final String studentId;
  final String roomName;
  final int floor;
  final double posX;
  final double posY;
  final DistressStatus status;
  final String reqTime;
  final DateTime updatedAt;

  const UserDistressFeedback({
    required this.studentId,
    required this.roomName,
    required this.floor,
    this.posX = 0.5,
    this.posY = 0.5,
    required this.status,
    required this.reqTime,
    required this.updatedAt,
  });

  String get floorLabel => floor == 0 ? 'Ground Floor' : 'Second Floor';

  String get statusTitle {
    switch (status) {
      case DistressStatus.active:
        return 'Waiting for F.A.S.T.';
      case DistressStatus.dispatched:
        return 'F.A.S.T. is on the way';
      case DistressStatus.resolved:
        return 'F.A.S.T. resolved the issue.';
    }
  }
}

class DistressSyncService {
  static final ValueNotifier<List<DistressSignal>> activeSignalsNotifier =
      ValueNotifier<List<DistressSignal>>([]);

  static final ValueNotifier<List<EmergencyHistoryRecord>> historyRecordsNotifier =
      ValueNotifier<List<EmergencyHistoryRecord>>([]);

  static final ValueNotifier<DistressSignal?> newAlertNotifier =
      ValueNotifier<DistressSignal?>(null);

  /// Live status notifier for the currently logged-in user (Student / Faculty / Staff)
  static final ValueNotifier<UserDistressFeedback?> userFeedbackNotifier =
      ValueNotifier<UserDistressFeedback?>(null);

  static String? _dismissedResolvedKey;
  static String? _lastFeedbackUserId;

  static RealtimeChannel? _realtimeChannel;
  static Timer? _pollingTimer;
  static bool _isInitialized = false;

  /// Tracks signals already pushed to the currently logged-in Admin (`studentId|reqTime`).
  /// Only populated while `_isCurrentSessionAdmin` is true so signals loaded on the Login
  /// screen never suppress Admin notifications after sign-in.
  static final Set<String> _notifiedAdminSignalKeys = <String>{};

  /// Tracks the exact `reqTime` that was resolved locally per student ID so in-flight
  /// polling doesn't resurrect a just-resolved signal, while any NEW distress signal from
  /// the same student (with a newer `reqTime`) immediately lifts the tombstone.
  static final Map<String, String> _resolvedReqTimeByStudent = <String, String>{};

  static bool get _isWidgetTest =>
      WidgetsBinding.instance.runtimeType.toString() ==
      'AutomatedTestWidgetsFlutterBinding';

  static String _normalizedKey(String studentId) {
    final numeric = SupabaseService.toNumericDbId(studentId);
    return numeric?.toString() ?? studentId.trim();
  }

  /// Initialize real-time synchronization and polling
  static Future<void> initialize() async {
    if (_isInitialized) {
      if (!_isWidgetTest && (_pollingTimer == null || !_pollingTimer!.isActive)) {
        _startRealtimeChannel();
        _startPollingTimer();
      }
      return;
    }
    _isInitialized = true;

    // Initial fetch
    await refresh();

    // Start Realtime channel & background polling if not running under automated test
    if (!_isWidgetTest) {
      _startRealtimeChannel();
      _startPollingTimer();
    }
  }

  /// Called right after Login / Sign Up so Admin or User starts with fresh notification
  /// and sync tracking for the newly authenticated account.
  static Future<void> onSessionChanged() async {
    _notifiedAdminSignalKeys.clear();
    _resolvedReqTimeByStudent.clear();
    _dismissedResolvedKey = null;
    _lastFeedbackUserId = currentStudent.studentId;
    userFeedbackNotifier.value = null;
    newAlertNotifier.value = null;
    PushNotificationService.resetSessionDedupe();

    await initialize();
    await refresh();
  }

  /// Sends a distress signal from user to Supabase & notifies Admins
  static Future<bool> sendDistressSignal({
    required String studentId,
    required String studentName,
    required String program,
    required String yearLevel,
    required String phoneNumber,
    required String roomName,
    required int floor,
    required double posX,
    required double posY,
    required String emergencyType,
    String section = 'Section A',
    String? userRole,
  }) async {
    final now = DateTime.now();
    final String signalId = 'DS-${now.millisecondsSinceEpoch}';
    final String reqTimeIso = now.toIso8601String();
    final String formattedTime =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final String resolvedRole = (userRole != null && userRole.trim().isNotEmpty)
        ? userRole.trim().toUpperCase()
        : (currentStudent.userRole.trim().isNotEmpty
            ? currentStudent.userRole.trim().toUpperCase()
            : 'STUDENT');

    final distress = DistressSignal(
      id: signalId,
      studentId: studentId,
      studentName: studentName,
      program: program,
      yearLevel: yearLevel,
      phoneNumber: phoneNumber,
      floor: floor,
      roomName: roomName,
      position: Offset(posX, posY),
      emergencyType: emergencyType,
      urgency: DistressUrgency.critical,
      status: DistressStatus.active,
      reqTime: reqTimeIso,
      userRole: resolvedRole,
      timestamp: now,
    );

    final historyItem = EmergencyHistoryRecord(
      id: signalId,
      studentId: studentId,
      completeName: studentName,
      program: program,
      yearLevel: yearLevel,
      userReqTime:
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} $formattedTime:00',
      roomName: roomName,
      floor: floor,
      emergencyCategory: emergencyType,
      status: 'ACTIVE DISTRESS',
      responderNotes: 'Live request transmitted by user via FASTER App.',
    );

    // 1. Immediately reflect in memory for instant local UI responsiveness
    final normId = _normalizedKey(studentId);
    _resolvedReqTimeByStudent.remove(normId);
    _dismissedResolvedKey = null;

    // Replace any older active entry for the same student instead of duplicating
    activeSignalsNotifier.value = [
      distress,
      ...activeSignalsNotifier.value
          .where((s) => _normalizedKey(s.studentId) != normId),
    ];
    historyRecordsNotifier.value = [historyItem, ...historyRecordsNotifier.value];

    // Update user-end status interface immediately to "Waiting for F.A.S.T."
    if (_matchesCurrentUser(studentId)) {
      _lastFeedbackUserId = currentStudent.studentId;
      userFeedbackNotifier.value = UserDistressFeedback(
        studentId: studentId,
        roomName: roomName,
        floor: floor,
        posX: posX,
        posY: posY,
        status: DistressStatus.active,
        reqTime: reqTimeIso,
        updatedAt: now,
      );
    }

    // 2. Trigger high-priority native push notification if this device is an Admin session
    //    AND relay remote FCM push to backgrounded Admin APKs / Web browsers
    if (_isCurrentSessionAdmin) {
      _notifiedAdminSignalKeys.add('$normId|$reqTimeIso');
    }
    triggerAlertNotification(distress);

    final floorLabel = floor == 0 ? 'Ground Floor' : 'Second Floor';
    unawaited(
      PushNotificationService.triggerRemotePush(
        title: 'DISTRESS SIGNAL — $floorLabel',
        body: '$studentName needs help at $roomName ($program • $formattedTime).',
        target: 'admin',
        eventType: 'distress',
        eventKey: 'admin:distress:$normId:$reqTimeIso',
        extraData: {
          'signalId': signalId,
          'studentId': studentId,
          'roomName': roomName,
          'floor': floor.toString(),
        },
      ),
    );

    // 3. Persist in Supabase (fast_stud_info, user_request, fast_stud_record)
    try {
      await SupabaseService.sendDistressSignal(
        studentId: studentId,
        studentName: studentName,
        program: program,
        yearLevel: yearLevel,
        phoneNumber: phoneNumber,
        roomName: roomName,
        floor: floor,
        posX: posX,
        posY: posY,
        emergencyType: emergencyType,
        section: section,
        userRole: resolvedRole,
      );
      await refresh();
    } catch (e) {
      debugPrint('Supabase insert warning: $e');
    }

    return true;
  }

  static bool get _isCurrentSessionAdmin {
    final role = currentStudent.userRole.toUpperCase();
    return role == 'ADMIN' ||
        role == 'OFFICER' ||
        currentStudent.studentId == 'admin00';
  }

  /// Triggers haptic, sound, and native OS/browser push notification on admin sessions
  static void triggerAlertNotification(DistressSignal signal) {
    newAlertNotifier.value = signal;

    // Only dispatch the Admin distress push notification to signed-in FAST Officers
    if (!_isCurrentSessionAdmin) return;

    try {
      HapticFeedback.heavyImpact();
      SystemSound.play(SystemSoundType.alert);
    } catch (_) {}

    unawaited(PushNotificationService.notifyAdminDistress(signal));
  }

  /// Dismisses active alert notifier
  static void clearAlertNotification() {
    newAlertNotifier.value = null;
  }

  /// Confirms and clears the user-end status card (after the user confirms resolution)
  static void dismissUserFeedback() {
    final current = userFeedbackNotifier.value;
    if (current != null) {
      _dismissedResolvedKey =
          '${_normalizedKey(current.studentId)}|${current.reqTime}';
    }
    userFeedbackNotifier.value = null;
  }

  /// Resets user feedback state when switching accounts or signing out
  static void resetUserFeedbackForSession() {
    _dismissedResolvedKey = null;
    _lastFeedbackUserId = null;
    _notifiedAdminSignalKeys.clear();
    userFeedbackNotifier.value = null;
  }

  static bool _matchesCurrentUser(String candidateId) {
    final curId = currentStudent.studentId.trim();
    if (curId.isEmpty || curId == 'admin00') return false;
    if (candidateId.trim() == curId) return true;
    final numCandidate = SupabaseService.toNumericDbId(candidateId);
    final numCur = SupabaseService.toNumericDbId(curId);
    return numCandidate != null && numCur != null && numCandidate == numCur;
  }

  /// Dispatches the F.A.S.T. team for an active distress signal & syncs status to Supabase
  static Future<void> dispatchDistressSignal(
    String studentId, {
    String? signalId,
  }) async {
    String roomName = 'Campus Grounds';
    int floor = 0;
    double posX = 0.5;
    double posY = 0.5;
    String reqTime = DateTime.now().toIso8601String();
    final normId = _normalizedKey(studentId);

    final updatedList = activeSignalsNotifier.value.map((s) {
      if (_normalizedKey(s.studentId) == normId ||
          (signalId != null && s.id == signalId)) {
        s.status = DistressStatus.dispatched;
        roomName = s.roomName;
        floor = s.floor;
        posX = s.position.dx;
        posY = s.position.dy;
        reqTime = s.reqTime;
      }
      return s;
    }).toList();
    activeSignalsNotifier.value = updatedList;

    // Immediately notify user via status UI + native OS/browser push if same session
    final prev = userFeedbackNotifier.value;
    final resolvedRoomName = roomName != 'Campus Grounds'
        ? roomName
        : (prev?.roomName ?? roomName);
    final resolvedFloor = roomName != 'Campus Grounds'
        ? floor
        : (prev?.floor ?? floor);

    if (_matchesCurrentUser(studentId)) {
      userFeedbackNotifier.value = UserDistressFeedback(
        studentId: studentId,
        roomName: resolvedRoomName,
        floor: resolvedFloor,
        posX: roomName != 'Campus Grounds' ? posX : (prev?.posX ?? posX),
        posY: roomName != 'Campus Grounds' ? posY : (prev?.posY ?? posY),
        status: DistressStatus.dispatched,
        reqTime: reqTime,
        updatedAt: DateTime.now(),
      );
      try {
        HapticFeedback.mediumImpact();
      } catch (_) {}
      unawaited(
        PushNotificationService.notifyUserDispatched(
          studentId: studentId,
          roomName: resolvedRoomName,
          floor: resolvedFloor,
          reqTime: reqTime,
        ),
      );
    }

    // Trigger remote FCM push for the user's backgrounded APK / Web browser
    final floorLabel = resolvedFloor == 0 ? 'Ground Floor' : 'Second Floor';
    unawaited(
      PushNotificationService.triggerRemotePush(
        title: 'F.A.S.T. is on the way',
        body:
            'Responders have been dispatched to $resolvedRoomName ($floorLabel). Stay calm and remain in place.',
        target: 'user',
        eventType: 'dispatched',
        targetStudentId: studentId,
        eventKey: 'user:dispatched:$normId:$reqTime',
        extraData: {
          'studentId': studentId,
          'roomName': resolvedRoomName,
          'floor': resolvedFloor.toString(),
        },
      ),
    );

    try {
      await SupabaseService.dispatchDistressSignal(
        studentId: studentId,
        signalId: signalId,
        roomName: resolvedRoomName,
        floor: resolvedFloor,
      );
      await refresh();
    } catch (e) {
      debugPrint('Error dispatching distress signal in Supabase: $e');
    }
  }

  /// Synchronizes the currently logged-in user's own distress status from Supabase
  /// so DISPATCHED and RESOLVED actions from any Admin device immediately update the
  /// user status interface, trigger the resolution confirmation dialog, and fire push alerts.
  static Future<void> _syncCurrentUserFeedback() async {
    if (_isCurrentSessionAdmin) return;

    // If account changed, clear stale feedback from previous account
    if (_lastFeedbackUserId != null &&
        _lastFeedbackUserId != currentStudent.studentId) {
      _dismissedResolvedKey = null;
      userFeedbackNotifier.value = null;
    }
    _lastFeedbackUserId = currentStudent.studentId;

    final latest = await SupabaseService.fetchUserLatestDistressRecord(
      currentStudent.studentId,
    );
    if (latest == null) return;

    final dismissKey = '${_normalizedKey(latest.studentId)}|${latest.reqTime}';
    if (latest.status == DistressStatus.resolved &&
        _dismissedResolvedKey == dismissKey) {
      return;
    }

    final prev = userFeedbackNotifier.value;
    // Ignore old historical RESOLVED records if the user hasn't had an active/dispatched signal in this session
    if (latest.status == DistressStatus.resolved && prev == null) {
      return;
    }

    final statusChanged = prev == null || prev.status != latest.status;
    final room = latest.roomName != 'Campus Grounds'
        ? latest.roomName
        : (prev?.roomName ?? latest.roomName);
    final flr = latest.roomName != 'Campus Grounds'
        ? latest.floor
        : (prev?.floor ?? latest.floor);
    final px = latest.roomName != 'Campus Grounds'
        ? latest.position.dx
        : (prev?.posX ?? latest.position.dx);
    final py = latest.roomName != 'Campus Grounds'
        ? latest.position.dy
        : (prev?.posY ?? latest.position.dy);

    if (statusChanged || prev.roomName != room || prev.reqTime != latest.reqTime) {
      userFeedbackNotifier.value = UserDistressFeedback(
        studentId: latest.studentId,
        roomName: room,
        floor: flr,
        posX: px,
        posY: py,
        status: latest.status,
        reqTime: latest.reqTime,
        updatedAt: DateTime.now(),
      );

      if (statusChanged) {
        if (latest.status == DistressStatus.dispatched) {
          try {
            HapticFeedback.mediumImpact();
            SystemSound.play(SystemSoundType.alert);
          } catch (_) {}
          unawaited(
            PushNotificationService.notifyUserDispatched(
              studentId: latest.studentId,
              roomName: room,
              floor: flr,
              reqTime: latest.reqTime,
            ),
          );
        } else if (latest.status == DistressStatus.resolved) {
          try {
            HapticFeedback.mediumImpact();
            SystemSound.play(SystemSoundType.alert);
          } catch (_) {}
          unawaited(
            PushNotificationService.notifyUserResolved(
              studentId: latest.studentId,
              roomName: room,
              floor: flr,
              reqTime: latest.reqTime,
            ),
          );
        }
      }
    }
  }

  /// Refreshes distress signals and history from Supabase fast_stud_record
  static Future<void> refresh() async {
    try {
      final historyData = await SupabaseService.fetchEmergencyHistory();
      final records =
          historyData.map((m) => EmergencyHistoryRecord.fromMap(m)).toList();

      final activeSignals = await SupabaseService.fetchActiveDistressSignals();

      // Exclude only the exact signal reqTime we just resolved locally;
      // if the same student sends a NEW signal (different reqTime), accept it immediately!
      final activeFiltered = <DistressSignal>[];
      for (final s in activeSignals) {
        if (s.status == DistressStatus.resolved) continue;
        final normId = _normalizedKey(s.studentId);
        final resolvedReq = _resolvedReqTimeByStudent[normId];
        if (resolvedReq != null && resolvedReq == s.reqTime) {
          continue;
        }
        // Newer active signal arrived -> lift any older resolved tombstone
        if (resolvedReq != null && resolvedReq != s.reqTime) {
          _resolvedReqTimeByStudent.remove(normId);
        }
        activeFiltered.add(s);
      }

      // Notify signed-in Admins of any new active distress signal not yet notified
      if (_isCurrentSessionAdmin) {
        for (final sig in activeFiltered) {
          if (sig.status != DistressStatus.active) continue;
          final alertKey = '${_normalizedKey(sig.studentId)}|${sig.reqTime}';
          if (!_notifiedAdminSignalKeys.contains(alertKey)) {
            _notifiedAdminSignalKeys.add(alertKey);
            triggerAlertNotification(sig);
          }
        }
      }

      // Preserve richer room/position info from local optimistic entries when merging
      final existingActive = activeSignalsNotifier.value;
      final Map<String, DistressSignal> existingByStudent = {
        for (final s in existingActive) _normalizedKey(s.studentId): s,
      };

      final Set<String> loadedStudents = <String>{};
      final List<DistressSignal> enrichedLoaded = [];
      for (final s in activeFiltered) {
        final normId = _normalizedKey(s.studentId);
        loadedStudents.add(normId);
        final local = existingByStudent[normId];
        if (s.roomName == 'Campus Grounds' &&
            local != null &&
            local.roomName != 'Campus Grounds') {
          enrichedLoaded.add(
            DistressSignal(
              id: s.id,
              studentId: s.studentId,
              studentName: s.studentName,
              program: s.program,
              yearLevel: s.yearLevel,
              phoneNumber: s.phoneNumber,
              floor: local.floor,
              roomName: local.roomName,
              position: local.position,
              emergencyType: local.emergencyType,
              urgency: s.urgency,
              status: s.status,
              reqTime: s.reqTime,
              userRole: s.userRole,
              timestamp: s.timestamp,
            ),
          );
        } else {
          enrichedLoaded.add(s);
        }
      }

      // Keep any in-memory-only signals (e.g., offline mode or automated tests) not yet in DB
      final List<DistressSignal> merged = [
        ...enrichedLoaded,
        ...existingActive.where((s) {
          final normId = _normalizedKey(s.studentId);
          final resolvedReq = _resolvedReqTimeByStudent[normId];
          return !loadedStudents.contains(normId) &&
              s.status != DistressStatus.resolved &&
              (resolvedReq == null || resolvedReq != s.reqTime);
        }),
      ];

      activeSignalsNotifier.value = merged;

      // Merge history
      final existingHistory = historyRecordsNotifier.value;
      final Set<String> loadedHistIds = records.map((r) => r.id).toSet();
      final Set<String> loadedStudentIds =
          records.map((r) => _normalizedKey(r.studentId)).toSet();

      final Map<String, EmergencyHistoryRecord> localInfo = {
        for (final h in existingHistory)
          if (h.roomName != 'Campus Grounds') _normalizedKey(h.studentId): h
      };

      final List<EmergencyHistoryRecord> enrichedRecords = records.map((r) {
        final normId = _normalizedKey(r.studentId);
        if (r.roomName == 'Campus Grounds' && localInfo.containsKey(normId)) {
          final local = localInfo[normId]!;
          return EmergencyHistoryRecord(
            id: r.id,
            studentId: r.studentId,
            completeName: r.completeName,
            program: r.program,
            yearLevel: r.yearLevel,
            userReqTime: r.userReqTime,
            roomName: local.roomName,
            floor: local.floor,
            emergencyCategory: local.emergencyCategory,
            status: r.status,
            responderNotes: r.responderNotes,
          );
        }
        return r;
      }).toList();

      final List<EmergencyHistoryRecord> mergedHistory = [
        ...enrichedRecords,
        ...existingHistory.where(
          (r) =>
              !loadedHistIds.contains(r.id) &&
              !loadedStudentIds.contains(_normalizedKey(r.studentId)),
        ),
      ];

      historyRecordsNotifier.value = mergedHistory;

      // Sync the currently logged-in user's live distress feedback (WAITING / ON THE WAY / RESOLVED)
      await _syncCurrentUserFeedback();
    } catch (e) {
      debugPrint('DistressSyncService refresh error: $e');
    }
  }

  /// Resolves an active distress signal and clears is_distress in fast_stud_info
  static Future<void> resolveDistressSignal(
    String studentId, {
    String? signalId,
  }) async {
    final normId = _normalizedKey(studentId);
    String resolvedRoom = 'Campus Grounds';
    int resolvedFloor = 0;
    double resolvedX = 0.5;
    double resolvedY = 0.5;
    String resolvedReqTime = DateTime.now().toIso8601String();

    for (final s in activeSignalsNotifier.value) {
      if (_normalizedKey(s.studentId) == normId ||
          (signalId != null && s.id == signalId)) {
        resolvedRoom = s.roomName;
        resolvedFloor = s.floor;
        resolvedX = s.position.dx;
        resolvedY = s.position.dy;
        resolvedReqTime = s.reqTime;
        _resolvedReqTimeByStudent[_normalizedKey(s.studentId)] = s.reqTime;
      }
    }
    _resolvedReqTimeByStudent.putIfAbsent(normId, () => resolvedReqTime);

    // Notify user immediately via status UI + confirmation modal + native push if same session
    final prev = userFeedbackNotifier.value;
    final finalRoom = resolvedRoom != 'Campus Grounds'
        ? resolvedRoom
        : (prev?.roomName ?? resolvedRoom);
    final finalFloor = resolvedRoom != 'Campus Grounds'
        ? resolvedFloor
        : (prev?.floor ?? resolvedFloor);

    if (_matchesCurrentUser(studentId)) {
      userFeedbackNotifier.value = UserDistressFeedback(
        studentId: studentId,
        roomName: finalRoom,
        floor: finalFloor,
        posX: resolvedRoom != 'Campus Grounds' ? resolvedX : (prev?.posX ?? resolvedX),
        posY: resolvedRoom != 'Campus Grounds' ? resolvedY : (prev?.posY ?? resolvedY),
        status: DistressStatus.resolved,
        reqTime: resolvedReqTime,
        updatedAt: DateTime.now(),
      );
      unawaited(
        PushNotificationService.notifyUserResolved(
          studentId: studentId,
          roomName: finalRoom,
          floor: finalFloor,
          reqTime: resolvedReqTime,
        ),
      );
    }

    // Trigger remote FCM push for the user's backgrounded APK / Web browser
    final floorLabel = finalFloor == 0 ? 'Ground Floor' : 'Second Floor';
    unawaited(
      PushNotificationService.triggerRemotePush(
        title: 'F.A.S.T. resolved the issue.',
        body:
            'Your distress signal at $finalRoom ($floorLabel) has been marked as resolved by F.A.S.T. Officers. Open FASTER to confirm.',
        target: 'user',
        eventType: 'resolved',
        targetStudentId: studentId,
        eventKey: 'user:resolved:$normId:$resolvedReqTime',
        extraData: {
          'studentId': studentId,
          'roomName': finalRoom,
          'floor': finalFloor.toString(),
        },
      ),
    );

    activeSignalsNotifier.value = activeSignalsNotifier.value
        .where(
          (s) =>
              _normalizedKey(s.studentId) != normId &&
              (signalId == null || s.id != signalId),
        )
        .toList();

    // Clear active alert notifier if it corresponds to this resolved emergency
    if (newAlertNotifier.value != null) {
      final currentAlert = newAlertNotifier.value!;
      if (_normalizedKey(currentAlert.studentId) == normId ||
          (signalId != null && currentAlert.id == signalId)) {
        clearAlertNotification();
      }
    }

    // Immediately update in-memory history status to RESOLVED
    historyRecordsNotifier.value = historyRecordsNotifier.value.map((rec) {
      if (_normalizedKey(rec.studentId) == normId ||
          rec.studentId.contains(studentId) ||
          (signalId != null && rec.id == signalId)) {
        return EmergencyHistoryRecord(
          id: rec.id,
          studentId: rec.studentId,
          completeName: rec.completeName,
          program: rec.program,
          yearLevel: rec.yearLevel,
          userReqTime: rec.userReqTime,
          roomName: rec.roomName,
          floor: rec.floor,
          emergencyCategory: rec.emergencyCategory,
          status: 'RESOLVED',
          responderNotes: 'Resolved by FAST Officer.',
        );
      }
      return rec;
    }).toList();

    try {
      await SupabaseService.resolveDistressSignal(
        studentId: studentId,
        signalId: signalId,
      );
      await refresh();
    } catch (e) {
      debugPrint('Error resolving distress signal in Supabase: $e');
    }
  }

  /// Clears all emergency history records in memory and Supabase
  static Future<bool> clearHistory() async {
    historyRecordsNotifier.value = [];
    _resolvedReqTimeByStudent.clear();
    _notifiedAdminSignalKeys.clear();
    final success = await SupabaseService.clearEmergencyHistory();
    return success;
  }

  /// Supabase Realtime WebSocket subscription
  static void _startRealtimeChannel() {
    if (!SupabaseService.isConfigured) return;
    final cli = SupabaseService.client;
    if (cli == null) return;

    try {
      _realtimeChannel?.unsubscribe();
      _realtimeChannel = cli.channel('public:distress_sync')
        ..onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'user_request',
          callback: (payload) {
            debugPrint('Realtime PostgresChangeEvent on user_request received');
            refresh();
          },
        )
        ..onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'fast_stud_info',
          callback: (payload) {
            debugPrint('Realtime PostgresChangeEvent on fast_stud_info received');
            refresh();
          },
        )
        ..onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'fast_stud_record',
          callback: (payload) {
            debugPrint('Realtime PostgresChangeEvent on fast_stud_record received');
            refresh();
          },
        )
        ..subscribe();
    } catch (e) {
      debugPrint('Realtime subscription warning: $e');
    }
  }

  /// Background polling timer (every 2 seconds) for guaranteed cross-device sync
  static void _startPollingTimer() {
    _pollingTimer?.cancel();
    _pollingTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (SupabaseService.isConfigured) {
        refresh();
      }
    });
  }

  static void dispose() {
    _pollingTimer?.cancel();
    _realtimeChannel?.unsubscribe();
  }
}
