import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/constants.dart';
import '../../models/student_profile.dart';
import '../../services/push_notification_service.dart';
import '../../widgets/glass_widgets.dart';
import '../admin/models/distress_signal.dart';
import '../admin/services/distress_sync_service.dart';
import '../map/map_screen.dart';
import '../contacts/contacts_screen.dart';
import '../what_to_do/what_to_do_screen.dart';
import '../profile/profile_screen.dart';

// ============================================================
// HOME PAGE NAVIGATION
// ============================================================

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int selectedTab = 0;
  String? _promptedResolvedKey;
  bool _isConfirmDialogOpen = false;

  @override
  void initState() {
    super.initState();
    DistressSyncService.initialize();
    DistressSyncService.userFeedbackNotifier.addListener(_onUserFeedbackChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(PushNotificationService.requestPermissions());
      _checkAndPromptResolvedConfirmation();
    });
  }

  @override
  void dispose() {
    DistressSyncService.userFeedbackNotifier.removeListener(_onUserFeedbackChanged);
    super.dispose();
  }

  void _onUserFeedbackChanged() {
    if (!mounted) return;
    _checkAndPromptResolvedConfirmation();
  }

  void _checkAndPromptResolvedConfirmation() {
    final feedback = DistressSyncService.userFeedbackNotifier.value;
    if (feedback == null || feedback.status != DistressStatus.resolved) {
      return;
    }

    final resolvedKey = '${feedback.studentId}|${feedback.reqTime}';
    if (_promptedResolvedKey == resolvedKey || _isConfirmDialogOpen) {
      return;
    }

    _promptedResolvedKey = resolvedKey;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _isConfirmDialogOpen) return;
      _showResolvedConfirmationDialog(feedback);
    });
  }

  Future<void> _showResolvedConfirmationDialog(UserDistressFeedback feedback) async {
    _isConfirmDialogOpen = true;
    final dark = isGlassDark(context);

    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogCtx) {
          final accentGreen = dark ? const Color(0xFF69F0AE) : const Color(0xFF2E7D32);
          final textColor = dark ? Colors.white : const Color(0xFF16181F);
          final subTextColor = dark ? Colors.white70 : const Color(0xFF4B5563);

          return AlertDialog(
            key: const ValueKey('user_resolved_confirmation_dialog'),
            backgroundColor: dark ? const Color(0xFF141722) : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
              side: BorderSide(
                color: accentGreen.withValues(alpha: dark ? 0.55 : 0.35),
                width: 1.4,
              ),
            ),
            contentPadding: const EdgeInsets.fromLTRB(22, 22, 22, 16),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: accentGreen.withValues(alpha: dark ? 0.18 : 0.12),
                    border: Border.all(
                      color: accentGreen.withValues(alpha: 0.6),
                      width: 1.5,
                    ),
                  ),
                  child: Icon(
                    Icons.verified_rounded,
                    color: accentGreen,
                    size: 32,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Confirm Resolution',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: textColor,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'F.A.S.T. resolved the issue.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: accentGreen,
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: dark
                        ? Colors.white.withValues(alpha: 0.06)
                        : const Color(0xFFF3F6FA),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: dark ? Colors.white12 : Colors.black12,
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.location_on_rounded,
                        color: Color(0xFFE50914),
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${feedback.roomName} • ${feedback.floorLabel}',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: textColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'F.A.S.T. Officers have marked your emergency request as resolved. Please confirm that assistance arrived and you are now safe.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.4,
                    color: subTextColor,
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: ElevatedButton.icon(
                    key: const ValueKey('confirm_resolved_btn'),
                    onPressed: () {
                      Navigator.of(dialogCtx).pop();
                      DistressSyncService.dismissUserFeedback();
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            backgroundColor: Color(0xFF2E7D32),
                            behavior: SnackBarBehavior.floating,
                            content: Text(
                              'Resolution confirmed. Glad you are safe!',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.check_circle_outline_rounded, size: 19),
                    label: const Text(
                      'CONFIRM RESOLVED',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.5,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2E7D32),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  height: 40,
                  child: TextButton.icon(
                    key: const ValueKey('still_need_help_btn'),
                    onPressed: () async {
                      Navigator.of(dialogCtx).pop();
                      _promptedResolvedKey = null;
                      await DistressSyncService.sendDistressSignal(
                        studentId: currentStudent.studentId,
                        studentName: currentStudent.fullName,
                        program: currentStudent.program,
                        yearLevel: currentStudent.yearLevel,
                        phoneNumber: currentStudent.phoneNumber,
                        roomName: feedback.roomName,
                        floor: feedback.floor,
                        posX: feedback.posX,
                        posY: feedback.posY,
                        emergencyType: 'Follow-Up Distress Call',
                        section: currentStudent.section,
                        userRole: currentStudent.userRole,
                      );
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            backgroundColor: const Color(0xFFB71C1C),
                            behavior: SnackBarBehavior.floating,
                            content: Text(
                              'Follow-up distress signal sent to F.A.S.T. Officers at ${feedback.roomName}.',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        );
                      }
                    },
                    icon: const Icon(
                      Icons.warning_amber_rounded,
                      color: Color(0xFFE50914),
                      size: 18,
                    ),
                    label: const Text(
                      'Still Need Help — Re-send Signal',
                      style: TextStyle(
                        color: Color(0xFFE50914),
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      );
    } finally {
      _isConfirmDialogOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: appThemeMode,
      builder: (context, currentMode, _) {
        final List<Widget> pages = [
          const MapHomePage(),
          const ContactsPage(),
          const WhatToDoPage(),
          const ProfilePage(),
        ];

        return GlassBackground(
          key: ValueKey(currentMode),
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: SafeArea(
              child: Column(
                children: [
                  UserDistressFeedbackBanner(
                    onTapConfirmResolved: _showResolvedConfirmationDialog,
                  ),
                  Expanded(child: pages[selectedTab]),
                ],
              ),
            ),
            bottomNavigationBar: GlassBottomNavBar(
              currentIndex: selectedTab,
              onTap: (index) => setState(() => selectedTab = index),
            ),
          ),
        );
      },
    );
  }
}

