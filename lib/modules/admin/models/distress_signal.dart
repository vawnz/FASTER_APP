import 'dart:convert';
import 'package:flutter/material.dart';
import '../../map/map_search.dart';

enum DistressUrgency { critical, high, moderate }
enum DistressStatus { active, dispatched, resolved }

class DistressSignal {
  final String id;
  final String studentId;
  final String studentName;
  final String program;
  final String yearLevel;
  final String phoneNumber;
  final int floor; // 0: Ground Floor, 1: Second Floor
  final String roomName;
  final Offset position; // Normalized coordinates (0.0 to 1.0)
  final String emergencyType;
  final DistressUrgency urgency;
  DistressStatus status;
  final String reqTime; // user_reqtime formatted string
  final String userRole; // STUDENT, FACULTY, STAFF
  final DateTime timestamp;

  DistressSignal({
    required this.id,
    required this.studentId,
    required this.studentName,
    required this.program,
    required this.yearLevel,
    required this.phoneNumber,
    required this.floor,
    required this.roomName,
    required this.position,
    required this.emergencyType,
    required this.urgency,
    this.status = DistressStatus.active,
    required this.reqTime,
    this.userRole = 'STUDENT',
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();

  String get urgencyLabel {
    switch (urgency) {
      case DistressUrgency.critical:
        return 'CRITICAL';
      case DistressUrgency.high:
        return 'HIGH';
      case DistressUrgency.moderate:
        return 'MODERATE';
    }
  }

  Color get urgencyColor {
    switch (urgency) {
      case DistressUrgency.critical:
        return const Color(0xFFE50914);
      case DistressUrgency.high:
        return const Color(0xFFFF9100);
      case DistressUrgency.moderate:
        return const Color(0xFFFFD600);
    }
  }

  String get statusLabel {
    switch (status) {
      case DistressStatus.active:
        return 'ACTIVE DISTRESS';
      case DistressStatus.dispatched:
        return 'DISPATCHED';
      case DistressStatus.resolved:
        return 'RESOLVED';
    }
  }

  factory DistressSignal.fromMap(Map<String, dynamic> map) {
    int floorVal = int.tryParse(map['floor']?.toString() ?? '0') ?? 0;
    double posX = double.tryParse(map['coord_x']?.toString() ?? '') ?? 0.5;
    double posY = double.tryParse(map['coord_y']?.toString() ?? '') ?? 0.5;
    String room = map['room_name']?.toString() ?? 'Campus Grounds';
    String emergencyType = map['emergency_type']?.toString() ?? 'Emergency Distress Call';
    String phone = map['phone_number']?.toString() ?? map['stud_phoneno']?.toString() ?? '09123456789';

    // Prefer the dedicated `distress_loc` column; fall back to compact `stud_status` tag
    // (`ACTIVE DISTRESS|<floor>|<room>`) or legacy JSON inside `user_role` if present.
    final rawDistressLoc = map['distress_loc']?.toString().trim() ?? '';
    final rawUserRole = map['user_role']?.toString().trim() ?? '';
    final rawStatus = (map['stud_status'] ?? map['status'])?.toString().trim() ?? '';
    final locSource = rawDistressLoc.isNotEmpty
        ? rawDistressLoc
        : (rawUserRole.startsWith('{') && rawUserRole.endsWith('}') ? rawUserRole : '');

    bool coordsResolved = map['coord_x'] != null && map['coord_y'] != null;

    if (locSource.startsWith('{') && locSource.endsWith('}')) {
      try {
        final decoded = jsonDecode(locSource);
        if (decoded is Map) {
          if (decoded['floor'] != null) floorVal = int.tryParse(decoded['floor'].toString()) ?? floorVal;
          if (decoded['x'] != null) {
            posX = double.tryParse(decoded['x'].toString()) ?? posX;
            coordsResolved = true;
          }
          if (decoded['y'] != null) {
            posY = double.tryParse(decoded['y'].toString()) ?? posY;
            coordsResolved = true;
          }
          if (decoded['room'] != null) room = decoded['room'].toString();
          if (decoded['type'] != null) emergencyType = decoded['type'].toString();
          if (decoded['phone'] != null) phone = decoded['phone'].toString();
        }
      } catch (_) {}
    } else if (locSource.isNotEmpty && room == 'Campus Grounds') {
      room = locSource;
    }

    // Parse compact fallback status tag (`ACTIVE DISTRESS|<floor>|<room>` or `DISPATCHED|<floor>|<room>`)
    if (rawStatus.contains('|')) {
      final parts = rawStatus.split('|');
      if (parts.length >= 3) {
        final parsedFloor = int.tryParse(parts[1].trim());
        final parsedRoom = parts.sublist(2).join('|').trim();
        if (parsedFloor != null && rawDistressLoc.isEmpty) {
          floorVal = parsedFloor;
        }
        if (parsedRoom.isNotEmpty && room == 'Campus Grounds') {
          room = parsedRoom;
        }
      }
    }

    // If coordinates weren't explicitly stored yet, resolve them from the campus room catalog
    if (!coordsResolved && room != 'Campus Grounds') {
      final upperRoom = room.toUpperCase();
      for (final loc in kCampusLocations) {
        final locUpper = loc.name.toUpperCase();
        if (locUpper == upperRoom ||
            locUpper.startsWith(upperRoom) ||
            upperRoom.startsWith(locUpper)) {
          posX = loc.coordinates.dx;
          posY = loc.coordinates.dy;
          floorVal = loc.floor;
          break;
        }
      }
    }

    final cleanRole = (rawUserRole.isNotEmpty && !rawUserRole.startsWith('{'))
        ? rawUserRole.toUpperCase()
        : 'STUDENT';

    final urgStr = (map['urgency'] ?? emergencyType).toString().toUpperCase();
    DistressUrgency urgency = DistressUrgency.critical;
    if (urgStr.contains('HIGH')) urgency = DistressUrgency.high;
    if (urgStr.contains('MODERATE') || urgStr.contains('LOW')) urgency = DistressUrgency.moderate;

    final statusStr = rawStatus.toUpperCase();
    DistressStatus status = DistressStatus.active;
    if (statusStr.contains('DISPATCH')) status = DistressStatus.dispatched;
    if (statusStr.contains('RESOLVE')) status = DistressStatus.resolved;

    return DistressSignal(
      id: map['id']?.toString() ?? map['record_id']?.toString() ?? 'DS-${map['stud_id'] ?? DateTime.now().millisecondsSinceEpoch}',
      studentId: map['stud_id']?.toString() ?? map['student_id']?.toString() ?? 'Unknown ID',
      studentName: map['stud_name']?.toString() ??
          map['complete_name']?.toString() ??
          map['stud_fullname']?.toString() ??
          map['student_name']?.toString() ??
          '${map['stud_fn'] ?? ''} ${map['stud_ln'] ?? ''}'.trim(),
      program: map['stud_program']?.toString() ?? map['program']?.toString() ?? 'BSCS',
      yearLevel: map['stud_yrlevel']?.toString() ?? map['year_level']?.toString() ?? '1st Year',
      phoneNumber: phone,
      floor: floorVal,
      roomName: room,
      position: Offset(posX, posY),
      emergencyType: emergencyType,
      urgency: urgency,
      status: status,
      reqTime: map['stud_reqtime']?.toString() ?? map['user_reqtime']?.toString() ?? DateTime.now().toIso8601String(),
      userRole: cleanRole,
    );
  }
}

class HeatPoint {
  final double normX;
  final double normY;
  final double intensity; // 0.0 to 1.0
  final double radius;
  final Color? color;
  final int count;

  const HeatPoint({
    required this.normX,
    required this.normY,
    required this.intensity,
    this.radius = 90.0,
    this.color,
    this.count = 1,
  });
}

class EmergencyHistoryRecord {
  final String id;
  final String studentId;
  final String completeName; // from fast_stud_record
  final String program;
  final String yearLevel;
  final String userReqTime; // user_reqtime
  final String roomName;
  final int floor;
  final String emergencyCategory;
  final String status;
  final String? responderNotes;

  const EmergencyHistoryRecord({
    required this.id,
    required this.studentId,
    required this.completeName,
    required this.program,
    required this.yearLevel,
    required this.userReqTime,
    required this.roomName,
    required this.floor,
    required this.emergencyCategory,
    required this.status,
    this.responderNotes,
  });

  factory EmergencyHistoryRecord.fromMap(Map<String, dynamic> map) {
    String roomName = map['room_name']?.toString() ?? map['location']?.toString() ?? 'Campus Grounds';
    int floorVal = int.tryParse(map['floor']?.toString() ?? '0') ?? 0;
    String category = map['emergency_type']?.toString() ?? map['category']?.toString() ?? 'Medical Emergency';

    // Prefer the dedicated `distress_loc` column; fall back to legacy JSON inside `user_role` if present.
    final rawDistressLoc = map['distress_loc']?.toString().trim() ?? '';
    final rawUserRole = map['user_role']?.toString().trim() ?? '';
    final locSource = rawDistressLoc.isNotEmpty
        ? rawDistressLoc
        : (rawUserRole.startsWith('{') && rawUserRole.endsWith('}') ? rawUserRole : '');

    if (locSource.startsWith('{') && locSource.endsWith('}')) {
      try {
        final decoded = jsonDecode(locSource);
        if (decoded is Map) {
          if (decoded['room'] != null) roomName = decoded['room'].toString();
          if (decoded['floor'] != null) floorVal = int.tryParse(decoded['floor'].toString()) ?? floorVal;
          if (decoded['type'] != null) category = decoded['type'].toString();
        }
      } catch (_) {}
    } else if (locSource.isNotEmpty && roomName == 'Campus Grounds') {
      roomName = locSource;
    }

    final rawStatus = (map['stud_status'] ?? map['status'])?.toString().toUpperCase() ?? '';
    String status = 'RESOLVED';
    if (rawStatus.contains('ACTIVE')) {
      status = 'ACTIVE DISTRESS';
    } else if (rawStatus.contains('DISPATCH')) {
      status = 'DISPATCHED';
    }

    return EmergencyHistoryRecord(
      id: map['id']?.toString() ?? map['record_id']?.toString() ?? 'REC-${DateTime.now().millisecondsSinceEpoch}',
      studentId: map['stud_id']?.toString() ?? map['student_id']?.toString() ?? '202601234',
      completeName: map['stud_name']?.toString() ??
          map['complete_name']?.toString() ??
          map['stud_fullname']?.toString() ??
          map['student_name']?.toString() ??
          '${map['stud_fn'] ?? ''} ${map['stud_ln'] ?? ''}'.trim().replaceAll(RegExp(r'\s+'), ' '),
      program: map['stud_program']?.toString() ?? map['program']?.toString() ?? 'BSCS',
      yearLevel: map['stud_yrlevel']?.toString() ?? map['year_level']?.toString() ?? '4th Year',
      userReqTime: (map['user_reqtime']?.toString() ?? map['stud_reqtime']?.toString() ?? map['created_at']?.toString() ?? '2026-10-12 10:30:00')
          .replaceAll('T', ' ')
          .split('.')
          .first,
      roomName: roomName,
      floor: floorVal,
      emergencyCategory: category,
      status: status,
      responderNotes: map['responder_notes']?.toString() ?? map['notes']?.toString(),
    );
  }

}

/// Heat Map via simultaneous distress signals per location:
/// - 1 signal: Green pulse (#00BF63)
/// - 2 signals: Orange pulse (#FF715F)
/// - 3 or more signals: Red pulse (#E50914)
List<HeatPoint> computeDynamicHeatPoints(List<DistressSignal> signals, int floor) {
  final floorSignals = signals.where((s) => s.floor == floor && s.status != DistressStatus.resolved).toList();

  final Map<String, List<DistressSignal>> grouped = {};
  for (final s in floorSignals) {
    final key = s.roomName.trim().toUpperCase();
    grouped.putIfAbsent(key, () => []).add(s);
  }

  return grouped.values.map((list) {
    final first = list.first;
    final count = list.length;
    Color pulseColor;
    if (count <= 1) {
      pulseColor = const Color(0xFF00BF63); // Green pulse for 1
    } else if (count == 2) {
      pulseColor = const Color(0xFFFF715F); // Orange pulse for 2
    } else {
      pulseColor = const Color(0xFFE50914); // Red pulse for 3 or more
    }

    final double intensity = count == 1 ? 0.65 : (count == 2 ? 0.85 : 1.0);
    return HeatPoint(
      normX: first.position.dx,
      normY: first.position.dy,
      intensity: intensity,
      radius: 95.0 + (count - 1) * 20.0,
      color: pulseColor,
      count: count,
    );
  }).toList();
}
