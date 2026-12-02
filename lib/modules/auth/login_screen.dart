import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../supabase_service.dart';
import '../../services/firebase_email_auth_service.dart';
import '../../services/push_notification_service.dart';
import '../../core/constants.dart';
import '../../models/student_profile.dart';
import '../../widgets/glass_widgets.dart';
import '../../widgets/resq_logo.dart';
import 'terms_and_conditions_screen.dart';
import '../home/home_screen.dart';
import '../admin/admin_main_screen.dart';
import '../admin/services/distress_sync_service.dart';

class AuthSplashScreen extends StatefulWidget {
  final bool skipSplash;
  const AuthSplashScreen({super.key, this.skipSplash = false});

  @override
  State<AuthSplashScreen> createState() => _AuthSplashScreenState();
}

class _AuthSplashScreenState extends State<AuthSplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  late Animation<double> _morphProgress;
  late Animation<double> _contentFadeIn;

  bool _isSignUp = false;
  int _signUpPhase = 1; // 1: Student Details, 2: CvSU Email, 3: Waiting for Email Verification
  bool _rememberMe = true;
  bool _obscurePassword = true;
  bool _isSubmitting = false;

  // LOG IN 
  final _loginIdentifierController = TextEditingController();
  final _loginPasswordController = TextEditingController();

  // SIGN UP 
  final _signUpStudentIDController = TextEditingController();
  final _firstNameController = TextEditingController();
  final _middleInitialController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _signUpUsernameController = TextEditingController();
  final _signUpPasswordController = TextEditingController();
  final _otherYearLevelController = TextEditingController();
  final _otherSectionController = TextEditingController();

  // SIGN UP - CvSU Email Verification
  final _emailController = TextEditingController();

  // SIGN UP -- Stakeholder & Academic Selection
  StakeholderType _selectedStakeholder = StakeholderType.student;
  String? _selectedProgram;
  String? _selectedYearLevel;
  String? _selectedSection;

  // Error Validation Message
  String? _loginIdentifierError;
  String? _loginPasswordError;
  String? _signUpStudentIDError;
  String? _firstNameError;
  String? _middleInitialError;
  String? _lastNameError;
  String? _programError;
  String? _yearLevelError;
  String? _otherYearLevelError;
  String? _sectionError;
  String? _otherSectionError;
  String? _signUpUsernameError;
  String? _signUpPasswordError;
  String? _emailError;
  String? _verificationError;
  Timer? _resendTimer;
  int _resendSecondsLeft = 0;

  void _triggerLogoAnimation() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void initState() {
    super.initState();

    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3000),
    );

    // 0.85 -> 1.0: Animation Red
    _morphProgress = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _animController,
        curve: const Interval(0.85, 1.0, curve: Curves.easeInOutCubic),
      ),
    );

    // 0.88 -> 1.0: Form elements smoothly fade & slide in
    _contentFadeIn = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _animController,
        curve: const Interval(0.88, 1.0, curve: Curves.easeOutCubic),
      ),
    );

    if (widget.skipSplash) {
      _animController.value = 1.0;
    } else {
      _animController.value = 0.0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !widget.skipSplash) {
          _animController.forward(from: 0.0);
        }
      });
    }
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _animController.dispose();
    _loginIdentifierController.dispose();
    _loginPasswordController.dispose();
    _signUpStudentIDController.dispose();
    _firstNameController.dispose();
    _middleInitialController.dispose();
    _lastNameController.dispose();
    _signUpUsernameController.dispose();
    _signUpPasswordController.dispose();
    _otherYearLevelController.dispose();
    _otherSectionController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  void _skipSplash() {
    if (_animController.value < 0.95) {
      _animController.animateTo(1.0, duration: const Duration(milliseconds: 300));
    }
  }

  bool _validateInputs() {
    setState(() {
      _loginIdentifierError = null;
      _loginPasswordError = null;
      _signUpStudentIDError = null;
      _firstNameError = null;
      _middleInitialError = null;
      _lastNameError = null;
      _programError = null;
      _yearLevelError = null;
      _otherYearLevelError = null;
      _sectionError = null;
      _otherSectionError = null;
      _signUpUsernameError = null;
      _signUpPasswordError = null;
      _emailError = null;
      _verificationError = null;
    });

    bool isValid = true;

    if (!_isSignUp) {
      // LOG IN Validation:
      // 1. Student ID or Username
      final idOrUser = _loginIdentifierController.text.trim();
      if (idOrUser.isEmpty) {
        _loginIdentifierError = 'Please enter your ID (Student, Faculty, Staff), Username, or Email.';
        isValid = false;
      } else if (idOrUser.length < 3) {
        _loginIdentifierError = 'Must be at least 3 characters.';
        isValid = false;
      }

      // 2. Password
      final pwd = _loginPasswordController.text;
      if (pwd.isEmpty) {
        _loginPasswordError = 'Please enter your password.';
        isValid = false;
      } else if (pwd.length < 8) {
        _loginPasswordError = 'Password must be at least 8 characters.';
        isValid = false;
      }
    } else {
      // SIGN UP Validation:
      // 1. Stakeholder ID (Student: 9-digit BIGINT | Instructor/Faculty: 10-char VARCHAR)
      final idValidationErr =
          _selectedStakeholder.validateId(_signUpStudentIDController.text);
      if (idValidationErr != null) {
        _signUpStudentIDError = idValidationErr;
        isValid = false;
      }

      // 2. Program (Student) / Department (Faculty) / Category (Staff)
      if (_selectedProgram == null || _selectedProgram!.isEmpty) {
        _programError = _selectedStakeholder.affiliationErrorText;
        isValid = false;
      }

      // 3. First Name
      final firstName = _firstNameController.text.trim();
      if (firstName.isEmpty) {
        _firstNameError = 'First name is required.';
        isValid = false;
      }

      // 4. Middle Initial (or N/A)
      final mi = _middleInitialController.text.trim();
      if (mi.isEmpty) {
        _middleInitialError = 'M.I. required (or N/A).';
        isValid = false;
      }

      // 5. Last Name
      final lastName = _lastNameController.text.trim();
      if (lastName.isEmpty) {
        _lastNameError = 'Last name is required.';
        isValid = false;
      }

      // 6 & 7. Year Level & Section (Students only)
      if (_selectedStakeholder == StakeholderType.student) {
        if (_selectedYearLevel == null || _selectedYearLevel!.isEmpty) {
          _yearLevelError = 'Select year level.';
          isValid = false;
        } else if (_selectedYearLevel == 'Other') {
          final otherYr = _otherYearLevelController.text.trim();
          if (otherYr.isEmpty) {
            _otherYearLevelError = 'Enter 1 character.';
            isValid = false;
          } else if (otherYr.length > 1) {
            _otherYearLevelError = '1 character only.';
            isValid = false;
          }
        }

        if (_selectedSection == null || _selectedSection!.isEmpty) {
          _sectionError = 'Select section.';
          isValid = false;
        } else if (_selectedSection == 'Other') {
          final otherSec = _otherSectionController.text.trim();
          if (otherSec.isEmpty) {
            _otherSectionError = 'Enter 1 character.';
            isValid = false;
          } else if (otherSec.length > 1) {
            _otherSectionError = '1 character only.';
            isValid = false;
          }
        }
      }

      // 8. Username
      final userText = _signUpUsernameController.text.trim();
      if (userText.isEmpty) {
        _signUpUsernameError = 'Please enter a username.';
        isValid = false;
      } else if (userText.length < 3) {
        _signUpUsernameError = 'Username must be at least 3 characters.';
        isValid = false;
      } else if (userText.contains(' ')) {
        _signUpUsernameError = 'Username must not include spaces.';
        isValid = false;
      }

      // 9. Password
      final pwdText = _signUpPasswordController.text;
      if (pwdText.isEmpty) {
        _signUpPasswordError = 'Please enter your password.';
        isValid = false;
      } else if (pwdText.length < 8) {
        _signUpPasswordError = 'Password must be at least 8 characters.';
        isValid = false;
      } else if (pwdText.contains(' ')) {
        _signUpPasswordError = 'Password must not include spaces.';
        isValid = false;
      } else if (userText.isNotEmpty && pwdText == userText) {
        _signUpPasswordError = 'Password cannot be the same as your username.';
        isValid = false;
      }
    }

    return isValid;
  }

  bool _validateEmail() {
    final email = _emailController.text.trim();
    final bool requiresCvsuEmail = _selectedStakeholder == StakeholderType.student;
    if (email.isEmpty) {
      setState(
        () => _emailError = requiresCvsuEmail
            ? 'Please enter your CvSU email address.'
            : 'Please enter your email address.',
      );
      return false;
    }
    if (email.contains(' ')) {
      setState(() => _emailError = 'Email address must not include spaces.');
      return false;
    }
    if (requiresCvsuEmail) {
      if (!email.toLowerCase().endsWith(SupabaseService.kCvsuEmailDomain)) {
        setState(() => _emailError = 'Must end with @cvsu.edu.ph');
        return false;
      }
      if (!SupabaseService.isValidCvsuEmail(email)) {
        setState(() => _emailError = 'Enter a valid @cvsu.edu.ph email address.');
        return false;
      }
    } else {
      if (!SupabaseService.isValidEmail(email)) {
        setState(() => _emailError = 'Enter a valid email address.');
        return false;
      }
    }
    setState(() => _emailError = null);
    return true;
  }

  void _startResendCooldown() {
    _resendTimer?.cancel();
    setState(() => _resendSecondsLeft = 60);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendSecondsLeft <= 1) {
        timer.cancel();
        setState(() => _resendSecondsLeft = 0);
      } else {
        setState(() => _resendSecondsLeft -= 1);
      }
    });
  }

  Future<void> _showForgotPasswordDialog() async {
    FocusScope.of(context).unfocus();
    final initialEmail = _loginIdentifierController.text.contains('@')
        ? _loginIdentifierController.text.trim()
        : '';

    final sentEmail = await showDialog<String>(
      context: context,
      barrierDismissible: true,
      builder: (_) => _ForgotPasswordDialog(initialEmail: initialEmail),
    );

    if (sentEmail != null && sentEmail.isNotEmpty && mounted) {
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF2E7D32),
          duration: const Duration(seconds: 4),
          content: Text(
            'Password reset email sent to $sentEmail. Check your Inbox or Spam folder.',
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
        ),
      );
    }
  }

  Future<void> _handleSubmit() async {
    if (_isSubmitting) return;

    if (!_isSignUp) {
      // LOG IN FLOW:
      // Validates login credentials and sync to db fast_user_info
      if (_validateInputs()) {
        setState(() => _isSubmitting = true);
        try {
          final idOrUser = _loginIdentifierController.text.trim();
          final pwd = _loginPasswordController.text;

          final result = await SupabaseService.login(
            identifier: idOrUser,
            password: pwd,
          );

          if (!result.isSuccess) {
            if (mounted) {
              setState(() {
                _loginPasswordError = result.errorMessage;
              });
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  backgroundColor: const Color(0xFFC62828),
                  content: Text(
                    result.errorMessage ?? 'Login failed. Please check credentials.',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              );
            }
            return;
          }
          //Admin Account (Temporary)
          currentStudent = result.student!;
          final bool isAdmin = (idOrUser == 'admin00' && pwd == 'admin1234') ||
              currentStudent.userRole == 'ADMIN' ||
              currentStudent.userRole == 'OFFICER';

          if (!isAdmin && currentStudent.email.isNotEmpty) {
            unawaited(
              FirebaseEmailAuthService.signInWithEmail(
                email: currentStudent.email,
                password: pwd,
              ),
            );
          }

          unawaited(
            PushNotificationService.registerDeviceForUser(
              studentId: currentStudent.studentId,
              userRole: isAdmin ? 'ADMIN' : currentStudent.userRole,
            ),
          );
          unawaited(DistressSyncService.onSessionChanged());

          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                backgroundColor: isAdmin ? const Color(0xFFB71C1C) : const Color(0xFF2E7D32),
                content: Text(
                  isAdmin
                      ? 'FAST Officer verified! Welcome to HQ Monitoring.'
                      : 'Sign in successful! Welcome back, ${currentStudent.firstName}!',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                duration: const Duration(milliseconds: 1000),
              ),
            );

            navigateWithPseudoLoading(
              context,
              destination: isAdmin ? const AdminMainScreen() : const HomePage(),
              message: isAdmin ? 'Opening FAST HQ Portal...' : 'Signing you in...',
            );
          }
        } finally {
          if (mounted) {
            setState(() => _isSubmitting = false);
          }
        }
      }
    } else {
      // SIGN UP FLOW:
      if (_signUpPhase == 1) {
        // Phase 1: Validate Student Info & verify Student ID / Username aren't already taken
        if (_validateInputs()) {
          setState(() => _isSubmitting = true);
          try {
            final availability = await SupabaseService.checkStudentAvailability(
              studentId: _signUpStudentIDController.text.trim(),
              username: _signUpUsernameController.text.trim(),
              stakeholderType: _selectedStakeholder,
            );
            if (availability.isNotEmpty) {
              if (mounted) {
                setState(() {
                  _signUpStudentIDError = availability['studentIdError'];
                  _signUpUsernameError = availability['usernameError'];
                });
                final msg = availability['studentIdError'] ??
                    availability['usernameError'] ??
                    'Account already exists.';
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    backgroundColor: const Color(0xFFC62828),
                    content: Text(
                      msg,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                );
              }
              return;
            }
            if (mounted) {
              setState(() {
                _signUpPhase = 2;
                _emailError = null;
              });
            }
          } finally {
            if (mounted) {
              setState(() => _isSubmitting = false);
            }
          }
        }
      } else if (_signUpPhase == 2) {
        // Phase 2: Validate email (@cvsu.edu.ph for Students; any valid email for Faculty & Staff),
        // send Firebase verification link, & advance to Phase 3
        if (_validateEmail()) {
          final emailAddr = _emailController.text.trim().toLowerCase();
          final passwordText = _signUpPasswordController.text;
          setState(() => _isSubmitting = true);
          try {
            final alreadyRegistered =
                await SupabaseService.isEmailAlreadyRegistered(emailAddr);
            if (alreadyRegistered) {
              if (mounted) {
                setState(() {
                  _emailError = _selectedStakeholder == StakeholderType.student
                      ? 'This @cvsu.edu.ph email is already registered.'
                      : 'This email address is already registered.';
                });
              }
              return;
            }

            final sendResult = await FirebaseEmailAuthService.sendVerificationEmail(
              email: emailAddr,
              password: passwordText,
              stakeholderType: _selectedStakeholder,
            );
            if (!sendResult.isSuccess) {
              if (mounted) {
                setState(() {
                  _emailError =
                      sendResult.errorMessage ?? 'Failed to send verification email.';
                });
              }
              return;
            }

            if (mounted) {
              setState(() {
                _verificationError = null;
                _signUpPhase = 3;
              });
              _startResendCooldown();
            }
          } finally {
            if (mounted) {
              setState(() => _isSubmitting = false);
            }
          }
        }
      } else if (_signUpPhase == 3) {
        // Phase 3: Check Firebase emailVerified status & sync to Supabase
        setState(() {
          _isSubmitting = true;
          _verificationError = null;
        });
        try {
          final emailAddr = _emailController.text.trim().toLowerCase();
          final passwordText = _signUpPasswordController.text;

          final checkResult = await FirebaseEmailAuthService.checkEmailVerified(
            email: emailAddr,
          );

          if (!checkResult.isVerified) {
            if (mounted) {
              setState(() {
                _verificationError = checkResult.errorMessage ??
                    'Email is not verified yet. Please click the verification link sent to your email.';
              });
            }
            return;
          }

          final bool isStudentRole = _selectedStakeholder == StakeholderType.student;
          final year = isStudentRole
              ? (_selectedYearLevel == 'Other'
                  ? _otherYearLevelController.text.trim()
                  : (_selectedYearLevel ?? '1st Year'))
              : _selectedStakeholder.label;
          final sec = isStudentRole
              ? (_selectedSection == 'Other'
                  ? _otherSectionController.text.trim().toUpperCase()
                  : (_selectedSection ?? 'Section A'))
              : 'N';
          final resolvedProgram = _selectedProgram ??
              (isStudentRole
                  ? '(BSCS) Bachelor of Science in Computer Science'
                  : 'CvSU-CCC ${_selectedStakeholder.label}');

          final result = await SupabaseService.signUp(
            studentId: _signUpStudentIDController.text.trim(),
            firstName: _firstNameController.text.trim(),
            middleInitial: _middleInitialController.text.trim(),
            lastName: _lastNameController.text.trim(),
            program: resolvedProgram,
            yearLevel: year,
            section: sec,
            username: _signUpUsernameController.text.trim(),
            password: passwordText,
            email: emailAddr,
            stakeholderType: _selectedStakeholder,
            firebaseUid: checkResult.firebaseUid,
            emailVerified: true,
          );

          if (!result.isSuccess) {
            await FirebaseEmailAuthService.rollbackCreatedUser(
              checkResult.firebaseUid,
            );
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  backgroundColor: const Color(0xFFC62828),
                  content: Text(
                    result.errorMessage ?? 'Sign up failed.',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              );
            }
            return;
          }

          currentStudent = result.student!;
          _resendTimer?.cancel();

          unawaited(
            PushNotificationService.registerDeviceForUser(
              studentId: currentStudent.studentId,
              userRole: currentStudent.userRole,
            ),
          );
          unawaited(DistressSyncService.onSessionChanged());

          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                backgroundColor: const Color(0xFF2E7D32),
                content: Text(
                  'Email Verified! Welcome to FASTER, ${currentStudent.firstName}!',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                duration: const Duration(milliseconds: 1000),
              ),
            );

            navigateWithPseudoLoading(
              context,
              destination: const HomePage(),
              message: 'Setting up your account...',
            );
          }
        } finally {
          if (mounted) {
            setState(() => _isSubmitting = false);
          }
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _skipSplash,
      child: Scaffold(
        backgroundColor: isGlassDark(context) ? const Color(0xFF0A0B0E) : Colors.white,
        body: AnimatedBuilder(
          animation: _animController,
          builder: (context, _) {
            final animVal = _animController.value;
            final morphVal = _morphProgress.value;

            return Stack(
              children: [
                // 1. Red background
                Positioned.fill(
                  child: CustomPaint(
                    painter: _RedCurvedHeaderPainter(
                      progress: morphVal,
                      color: kGoogleRed,
                    ),
                  ),
                ),

                // 2. Splash into animation ( 3000 ms)
                if (animVal < 0.98)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: Center(
                        child: Opacity(
                          opacity: ((1.0 - animVal) / 0.15).clamp(0.0, 1.0),
                          child: ResQLogo(
                            height: 72,
                            animate: true,
                            autoPlay: false,
                            progress: (animVal / 0.85).clamp(0.0, 1.0),
                          ),
                        ),
                      ),
                    ),
                  ),

                // 3. Header Text
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(28, 16, 28, 0),
                      child: Opacity(
                        opacity: _contentFadeIn.value.clamp(0.0, 1.0),
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 250),
                          switchInCurve: Curves.easeInOut,
                          switchOutCurve: Curves.easeInOut,
                          layoutBuilder: (currentChild, previousChildren) {
                            return Stack(
                              alignment: Alignment.topLeft,
                              children: <Widget>[
                                ...previousChildren,
                                ?currentChild,
                              ],
                            );
                          },
                          transitionBuilder: (child, animation) =>
                              FadeTransition(opacity: animation, child: child),
                          child: Column(
                            key: ValueKey<String>(_isSignUp ? 'signup_$_signUpPhase' : 'login'),
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _isSignUp ? 'SIGN UP' : 'LOG IN',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 24,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.5,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _isSignUp
                                    ? (_signUpPhase == 1
                                        ? 'Create an Account (Step 1 of 3)'
                                        : _signUpPhase == 2
                                            ? 'CvSU Email (Step 2 of 3)'
                                            : 'Verify Email (Step 3 of 3)')
                                    : 'Log In to Existing Account',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                // 4. Login / Sign-up Display
                Positioned.fill(
                  child: IgnorePointer(
                    ignoring: _contentFadeIn.value < 0.9,
                    child: Opacity(
                      opacity: _contentFadeIn.value.clamp(0.0, 1.0),
                      child: Transform.translate(
                        offset: Offset(0, 24 * (1.0 - _contentFadeIn.value)),
                        child: SafeArea(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.symmetric(horizontal: 28),
                            child: Column(
                              children: [
                                SizedBox(height: MediaQuery.of(context).size.height * 0.17),

                                // FASTER Logo
                                const ResQLogo(
                                  height: 48,
                                  animate: false,
                                ),
                                const SizedBox(height: 24),

                                AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 250),
                                  switchInCurve: Curves.easeInOut,
                                  switchOutCurve: Curves.easeInOut,
                                  layoutBuilder: (currentChild, previousChildren) {
                                    return Stack(
                                      alignment: Alignment.topCenter,
                                      children: <Widget>[
                                        ...previousChildren,
                                        ?currentChild,
                                      ],
                                    );
                                  },
                                  transitionBuilder: (child, animation) =>
                                      FadeTransition(opacity: animation, child: child),
                                  child: SizedBox(
                                    key: ValueKey<bool>(_isSignUp),
                                    width: double.infinity,
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (!_isSignUp) ...[
                                  // ==================== LOG IN MODULE ====================
                                  // Student ID or Username
                                  _buildTextField(
                                    controller: _loginIdentifierController,
                                    hintText: 'Enter your ID, Username or Email.',
                                    prefixIcon: const Icon(Icons.person_outline, color: Color(0xFFDF0D18), size: 20),
                                    keyboardType: TextInputType.text,
                                    errorText: _loginIdentifierError,
                                  ),

                                  const SizedBox(height: 14),

                                  // Password
                                  _buildTextField(
                                    controller: _loginPasswordController,
                                    hintText: 'Enter Password',
                                    prefixIcon: const Icon(Icons.lock_outline, color: Color(0xFFDF0D18), size: 20),
                                    obscureText: _obscurePassword,
                                    suffixIcon: IconButton(
                                      icon: Icon(
                                        _obscurePassword
                                            ? Icons.visibility_off_outlined
                                            : Icons.visibility_outlined,
                                        color: const Color(0xFFDF0D18),
                                        size: 20,
                                      ),
                                      onPressed: () {
                                        setState(() {
                                          _obscurePassword = !_obscurePassword;
                                        });
                                      },
                                    ),
                                    errorText: _loginPasswordError,
                                  ),

                                  // Constraints
                                  const SizedBox(height: 10),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 8),
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: const [
                                          Text(
                                            '• Sign in using your Student ID or Username',
                                            style: TextStyle(
                                              color: Color(0xFF7D6B6B),
                                              fontSize: 11.0,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          Text(
                                            '• Password must be at least 8 characters',
                                            style: TextStyle(
                                              color: Color(0xFF7D6B6B),
                                              fontSize: 11.0,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),

                                  const SizedBox(height: 12),

                                  // Options: Remember me & Forgot Password
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      GestureDetector(
                                        onTap: () {
                                          setState(() => _rememberMe = !_rememberMe);
                                        },
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            SizedBox(
                                              width: 22,
                                              height: 22,
                                              child: Checkbox(
                                                value: _rememberMe,
                                                activeColor: const Color(0xFFDF0D18),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius: BorderRadius.circular(4),
                                                ),
                                                onChanged: (v) {
                                                  setState(() => _rememberMe = v ?? true);
                                                },
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            const Text(
                                              'Remember me',
                                              style: TextStyle(
                                                color: Color(0xFFF45C5C),
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      GestureDetector(
                                        onTap: _showForgotPasswordDialog,
                                        child: const Text(
                                          'Forgot Password?',
                                          style: TextStyle(
                                            color: Color(0xFFF45C5C),
                                            fontSize: 12.0,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ] else if (_signUpPhase == 1) ...[
                                  // ==================== SIGN UP: STAKEHOLDER & INFO ====================
                                  // 0. Stakeholder Role Selector (Student / Instructor / Faculty)
                                  _buildStakeholderSelector(),
                                  const SizedBox(height: 10),

                                  // 1. Stakeholder ID (Student: 9 digits | Instructor/Faculty: 10 chars)
                                  _buildTextField(
                                    controller: _signUpStudentIDController,
                                    hintText: _selectedStakeholder.idHint,
                                    prefixIcon: const Icon(Icons.badge_outlined, color: Color(0xFFDF0D18), size: 20),
                                    keyboardType: _selectedStakeholder.isNumericOnly
                                        ? TextInputType.number
                                        : TextInputType.text,
                                    maxLength: _selectedStakeholder.requiredIdLength,
                                    inputFormatters: _selectedStakeholder.isNumericOnly
                                        ? [
                                            FilteringTextInputFormatter.digitsOnly,
                                            LengthLimitingTextInputFormatter(9),
                                          ]
                                        : [
                                            FilteringTextInputFormatter.deny(RegExp(r'\s')),
                                            LengthLimitingTextInputFormatter(10),
                                          ],
                                    errorText: _signUpStudentIDError,
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.only(left: 10, top: 4),
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        '• ${_selectedStakeholder.idConstraintNote}',
                                        style: const TextStyle(
                                          color: Color(0xFF7D6B6B),
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),

                                  const SizedBox(height: 12),

                                  // 2. Degree Program (Student) / Department (Faculty) / Staff Category (Staff)
                                  _buildDropdownField<String>(
                                    value: _selectedStakeholder.affiliationOptions
                                            .contains(_selectedProgram)
                                        ? _selectedProgram
                                        : null,
                                    hintText: _selectedStakeholder.affiliationHint,
                                    prefixIcon: Icon(
                                      _selectedStakeholder == StakeholderType.student
                                          ? Icons.school_outlined
                                          : _selectedStakeholder == StakeholderType.faculty
                                              ? Icons.apartment_outlined
                                              : Icons.work_outline_rounded,
                                      color: const Color(0xFFDF0D18),
                                      size: 20,
                                    ),
                                    errorText: _programError,
                                    items: _selectedStakeholder.affiliationOptions
                                        .map((option) => DropdownMenuItem(
                                              value: option,
                                              child: SingleChildScrollView(
                                                scrollDirection: Axis.horizontal,
                                                physics: const BouncingScrollPhysics(),
                                                child: Text(
                                                  option,
                                                  style: const TextStyle(
                                                    fontSize: 12.5,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ),
                                            ))
                                        .toList(),
                                    onChanged: (val) => setState(() {
                                      _selectedProgram = val;
                                      _programError = null;
                                    }),
                                  ),

                                  const SizedBox(height: 12),

                                  // 3. First Name & Middle Initial
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        flex: 5,
                                        child: _buildTextField(
                                          controller: _firstNameController,
                                          hintText: 'First Name',
                                          prefixIcon: const Icon(Icons.person, color: Color(0xFFDF0D18), size: 18),
                                          keyboardType: TextInputType.name,
                                          textCapitalization: TextCapitalization.words,
                                          errorText: _firstNameError,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        flex: 3,
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            _buildTextField(
                                              controller: _middleInitialController,
                                              hintText: 'M.I. / N/A',
                                              keyboardType: TextInputType.text,
                                              maxLength: 3,
                                              textCapitalization: TextCapitalization.characters,
                                              errorText: _middleInitialError,
                                            ),
                                            const SizedBox(height: 2),
                                            Align(
                                              alignment: Alignment.centerRight,
                                              child: GestureDetector(
                                                onTap: () {
                                                  setState(() {
                                                    if (_middleInitialController.text.toUpperCase() == 'N/A') {
                                                      _middleInitialController.clear();
                                                    } else {
                                                      _middleInitialController.text = 'N/A';
                                                    }
                                                    _middleInitialError = null;
                                                  });
                                                },
                                                child: Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: _middleInitialController.text.toUpperCase() == 'N/A'
                                                        ? const Color(0xFFDF0D18)
                                                        : const Color(0xFFEEEEEE),
                                                    borderRadius: BorderRadius.circular(6),
                                                  ),
                                                  child: Text(
                                                    'N/A',
                                                    style: TextStyle(
                                                      fontSize: 10,
                                                      fontWeight: FontWeight.bold,
                                                      color: _middleInitialController.text.toUpperCase() == 'N/A'
                                                          ? Colors.white
                                                          : const Color(0xFF616161),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),

                                  const SizedBox(height: 12),

                                  // 4. Last Name
                                  _buildTextField(
                                    controller: _lastNameController,
                                    hintText: 'Last Name',
                                    prefixIcon: const Icon(Icons.family_restroom, color: Color(0xFFDF0D18), size: 18),
                                    keyboardType: TextInputType.name,
                                    textCapitalization: TextCapitalization.words,
                                    errorText: _lastNameError,
                                  ),

                                  const SizedBox(height: 12),

                                  // 5. Year Level & Section (Students only)
                                  if (_selectedStakeholder == StakeholderType.student) ...[
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        flex: 1,
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            _buildDropdownField<String>(
                                              value: _selectedYearLevel,
                                              hintText: 'Year Level',
                                              prefixIcon: const Icon(Icons.calendar_today_outlined, color: Color(0xFFDF0D18), size: 18),
                                              errorText: _yearLevelError,
                                              items: kYearLevels.map((yr) => DropdownMenuItem(
                                                value: yr,
                                                child: Text(
                                                  yr,
                                                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              )).toList(),
                                              onChanged: (val) {
                                                setState(() {
                                                  _selectedYearLevel = val;
                                                  _yearLevelError = null;
                                                });
                                              },
                                            ),
                                            if (_selectedYearLevel == 'Other') ...[
                                              const SizedBox(height: 6),
                                              _buildTextField(
                                                controller: _otherYearLevelController,
                                                hintText: 'Year (1 char)',
                                                prefixIcon: const Icon(Icons.edit_outlined, color: Color(0xFFDF0D18), size: 16),
                                                keyboardType: TextInputType.text,
                                                maxLength: 1,
                                                errorText: _otherYearLevelError,
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        flex: 1,
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            _buildDropdownField<String>(
                                              value: _selectedSection,
                                              hintText: 'Section',
                                              prefixIcon: const Icon(Icons.group_outlined, color: Color(0xFFDF0D18), size: 18),
                                              errorText: _sectionError,
                                              items: kSections.map((sec) => DropdownMenuItem(
                                                value: sec,
                                                child: Text(
                                                  sec,
                                                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              )).toList(),
                                              onChanged: (val) {
                                                setState(() {
                                                  _selectedSection = val;
                                                  _sectionError = null;
                                                });
                                              },
                                            ),
                                            if (_selectedSection == 'Other') ...[
                                              const SizedBox(height: 6),
                                              _buildTextField(
                                                controller: _otherSectionController,
                                                hintText: 'Section (1 char)',
                                                prefixIcon: const Icon(Icons.edit_outlined, color: Color(0xFFDF0D18), size: 16),
                                                keyboardType: TextInputType.text,
                                                maxLength: 1,
                                                textCapitalization: TextCapitalization.characters,
                                                errorText: _otherSectionError,
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),

                                  const SizedBox(height: 12),
                                  ],

                                  // 6. Username
                                  _buildTextField(
                                    controller: _signUpUsernameController,
                                    hintText: '${_selectedStakeholder.label} Username',
                                    prefixIcon: const Icon(Icons.alternate_email, color: Color(0xFFDF0D18), size: 18),
                                    keyboardType: TextInputType.text,
                                    errorText: _signUpUsernameError,
                                  ),

                                  const SizedBox(height: 12),

                                  // 7. Password
                                  _buildTextField(
                                    controller: _signUpPasswordController,
                                    hintText: '${_selectedStakeholder.label} Password',
                                    prefixIcon: const Icon(Icons.lock_outline, color: Color(0xFFDF0D18), size: 18),
                                    obscureText: _obscurePassword,
                                    suffixIcon: IconButton(
                                      icon: Icon(
                                        _obscurePassword
                                            ? Icons.visibility_off_outlined
                                            : Icons.visibility_outlined,
                                        color: const Color(0xFFDF0D18),
                                        size: 20,
                                      ),
                                      onPressed: () {
                                        setState(() {
                                          _obscurePassword = !_obscurePassword;
                                        });
                                      },
                                    ),
                                    errorText: _signUpPasswordError,
                                  ),

                                  // Constraintss
                                  const SizedBox(height: 8),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 8),
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: const [
                                          Text(
                                            '• Required fields MUST be filled to enter the application',
                                            style: TextStyle(
                                              color: Color(0xFF7D6B6B),
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          Text(
                                            '• Password must be at least 8 characters (no spaces)',
                                            style: TextStyle(
                                              color: Color(0xFF7D6B6B),
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          Text(
                                            '• Password cannot be identical to your username',
                                            style: TextStyle(
                                              color: Color(0xFF7D6B6B),
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ] else if (_signUpPhase == 2) ...[
                                  // ==================== SIGN UP PHASE 2: EMAIL VERIFICATION ====================
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      _selectedStakeholder == StakeholderType.student
                                          ? 'Enter your official CvSU email address to complete registration.'
                                          : 'Enter your email address to complete registration.',
                                      style: TextStyle(
                                        color: isGlassDark(context)
                                            ? Colors.white70
                                            : const Color(0xFF555555),
                                        fontSize: 13,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 14),

                                  _buildTextField(
                                    controller: _emailController,
                                    hintText: _selectedStakeholder == StakeholderType.student
                                        ? 'armin.aragoncillo@cvsu.edu.ph'
                                        : 'your.name@email.com',
                                    prefixIcon: const Icon(Icons.email_outlined, color: Color(0xFFDF0D18), size: 20),
                                    keyboardType: TextInputType.emailAddress,
                                    errorText: _emailError,
                                  ),

                                  const SizedBox(height: 8),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 8),
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            _selectedStakeholder == StakeholderType.student
                                                ? '• Must use an official @cvsu.edu.ph email address'
                                                : '• Any valid personal or institutional email address is accepted',
                                            style: const TextStyle(
                                              color: Color(0xFF7D6B6B),
                                              fontSize: 11.0,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          const Text(
                                            '• Must be a valid email format with no spaces',
                                            style: TextStyle(
                                              color: Color(0xFF7D6B6B),
                                              fontSize: 11.0,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),

                                  const SizedBox(height: 8),
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: TextButton.icon(
                                      onPressed: () {
                                        setState(() {
                                          _signUpPhase = 1;
                                          _emailError = null;
                                        });
                                        _triggerLogoAnimation();
                                      },
                                      icon: const Icon(Icons.arrow_back, size: 16, color: Color(0xFFDF0D18)),
                                      label: Text(
                                        'Back to ${_selectedStakeholder.label} Details',
                                        style: const TextStyle(
                                          color: Color(0xFFDF0D18),
                                          fontWeight: FontWeight.w700,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ),
                                  ),
                                ] else if (_signUpPhase == 3) ...[
                                  // ==================== SIGN UP PHASE 3: WAITING FOR EMAIL VERIFICATION ====================
                                  Builder(
                                    builder: (ctx) {
                                      final dark = isGlassDark(ctx);
                                      final pendingUsername =
                                          _signUpUsernameController.text.trim().isNotEmpty
                                              ? _signUpUsernameController.text.trim()
                                              : _selectedStakeholder.label.toLowerCase();
                                      final pendingEmail =
                                          _emailController.text.trim().toLowerCase();

                                      return Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.all(16),
                                        decoration: BoxDecoration(
                                          color: dark
                                              ? const Color(0xCC1A1C28)
                                              : Colors.white,
                                          borderRadius: BorderRadius.circular(22),
                                          border: Border.all(
                                            color: dark
                                                ? const Color(0xFFE50914)
                                                    .withValues(alpha: 0.45)
                                                : const Color(0xFFF02626)
                                                    .withValues(alpha: 0.35),
                                            width: 1.5,
                                          ),
                                          boxShadow: [
                                            BoxShadow(
                                              color: Colors.black
                                                  .withValues(alpha: dark ? 0.35 : 0.05),
                                              blurRadius: 12,
                                              offset: const Offset(0, 4),
                                            ),
                                          ],
                                        ),
                                        child: Column(
                                          children: [
                                            Container(
                                              width: 52,
                                              height: 52,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: const Color(0xFFDF0D18)
                                                    .withValues(alpha: 0.14),
                                                border: Border.all(
                                                  color: const Color(0xFFDF0D18)
                                                      .withValues(alpha: 0.45),
                                                  width: 1.5,
                                                ),
                                              ),
                                              child: const Icon(
                                                Icons.mark_email_unread_outlined,
                                                color: Color(0xFFDF0D18),
                                                size: 26,
                                              ),
                                            ),
                                            const SizedBox(height: 10),
                                            Text(
                                              "Waiting for '$pendingUsername' to verify email",
                                              textAlign: TextAlign.center,
                                              style: TextStyle(
                                                color: dark
                                                    ? Colors.white
                                                    : const Color(0xFF202124),
                                                fontSize: 15,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                            const SizedBox(height: 6),
                                            Container(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 12,
                                                vertical: 5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: dark
                                                    ? Colors.white.withValues(alpha: 0.07)
                                                    : const Color(0xFFF5F5F7),
                                                borderRadius: BorderRadius.circular(12),
                                              ),
                                              child: Text(
                                                pendingEmail,
                                                textAlign: TextAlign.center,
                                                style: TextStyle(
                                                  color: dark
                                                      ? const Color(0xFFFF8A80)
                                                      : const Color(0xFFDF0D18),
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(height: 10),
                                            Text(
                                              _selectedStakeholder == StakeholderType.student
                                                  ? 'A verification link has been sent to your CvSU student email. Open your inbox (or Spam folder), click the link, then tap "I\'VE VERIFIED MY EMAIL" below.'
                                                  : 'A verification link has been sent to your ${_selectedStakeholder.label.toLowerCase()} email. Open your inbox (or Spam folder), click the link, then tap "I\'VE VERIFIED MY EMAIL" below.',
                                              textAlign: TextAlign.center,
                                              style: TextStyle(
                                                color: dark
                                                    ? Colors.white70
                                                    : const Color(0xFF555555),
                                                fontSize: 12.0,
                                                height: 1.4,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                  ),

                                  if (_verificationError != null) ...[
                                    const SizedBox(height: 10),
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 6),
                                        child: Text(
                                          _verificationError!,
                                          style: TextStyle(
                                            color: Colors.red.shade400,
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],

                                  const SizedBox(height: 14),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      TextButton.icon(
                                        onPressed: _isSubmitting
                                            ? null
                                            : () async {
                                                await FirebaseEmailAuthService
                                                    .cancelPendingVerification();
                                                if (!mounted) return;
                                                _resendTimer?.cancel();
                                                setState(() {
                                                  _resendSecondsLeft = 0;
                                                  _signUpPhase = 2;
                                                  _verificationError = null;
                                                });
                                                _triggerLogoAnimation();
                                              },
                                        style: TextButton.styleFrom(
                                          padding: EdgeInsets.zero,
                                          minimumSize: const Size(0, 32),
                                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                        ),
                                        icon: const Icon(Icons.arrow_back, size: 16, color: Color(0xFFDF0D18)),
                                        label: const Text(
                                          'Change Email',
                                          style: TextStyle(
                                            color: Color(0xFFDF0D18),
                                            fontWeight: FontWeight.w700,
                                            fontSize: 12.5,
                                          ),
                                        ),
                                      ),
                                      TextButton(
                                        onPressed: _resendSecondsLeft > 0 || _isSubmitting
                                            ? null
                                            : () async {
                                                final messenger = ScaffoldMessenger.of(context);
                                                final emailAddr =
                                                    _emailController.text.trim().toLowerCase();
                                                final err = await FirebaseEmailAuthService
                                                    .resendVerificationEmail();
                                                if (!mounted) return;
                                                if (err != null) {
                                                  setState(() => _verificationError = err);
                                                  return;
                                                }
                                                setState(() => _verificationError = null);
                                                _startResendCooldown();
                                                messenger.showSnackBar(
                                                  SnackBar(
                                                    backgroundColor: const Color(0xFF1E293B),
                                                    content: Text(
                                                      'Verification link resent to $emailAddr.',
                                                      style: const TextStyle(
                                                        fontWeight: FontWeight.bold,
                                                        color: Colors.white,
                                                      ),
                                                    ),
                                                    duration: const Duration(seconds: 3),
                                                  ),
                                                );
                                              },
                                        style: TextButton.styleFrom(
                                          padding: EdgeInsets.zero,
                                          minimumSize: const Size(0, 32),
                                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                        ),
                                        child: Text(
                                          _resendSecondsLeft > 0
                                              ? 'Resend Link (${_resendSecondsLeft}s)'
                                              : 'Resend Link',
                                          style: TextStyle(
                                            color: _resendSecondsLeft > 0
                                                ? Colors.grey
                                                : const Color(0xFFF45C5C),
                                            fontWeight: FontWeight.w700,
                                            fontSize: 12.5,
                                            decoration: _resendSecondsLeft > 0
                                                ? TextDecoration.none
                                                : TextDecoration.underline,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],

                                const SizedBox(height: 24),

                                // Submit 
                                SizedBox(
                                  width: double.infinity,
                                  height: 52,
                                  child: ElevatedButton(
                                    onPressed: _handleSubmit,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFFDF0D18),
                                      foregroundColor: Colors.white,
                                      elevation: 3,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(22),
                                      ),
                                    ),
                                    child: _isSubmitting
                                        ? const SizedBox(
                                            width: 22,
                                            height: 22,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2.5,
                                              color: Colors.white,
                                            ),
                                          )
                                        : Text(
                                            !_isSignUp
                                                ? 'LOG IN'
                                                : _signUpPhase == 1
                                                    ? 'CONTINUE TO VERIFICATION'
                                                    : _signUpPhase == 2
                                                        ? 'SEND VERIFICATION EMAIL'
                                                        : "I'VE VERIFIED MY EMAIL",
                                            style: const TextStyle(
                                              fontSize: 16.5,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: 0.8,
                                            ),
                                          ),
                                  ),
                                ),

                                const SizedBox(height: 16),

                                // Switch between Log In/ Sign up
                                GestureDetector(
                                  onTap: () async {
                                    if (!_isSignUp) {
                                      // Mandatory Terms & Conditions gate before entering Sign Up
                                      final accepted = await Navigator.of(context).push<bool>(
                                        PageRouteBuilder<bool>(
                                          pageBuilder: (_, _, _) =>
                                              const TermsAndConditionsScreen(),
                                          transitionsBuilder: (_, anim, _, child) =>
                                              FadeTransition(opacity: anim, child: child),
                                          transitionDuration:
                                              const Duration(milliseconds: 220),
                                        ),
                                      );
                                      if (!mounted || accepted != true) {
                                        return;
                                      }
                                    } else if (_signUpPhase == 3) {
                                      unawaited(
                                        FirebaseEmailAuthService.cancelPendingVerification(),
                                      );
                                    }
                                    _resendTimer?.cancel();
                                    setState(() {
                                      _resendSecondsLeft = 0;
                                      _isSignUp = !_isSignUp;
                                      _signUpPhase = 1;
                                      _loginIdentifierError = null;
                                      _loginPasswordError = null;
                                      _signUpStudentIDError = null;
                                      _firstNameError = null;
                                      _middleInitialError = null;
                                      _lastNameError = null;
                                      _programError = null;
                                      _yearLevelError = null;
                                      _otherYearLevelError = null;
                                      _sectionError = null;
                                      _otherSectionError = null;
                                      _signUpUsernameError = null;
                                      _signUpPasswordError = null;
                                      _emailError = null;
                                      _verificationError = null;
                                    });
                                    _triggerLogoAnimation();
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 8),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        const Text(
                                          'Or ',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                            color: Color(0xFF202124),
                                          ),
                                        ),
                                        Text(
                                          _isSignUp
                                              ? 'Log into Existing Account?'
                                              : 'Create an Account?',
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                            color: Color(0xFF5739FE),
                                            decoration: TextDecoration.underline,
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

                                const SizedBox(height: 24),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildDropdownField<T>({
    required T? value,
    required String hintText,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?> onChanged,
    Widget? prefixIcon,
    String? errorText,
  }) {
    final dark = isGlassDark(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          decoration: BoxDecoration(
            color: dark ? const Color(0xCC1A1C28) : Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: errorText != null
                  ? Colors.red.shade700
                  : (dark ? const Color(0xFFE50914).withValues(alpha: 0.50) : const Color(0xFFF02626)),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: dark ? 0.35 : 0.03),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              if (prefixIcon != null) ...[
                prefixIcon,
                const SizedBox(width: 8),
              ],
              Expanded(
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<T>(
                    value: value,
                    isExpanded: true,
                    menuMaxHeight: 340,
                    hint: Text(
                      hintText,
                      style: TextStyle(
                        color: dark ? Colors.white60 : const Color(0xFF202124).withValues(alpha: 0.6),
                        fontSize: 13.0,
                        fontWeight: FontWeight.w400,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Color(0xFFDF0D18)),
                    dropdownColor: dark ? const Color(0xFF1E202B) : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    selectedItemBuilder: (BuildContext context) {
                      return items.map<Widget>((DropdownMenuItem<T> item) {
                        return Container(
                          alignment: Alignment.centerLeft,
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            physics: const BouncingScrollPhysics(),
                            child: Text(
                              item.value?.toString() ?? '',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: dark ? Colors.white : const Color(0xFF202124),
                              ),
                            ),
                          ),
                        );
                      }).toList();
                    },
                    items: items,
                    onChanged: onChanged,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (errorText != null)
          Padding(
            padding: const EdgeInsets.only(left: 16, top: 4),
            child: Text(
              errorText,
              style: TextStyle(
                color: Colors.red.shade700,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildStakeholderSelector() {
    final dark = isGlassDark(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: dark ? const Color(0xCC1A1C28) : const Color(0xFFF3F4F8),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: dark
              ? const Color(0xFFE50914).withValues(alpha: 0.45)
              : const Color(0xFFF02626).withValues(alpha: 0.55),
          width: 1.4,
        ),
      ),
      child: Row(
        children: StakeholderType.values.map((type) {
          final isSelected = _selectedStakeholder == type;
          return Expanded(
            child: GestureDetector(
              key: ValueKey('stakeholder_${type.name}'),
              onTap: () {
                if (_selectedStakeholder == type) return;
                setState(() {
                  _selectedStakeholder = type;
                  _signUpStudentIDController.clear();
                  _signUpStudentIDError = null;
                  _selectedProgram = null;
                  _programError = null;
                  _yearLevelError = null;
                  _sectionError = null;
                });
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  color: isSelected ? const Color(0xFFDF0D18) : Colors.transparent,
                  borderRadius: BorderRadius.circular(18),
                ),
                alignment: Alignment.center,
                child: Text(
                  type.label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: isSelected
                        ? Colors.white
                        : (dark ? Colors.white70 : const Color(0xFF374151)),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String hintText,
    TextInputType keyboardType = TextInputType.text,
    bool obscureText = false,
    Widget? prefixIcon,
    Widget? suffixIcon,
    String? errorText,
    int? maxLength,
    List<TextInputFormatter>? inputFormatters,
    TextCapitalization textCapitalization = TextCapitalization.none,
  }) {
    final dark = isGlassDark(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          decoration: BoxDecoration(
            color: dark ? const Color(0xCC1A1C28) : Colors.white,
            borderRadius: BorderRadius.circular(22),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: dark ? 0.35 : 0.03),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: TextField(
            controller: controller,
            keyboardType: keyboardType,
            obscureText: obscureText,
            maxLength: maxLength,
            inputFormatters: inputFormatters,
            textCapitalization: textCapitalization,
            buildCounter: maxLength != null
                ? (_, {required currentLength, required isFocused, maxLength}) => null
                : null,
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w500,
              color: dark ? Colors.white : const Color(0xFF202124),
            ),
            decoration: InputDecoration(
              hintText: hintText,
              hintStyle: TextStyle(
                color: dark ? Colors.white60 : const Color(0xFF202124).withValues(alpha: 0.6),
                fontSize: 13.5,
                fontWeight: FontWeight.w400,
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
              prefixIcon: prefixIcon,
              suffixIcon: suffixIcon,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(22),
                borderSide: BorderSide(
                  color: dark ? const Color(0xFFE50914).withValues(alpha: 0.50) : const Color(0xFFF02626),
                  width: 1.5,
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(22),
                borderSide: BorderSide(
                  color: errorText != null
                      ? Colors.red.shade700
                      : (dark ? const Color(0xFFE50914).withValues(alpha: 0.40) : const Color(0xFFF02626)),
                  width: 1.5,
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(22),
                borderSide: const BorderSide(color: Color(0xFFDF0D18), width: 2.0),
              ),
            ),
          ),
        ),
        if (errorText != null)
          Padding(
            padding: const EdgeInsets.only(left: 16, top: 4),
            child: Text(
              errorText,
              style: TextStyle(
                color: Colors.red.shade700,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
      ],
    );
  }
}

// Red Design Element -- From Figma
class _RedCurvedHeaderPainter extends CustomPainter {
  final double progress;
  final Color color;

  _RedCurvedHeaderPainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    if (progress <= 0.0) return;

    final double w = size.width;
    final double h = size.height;

    // Animation emerut from Figma
    final double leftY = progress * (h * 0.22);
    final double rightY = progress * (h * 0.035);
    final double cpX = w * (0.50 - 0.06 * progress);
    final double cpY = progress * (h * 0.215);

    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(w, 0)
      ..lineTo(w, rightY)
      ..quadraticBezierTo(cpX, cpY, 0, leftY)
      ..close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _RedCurvedHeaderPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}

/// Dedicated StatefulWidget for the Forgot Password modal so its
/// [TextEditingController] is disposed only in [dispose] after the dialog
/// exit transition finishes (preventing `_dependents.isEmpty` assertions).
class _ForgotPasswordDialog extends StatefulWidget {
  final String initialEmail;

  const _ForgotPasswordDialog({this.initialEmail = ''});

  @override
  State<_ForgotPasswordDialog> createState() => _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState extends State<_ForgotPasswordDialog> {
  late final TextEditingController _emailController;
  String? _dialogError;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _submitReset() async {
    if (_sending) return;
    final email = _emailController.text.trim();
    if (!SupabaseService.isValidEmail(email)) {
      setState(() {
        _dialogError = 'Enter a valid email address.';
      });
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _dialogError = null;
      _sending = true;
    });

    final err = await FirebaseEmailAuthService.sendPasswordReset(email);
    if (!mounted) return;

    if (err != null) {
      setState(() {
        _sending = false;
        _dialogError = err;
      });
      return;
    }

    Navigator.of(context).pop(email.toLowerCase());
  }

  @override
  Widget build(BuildContext context) {
    final dark = isGlassDark(context);

    return AlertDialog(
      backgroundColor: dark ? const Color(0xFF1A1C28) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: dark
              ? const Color(0xFFE50914).withValues(alpha: 0.35)
              : Colors.black12,
        ),
      ),
      title: Text(
        'Reset Password',
        style: TextStyle(
          fontWeight: FontWeight.w800,
          color: dark ? Colors.white : const Color(0xFF202124),
        ),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Enter your registered email address to receive a Firebase password reset link.',
              style: TextStyle(
                fontSize: 12.5,
                color: dark ? Colors.white70 : const Color(0xFF555555),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              key: const ValueKey('forgot_password_email_field'),
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              enabled: !_sending,
              style: TextStyle(
                fontSize: 13.5,
                color: dark ? Colors.white : const Color(0xFF202124),
              ),
              decoration: InputDecoration(
                hintText: 'juandelacruz@cvsu.edu.ph',
                hintStyle: TextStyle(
                  color: dark ? Colors.white54 : Colors.black45,
                ),
                prefixIcon: const Icon(
                  Icons.email_outlined,
                  color: Color(0xFFDF0D18),
                  size: 20,
                ),
                errorText: _dialogError,
                errorMaxLines: 2,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _sending ? null : () => Navigator.of(context).pop(),
          child: Text(
            'Cancel',
            style: TextStyle(color: dark ? Colors.white70 : Colors.black54),
          ),
        ),
        ElevatedButton(
          key: const ValueKey('forgot_password_send_btn'),
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFDF0D18),
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          onPressed: _sending ? null : _submitReset,
          child: _sending
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text(
                  'Send Reset Link',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
        ),
      ],
    );
  }
}

