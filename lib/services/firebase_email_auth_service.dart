import 'dart:async';
import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import '../firebase_options.dart';
import '../models/student_profile.dart';
import '../supabase_service.dart';

class EmailVerificationSendResult {
  final bool isSuccess;
  final String? firebaseUid;
  final String? errorMessage;

  const EmailVerificationSendResult({
    required this.isSuccess,
    this.firebaseUid,
    this.errorMessage,
  });
}

class EmailVerificationCheckResult {
  final bool isVerified;
  final String? firebaseUid;
  final String? errorMessage;

  const EmailVerificationCheckResult({
    required this.isVerified,
    this.firebaseUid,
    this.errorMessage,
  });
}

/// Manages 100% free Firebase Spark Email Link Verification (`sendEmailVerification`
/// + `user.reload()` + `emailVerified`) and Password Reset (`sendPasswordResetEmail`),
/// backed by a direct HTTPS Identity Toolkit REST fallback so email delivery works
/// reliably across ANY Wi-Fi network, cellular network (4G/5G), Android, iOS, and Web.
class FirebaseEmailAuthService {
  static final Set<String> _testVerifiedEmails = {};

  // Pending REST session state (survives Wi-Fi <-> Cellular handoffs and SDK fallbacks)
  static String? _pendingRestIdToken;
  static String? _pendingRestUid;
  static String? _pendingRestEmail;

  static const String _identityToolkitBase =
      'https://identitytoolkit.googleapis.com/v1';

  /// Uses the active platform's Firebase API key (falling back to the Web key)
  static String get _apiKey =>
      DefaultFirebaseOptions.currentPlatformOrNull?.apiKey ??
      DefaultFirebaseOptions.web.apiKey;

  /// Marks an email as verified in widget test environments where native Firebase is absent.
  @visibleForTesting
  static void markTestEmailVerified(String email) {
    _testVerifiedEmails.add(email.trim().toLowerCase());
  }

  /// Clears test verification state between tests.
  @visibleForTesting
  static void clearTestVerificationState() {
    _testVerifiedEmails.clear();
  }

  static bool get _isWidgetTest {
    try {
      return WidgetsBinding.instance.runtimeType.toString() ==
          'AutomatedTestWidgetsFlutterBinding';
    } catch (_) {
      return false;
    }
  }

