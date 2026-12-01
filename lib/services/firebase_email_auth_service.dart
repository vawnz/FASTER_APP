import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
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
/// + `user.reload()` + `emailVerified`), synchronized with Supabase's
/// `fast_stud_email` table (`firebase_uid` & `email_verified`).
class FirebaseEmailAuthService {
  static final Set<String> _testVerifiedEmails = {};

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

  static bool get _isFirebaseReady {
    try {
      return Firebase.apps.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Step 2 ("SEND VERIFICATION EMAIL"):
  /// Creates the Firebase Auth account for the `@cvsu.edu.ph` address and triggers
  /// Firebase's built-in verification link email (100% free on Firebase Spark plan).
  static Future<EmailVerificationSendResult> sendVerificationEmail({
    required String email,
    required String password,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    if (!SupabaseService.isValidCvsuEmail(cleanEmail)) {
      return const EmailVerificationSendResult(
        isSuccess: false,
        errorMessage: 'Must be a valid @cvsu.edu.ph email address.',
      );
    }

    if (!_isFirebaseReady) {
      // Widget test / offline fallback when Firebase is not initialized
      return const EmailVerificationSendResult(isSuccess: true);
    }

    try {
      final credential = await FirebaseAuth.instance
          .createUserWithEmailAndPassword(
        email: cleanEmail,
        password: password,
      );

      final user = credential.user;
      if (user == null) {
        return const EmailVerificationSendResult(
          isSuccess: false,
          errorMessage: 'Failed to create Firebase user account.',
        );
      }

      await user.sendEmailVerification();
      return EmailVerificationSendResult(
        isSuccess: true,
        firebaseUid: user.uid,
      );
    } on FirebaseAuthException catch (e) {
      if (e.code == 'email-already-in-use') {
        // Check if an unverified pending registration exists with the same password
        try {
          final existingCred = await FirebaseAuth.instance
              .signInWithEmailAndPassword(
            email: cleanEmail,
            password: password,
          );
          final existingUser = existingCred.user;
          if (existingUser != null && !existingUser.emailVerified) {
            await existingUser.sendEmailVerification();
            return EmailVerificationSendResult(
              isSuccess: true,
              firebaseUid: existingUser.uid,
            );
          }
          await FirebaseAuth.instance.signOut();
        } catch (_) {
          // Different password or cannot sign in — treat as already registered
        }
        return const EmailVerificationSendResult(
          isSuccess: false,
          errorMessage: 'This @cvsu.edu.ph email is already registered.',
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
              'Too many requests. Please wait a moment before trying again.',
        );
      }
      return EmailVerificationSendResult(
        isSuccess: false,
        errorMessage: e.message ?? 'Could not send verification email.',
      );
    } catch (e) {
      debugPrint('[FASTER] sendVerificationEmail error: $e');
      return EmailVerificationSendResult(
        isSuccess: false,
        errorMessage: 'Could not send verification email: $e',
      );
    }
  }

  /// Resends the built-in Firebase verification link to the currently pending user.
  static Future<String?> resendVerificationEmail() async {
    if (!_isFirebaseReady) return null;
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        return 'Session expired. Please go back and enter your email again.';
      }
      await user.sendEmailVerification();
      return null; // null == success
    } on FirebaseAuthException catch (e) {
      if (e.code == 'too-many-requests') {
        return 'Please wait a minute before requesting another verification email.';
      }
      return e.message ?? 'Failed to resend verification email.';
    } catch (e) {
      return 'Failed to resend verification email: $e';
    }
  }

  /// Step 3 ("I'VE VERIFIED MY EMAIL"):
  /// Reloads the Firebase Auth user from the server and confirms `emailVerified == true`.
  static Future<EmailVerificationCheckResult> checkEmailVerified({
    required String email,
  }) async {
    final cleanEmail = email.trim().toLowerCase();

    if (!_isFirebaseReady) {
      if (_testVerifiedEmails.contains(cleanEmail)) {
        return const EmailVerificationCheckResult(
          isVerified: true,
          firebaseUid: 'test-firebase-uid',
        );
      }
      return const EmailVerificationCheckResult(
        isVerified: false,
        errorMessage:
            'Email is not verified yet. Please click the verification link in your @cvsu.edu.ph inbox, then tap again.',
      );
    }

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        return const EmailVerificationCheckResult(
          isVerified: false,
          errorMessage:
              'Verification session expired. Please tap Change Email and try again.',
        );
      }

      await user.reload();
      final refreshedUser = FirebaseAuth.instance.currentUser;

      if (refreshedUser != null && refreshedUser.emailVerified) {
        return EmailVerificationCheckResult(
          isVerified: true,
          firebaseUid: refreshedUser.uid,
        );
      }

      return const EmailVerificationCheckResult(
        isVerified: false,
        errorMessage:
            'Email is not verified yet. Please click the verification link in your @cvsu.edu.ph inbox, then tap again.',
      );
    } catch (e) {
      debugPrint('[FASTER] checkEmailVerified error: $e');
      return EmailVerificationCheckResult(
        isVerified: false,
        errorMessage: 'Could not check verification status. Please try again.',
      );
    }
  }

  /// Cleans up an unverified pending Firebase user if the student taps "Change Email" or cancels.
  static Future<void> cancelPendingVerification() async {
    if (!_isFirebaseReady) return;
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null && !user.emailVerified) {
        await user.delete();
      }
      await FirebaseAuth.instance.signOut();
    } catch (e) {
      debugPrint('[FASTER] cancelPendingVerification notice: $e');
      try {
        await FirebaseAuth.instance.signOut();
      } catch (_) {}
    }
  }

  /// Signs in to Firebase Auth if initialized (best-effort sync alongside Supabase login)
  static Future<String?> signInWithEmail({
    required String email,
    required String password,
  }) async {
    if (!_isFirebaseReady || email.trim().isEmpty) return null;
    try {
      final cred = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email.trim().toLowerCase(),
        password: password,
      );
      return cred.user?.uid;
    } catch (e) {
      debugPrint('[FASTER] FirebaseAuth signIn sync notice: $e');
      return null;
    }
  }

  /// Sends a Firebase password reset email to a `@cvsu.edu.ph` address
  static Future<String?> sendPasswordReset(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    if (!SupabaseService.isValidCvsuEmail(cleanEmail)) {
      return 'Please enter a valid @cvsu.edu.ph email address.';
    }
    if (!_isFirebaseReady) {
      return 'Firebase Auth is not initialized on this platform.';
    }
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: cleanEmail);
      return null; // null == success
    } on FirebaseAuthException catch (e) {
      if (e.code == 'user-not-found') {
        return 'No Firebase account found for $cleanEmail.';
      }
      return e.message ?? 'Could not send password reset email.';
    } catch (e) {
      return 'Could not send password reset email: $e';
    }
  }

  /// Deletes a just-created Firebase user if downstream Supabase registration fails
  static Future<void> rollbackCreatedUser(String? expectedUid) async {
    if (!_isFirebaseReady || expectedUid == null || expectedUid.isEmpty) return;
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null && user.uid == expectedUid) {
        await user.delete();
      }
    } catch (e) {
      debugPrint('[FASTER] FirebaseAuth rollback notice: $e');
    }
  }

  /// Signs out of Firebase Auth cleanly
  static Future<void> signOut() async {
    if (!_isFirebaseReady) return;
    try {
      await FirebaseAuth.instance.signOut();
    } catch (e) {
      debugPrint('[FASTER] FirebaseAuth signOut notice: $e');
    }
  }
}