/// Real-time User Viewpoint emergency status interface shown whenever the user has
/// sent a distress signal:
///   1. Waiting for F.A.S.T.
///   2. F.A.S.T. is on the way
///   3. F.A.S.T. resolved the issue.
class UserDistressFeedbackBanner extends StatelessWidget {
  final ValueChanged<UserDistressFeedback>? onTapConfirmResolved;

  const UserDistressFeedbackBanner({
    super.key,
    this.onTapConfirmResolved,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<UserDistressFeedback?>(
      valueListenable: DistressSyncService.userFeedbackNotifier,
      builder: (context, feedback, _) {
        if (feedback == null) return const SizedBox.shrink();

        final dark = isGlassDark(context);

        late final Color accentColor;
        late final Color bgColor;
        late final Color borderColor;
        late final IconData icon;
        late final String badgeText;
        late final String title;
        late final String subtitle;
        late final int stepIndex;

        switch (feedback.status) {
          case DistressStatus.active:
            accentColor = const Color(0xFFE50914);
            bgColor = dark
                ? const Color(0xE6261216)
                : const Color(0xFFFFF1F2);
            borderColor = accentColor.withValues(alpha: dark ? 0.65 : 0.45);
            icon = Icons.emergency_share_rounded;
            badgeText = 'SIGNAL SENT';
            title = 'Waiting for F.A.S.T.';
            subtitle =
                'Distress signal active at ${feedback.roomName} (${feedback.floorLabel}). Stand by for officer dispatch.';
            stepIndex = 0;
            break;
          case DistressStatus.dispatched:
            accentColor = dark
                ? const Color(0xFF40C4FF)
                : const Color(0xFF1565C0);
            bgColor = dark
                ? const Color(0xE60D1F33)
                : const Color(0xFFE3F2FD);
            borderColor = accentColor.withValues(alpha: dark ? 0.70 : 0.45);
            icon = Icons.local_hospital_rounded;
            badgeText = 'DISPATCHED';
            title = 'F.A.S.T. is on the way';
            subtitle =
                'Responders have been dispatched to ${feedback.roomName} (${feedback.floorLabel}). Stay calm and remain in place.';
            stepIndex = 1;
            break;
          case DistressStatus.resolved:
            accentColor = dark
                ? const Color(0xFF69F0AE)
                : const Color(0xFF2E7D32);
            bgColor = dark
                ? const Color(0xE60F261A)
                : const Color(0xFFE8F5E9);
            borderColor = accentColor.withValues(alpha: dark ? 0.70 : 0.45);
            icon = Icons.verified_rounded;
            badgeText = 'RESOLVED';
            title = 'F.A.S.T. resolved the issue.';
            subtitle =
                'Marked resolved at ${feedback.roomName} (${feedback.floorLabel}). Please confirm you are safe.';
            stepIndex = 2;
            break;
        }

        final Color textColor = dark ? Colors.white : const Color(0xFF16181F);
        final Color subTextColor = dark
            ? Colors.white.withValues(alpha: 0.82)
            : const Color(0xFF374151);

        return AnimatedContainer(
          key: ValueKey('user_feedback_${feedback.status.name}'),
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          margin: const EdgeInsets.fromLTRB(14, 10, 14, 4),
          padding: const EdgeInsets.fromLTRB(12, 11, 12, 10),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderColor, width: 1.4),
            boxShadow: [
              BoxShadow(
                color: accentColor.withValues(alpha: dark ? 0.22 : 0.12),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: dark ? 0.22 : 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, color: accentColor, size: 22),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: accentColor.withValues(
                                  alpha: dark ? 0.25 : 0.15,
                                ),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                badgeText,
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.6,
                                  color: accentColor,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                title,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w900,
                                  color: textColor,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          subtitle,
                          style: TextStyle(
                            fontSize: 11.5,
                            height: 1.35,
                            fontWeight: FontWeight.w500,
                            color: subTextColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (feedback.status == DistressStatus.resolved) ...[
                    const SizedBox(width: 6),
                    ElevatedButton(
                      key: const ValueKey('open_confirm_resolved_btn'),
                      onPressed: () {
                        if (onTapConfirmResolved != null) {
                          onTapConfirmResolved!(feedback);
                        } else {
                          DistressSyncService.dismissUserFeedback();
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: accentColor,
                        foregroundColor: dark ? Colors.black : Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        minimumSize: const Size(0, 30),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text(
                        'Confirm',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 9),
              _EmergencyProgressBar(
                stepIndex: stepIndex,
                accentColor: accentColor,
                dark: dark,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _EmergencyProgressBar extends StatelessWidget {
  final int stepIndex;
  final Color accentColor;
  final bool dark;

  const _EmergencyProgressBar({
    required this.stepIndex,
    required this.accentColor,
    required this.dark,
  });

  @override
  Widget build(BuildContext context) {
    final labels = const ['Waiting', 'On the way', 'Resolved'];
    final inactiveColor = dark ? Colors.white24 : Colors.black12;
    final inactiveText = dark ? Colors.white54 : Colors.black45;

    return Row(
      children: List.generate(labels.length * 2 - 1, (i) {
        if (i.isOdd) {
          final connectorStep = i ~/ 2;
          final completed = stepIndex > connectorStep;
          return Expanded(
            child: Container(
              height: 2,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              color: completed ? accentColor : inactiveColor,
            ),
          );
        }
        final idx = i ~/ 2;
        final isReached = stepIndex >= idx;
        final isCompleted = stepIndex > idx || stepIndex == 2;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isCompleted
                  ? Icons.check_circle_rounded
                  : (isReached
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_unchecked_rounded),
              size: 13,
              color: isReached ? accentColor : inactiveColor,
            ),
            const SizedBox(width: 4),
            Text(
              labels[idx],
              style: TextStyle(
                fontSize: 10,
                fontWeight: isReached ? FontWeight.w800 : FontWeight.w600,
                color: isReached ? accentColor : inactiveText,
              ),
            ),
          ],
        );
      }),
    );
  }
}
