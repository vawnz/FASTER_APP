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
  final DistressStatus status;
  final String reqTime;
  final DateTime updatedAt;

  const UserDistressFeedback({
    required this.studentId,
    required this.roomName,
    required this.floor,
    required this.status,
    required this.reqTime,
    required this.updatedAt,
  });

  String get floorLabel => floor == 0 ? 'Ground Floor' : 'Second Floor';
}

class DistressSyncService {
  static final ValueNotifier<List<DistressSignal>> activeSignalsNotifier =
      ValueNotifier<List<DistressSignal>>([]);

  static final ValueNotifier<List<EmergencyHistoryRecord>> historyRecordsNotifier =
      ValueNotifier<List<EmergencyHistoryRecord>>([]);

  static final ValueNotifier<DistressSignal?> newAlertNotifier =
      ValueNotifier<DistressSignal?>(null);

  /// Live feedback notifier for the currently logged-in user (student/instructor/faculty)
  static final ValueNotifier<UserDistressFeedback?> userFeedbackNotifier =
      ValueNotifier<UserDistressFeedback?>(null);

  static String? _dismissedResolvedReqTime;
  static String? _lastFeedbackUserId;

  static RealtimeChannel? _realtimeChannel;
  static Timer? _pollingTimer;
  static bool _isInitialized = false;
  static final Set<String> _knownSignalIds = <String>{};
  static final Set<String> _resolvedStudentIds = <String>{};
  static final Set<String> _resolvedSignalIds = <String>{};

  /// Initialize real-time synchronization and polling
  static Future<void> initialize() async {
    if (_isInitialized) return;
    _isInitialized = true;

    // Initial fetch
    await refresh();

    // Start Realtime channel & background polling if not running under automated test
    if (WidgetsBinding.instance.runtimeType.toString() != 'AutomatedTestWidgetsFlutterBinding') {
      _startRealtimeChannel();
      _startPollingTimer();
    }
  }