  static bool get _isFirebaseReady {
    try {
      return Firebase.apps.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Ensures Firebase is initialized before calling any FirebaseAuth SDK method.
  static Future<bool> ensureInitialized() async {
    if (_isWidgetTest) return false;
    if (_isFirebaseReady) return true;
    try {
      final opts = DefaultFirebaseOptions.currentPlatformOrNull;
      if (opts != null) {
        await Firebase.initializeApp(options: opts);
      } else {
        await Firebase.initializeApp();
      }
      return Firebase.apps.isNotEmpty;
    } catch (e) {
      debugPrint('[FASTER] Lazy Firebase initialization error: $e');
      return _isFirebaseReady;
    }
  }

  static Future<void> _ensureLocale() async {
    try {
      await FirebaseAuth.instance.setLanguageCode('en');
    } catch (_) {}
  }

  /// Resilient HTTPS POST to Firebase Identity Toolkit with automatic retry on
  /// transient Wi-Fi <-> Cellular handoff or socket hiccups.
  static Future<({int statusCode, Map<String, dynamic> body})> _restPost(
    String endpoint,
    Map<String, dynamic> payload,
  ) async {
    final uri = Uri.parse('$_identityToolkitBase/$endpoint?key=$_apiKey');
    Object? lastError;

    for (int attempt = 0; attempt < 2; attempt++) {
      try {
        final response = await http
            .post(
              uri,
              headers: const {
                'Content-Type': 'application/json',
                'X-Firebase-Locale': 'en',
              },
              body: jsonEncode(payload),
            )
            .timeout(const Duration(seconds: 15));

        Map<String, dynamic> decoded = {};
        try {
          final parsed = jsonDecode(response.body);
          if (parsed is Map<String, dynamic>) {
            decoded = parsed;
          }
        } catch (_) {}

        return (statusCode: response.statusCode, body: decoded);
      } catch (e) {
        lastError = e;
        if (attempt == 0) {
          await Future.delayed(const Duration(milliseconds: 600));
        }
      }
    }

    throw Exception('Network request failed ($lastError)');
  }

  static String _extractRestError(Map<String, dynamic> body) {
    final err = body['error'];
    if (err is Map && err['message'] != null) {
      return err['message'].toString();
    }
    return 'UNKNOWN_ERROR';
  }

  static String _friendlyRestError(String code) {
    if (code.contains('EMAIL_EXISTS')) {
      return 'This email address is already registered. Use Log In or Forgot Password.';
    }
    if (code.contains('WEAK_PASSWORD')) {
      return 'Password is too weak. Use at least 8 characters.';
    }
    if (code.contains('TOO_MANY_ATTEMPTS_TRY_LATER') ||
        code.contains('RESET_PASSWORD_EXCEED_LIMIT')) {
      return 'Too many email requests. Please wait a few minutes and try again.';
    }
    if (code.contains('OPERATION_NOT_ALLOWED')) {
      return 'Enable Email/Password sign-in in Firebase Console (sample-be6aa).';
    }
    if (code.contains('INVALID_EMAIL')) {
      return 'Please enter a valid email address.';
    }
    if (code.contains('EMAIL_NOT_FOUND')) {
      return 'No account found for this email address.';
    }
    return 'Firebase email service error: $code';
  }

  /// Direct HTTPS REST path for creating/reusing a pending user and dispatching VERIFY_EMAIL.
  /// Works over plain HTTPS port 443 on ANY Wi-Fi or cellular network without Play Services/Keychain.
  static Future<EmailVerificationSendResult> _sendVerificationViaRest({
    required String cleanEmail,
    required String password,
  }) async {
    try {
      String? idToken;
      String? uid;

      final signUpRes = await _restPost('accounts:signUp', {
        'email': cleanEmail,
        'password': password,
        'returnSecureToken': true,
      });

      if (signUpRes.statusCode == 200) {
        idToken = signUpRes.body['idToken']?.toString();
        uid = signUpRes.body['localId']?.toString();
      } else {
        final errCode = _extractRestError(signUpRes.body);
        if (errCode.contains('EMAIL_EXISTS')) {
          // Try signing in with the same password to see if verification is still pending
          final signInRes = await _restPost('accounts:signInWithPassword', {
            'email': cleanEmail,
            'password': password,
            'returnSecureToken': true,
          });
          if (signInRes.statusCode != 200) {
            return EmailVerificationSendResult(
              isSuccess: false,
              errorMessage: _friendlyRestError('EMAIL_EXISTS'),
            );
          }
          idToken = signInRes.body['idToken']?.toString();
          uid = signInRes.body['localId']?.toString();

          if (idToken != null) {
            final lookupRes = await _restPost('accounts:lookup', {'idToken': idToken});
            final users = lookupRes.body['users'];
            final alreadyVerified = users is List &&
                users.isNotEmpty &&
                (users.first as Map)['emailVerified'] == true;
            if (alreadyVerified) {
              final inSupabase =
                  await SupabaseService.isEmailAlreadyRegistered(cleanEmail);
              if (!inSupabase) {
                _pendingRestIdToken = idToken;
                _pendingRestUid = uid;
                _pendingRestEmail = cleanEmail;
                return EmailVerificationSendResult(
                  isSuccess: true,
                  firebaseUid: uid,
                );
              }
              return EmailVerificationSendResult(
                isSuccess: false,
                errorMessage: _friendlyRestError('EMAIL_EXISTS'),
              );
            }
          }
        } else {
          return EmailVerificationSendResult(
            isSuccess: false,
            errorMessage: _friendlyRestError(errCode),
          );
        }
      }

      if (idToken == null || idToken.isEmpty) {
        return const EmailVerificationSendResult(
          isSuccess: false,
          errorMessage: 'Failed to obtain Firebase auth token for verification.',
        );
      }

      // Send the verification email via Firebase Identity Toolkit HTTPS API
      final oobRes = await _restPost('accounts:sendOobCode', {
        'requestType': 'VERIFY_EMAIL',
        'idToken': idToken,
      });

      if (oobRes.statusCode != 200) {
        final errCode = _extractRestError(oobRes.body);
        return EmailVerificationSendResult(
          isSuccess: false,
          errorMessage: _friendlyRestError(errCode),
        );
      }

      _pendingRestIdToken = idToken;
      _pendingRestUid = uid;
      _pendingRestEmail = cleanEmail;
      debugPrint(
        '[FASTER] Verification email sent via Firebase HTTPS REST to $cleanEmail',
      );
      return EmailVerificationSendResult(
        isSuccess: true,
        firebaseUid: uid,
      );
    } catch (e) {
      debugPrint('[FASTER] _sendVerificationViaRest error: $e');
      return const EmailVerificationSendResult(
        isSuccess: false,
        errorMessage:
            'Could not reach Firebase servers. Please check your Wi-Fi or cellular data connection and try again.',
      );
    }
  }

  /// Step 2 ("SEND VERIFICATION EMAIL"):
  /// Creates the Firebase Auth account for the user's email address and triggers
  /// Firebase's verification link email — automatically falling back to direct HTTPS REST
  /// if the native SDK encounters a network, Play Services, or reCAPTCHA error.
  /// Students require `@cvsu.edu.ph`; Faculty & Staff may use any valid email address.
  static Future<EmailVerificationSendResult> sendVerificationEmail({
    required String email,
    required String password,
    StakeholderType stakeholderType = StakeholderType.student,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    if (!SupabaseService.isValidEmailForStakeholder(cleanEmail, stakeholderType)) {
      return EmailVerificationSendResult(
        isSuccess: false,
        errorMessage: stakeholderType == StakeholderType.student
            ? 'Must be a valid @cvsu.edu.ph email address.'
            : 'Must be a valid email address.',
      );
    }

    if (_isWidgetTest) {
      return const EmailVerificationSendResult(isSuccess: true);
    }

    _pendingRestIdToken = null;
    _pendingRestUid = null;
    _pendingRestEmail = null;

    final ready = await ensureInitialized();
    if (!ready) {
      return _sendVerificationViaRest(cleanEmail: cleanEmail, password: password);
    }

    await _ensureLocale();

    try {
      if (FirebaseAuth.instance.currentUser != null) {
        await FirebaseAuth.instance.signOut();
      }

      final credential = await FirebaseAuth.instance
          .createUserWithEmailAndPassword(
        email: cleanEmail,
        password: password,
      );

      final user = credential.user;
      if (user == null) {
        return await _sendVerificationViaRest(cleanEmail: cleanEmail, password: password);
      }

      // Cache ID token so Resend/Check still work even if user switches Wi-Fi <-> Cellular
      try {
        _pendingRestIdToken = await user.getIdToken();
        _pendingRestUid = user.uid;
        _pendingRestEmail = cleanEmail;
      } catch (_) {}

      try {
        await user.sendEmailVerification();
      } catch (sendErr) {
        debugPrint(
          '[FASTER] Native sendEmailVerification failed ($sendErr); dispatching via HTTPS REST',
        );
        final token = _pendingRestIdToken ?? await user.getIdToken(true);
        if (token != null && token.isNotEmpty) {
          final oobRes = await _restPost('accounts:sendOobCode', {
            'requestType': 'VERIFY_EMAIL',
            'idToken': token,
          });
          if (oobRes.statusCode != 200) {
            return EmailVerificationSendResult(
              isSuccess: false,
              errorMessage: _friendlyRestError(_extractRestError(oobRes.body)),
            );
          }
        } else {
          rethrow;
        }
      }

      debugPrint('[FASTER] Verification email sent via Firebase to $cleanEmail');
      return EmailVerificationSendResult(
        isSuccess: true,
        firebaseUid: user.uid,
      );
    } on FirebaseAuthException catch (e) {
      if (e.code == 'email-already-in-use') {
        try {
          final existingCred = await FirebaseAuth.instance
              .signInWithEmailAndPassword(
            email: cleanEmail,
            password: password,
          );
          final existingUser = existingCred.user;
          if (existingUser != null) {
            try {
              _pendingRestIdToken = await existingUser.getIdToken();
              _pendingRestUid = existingUser.uid;
              _pendingRestEmail = cleanEmail;
            } catch (_) {}

            if (!existingUser.emailVerified) {
              await existingUser.sendEmailVerification();
              return EmailVerificationSendResult(
                isSuccess: true,
                firebaseUid: existingUser.uid,
              );
            }
            final inSupabase =
                await SupabaseService.isEmailAlreadyRegistered(cleanEmail);
            if (!inSupabase) {
              return EmailVerificationSendResult(
                isSuccess: true,
                firebaseUid: existingUser.uid,
              );
            }
          }
          await FirebaseAuth.instance.signOut();
        } catch (_) {}
        return const EmailVerificationSendResult(
          isSuccess: false,
          errorMessage:
              'This email address is already registered. Use Log In or Forgot Password.',
        );
      } else if (e.code == 'weak-password') {
        return const EmailVerificationSendResult(
          isSuccess: false,
          errorMessage: 'Password is too weak. Use at least 8 characters.',
        );
      } else if (e.code == 'operation-not-allowed') {
        return const EmailVerificationSendResult(
          isSuccess: false,
          errorMessage:
              'Enable Email/Password sign-in in Firebase Console (sample-be6aa).',
        );
      } else if (e.code == 'too-many-requests') {
        return const EmailVerificationSendResult(
          isSuccess: false,
          errorMessage:
              'Too many requests. Please wait 1 minute before requesting another email.',
        );
      }
      // For network-request-failed, internal-error, recaptcha/Play Services issues on
      // different Wi-Fi/cellular networks, seamlessly fall back to direct HTTPS REST!
      debugPrint(
        '[FASTER] Native FirebaseAuthException (${e.code}); falling back to direct HTTPS REST',
      );
      return _sendVerificationViaRest(cleanEmail: cleanEmail, password: password);
    } catch (e) {
      debugPrint(
        '[FASTER] Native sendVerificationEmail error ($e); falling back to direct HTTPS REST',
      );
      return _sendVerificationViaRest(cleanEmail: cleanEmail, password: password);
    }
  }

  /// Resends the Firebase verification link via native SDK with direct HTTPS REST fallback.
  static Future<String?> resendVerificationEmail() async {
    if (_isWidgetTest) return null;

    final ready = await ensureInitialized();
    if (ready) {
      await _ensureLocale();
      try {
        final user = FirebaseAuth.instance.currentUser;
        if (user != null) {
          await user.reload();
          final refreshed = FirebaseAuth.instance.currentUser;
          if (refreshed != null && refreshed.emailVerified) {
            return 'Your email is already verified! Tap "I\'VE VERIFIED MY EMAIL" below.';
          }
          await (refreshed ?? user).sendEmailVerification();
          return null;
        }
      } on FirebaseAuthException catch (e) {
        if (e.code == 'too-many-requests') {
          return 'Please wait a minute before requesting another verification email.';
        }
        debugPrint(
          '[FASTER] Native resend failed (${e.code}); trying HTTPS REST fallback',
        );
      } catch (e) {
        debugPrint('[FASTER] Native resend error ($e); trying HTTPS REST fallback');
      }
    }

    // Direct HTTPS REST fallback (works even after Wi-Fi <-> Cellular switch)
    if (_pendingRestIdToken != null && _pendingRestIdToken!.isNotEmpty) {
      try {
        final oobRes = await _restPost('accounts:sendOobCode', {
          'requestType': 'VERIFY_EMAIL',
          'idToken': _pendingRestIdToken!,
        });
        if (oobRes.statusCode == 200) {
          return null;
        }
        return _friendlyRestError(_extractRestError(oobRes.body));
      } catch (e) {
        return 'Network error while resending email. Check your Wi-Fi or cellular data.';
      }
    }

    return 'Session expired. Please tap Change Email and enter your email again.';
  }

  /// Step 3 ("I'VE VERIFIED MY EMAIL"):
  /// Confirms `emailVerified == true` via native SDK and/or direct HTTPS `accounts:lookup`.
  static Future<EmailVerificationCheckResult> checkEmailVerified({
    required String email,
  }) async {
    final cleanEmail = email.trim().toLowerCase();

    if (_isWidgetTest) {
      if (_testVerifiedEmails.contains(cleanEmail)) {
        return const EmailVerificationCheckResult(
          isVerified: true,
          firebaseUid: 'test-firebase-uid',
        );
      }
      return const EmailVerificationCheckResult(
        isVerified: false,
        errorMessage:
            'Email is not verified yet. Please click the verification link in your email inbox, then tap again.',
      );
    }

    // 1. Try native FirebaseAuth reload
    final ready = await ensureInitialized();
    if (ready) {
      try {
        final user = FirebaseAuth.instance.currentUser;
        if (user != null) {
          await user.reload();
          final refreshedUser = FirebaseAuth.instance.currentUser;
          if (refreshedUser != null && refreshedUser.emailVerified) {
            return EmailVerificationCheckResult(
              isVerified: true,
              firebaseUid: refreshedUser.uid,
            );
          }
          // Update cached token in case we need REST check next
          try {
            _pendingRestIdToken = await refreshedUser?.getIdToken(true);
            _pendingRestUid = refreshedUser?.uid;
          } catch (_) {}
        }
      } catch (e) {
        debugPrint(
          '[FASTER] Native checkEmailVerified notice ($e); checking via HTTPS REST',
        );
      }
    }

    // 2. Direct HTTPS REST lookup (survives Wi-Fi <-> Cellular transitions!)
    if (_pendingRestIdToken != null &&
        _pendingRestIdToken!.isNotEmpty &&
        (_pendingRestEmail == null || _pendingRestEmail == cleanEmail)) {
      try {
        final lookupRes = await _restPost('accounts:lookup', {
          'idToken': _pendingRestIdToken!,
        });
        if (lookupRes.statusCode == 200) {
          final users = lookupRes.body['users'];
          if (users is List && users.isNotEmpty) {
            final u = users.first as Map;
            if (u['emailVerified'] == true) {
              return EmailVerificationCheckResult(
                isVerified: true,
                firebaseUid: u['localId']?.toString() ?? _pendingRestUid,
              );
            }
          }
          return const EmailVerificationCheckResult(
            isVerified: false,
            errorMessage:
                'Email is not verified yet. Please click the link in your email inbox (or Spam folder), then tap again.',
          );
        }
      } catch (e) {
        debugPrint('[FASTER] REST checkEmailVerified error: $e');
        return const EmailVerificationCheckResult(
          isVerified: false,
          errorMessage:
              'Network error checking verification status. Check your Wi-Fi or cellular data and try again.',
        );
      }
    }

    if (ready && FirebaseAuth.instance.currentUser != null) {
      return const EmailVerificationCheckResult(
        isVerified: false,
        errorMessage:
            'Email is not verified yet. Please click the link in your email inbox (or Spam folder), then tap again.',
      );
    }

    return const EmailVerificationCheckResult(
      isVerified: false,
      errorMessage:
          'Verification session expired. Please tap Change Email and try again.',
    );
  }

  /// Cleans up an unverified pending Firebase user if the user taps "Change Email" or cancels.
  static Future<void> cancelPendingVerification() async {
    if (_isWidgetTest) return;
    final tokenToDelete = _pendingRestIdToken;
    _pendingRestIdToken = null;
    _pendingRestUid = null;
    _pendingRestEmail = null;

    bool deletedViaSdk = false;
    if (_isFirebaseReady) {
      try {
        final user = FirebaseAuth.instance.currentUser;
        if (user != null && !user.emailVerified) {
          await user.delete();
          deletedViaSdk = true;
        }
        await FirebaseAuth.instance.signOut();
      } catch (e) {
        debugPrint('[FASTER] cancelPendingVerification SDK notice: $e');
        try {
          await FirebaseAuth.instance.signOut();
        } catch (_) {}
      }
    }

    if (!deletedViaSdk && tokenToDelete != null && tokenToDelete.isNotEmpty) {
      try {
        await _restPost('accounts:delete', {'idToken': tokenToDelete});
      } catch (_) {}
    }
  }

  /// Signs in to Firebase Auth (tries native SDK, falls back to direct HTTPS REST)
  static Future<String?> signInWithEmail({
    required String email,
    required String password,
  }) async {
    if (_isWidgetTest || email.trim().isEmpty) return null;
    final cleanEmail = email.trim().toLowerCase();

    final ready = await ensureInitialized();
    if (ready) {
      try {
        final cred = await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: cleanEmail,
          password: password,
        );
        if (cred.user?.uid != null) return cred.user!.uid;
      } catch (e) {
        debugPrint('[FASTER] Native signIn sync notice ($e); checking REST');
      }
    }

    try {
      final res = await _restPost('accounts:signInWithPassword', {
        'email': cleanEmail,
        'password': password,
        'returnSecureToken': true,
      });
      if (res.statusCode == 200) {
        return res.body['localId']?.toString();
      }
    } catch (_) {}

    return null;
  }

  /// Sends a Firebase password reset email to any registered user email address.
  /// - Auto-links legacy Supabase `fast_stud_email` accounts that don't have a Firebase UID yet.
  /// - Uses native SDK with automatic direct HTTPS REST fallback so it works on any Wi-Fi/cellular.
  static Future<String?> sendPasswordReset(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    if (!SupabaseService.isValidEmail(cleanEmail)) {
      return 'Please enter a valid email address.';
    }
    if (_isWidgetTest) return null;

    // 1. Check Supabase fast_stud_email so legacy or Firebase-deleted accounts are
    //    re-provisioned in Firebase Auth BEFORE sending the reset email.
    //    (Otherwise Firebase Email Enumeration Protection silently returns 200 with no email!)
    try {
      final resetCtx = await SupabaseService.fetchEmailResetContext(cleanEmail);
      if (resetCtx != null) {
        final storedPwd = resetCtx['stud_password']?.toString() ?? '';
        if (storedPwd.length >= 6) {
          try {
            final provRes = await _restPost('accounts:signUp', {
              'email': cleanEmail,
              'password': storedPwd,
              'returnSecureToken': true,
            });
            if (provRes.statusCode == 200) {
              final newUid = provRes.body['localId']?.toString() ?? '';
              if (newUid.isNotEmpty) {
                await SupabaseService.updateFirebaseUidForEmail(cleanEmail, newUid);
              }
              debugPrint(
                '[FASTER] Re-provisioned missing Firebase Auth user for $cleanEmail before reset.',
              );
            }
          } catch (provErr) {
            // EMAIL_EXISTS is expected for accounts already present in Firebase Auth
            debugPrint('[FASTER] Firebase reset pre-provision check: $provErr');
          }
        }
      }
    } catch (e) {
      debugPrint('[FASTER] Reset pre-check notice: $e');
    }

    // 2. Try native FirebaseAuth SDK first
    final ready = await ensureInitialized();
    if (ready) {
      await _ensureLocale();
      try {
        await FirebaseAuth.instance.sendPasswordResetEmail(email: cleanEmail);
        debugPrint('[FASTER] Password reset email sent via Firebase SDK to $cleanEmail');
        return null; // success
      } on FirebaseAuthException catch (e) {
        if (e.code == 'user-not-found') {
          return 'No registered account found for $cleanEmail.';
        } else if (e.code == 'invalid-email') {
          return 'Invalid email address format.';
        } else if (e.code == 'too-many-requests') {
          return 'Too many reset requests. Please wait a few minutes and try again.';
        }
        debugPrint(
          '[FASTER] Native sendPasswordResetEmail (${e.code}); falling back to HTTPS REST',
        );
      } catch (e) {
        debugPrint(
          '[FASTER] Native sendPasswordResetEmail error ($e); falling back to HTTPS REST',
        );
      }
    }

    // 3. Direct HTTPS REST fallback (works over port 443 on ANY Wi-Fi or cellular network)
    try {
      final res = await _restPost('accounts:sendOobCode', {
        'requestType': 'PASSWORD_RESET',
        'email': cleanEmail,
      });
      if (res.statusCode == 200) {
        debugPrint(
          '[FASTER] Password reset email sent via Firebase HTTPS REST to $cleanEmail',
        );
        return null; // success
      }
      return _friendlyRestError(_extractRestError(res.body));
    } catch (e) {
      return 'Could not reach Firebase servers. Please check your Wi-Fi or cellular data and try again.';
    }
  }

  /// Deletes a just-created Firebase user if downstream Supabase registration fails
  static Future<void> rollbackCreatedUser(String? expectedUid) async {
    if (_isWidgetTest || expectedUid == null || expectedUid.isEmpty) {
      return;
    }
    bool deleted = false;
    if (_isFirebaseReady) {
      try {
        final user = FirebaseAuth.instance.currentUser;
        if (user != null && user.uid == expectedUid) {
          await user.delete();
          deleted = true;
        }
      } catch (e) {
        debugPrint('[FASTER] FirebaseAuth SDK rollback notice: $e');
      }
    }
    if (!deleted &&
        _pendingRestIdToken != null &&
        _pendingRestUid == expectedUid) {
      try {
        await _restPost('accounts:delete', {'idToken': _pendingRestIdToken!});
      } catch (_) {}
    }
    _pendingRestIdToken = null;
    _pendingRestUid = null;
    _pendingRestEmail = null;
  }

  /// Signs out of Firebase Auth cleanly
  static Future<void> signOut() async {
    _pendingRestIdToken = null;
    _pendingRestUid = null;
    _pendingRestEmail = null;
    if (_isWidgetTest || !_isFirebaseReady) return;
    try {
      await FirebaseAuth.instance.signOut();
    } catch (e) {
      debugPrint('[FASTER] FirebaseAuth signOut notice: $e');
    }
  }
}
