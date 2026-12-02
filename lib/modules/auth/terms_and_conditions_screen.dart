import 'package:flutter/material.dart';
import '../../core/constants.dart';
import '../../widgets/resq_logo.dart';

/// Mandatory Terms & Conditions gate shown at the start of the Sign Up flow.
/// Returns `true` ONLY when the user scrolls to the end and taps "Accept & Continue".
/// Tapping the top-right close button cancels Sign Up and returns `false` (back to Log In).
class TermsAndConditionsScreen extends StatefulWidget {
  const TermsAndConditionsScreen({super.key});

  @override
  State<TermsAndConditionsScreen> createState() =>
      _TermsAndConditionsScreenState();
}

class _TermsAndConditionsScreenState extends State<TermsAndConditionsScreen> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToTop() {
    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = isGlassDark(context);

    final Color bgColor = dark ? const Color(0xFF0A0B0E) : const Color(0xFFF5F6FA);
    final Color surfaceColor = dark ? const Color(0xFF141620) : Colors.white;
    final Color titleColor = dark ? Colors.white : const Color(0xFF16181F);
    final Color bodyColor =
        dark ? Colors.white.withValues(alpha: 0.86) : const Color(0xFF2B2F3A);
    final Color mutedColor =
        dark ? Colors.white.withValues(alpha: 0.62) : const Color(0xFF6B7280);
    final Color noticeColor =
        dark ? const Color(0xFFFF6B6B) : const Color(0xFFDF0D18);
    final Color dividerColor =
        dark ? Colors.white.withValues(alpha: 0.12) : Colors.black.withValues(alpha: 0.10);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          Navigator.of(context).pop(false);
        }
      },
      child: Scaffold(
        backgroundColor: bgColor,
        body: SafeArea(
          child: Column(
            children: [
              // ==================== TOP BRAND HEADER ====================
              Container(
                width: double.infinity,
                color: surfaceColor,
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
                child: Column(
                  children: [
                    const ResQLogo(height: 44, animate: false),
                    const SizedBox(height: 8),
                    Text(
                      'Please read the Terms & Conditions completely before creating an account.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: noticeColor,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),

              // Red Brand Accent Rule (matching Figma reference)
              Container(
                width: double.infinity,
                height: 3.5,
                color: kGoogleRed,
              ),

              // ==================== TERMS & CONDITIONS TITLE BAR ====================
              Container(
                width: double.infinity,
                color: surfaceColor,
                padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Terms & Conditions',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: titleColor,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('tos_decline_button'),
                      tooltip: 'Cancel Sign Up',
                      onPressed: () => Navigator.of(context).pop(false),
                      icon: Icon(
                        Icons.close_rounded,
                        color: titleColor,
                        size: 22,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
              ),
              Divider(height: 1, thickness: 1, color: dividerColor),

              // ==================== SCROLLABLE LEGAL TEXT + END ACTIONS ====================
              Expanded(
                child: Container(
                  color: surfaceColor,
                  child: Scrollbar(
                    controller: _scrollController,
                    thumbVisibility: true,
                    child: SingleChildScrollView(
                      key: const ValueKey('tos_scroll_view'),
                      controller: _scrollController,
                      padding: const EdgeInsets.fromLTRB(22, 18, 22, 36),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'FAST-ER: FAST Emergency Response',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: noticeColor,
                            ),
                          ),
                          const SizedBox(height: 10),
                          _bodyParagraph(
                            'Welcome to FAST-ER: Emergency Response ("FAST-ER"). Please read these Terms and Conditions ("Terms") carefully before using the application. By downloading, accessing, or using FAST-ER, you agree to be bound by these Terms.',
                            bodyColor,
                          ),

                          // 1. Nature of the Service & Emergency Disclaimer
                          _sectionHeading(
                            '1. Nature of the Service & Emergency Disclaimer',
                            titleColor,
                          ),
                          _labeledBullet(
                            'Supplementary Tool: ',
                            'FAST-ER is designed to aid rescue operations during calamities by offering live GPS tracking, emergency contact quick access, and real-time connection with the FAST organization. It is not a complete replacement for primary national or local official emergency services.',
                            titleColor,
                            bodyColor,
                          ),
                          _labeledBullet(
                            'No Rescue Guarantee: ',
                            'While FAST-ER aims to support end-to-end rescue coordination, submitting a distress request or pinning a location does not guarantee immediate rescue or medical intervention. Operations depend on third-party responders, weather conditions, network availability, and physical access constraints.',
                            titleColor,
                            bodyColor,
                          ),

                          // 2. Account Registration, User Roles, & Security
                          _sectionHeading(
                            '2. Account Registration, User Roles, & Security',
                            titleColor,
                          ),
                          _labeledBullet(
                            'Role-Based Access: ',
                            'FAST-ER features separate user interfaces and access permissions based on whether an account is registered as a Regular User or a Registered Responder. You agree to access and use only the interface designated for your verified role.',
                            titleColor,
                            bodyColor,
                          ),
                          _labeledBullet(
                            'Profile & Medical Data: ',
                            'To facilitate rescue operations, users create a secure profile containing sensitive demographic and organizational email (including name, address, contact details, and CvSU email). You warrant that all information provided is accurate and up to date.',
                            titleColor,
                            bodyColor,
                          ),

                          // 3. Location Services & Emergency Contacts
                          _sectionHeading(
                            '3. Location Services & Emergency Contacts',
                            titleColor,
                          ),
                          _labeledBullet(
                            'Live GPS & Pin Location Tracking: ',
                            'FAST-ER enables real-time location sharing and precise pin-dropping features. By activating an emergency request, you grant FAST-ER permission to broadcast your real-time GPS coordinates to authorized Registered Responders and designated emergency contacts.',
                            titleColor,
                            bodyColor,
                          ),
                          _labeledBullet(
                            'Emergency Contact Access: ',
                            'FAST-ER provides quick access to your pre-saved emergency contacts to facilitate rapid communication during crisis situations. You are responsible for ensuring that your pre-saved contacts are correct.',
                            titleColor,
                            bodyColor,
                          ),

                          // 4. User Conduct, Prohibited Uses, & Applicable Penalties
                          _sectionHeading(
                            '4. User Conduct, Prohibited Uses, & Applicable Penalties',
                            titleColor,
                          ),
                          _bodyParagraph(
                            'Submitting false SOS signals, fake location pins, or fraudulent emergency reports is strictly prohibited. Misuse of the rescue system diverts critical life-saving resources and will result in immediate account termination. Users who violate this section may also face severe civil and criminal penalties under applicable laws, including:',
                            bodyColor,
                          ),

                          _lawHeading(
                            'Republic Act No. 10175 (Cybercrime Prevention Act of 2012):',
                            titleColor,
                          ),
                          _subBullet(
                            'Section 4(b)(2) (Computer-related Fraud): ',
                            'Penalizes unauthorized manipulation, deletion, or input of computer data to cause damage or obtain unauthorized outcomes with fraudulent intent.',
                            titleColor,
                            bodyColor,
                          ),
                          _subBullet(
                            'Section 4(a)(4) (System Interference): ',
                            'Penalizes intentionally hindering or disrupting the functioning of a computer network by transmitting unauthorized data messages.',
                            titleColor,
                            bodyColor,
                          ),
                          _subBullet(
                            'Section 6: ',
                            'Increases the baseline penalties for crimes defined under the Revised Penal Code when committed using information and communications technologies (ICT).',
                            titleColor,
                            bodyColor,
                          ),

                          _lawHeading(
                            'Revised Penal Code (Act No. 3815):',
                            titleColor,
                          ),
                          _subBullet(
                            'Article 155 (Alarms and Scandals): ',
                            'Punishes anyone who spreads false alarms or reports that cause public disturbance, panic, or disruption to public order.',
                            titleColor,
                            bodyColor,
                          ),
                          _subBullet(
                            'Article 287 (Unjust Vexation): ',
                            'Applies to deliberate prank reports or malicious actions that unduly distress responders and interrupt critical operations.',
                            titleColor,
                            bodyColor,
                          ),
                          _subBullet(
                            'Article 177 (Usurpation of Authority or Official Functions): ',
                            'Penalizes unauthorized access to the Responder Interface, illegal representation, or pretending to be an official emergency responder.',
                            titleColor,
                            bodyColor,
                          ),

                          _lawHeading(
                            'Republic Act No. 9514 (Revised Fire Code of the Philippines):',
                            titleColor,
                          ),
                          _subBullet(
                            'Section 8: ',
                            'Explicitly prohibits giving false or malicious emergency or fire alarms, subjecting violators to administrative fines and criminal prosecution.',
                            titleColor,
                            bodyColor,
                          ),

                          // 5. System Performance, Availability, & Service Standards
                          _sectionHeading(
                            '5. System Performance, Availability, & Service Standards',
                            titleColor,
                          ),
                          _labeledBullet(
                            'Cross-Platform Support: ',
                            'FAST-ER is built to support iOS and Android operating systems.',
                            titleColor,
                            bodyColor,
                          ),
                          _labeledBullet(
                            'Target Availability & Performance: ',
                            'We endeavor to maintain high service standards (including target response times of 500ms and 99.9% system availability for response workflows, alongside system capacity designed for up to 10,000 daily users).',
                            titleColor,
                            bodyColor,
                          ),
                          _labeledBullet(
                            'Service Interruptions: ',
                            'Despite design targets, uninterrupted operation cannot be guaranteed during severe infrastructure collapses, widespread telecom/data outages, hardware failures, or force majeure events.',
                            titleColor,
                            bodyColor,
                          ),

                          // 6. Data Privacy & Processing
                          _sectionHeading(
                            '6. Data Privacy & Processing',
                            titleColor,
                          ),
                          _bodyParagraph(
                            'Your use of FAST-ER is subject to our Privacy Policy. By using FAST-ER, you acknowledge and consent to:',
                            bodyColor,
                          ),
                          _plainBullet(
                            'The collection and processing of sensitive personal and medical data for rescue coordination.',
                            bodyColor,
                          ),
                          _plainBullet(
                            'The transmission of real-time location data to verified emergency responders and your pre-saved contacts during active distress events.',
                            bodyColor,
                          ),

                          // 7. Limitation of Liability
                          _sectionHeading(
                            '7. Limitation of Liability',
                            titleColor,
                          ),
                          _bodyParagraph(
                            'To the maximum extent permitted by applicable law, FAST-ER, its developers, operators, and partners shall not be held liable for:',
                            bodyColor,
                          ),
                          _plainBullet(
                            'Delayed, failed, or obstructed rescue attempts due to external environmental or disaster conditions.',
                            bodyColor,
                          ),
                          _plainBullet(
                            'Inaccuracies in user-provided health data, location pins, or third-party mapping/integrated map updates.',
                            bodyColor,
                          ),
                          _plainBullet(
                            'System outages resulting from severe telecom grid failures, satellite/GPS connectivity loss, or extreme disaster events.',
                            bodyColor,
                          ),
                          _plainBullet(
                            'Actions or omissions of third-party volunteers, responders, or government agencies using the system.',
                            bodyColor,
                          ),

                          // 8. Modifications to Terms
                          _sectionHeading(
                            '8. Modifications to Terms',
                            titleColor,
                          ),
                          _bodyParagraph(
                            'We reserve the right to revise these Terms at any time to reflect operational, legal, or technical updates. Continued use of FAST-ER following any modifications constitutes acceptance of the updated Terms.',
                            bodyColor,
                          ),

                          // 9. Governing Law
                          _sectionHeading(
                            '9. Governing Law',
                            titleColor,
                          ),
                          _bodyParagraph(
                            'These Terms are governed by and construed in accordance with the laws of the Republic of the Philippines, without regard to its conflict of law rules.',
                            bodyColor,
                          ),

                          const SizedBox(height: 10),
                          Text(
                            'All rights reserved. FAST-ER',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: mutedColor,
                            ),
                          ),

                          const SizedBox(height: 28),
                          Divider(height: 1, thickness: 1, color: dividerColor),
                          const SizedBox(height: 24),

                          // ==================== END-OF-TEXT ACTION BUTTONS ====================
                          Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 250),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  SizedBox(
                                    height: 48,
                                    child: ElevatedButton(
                                      key: const ValueKey('tos_accept_button'),
                                      onPressed: () =>
                                          Navigator.of(context).pop(true),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: kGoogleRed,
                                        foregroundColor: Colors.white,
                                        elevation: 3,
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(24),
                                        ),
                                      ),
                                      child: const Text(
                                        'Accept & Continue',
                                        style: TextStyle(
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 0.3,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  SizedBox(
                                    height: 46,
                                    child: OutlinedButton(
                                      key: const ValueKey(
                                          'tos_scroll_top_button'),
                                      onPressed: _scrollToTop,
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: noticeColor,
                                        side: BorderSide(
                                          color: noticeColor,
                                          width: 1.5,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(24),
                                        ),
                                      ),
                                      child: const Text(
                                        'Scroll to Top',
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 0.3,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionHeading(String text, Color color) {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 6),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w800,
          color: color,
          height: 1.35,
        ),
      ),
    );
  }

  Widget _lawHeading(String text, Color color) {
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 4, left: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '•  ',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: color,
              height: 1.45,
            ),
          ),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: color,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _bodyParagraph(String text, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          color: color,
          height: 1.5,
        ),
      ),
    );
  }

  Widget _labeledBullet(
    String label,
    String body,
    Color labelColor,
    Color bodyColor,
  ) {
    return Padding(
      padding: const EdgeInsets.only(left: 6, bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '•  ',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: labelColor,
              height: 1.5,
            ),
          ),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: TextStyle(
                  fontSize: 13,
                  color: bodyColor,
                  height: 1.5,
                ),
                children: [
                  TextSpan(
                    text: label,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: labelColor,
                    ),
                  ),
                  TextSpan(text: body),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _subBullet(
    String label,
    String body,
    Color labelColor,
    Color bodyColor,
  ) {
    return Padding(
      padding: const EdgeInsets.only(left: 20, bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '◦  ',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: labelColor,
              height: 1.5,
            ),
          ),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: TextStyle(
                  fontSize: 12.5,
                  color: bodyColor,
                  height: 1.5,
                ),
                children: [
                  TextSpan(
                    text: label,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: labelColor,
                    ),
                  ),
                  TextSpan(text: body),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _plainBullet(String text, Color bodyColor) {
    return Padding(
      padding: const EdgeInsets.only(left: 10, bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '•  ',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: bodyColor,
              height: 1.5,
            ),
          ),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                color: bodyColor,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