  /// Sends a distress signal from student to Supabase & notifies admins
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
      reqTime: formattedTime,
      userRole: resolvedRole,
      timestamp: now,
    );

    final historyItem = EmergencyHistoryRecord(
      id: signalId,
      studentId: studentId,
      completeName: studentName,
      program: program,
      yearLevel: yearLevel,
      userReqTime: '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} $formattedTime:00',
      roomName: roomName,
      floor: floor,
      emergencyCategory: emergencyType,
      status: 'ACTIVE DISTRESS',
      responderNotes: 'Live request transmitted by user via FASTER Mobile App.',
    );

    // 1. Immediately reflect in memory for instant local UI responsiveness
    _knownSignalIds.add(signalId);
    _resolvedStudentIds.remove(studentId);
    _resolvedSignalIds.remove(signalId);
    _dismissedResolvedReqTime = null;
    activeSignalsNotifier.value = [distress, ...activeSignalsNotifier.value];
    historyRecordsNotifier.value = [historyItem, ...historyRecordsNotifier.value];

    // Update user-end feedback banner immediately to ACTIVE
    if (_matchesCurrentUser(studentId)) {
      _lastFeedbackUserId = currentStudent.studentId;
      userFeedbackNotifier.value = UserDistressFeedback(
        studentId: studentId,
        roomName: roomName,
        floor: floor,
        status: DistressStatus.active,
        reqTime: formattedTime,
        updatedAt: now,
      );
    }

    // 2. Trigger high-priority native push notification for any open admin session
    //    AND relay remote FCM push to backgrounded Admin APKs / Web browsers
    triggerAlertNotification(distress);
    final floorLabel = floor == 0 ? 'Ground Floor' : 'Second Floor';
    unawaited(
      PushNotificationService.triggerRemotePush(
        title: 'DISTRESS SIGNAL — $floorLabel',
        body: '$studentName needs help at $roomName ($program • $formattedTime).',
        target: 'admin',
        eventType: 'distress',
        eventKey: 'admin:distress:$signalId:$formattedTime',
        extraData: {
          'signalId': signalId,
          'studentId': studentId,
          'roomName': roomName,
          'floor': floor.toString(),
        },
      ),
    );

    // 3. Persist asynchronously in Supabase fast_stud_record table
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
    return role == 'ADMIN' || role == 'OFFICER' || currentStudent.studentId == 'admin00';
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

  /// Dismisses active alert banner
  static void clearAlertNotification() {
    newAlertNotifier.value = null;
  }

  /// Dismisses the user-end feedback card (typically after a signal is resolved)
  static void dismissUserFeedback() {
    final current = userFeedbackNotifier.value;
    if (current != null) {
      _dismissedResolvedReqTime = '${current.studentId}|${current.reqTime}';
    }
    userFeedbackNotifier.value = null;
  }

  /// Resets user feedback state when switching accounts or signing out
  static void resetUserFeedbackForSession() {
    _dismissedResolvedReqTime = null;
    _lastFeedbackUserId = null;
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

  /// Dispatches the FAST team for an active distress signal & syncs status to Supabase
  static Future<void> dispatchDistressSignal(String studentId, {String? signalId}) async {
    String roomName = 'Campus Grounds';
    int floor = 0;
    String reqTime = DateTime.now().toIso8601String();

    final updatedList = activeSignalsNotifier.value.map((s) {
      if (s.studentId == studentId || (signalId != null && s.id == signalId)) {
        s.status = DistressStatus.dispatched;
        roomName = s.roomName;
        floor = s.floor;
        reqTime = s.reqTime;
      }
      return s;
    }).toList();
    activeSignalsNotifier.value = updatedList;

    // Immediately notify user via native OS/browser push if same device/session
    final resolvedRoomName = roomName != 'Campus Grounds'
        ? roomName
        : (userFeedbackNotifier.value?.roomName ?? roomName);
    final resolvedFloor = roomName != 'Campus Grounds'
        ? floor
        : (userFeedbackNotifier.value?.floor ?? floor);

    if (_matchesCurrentUser(studentId)) {
      userFeedbackNotifier.value = UserDistressFeedback(
        studentId: studentId,
        roomName: resolvedRoomName,
        floor: resolvedFloor,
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
        title: 'FAST Team Dispatched!',
        body:
            'Responders are on the way to $resolvedRoomName ($floorLabel). Stay calm and remain in place.',
        target: 'user',
        eventType: 'dispatched',
        targetStudentId: studentId,
        eventKey: 'user:dispatched:$studentId:$reqTime',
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
      );
      await refresh();
    } catch (e) {
      debugPrint('Error dispatching distress signal in Supabase: $e');
    }
  }

  /// Synchronizes the currently logged-in user's own distress status from Supabase
  /// so DISPATCHED and RESOLVED actions from any Admin device trigger native push notifications.
  static Future<void> _syncCurrentUserFeedback() async {
    final role = currentStudent.userRole.toUpperCase();
    if (role == 'ADMIN' || role == 'OFFICER' || currentStudent.studentId == 'admin00') {
      return;
    }

    // If account changed, clear stale feedback from previous account
    if (_lastFeedbackUserId != null && _lastFeedbackUserId != currentStudent.studentId) {
      _dismissedResolvedReqTime = null;
      userFeedbackNotifier.value = null;
    }
    _lastFeedbackUserId = currentStudent.studentId;

    final latest = await SupabaseService.fetchUserLatestDistressRecord(
      currentStudent.studentId,
    );
    if (latest == null) return;

    final dismissKey = '${latest.studentId}|${latest.reqTime}';
    if (latest.status == DistressStatus.resolved &&
        _dismissedResolvedReqTime == dismissKey) {
      return;
    }

    final prev = userFeedbackNotifier.value;
    // Only notify RESOLVED from remote if the user previously had an active/dispatched signal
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

    if (statusChanged || prev.roomName != latest.roomName) {
      userFeedbackNotifier.value = UserDistressFeedback(
        studentId: latest.studentId,
        roomName: room,
        floor: flr,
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
      final records = historyData.map((m) => EmergencyHistoryRecord.fromMap(m)).toList();

      final activeSignals = await SupabaseService.fetchActiveDistressSignals();

      // Exclude any distress signals that were resolved locally or in tombstone
      final activeFiltered = <DistressSignal>[];
      for (final s in activeSignals) {
        if (_resolvedSignalIds.contains(s.id) || s.status == DistressStatus.resolved) {
          continue;
        }
        // If a student who was previously resolved sends a new active distress signal, lift the tombstone
        if (_resolvedStudentIds.contains(s.studentId)) {
          _resolvedStudentIds.remove(s.studentId);
        }
        activeFiltered.add(s);
      }

      // Check for any newly incoming distress signal not seen before
      for (final sig in activeFiltered) {
        if (!_knownSignalIds.contains(sig.id)) {
          _knownSignalIds.add(sig.id);
          triggerAlertNotification(sig);
        }
      }

      // Merge with any in-memory active signals not yet resolved
      final existingActive = activeSignalsNotifier.value;
      final Set<String> loadedIds = activeFiltered.map((s) => s.id).toSet();
      final List<DistressSignal> merged = [
        ...activeFiltered,
        ...existingActive.where((s) =>
            !loadedIds.contains(s.id) &&
            s.status != DistressStatus.resolved &&
            !_resolvedSignalIds.contains(s.id)),
      ];

      activeSignalsNotifier.value = merged;

      // Merge history
      final existingHistory = historyRecordsNotifier.value;
      final Set<String> loadedHistIds = records.map((r) => r.id).toSet();
      final Set<String> loadedStudentIds = records.map((r) => r.studentId).toSet();

      // Preserve local roomName and floor if DB record only had default room name
      final Map<String, EmergencyHistoryRecord> localInfo = {
        for (final h in existingHistory)
          if (h.roomName != 'Campus Grounds') h.studentId: h
      };

      final List<EmergencyHistoryRecord> enrichedRecords = records.map((r) {
        if (r.roomName == 'Campus Grounds' && localInfo.containsKey(r.studentId)) {
          final local = localInfo[r.studentId]!;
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
        ...existingHistory.where((r) => !loadedHistIds.contains(r.id) && !loadedStudentIds.contains(r.studentId)),
      ];

      historyRecordsNotifier.value = mergedHistory;

      // Sync the currently logged-in user's live distress feedback (DISPATCHED / RESOLVED)
      await _syncCurrentUserFeedback();
    } catch (e) {
      debugPrint('DistressSyncService refresh error: $e');
    }
  }

  /// Resolves an active distress signal and clears is_distress in fast_stud_info
  static Future<void> resolveDistressSignal(String studentId, {String? signalId}) async {
    // Add to tombstone sets so polling and Realtime updates never bring it back
    _resolvedStudentIds.add(studentId);
    if (signalId != null && signalId.isNotEmpty) {
      _resolvedSignalIds.add(signalId);
    }

    // Also record any active signals matching this studentId or signalId
    String resolvedRoom = 'Campus Grounds';
    int resolvedFloor = 0;
    String resolvedReqTime = DateTime.now().toIso8601String();
    for (final s in activeSignalsNotifier.value) {
      if (s.studentId == studentId || (signalId != null && s.id == signalId)) {
        _resolvedStudentIds.add(s.studentId);
        _resolvedSignalIds.add(s.id);
        resolvedRoom = s.roomName;
        resolvedFloor = s.floor;
        resolvedReqTime = s.reqTime;
      }
    }

    // Notify user immediately via native OS/browser push if matching current session
    final finalRoom = resolvedRoom != 'Campus Grounds'
        ? resolvedRoom
        : (userFeedbackNotifier.value?.roomName ?? resolvedRoom);
    final finalFloor = resolvedRoom != 'Campus Grounds'
        ? resolvedFloor
        : (userFeedbackNotifier.value?.floor ?? resolvedFloor);

    if (_matchesCurrentUser(studentId)) {
      userFeedbackNotifier.value = UserDistressFeedback(
        studentId: studentId,
        roomName: finalRoom,
        floor: finalFloor,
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
        title: 'Emergency Signal Resolved',
        body:
            'Your distress signal at $finalRoom ($floorLabel) has been marked as resolved by FAST Officers.',
        target: 'user',
        eventType: 'resolved',
        targetStudentId: studentId,
        eventKey: 'user:resolved:$studentId:$resolvedReqTime',
        extraData: {
          'studentId': studentId,
          'roomName': finalRoom,
          'floor': finalFloor.toString(),
        },
      ),
    );

    activeSignalsNotifier.value = activeSignalsNotifier.value
        .where((s) =>
            s.studentId != studentId &&
            s.id != signalId &&
            !_resolvedStudentIds.contains(s.studentId) &&
            !_resolvedSignalIds.contains(s.id))
        .toList();

    // Dismiss active banner if it corresponds to this resolved emergency
    if (newAlertNotifier.value != null) {
      final currentAlert = newAlertNotifier.value!;
      if (currentAlert.studentId == studentId ||
          currentAlert.id == signalId ||
          _resolvedStudentIds.contains(currentAlert.studentId) ||
          _resolvedSignalIds.contains(currentAlert.id)) {
        clearAlertNotification();
      }
    }

    // Immediately update in-memory history status to RESOLVED
    historyRecordsNotifier.value = historyRecordsNotifier.value.map((rec) {
      if (rec.studentId == studentId ||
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
      await SupabaseService.resolveDistressSignal(studentId: studentId, signalId: signalId);
      await refresh();
    } catch (e) {
      debugPrint('Error resolving distress signal in Supabase: $e');
    }
  }

  /// Clears all emergency history records in memory and Supabase
  static Future<bool> clearHistory() async {
    historyRecordsNotifier.value = [];
    _resolvedStudentIds.clear();
    _resolvedSignalIds.clear();
    final success = await SupabaseService.clearEmergencyHistory();
    return success;
  }

  /// Supabase Realtime WebSocket subscription
  static void _startRealtimeChannel() {
    if (!SupabaseService.isConfigured) return;
    final cli = SupabaseService.client;
    if (cli == null) return;

    try {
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

  /// Background polling timer (every 3 seconds) for guaranteed synchronization
  static void _startPollingTimer() {
    _pollingTimer?.cancel();
    _pollingTimer = Timer.periodic(const Duration(seconds: 3), (_) {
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
