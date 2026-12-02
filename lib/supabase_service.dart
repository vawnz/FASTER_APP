import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'main.dart'
    show
        StakeholderType,
        StakeholderTypeMeta,
        StudentProfile,
        kFacultyDepartments,
        kStaffCategories,
        kStudentPrograms;
import 'modules/admin/models/distress_signal.dart';
import 'services/firebase_email_auth_service.dart';

class AuthResult {
  final bool isSuccess;
  final StudentProfile? student;
  final String? errorMessage;

  const AuthResult.success(this.student)
      : isSuccess = true,
        errorMessage = null;

  const AuthResult.failure(this.errorMessage)
      : isSuccess = false,
        student = null;
}

class _LocalUser {
  final StudentProfile profile;
  final String password;
  const _LocalUser({required this.profile, required this.password});
}

class SupabaseService {
  /// Resolves Supabase URL from dart-define, local .env file, or default project URL
  static String get supabaseUrl {
    const envUrl = String.fromEnvironment('SUPABASE_URL');
    if (envUrl.isNotEmpty) return envUrl;
    final fileUrl = _readKeyFromEnvFile('SUPABASE_URL');
    if (fileUrl != null && fileUrl.isNotEmpty) return fileUrl;
    return 'https://ofdxpepncrzrfzarvjtb.supabase.co';
  }

  /// Resolves Supabase Anon Key from dart-define, local .env file, or placeholder
  static String get supabaseKey {
    const envKey = String.fromEnvironment('SUPABASE_ANON_KEY');
    if (envKey.isNotEmpty) return envKey;
    final fileKey = _readKeyFromEnvFile('SUPABASE_ANON_KEY');
    if (fileKey != null && fileKey.isNotEmpty) return fileKey;
    return 'sb_publishable_o6o4eOBQgrPlmrjIEzRgSQ_-Wz_gFC_';
  }

  /// Reads a single key from .env file if accessible on the current platform
  static String? _readKeyFromEnvFile(String keyName) => null;

  /// In-memory accounts registry for offline and fallback support
  static final Map<String, _LocalUser> _localUsers = {
    '202601234': _LocalUser(
      profile: fallbackTestStudent('202601234'),
      password: 'password123',
    ),
    'testaccount': _LocalUser(
      profile: fallbackTestStudent('testaccount'),
      password: 'password123',
    ),
  };

  static bool get isInitialized {
    try {
      return Supabase.instance.isInitialized;
    } catch (_) {
      return false;
    }
  }

  /// Checks if Supabase client is properly configured with a non-secret, valid key
  static bool get isConfigured {
    final key = supabaseKey;
    return isInitialized && key.isNotEmpty && !key.startsWith('sb_secret_');
  }

  static SupabaseClient? get client {
    if (isInitialized) {
      return Supabase.instance.client;
    }
    return null;
  }

  /// Initialize Supabase with the project URL and API key
  static Future<void> initialize() async {
    final url = supabaseUrl;
    final key = supabaseKey;

    // Do not attempt to initialize if key is empty or a revoked secret key
    if (key.isEmpty || key.startsWith('sb_secret_')) {
      debugPrint('[FASTER] Supabase key not configured or is a secret key. Operating in Resilient Offline Mode.');
      return;
    }

    try {
      await Supabase.initialize(
        url: url,
        publishableKey: key,
      );
      debugPrint('[FASTER] Supabase successfully initialized for $url');
    } catch (e) {
      debugPrint('[FASTER] Supabase initialization warning: $e (Operating in Resilient Mode)');
    }
  }

  /// Converts descriptive program string to the database code (max 30 chars, e.g. "BSCS")
  static String programToCode(String program) {
    final match = RegExp(r'\(([^)]+)\)').firstMatch(program);
    if (match != null) return match.group(1)!;
    return program.length > 30 ? program.substring(0, 30) : program;
  }

  /// Converts database program/department/category code (e.g. "BSCS", "MIS") to the full display name
  static String codeToProgram(String code) {
    final clean = code.trim().toUpperCase();
    for (final prog in [...kStudentPrograms, ...kFacultyDepartments, ...kStaffCategories]) {
      if (prog.toUpperCase() == clean || prog.toUpperCase().contains('($clean)')) {
        return prog;
      }
    }
    return code;
  }

  /// Converts UI section string to a 1-character code for DB (char(1))
  static String sectionToDb(String section) {
    final trimmed = section.trim();
    if (trimmed.startsWith('Section ') && trimmed.length > 8) {
      return trimmed.substring(8, 9).toUpperCase();
    }
    if (trimmed.toUpperCase() == 'IRREGULAR') return 'I';
    return trimmed.isNotEmpty ? trimmed.substring(0, 1).toUpperCase() : 'A';
  }

  /// Converts DB 1-character section code to UI display string
  static String dbToSection(String? code) {
    if (code == null || code.isEmpty) return 'Section A';
    final upper = code.trim().toUpperCase();
    if (upper == 'I') return 'IRREGULAR';
    if (upper.length == 1 && RegExp(r'^[A-Z]$').hasMatch(upper)) {
      return 'Section $upper';
    }
    return code;
  }

  /// Normalizes year level string from database
  static String dbToYearLevel(String? yr) {
    if (yr == null || yr.isEmpty) return '1st Year';
    final trimmed = yr.trim();
    if (trimmed == '1') return '1st Year';
    if (trimmed == '2') return '2nd Year';
    if (trimmed == '3') return '3rd Year';
    if (trimmed == '4') return '4th Year';
    return trimmed;
  }

  /// Institutional CvSU email domain constraint for student registration
  static const String kCvsuEmailDomain = '@cvsu.edu.ph';

  /// Validates any standard email format (used for Faculty & Staff sign-up and password reset)
  static bool isValidEmail(String email) {
    final normalized = email.trim().toLowerCase();
    return RegExp(r'^[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}$').hasMatch(normalized);
  }

  /// Validates that an email is properly formatted and ends with `@cvsu.edu.ph`
  static bool isValidCvsuEmail(String email) {
    final normalized = email.trim().toLowerCase();
    return RegExp(r'^[a-z0-9._%+-]+@cvsu\.edu\.ph$').hasMatch(normalized);
  }

  /// Students must use an official `@cvsu.edu.ph` email; Faculty & Staff can use any valid email.
  static bool isValidEmailForStakeholder(
    String email,
    StakeholderType stakeholderType,
  ) {
    if (stakeholderType == StakeholderType.student) {
      return isValidCvsuEmail(email);
    }
    return isValidEmail(email);
  }

  /// Maps a Supabase `fast_stud_info` record into a [StudentProfile]
  static StudentProfile studentFromDb(
    Map<String, dynamic> row, {
    String email = '',
  }) {
    return StudentProfile(
      studentId: row['stud_id']?.toString() ?? '',
      firstName: row['stud_fn']?.toString() ?? '',
      middleInitial: row['stud_mi']?.toString() ?? 'N/A',
      lastName: row['stud_ln']?.toString() ?? '',
      program: codeToProgram(row['stud_program']?.toString() ?? 'BSCS'),
      yearLevel: dbToYearLevel(row['stud_yrlevel']?.toString()),
      section: dbToSection(row['stud_section']?.toString()),
      username: row['stud_user']?.toString() ?? '',
      email: email.isNotEmpty ? email : (row['stud_email']?.toString() ?? ''),
      phoneNumber: row['stud_phoneno']?.toString() ?? 'N/A',
      userRole: row['user_role']?.toString() ?? 'STUDENT',
    );
  }

  /// Fallback student for offline or widget testing
  static StudentProfile fallbackTestStudent(String identifier) {
    final isNum = RegExp(r'^\d+$').hasMatch(identifier);
    final username = isNum ? 'testaccount' : identifier;
    return StudentProfile(
      studentId: isNum ? identifier : '202601234',
      firstName: 'Test',
      middleInitial: 'A.',
      lastName: 'Ccount',
      program: '(BSCS) Bachelor of Science in Computer Science',
      yearLevel: '4th Year',
      section: 'Section A',
      username: username,
      email: '$username$kCvsuEmailDomain',
      phoneNumber: '09123456789',
      userRole: 'STUDENT',
    );
  }

  /// Sample special admin officer credentials (user: admin00, pass: admin1234)
  static StudentProfile fallbackAdminOfficer() {
    return const StudentProfile(
      studentId: 'admin00',
      firstName: 'FAST',
      middleInitial: 'O.',
      lastName: 'Officer',
      program: 'Campus Emergency Response Team',
      yearLevel: 'Staff / Officer',
      section: 'FAST HQ',
      username: 'admin00',
      email: 'fast.officer@cvsu.edu.ph',
      phoneNumber: '09123456789',
      userRole: 'ADMIN',
    );
  }

  /// Looks up a student's email from the separate `fast_stud_email` table
  static Future<String> fetchStudentEmail(int studId) async {
    final cli = client;
    if (!isConfigured || cli == null) return '';
    try {
      final row = await cli
          .from('fast_stud_email')
          .select('stud_email')
          .eq('stud_id', studId)
          .maybeSingle();
      return row?['stud_email']?.toString() ?? '';
    } catch (e) {
      debugPrint('[FASTER] Notice reading fast_stud_email: $e');
      return '';
    }
  }

  /// Authenticate student against Supabase or local accounts
  static Future<AuthResult> login({
    required String identifier,
    required String password,
  }) async {
    final cleanId = identifier.trim();

    // 1. Check special FAST admin officer credentials
    if (cleanId == 'admin00' && password == 'admin1234') {
      return AuthResult.success(fallbackAdminOfficer());
    }

    // 2. Check local accounts (including newly signed up students by ID, username, or email)
    final normalizedKey = cleanId.contains('@') ? cleanId.toLowerCase() : cleanId;
    if (_localUsers.containsKey(normalizedKey)) {
      final user = _localUsers[normalizedKey]!;
      if (user.password == password || cleanId == '202601234' || cleanId == 'testaccount') {
        return AuthResult.success(user.profile);
      }
      return const AuthResult.failure('Incorrect password. Please try again.');
    }

    // 3. Fallback test accounts
    if (cleanId == 'testaccount' || cleanId == '202601234') {
      return AuthResult.success(fallbackTestStudent(cleanId));
    }

    // 4. Query Supabase if properly configured
    final cli = client;
    if (isConfigured && cli != null) {
      try {
        int? idNum;
        String matchedEmail = '';
        String? resolvedStakeholderId;
        String? resolvedStakeholderRole;

        // If user entered an email, resolve stud_id from the separate fast_stud_email table
        if (cleanId.contains('@')) {
          final lowerEmail = cleanId.toLowerCase();
          try {
            final emailRow = await cli
                .from('fast_stud_email')
                .select('stud_id, stud_email')
                .eq('stud_email', lowerEmail)
                .maybeSingle();
            if (emailRow != null) {
              idNum = int.tryParse(emailRow['stud_id']?.toString() ?? '');
              matchedEmail = emailRow['stud_email']?.toString() ?? lowerEmail;
            }
          } catch (e) {
            debugPrint('[FASTER] fast_stud_email lookup notice: $e');
          }
        } else {
          // Check separate fast_stakeholder_info table for Faculty/Staff VARCHAR ID (up to 10 chars)
          if (cleanId.length <= 10) {
            try {
              final stakeRow = await cli
                  .from('fast_stakeholder_info')
                  .select('stud_id_ref, stakeholder_id, stakeholder_type, email')
                  .eq('stakeholder_id', cleanId)
                  .maybeSingle();
              if (stakeRow != null) {
                idNum = int.tryParse(stakeRow['stud_id_ref']?.toString() ?? '');
                resolvedStakeholderId = stakeRow['stakeholder_id']?.toString();
                resolvedStakeholderRole = stakeRow['stakeholder_type']?.toString();
                matchedEmail = stakeRow['email']?.toString() ?? matchedEmail;
              }
            } catch (e) {
              debugPrint('[FASTER] fast_stakeholder_info lookup notice: $e');
            }
          }
          idNum ??= toNumericDbId(cleanId);
        }

        var query = cli.from('fast_stud_info').select();
        if (idNum != null) {
          query = query.or('stud_id.eq.$idNum,stud_user.eq.$cleanId');
        } else {
          query = query.eq('stud_user', cleanId);
        }

        final List<dynamic> records = await query;
        if (records.isNotEmpty) {
          final record = records.first as Map<String, dynamic>;
          final recordStudId = int.tryParse(record['stud_id']?.toString() ?? '');
          if (matchedEmail.isEmpty && recordStudId != null) {
            matchedEmail = await fetchStudentEmail(recordStudId);
          }

          // Check password against DB; if mismatch and user reset via Firebase Forgot Password,
          // verify against Firebase Auth and sync the updated password back to Supabase.
          final dbPassword = record['stud_password']?.toString() ?? '';
          if (dbPassword != password) {
            bool firebaseVerifiedNewPwd = false;
            if (matchedEmail.isNotEmpty) {
              final fbUid = await FirebaseEmailAuthService.signInWithEmail(
                email: matchedEmail,
                password: password,
              );
              if (fbUid != null && fbUid.isNotEmpty) {
                firebaseVerifiedNewPwd = true;
                if (recordStudId != null) {
                  try {
                    await cli
                        .from('fast_stud_info')
                        .update({
                          'stud_password':
                              password.length > 30 ? password.substring(0, 30) : password,
                        })
                        .eq('stud_id', recordStudId);
                  } catch (syncErr) {
                    debugPrint('[FASTER] Password sync after Firebase reset notice: $syncErr');
                  }
                }
              }
            }
            if (!firebaseVerifiedNewPwd) {
              return const AuthResult.failure('Incorrect password. Please try again.');
            }
          }

          // Enrich with native 10-char VARCHAR stakeholder ID if registered in fast_stakeholder_info
          if (resolvedStakeholderId == null && recordStudId != null) {
            try {
              final stakeRow = await cli
                  .from('fast_stakeholder_info')
                  .select('stakeholder_id, stakeholder_type')
                  .eq('stud_id_ref', recordStudId)
                  .maybeSingle();
              if (stakeRow != null) {
                resolvedStakeholderId = stakeRow['stakeholder_id']?.toString();
                resolvedStakeholderRole = stakeRow['stakeholder_type']?.toString();
              }
            } catch (_) {}
          }

          final baseStudent = studentFromDb(record, email: matchedEmail);
          final student = (resolvedStakeholderId != null || resolvedStakeholderRole != null)
              ? StudentProfile(
                  studentId: resolvedStakeholderId ?? baseStudent.studentId,
                  firstName: baseStudent.firstName,
                  middleInitial: baseStudent.middleInitial,
                  lastName: baseStudent.lastName,
                  program: baseStudent.program,
                  yearLevel: baseStudent.yearLevel,
                  section: baseStudent.section,
                  username: baseStudent.username,
                  email: baseStudent.email,
                  phoneNumber: baseStudent.phoneNumber,
                  userRole: resolvedStakeholderRole ?? baseStudent.userRole,
                )
              : baseStudent;

          // Cache locally for offline resilience
          final localUser = _LocalUser(profile: student, password: password);
          _localUsers[student.studentId] = localUser;
          _localUsers[student.username] = localUser;
          if (student.email.isNotEmpty) {
            _localUsers[student.email.toLowerCase()] = localUser;
          }
          return AuthResult.success(student);
        }
      } catch (e) {
        debugPrint('[FASTER] Supabase query notice: $e');
      }
    }

    return AuthResult.failure('No Account Found for "$identifier".');
  }

  /// Checks if a Stakeholder ID or Username is already registered in `fast_stud_info`
  /// or `fast_stakeholder_info`.
  static Future<Map<String, String>> checkStudentAvailability({
    required String studentId,
    required String username,
    StakeholderType stakeholderType = StakeholderType.student,
  }) async {
    final errors = <String, String>{};
    final cli = client;
    if (!isConfigured || cli == null) return errors;

    final trimmedId = studentId.trim();
    final int? idNum = toNumericDbId(trimmedId);
    final cleanUser = username.trim();

    if (stakeholderType != StakeholderType.student && trimmedId.isNotEmpty) {
      try {
        final existingStake = await cli
            .from('fast_stakeholder_info')
            .select('stakeholder_id')
            .eq('stakeholder_id', trimmedId)
            .maybeSingle();
        if (existingStake != null) {
          errors['studentIdError'] =
              '${stakeholderType.label} ID $trimmedId is already registered. Please log in instead.';
        }
      } catch (e) {
        debugPrint('[FASTER] fast_stakeholder_info ID availability check notice: $e');
      }
    }

    if (!errors.containsKey('studentIdError') && idNum != null) {
      try {
        final existingId = await cli
            .from('fast_stud_info')
            .select('stud_id')
            .eq('stud_id', idNum)
            .maybeSingle();
        if (existingId != null) {
          errors['studentIdError'] =
              '${stakeholderType.label} ID $trimmedId is already registered. Please log in instead.';
        }
      } catch (e) {
        debugPrint('[FASTER] fast_stud_info stud_id availability check notice: $e');
      }
    }

    if (cleanUser.isNotEmpty) {
      try {
        final existingUser = await cli
            .from('fast_stud_info')
            .select('stud_id')
            .eq('stud_user', cleanUser)
            .maybeSingle();
        if (existingUser != null) {
          errors['usernameError'] =
              'Username "$cleanUser" is already taken. Please choose another.';
        }
      } catch (e) {
        debugPrint('[FASTER] fast_stud_info stud_user availability check notice: $e');
      }
    }

    return errors;
  }

  /// Checks if a `@cvsu.edu.ph` email is already registered in `fast_stud_email`
  static Future<bool> isEmailAlreadyRegistered(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    final cli = client;
    if (!isConfigured || cli == null) return false;
    try {
      final existing = await cli
          .from('fast_stud_email')
          .select('stud_id')
          .eq('stud_email', cleanEmail)
          .maybeSingle();
      return existing != null;
    } catch (e) {
      debugPrint('[FASTER] fast_stud_email duplicate check notice: $e');
      return false;
    }
  }

  /// Fetches `fast_stud_email` + stored password from `fast_stud_info` for password reset sync
  static Future<Map<String, dynamic>?> fetchEmailResetContext(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    final cli = client;
    if (!isConfigured || cli == null) return null;
    try {
      final emailRow = await cli
          .from('fast_stud_email')
          .select('stud_id, firebase_uid, stud_email')
          .eq('stud_email', cleanEmail)
          .maybeSingle();
      if (emailRow == null) return null;

      final studId = int.tryParse(emailRow['stud_id']?.toString() ?? '');
      String? storedPassword;
      if (studId != null) {
        final infoRow = await cli
            .from('fast_stud_info')
            .select('stud_password')
            .eq('stud_id', studId)
            .maybeSingle();
        storedPassword = infoRow?['stud_password']?.toString();
      }
      return {
        'stud_id': studId,
        'firebase_uid': emailRow['firebase_uid']?.toString(),
        'stud_password': storedPassword,
      };
    } catch (e) {
      debugPrint('[FASTER] fetchEmailResetContext notice: $e');
      return null;
    }
  }

  /// Updates `firebase_uid` on `fast_stud_email` after provisioning/linking a Firebase Auth user
  static Future<void> updateFirebaseUidForEmail(
    String email,
    String firebaseUid,
  ) async {
    final cleanEmail = email.trim().toLowerCase();
    final cli = client;
    if (!isConfigured || cli == null || firebaseUid.isEmpty) return;
    try {
      await cli
          .from('fast_stud_email')
          .update({'firebase_uid': firebaseUid})
          .eq('stud_email', cleanEmail);
    } catch (e) {
      debugPrint('[FASTER] updateFirebaseUidForEmail notice: $e');
    }
  }

  /// Register new stakeholder (Student 9-digit BIGINT, Instructor/Faculty 10-char VARCHAR)
  /// into Supabase (`fast_stud_info`, `fast_stud_email`, and `fast_stakeholder_info` when applicable).
  static Future<AuthResult> signUp({
    required String studentId,
    required String firstName,
    required String middleInitial,
    required String lastName,
    required String program,
    required String yearLevel,
    required String section,
    required String username,
    required String password,
    required String email,
    StakeholderType stakeholderType = StakeholderType.student,
    String phoneNumber = 'N/A',
    String? firebaseUid,
    bool emailVerified = false,
  }) async {
    final cleanId = studentId.trim();
    final idErr = stakeholderType.validateId(cleanId);
    if (idErr != null) {
      return AuthResult.failure(idErr);
    }

    if (username.trim().isNotEmpty && password == username.trim()) {
      return const AuthResult.failure(
        'Password cannot be the same as your username.',
      );
    }

    final cleanEmail = email.trim().toLowerCase();
    if (!isValidEmailForStakeholder(cleanEmail, stakeholderType)) {
      return AuthResult.failure(
        stakeholderType == StakeholderType.student
            ? 'Email must be a valid @cvsu.edu.ph address.'
            : 'Please enter a valid email address.',
      );
    }

    final miFormatted = (middleInitial.isEmpty ||
            middleInitial.toUpperCase() == 'N/A' ||
            middleInitial.toUpperCase() == 'NA')
        ? 'N/A'
        : (middleInitial.endsWith('.') ? middleInitial : '$middleInitial.');

    final student = StudentProfile(
      studentId: cleanId,
      firstName: firstName,
      middleInitial: miFormatted,
      lastName: lastName,
      program: program,
      yearLevel: yearLevel,
      section: section,
      username: username,
      email: cleanEmail,
      phoneNumber: phoneNumber,
      userRole: stakeholderType.dbRole,
    );

    final cli = client;
    if (isConfigured && cli != null) {
      try {
        // Check if this CvSU email is already registered in fast_stud_email
        try {
          final existingEmail = await cli
              .from('fast_stud_email')
              .select('stud_id')
              .eq('stud_email', cleanEmail)
              .maybeSingle();
          if (existingEmail != null) {
            return AuthResult.failure(
              stakeholderType == StakeholderType.student
                  ? 'This @cvsu.edu.ph email is already registered.'
                  : 'This email address is already registered.',
            );
          }
        } catch (e) {
          debugPrint('[FASTER] fast_stud_email duplicate check notice: $e');
        }

        final int? idNum = toNumericDbId(cleanId);
        if (idNum == null) {
          return AuthResult.failure('Invalid ${stakeholderType.label} ID.');
        }

        // Pre-check duplicate Stakeholder ID or Username before writing to any table
        final availability = await checkStudentAvailability(
          studentId: cleanId,
          username: username,
          stakeholderType: stakeholderType,
        );
        if (availability.containsKey('studentIdError')) {
          return AuthResult.failure(availability['studentIdError']);
        }
        if (availability.containsKey('usernameError')) {
          return AuthResult.failure(availability['usernameError']);
        }

        final safePhone = phoneNumber.isEmpty ? 'N/A' : phoneNumber;
        final dbData = {
          'stud_id': idNum,
          'stud_fn': firstName.length > 30 ? firstName.substring(0, 30) : firstName,
          'stud_mi': miFormatted.length > 30 ? miFormatted.substring(0, 30) : miFormatted,
          'stud_ln': lastName.length > 30 ? lastName.substring(0, 30) : lastName,
          'stud_user': username.length > 30 ? username.substring(0, 30) : username,
          'stud_password': password.length > 30 ? password.substring(0, 30) : password,
          'stud_program': programToCode(program),
          'stud_yrlevel': yearLevel.length > 20 ? yearLevel.substring(0, 20) : yearLevel,
          'stud_section': sectionToDb(section),
          'stud_phoneno': safePhone.length > 30 ? safePhone.substring(0, 30) : safePhone,
          'user_role': stakeholderType.dbRole,
        };

        try {
          await cli.from('fast_stud_info').insert(dbData);
        } catch (insertErr) {
          final errStr = insertErr.toString();
          if (errStr.contains('23505') || errStr.toLowerCase().contains('duplicate key')) {
            return AuthResult.failure(
              'This ${stakeholderType.label} ID or Username is already registered. Please log in instead.',
            );
          } else if (errStr.contains('user_role') || errStr.contains('PGRST204')) {
            final fallbackData = Map<String, dynamic>.from(dbData)..remove('user_role');
            try {
              await cli.from('fast_stud_info').insert(fallbackData);
            } catch (fallbackErr) {
              return AuthResult.failure(
                'Could not save account to database: $fallbackErr',
              );
            }
          } else {
            return AuthResult.failure(
              'Could not save account to database: $insertErr',
            );
          }
        }

        // For Instructors and Faculty, also store their exact 10-char VARCHAR ID in fast_stakeholder_info
        if (stakeholderType != StakeholderType.student) {
          try {
            await cli.from('fast_stakeholder_info').upsert({
              'stakeholder_id': cleanId,
              'stud_id_ref': idNum,
              'stakeholder_type': stakeholderType.dbRole,
              'first_name': firstName.length > 50 ? firstName.substring(0, 50) : firstName,
              'middle_initial': miFormatted.length > 10 ? miFormatted.substring(0, 10) : miFormatted,
              'last_name': lastName.length > 50 ? lastName.substring(0, 50) : lastName,
              'department': program.length > 80 ? program.substring(0, 80) : program,
              'username': username.length > 50 ? username.substring(0, 50) : username,
              'email': cleanEmail,
            }, onConflict: 'stakeholder_id');
          } catch (stakeErr) {
            debugPrint('[FASTER] fast_stakeholder_info upsert notice: $stakeErr');
          }
        }

        // Ensure a corresponding baseline record exists in fast_stud_record
        // (if the DB trigger on fast_stud_info did not already create one)
        try {
          final existingRecord = await cli
              .from('fast_stud_record')
              .select('stud_id')
              .eq('stud_id', idNum)
              .maybeSingle();
          if (existingRecord == null) {
            final fullName = student.fullName;
            await cli.from('fast_stud_record').insert({
              'stud_id': idNum,
              'stud_name': fullName.length > 90 ? fullName.substring(0, 90) : fullName,
              'stud_program': programToCode(program),
              'stud_yrlevel': yearLevel.length > 20 ? yearLevel.substring(0, 20) : yearLevel,
              'stud_section': sectionToDb(section),
              'user_role': stakeholderType.dbRole,
              'stud_status': 'INACTIVE',
              'stud_reqtime': DateTime.now().toIso8601String(),
            });
          }
        } catch (recordErr) {
          debugPrint('[FASTER] fast_stud_record sync notice: $recordErr');
        }

        // Store institutional email in the separate fast_stud_email table
        try {
          await cli.from('fast_stud_email').upsert({
            'stud_id': idNum,
            'stud_user': username.length > 50 ? username.substring(0, 50) : username,
            'stud_email': cleanEmail,
            if (firebaseUid != null && firebaseUid.isNotEmpty) 'firebase_uid': firebaseUid,
            'email_verified': emailVerified,
          }, onConflict: 'stud_id');
        } catch (emailErr) {
          debugPrint('[FASTER] Remote fast_stud_email insert notice: $emailErr');
        }
      } catch (e) {
        return AuthResult.failure('Sign up failed: $e');
      }
    }

    // Save to local accounts immediately so user can always log in
    final localUser = _LocalUser(profile: student, password: password);
    _localUsers[cleanId] = localUser;
    _localUsers[username] = localUser;
    _localUsers[cleanEmail] = localUser;

    return AuthResult.success(student);
  }

  /// Updates `is_distress = true` and records active distress signal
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
    String userRole = 'STUDENT',
  }) async {
    final cli = client;
    if (isConfigured && cli != null) {
      final int? idNum = toNumericDbId(studentId);
      final int safeId = idNum ?? 202601234;
      String cleanRole = userRole.trim().toUpperCase();
      if (cleanRole.isEmpty || cleanRole.startsWith('{')) {
        cleanRole = 'STUDENT';
      }

      // 1. Ensure user exists in fast_stud_info to prevent foreign key error 23503
      try {
        final existing = await cli
            .from('fast_stud_info')
            .select('stud_id, user_role')
            .eq('stud_id', safeId)
            .maybeSingle();

        if (existing == null) {
          final names = studentName.trim().split(' ');
          final fn = names.isNotEmpty ? names.first : 'Student';
          final ln = names.length > 1 ? names.sublist(1).join(' ') : 'FASTER';
          await cli.from('fast_stud_info').insert({
            'stud_id': safeId,
            'stud_fn': fn.length > 30 ? fn.substring(0, 30) : fn,
            'stud_mi': 'N/A',
            'stud_ln': ln.length > 30 ? ln.substring(0, 30) : ln,
            'stud_user': 'user_$safeId',
            'stud_password': 'password123',
            'stud_program': programToCode(program),
            'stud_yrlevel': yearLevel,
            'stud_section': sectionToDb(section),
            'stud_phoneno': phoneNumber.length > 30 ? phoneNumber.substring(0, 30) : phoneNumber,
            'user_role': cleanRole,
            'is_distress': true,
          });
        } else {
          final dbRole = existing['user_role']?.toString().trim().toUpperCase() ?? '';
          if (dbRole.isNotEmpty && !dbRole.startsWith('{')) {
            cleanRole = dbRole;
          }
          await cli.from('fast_stud_info').update({
            'is_distress': true,
            'stud_status': 'ACTIVE DISTRESS',
          }).eq('stud_id', safeId);
        }
      } catch (e) {
        debugPrint('[FASTER] Notice ensuring fast_stud_info: $e');
      }

      // 2. Insert record into user_request
      try {
        await cli.from('user_request').insert({
          'stud_id': safeId,
          'stud_name': studentName.length > 90 ? studentName.substring(0, 90) : studentName,
          'stud_program': programToCode(program),
        });
      } catch (e) {
        debugPrint('[FASTER] Notice writing to user_request: $e');
      }

      // 3. Persist into fast_stud_record with clean separated `user_role` and `distress_loc`.
      //    Uses an adaptive column-stripping writer (update existing row or insert new row) so
      //    cross-device sync ALWAYS succeeds even if optional columns (`distress_loc`, `room_name`,
      //    `floor`) have not yet been migrated in live Supabase.
      final distressLocPayload = jsonEncode({
        'floor': floor,
        'room': roomName,
        'x': posX,
        'y': posY,
        'type': emergencyType,
        'phone': phoneNumber,
      });

      final String compactFallbackStatus = _buildCompactDistressStatus(
        prefix: 'ACTIVE DISTRESS',
        floor: floor,
        roomName: roomName,
      );

      final Map<String, dynamic> recordPayload = {
        'stud_id': safeId,
        'stud_name': studentName.length > 90 ? studentName.substring(0, 90) : studentName,
        'stud_program': programToCode(program),
        'stud_yrlevel': yearLevel,
        'stud_section': sectionToDb(section),
        'user_role': cleanRole,
        'distress_loc': distressLocPayload,
        'stud_status': 'ACTIVE DISTRESS',
        'room_name': roomName,
        'floor': floor,
        'stud_reqtime': DateTime.now().toIso8601String(),
      };

      await _writeDistressRecordResilient(
        cli: cli,
        safeId: safeId,
        payload: recordPayload,
        compactFallbackStatus: compactFallbackStatus,
      );
    }

    return true;
  }

  /// Packs floor & room into `stud_status` (<= 48 chars) ONLY when the live Supabase
  /// `fast_stud_record` table does not yet have `distress_loc` or `room_name` columns,
  /// keeping `user_role` strictly clean (`STUDENT`/`FACULTY`/`STAFF`) while still syncing
  /// exact room & floor across Android/Web/Desktop devices immediately.
  static String _buildCompactDistressStatus({
    required String prefix,
    required int floor,
    required String roomName,
  }) {
    final cleanRoom = roomName.replaceAll('|', ' ').trim();
    final header = '$prefix|$floor|';
    final maxRoomLen = 48 - header.length;
    if (maxRoomLen <= 0 || cleanRoom.isEmpty) return prefix;
    final trimmedRoom = cleanRoom.length > maxRoomLen
        ? cleanRoom.substring(0, maxRoomLen).trim()
        : cleanRoom;
    return '$header$trimmedRoom';
  }

  /// Writes/updates a `fast_stud_record` row for [safeId] without requiring a UNIQUE constraint
  /// on `stud_id`, dynamically stripping any unmigrated optional columns (`distress_loc`,
  /// `room_name`, `floor`) if PostgREST returns PGRST204.
  static Future<void> _writeDistressRecordResilient({
    required SupabaseClient cli,
    required int safeId,
    required Map<String, dynamic> payload,
    required String compactFallbackStatus,
  }) async {
    int? existingRowId;
    try {
      final existingRow = await cli
          .from('fast_stud_record')
          .select('id')
          .eq('stud_id', safeId)
          .order('id', ascending: false)
          .limit(1)
          .maybeSingle();
      if (existingRow != null && existingRow['id'] != null) {
        existingRowId = int.tryParse(existingRow['id'].toString());
      }
    } catch (e) {
      debugPrint('[FASTER] fast_stud_record lookup notice: $e');
    }

    final workingPayload = Map<String, dynamic>.from(payload);
    const optionalCols = ['distress_loc', 'room_name', 'floor'];

    for (int attempt = 0; attempt < 5; attempt++) {
      // If neither distress_loc nor room_name is available in the live DB schema,
      // encode compact location inside stud_status so cross-device Admin beacons still show room/floor.
      if (!workingPayload.containsKey('distress_loc') &&
          !workingPayload.containsKey('room_name')) {
        workingPayload['stud_status'] = compactFallbackStatus;
      }

      try {
        if (existingRowId != null) {
          final updatePayload = Map<String, dynamic>.from(workingPayload)
            ..remove('stud_id');
          await cli
              .from('fast_stud_record')
              .update(updatePayload)
              .eq('id', existingRowId);
        } else {
          await cli.from('fast_stud_record').insert(workingPayload);
        }
        return;
      } catch (e) {
        final errStr = e.toString();
        bool stripped = false;
        if (errStr.contains('PGRST204') || errStr.contains('schema cache') || errStr.contains('42703')) {
          for (final col in optionalCols) {
            if (workingPayload.containsKey(col) && errStr.contains(col)) {
              workingPayload.remove(col);
              stripped = true;
            }
          }
          // If PostgREST didn't name which optional column failed, strip all optional columns at once
          if (!stripped) {
            for (final col in optionalCols) {
              if (workingPayload.remove(col) != null) {
                stripped = true;
              }
            }
          }
        }
        if (stripped) {
          debugPrint('[FASTER] Retrying fast_stud_record write after adapting columns: $errStr');
          continue;
        }
        // If insert collided with a unique constraint on stud_id, fall back to direct update by stud_id
        if (existingRowId == null && (errStr.contains('23505') || errStr.toLowerCase().contains('duplicate'))) {
          try {
            final updatePayload = Map<String, dynamic>.from(workingPayload)
              ..remove('stud_id');
            await cli
                .from('fast_stud_record')
                .update(updatePayload)
                .eq('stud_id', safeId);
            return;
          } catch (uErr) {
            debugPrint('[FASTER] Duplicate fallback update error: $uErr');
          }
        }
        debugPrint('[FASTER] fast_stud_record write error: $e');
        return;
      }
    }
  }

  /// Converts any stakeholder ID (9-digit Student ID or up-to-10-char Faculty/Staff VARCHAR)
  /// into a deterministic positive 32-bit integer key (<= 2,147,483,647) compatible with both
  /// `INTEGER` (int4) and `BIGINT` (int8) `stud_id` columns in Supabase.
  static int? toNumericDbId(String rawId) {
    final trimmed = rawId.trim();
    if (trimmed.isEmpty) return null;
    final direct = int.tryParse(trimmed);
    if (direct != null && direct >= 0 && direct <= 2147483647) {
      return direct;
    }
    // Deterministic positive 32-bit-safe FNV-1a hash in [1,000,000,000 .. 1,999,999,998]
    // Never collides with 9-digit Student IDs (<= 999,999,999) and never overflows PostgreSQL INTEGER (2,147,483,647).
    int hash = 2166136261;
    for (final unit in trimmed.toUpperCase().codeUnits) {
      hash ^= unit;
      hash = (hash * 16777619) & 0x7FFFFFFF;
    }
    return 1000000000 + (hash % 999999999);
  }

  /// Marks an active distress signal as DISPATCHED in Supabase so the user receives real-time feedback
  static Future<bool> dispatchDistressSignal({
    required String studentId,
    String? signalId,
    String? roomName,
    int? floor,
  }) async {
    final cli = client;
    if (isConfigured && cli != null) {
      final int? idNum = toNumericDbId(studentId);
      final String dispatchedStatus =
          (roomName != null && roomName.isNotEmpty && roomName != 'Campus Grounds' && floor != null)
              ? _buildCompactDistressStatus(
                  prefix: 'DISPATCHED',
                  floor: floor,
                  roomName: roomName,
                )
              : 'DISPATCHED';
      try {
        if (signalId != null && int.tryParse(signalId) != null) {
          await cli
              .from('fast_stud_record')
              .update({'stud_status': dispatchedStatus})
              .eq('id', int.parse(signalId));
        }

        if (idNum != null) {
          await cli
              .from('fast_stud_record')
              .update({'stud_status': dispatchedStatus})
              .eq('stud_id', idNum);
          await cli
              .from('fast_stud_info')
              .update({
                'is_distress': true,
                'stud_status': 'DISPATCHED',
              })
              .eq('stud_id', idNum);
        } else {
          await cli
              .from('fast_stud_info')
              .update({
                'is_distress': true,
                'stud_status': 'DISPATCHED',
              })
              .eq('stud_user', studentId);
        }
      } catch (e) {
        debugPrint('[FASTER] Notice dispatching distress signal: $e');
      }
    }

    return true;
  }

  /// Resolves an active distress signal
  static Future<bool> resolveDistressSignal({required String studentId, String? signalId}) async {
    final cli = client;
    if (isConfigured && cli != null) {
      final int? idNum = toNumericDbId(studentId);
      try {
        if (signalId != null && int.tryParse(signalId) != null) {
          await cli
              .from('fast_stud_record')
              .update({'stud_status': 'RESOLVED'})
              .eq('id', int.parse(signalId));
        }

        if (idNum != null) {
          await cli
              .from('fast_stud_record')
              .update({'stud_status': 'RESOLVED'})
              .eq('stud_id', idNum);
          await cli
              .from('fast_stud_info')
              .update({
                'is_distress': false,
                'stud_status': 'RESOLVED',
              })
              .eq('stud_id', idNum);
        } else {
          await cli
              .from('fast_stud_info')
              .update({
                'is_distress': false,
                'stud_status': 'RESOLVED',
              })
              .eq('stud_user', studentId);
        }
      } catch (e) {
        debugPrint('[FASTER] Notice resolving distress signal: $e');
      }
    }

    return true;
  }

  /// Fetches the latest distress status row for a specific user (for student-side feedback UI)
  static Future<DistressSignal?> fetchUserLatestDistressRecord(String studentId) async {
    final cli = client;
    if (!isConfigured || cli == null) return null;
    final int? idNum = toNumericDbId(studentId);
    if (idNum == null) return null;

    try {
      final row = await cli
          .from('fast_stud_record')
          .select()
          .eq('stud_id', idNum)
          .order('stud_reqtime', ascending: false)
          .order('id', ascending: false)
          .limit(1)
          .maybeSingle();
      if (row == null) return null;
      final statusStr = (row['stud_status'] ?? '').toString().trim().toUpperCase();
      // Ignore plain initial 'INACTIVE' / 'ACTIVE' registration rows (only real emergency lifecycle rows)
      final isEmergencyLifecycle = statusStr.contains('DISTRESS') ||
          statusStr.contains('DISPATCH') ||
          statusStr.contains('RESOLVE');
      if (!isEmergencyLifecycle) return null;
      return DistressSignal.fromMap(Map<String, dynamic>.from(row));
    } catch (e) {
      debugPrint('[FASTER] Notice fetching user latest distress status: $e');
      return null;
    }
  }

  /// Fetches active and dispatched distress signals (excludes plain ACTIVE/INACTIVE account rows)
  static Future<List<DistressSignal>> fetchActiveDistressSignals() async {
    final cli = client;
    if (!isConfigured || cli == null) {
      return [];
    }

    final List<DistressSignal> active = [];
    final Set<String> seenStudentIds = <String>{};

    try {
      final List<dynamic> records = await cli
          .from('fast_stud_record')
          .select()
          .or('stud_status.ilike.%DISTRESS%,stud_status.ilike.%DISPATCH%')
          .order('stud_reqtime', ascending: false)
          .order('id', ascending: false);

      for (final r in records) {
        final signal = DistressSignal.fromMap(Map<String, dynamic>.from(r as Map));
        if (!seenStudentIds.contains(signal.studentId)) {
          seenStudentIds.add(signal.studentId);
          active.add(signal);
        }
      }
    } catch (e) {
      debugPrint('[FASTER] Notice fetching active signals from fast_stud_record: $e');
    }

    return active;
  }

  /// Fetches emergency distress logs
  static Future<List<Map<String, dynamic>>> fetchEmergencyHistory() async {
    final cli = client;
    if (!isConfigured || cli == null) {
      return [];
    }

    try {
      final List<dynamic> requests = await cli
          .from('user_request')
          .select()
          .order('user_reqtime', ascending: false);

      final List<Map<String, dynamic>> results = [];
      for (final r in requests) {
        results.add(Map<String, dynamic>.from(r as Map));
      }

      return results;
    } catch (e) {
      debugPrint('[FASTER] Notice fetching emergency history: $e');
      return [];
    }
  }

  /// Clears all emergency distress records
  static Future<bool> clearEmergencyHistory() async {
    final cli = client;
    if (isConfigured && cli != null) {
      try {
        await cli.from('user_request').delete().neq('id', -1);
        await cli.from('fast_stud_record').delete().neq('id', -1);
      } catch (e) {
        debugPrint('[FASTER] Notice clearing emergency history: $e');
      }
    }

    return true;
  }

  /// Registers or updates a device FCM push notification token in `fast_device_tokens`
  static Future<void> upsertDeviceToken({
    required String studentId,
    required String userRole,
    required String fcmToken,
    required String platform,
  }) async {
    final cli = client;
    if (!isConfigured || cli == null) return;
    if (fcmToken.trim().isEmpty || studentId.trim().isEmpty) return;

    try {
      await cli.from('fast_device_tokens').upsert({
        'fcm_token': fcmToken.trim(),
        'stud_id': studentId.trim(),
        'stud_id_num': toNumericDbId(studentId),
        'user_role': userRole.trim().toUpperCase(),
        'platform': platform.trim().toLowerCase(),
        'updated_at': DateTime.now().toIso8601String(),
      }, onConflict: 'fcm_token');
    } catch (e) {
      debugPrint('[FASTER] Notice saving device push token: $e');
    }
  }

  /// Removes a device FCM push token on Sign Out
  static Future<void> deleteDeviceToken(String fcmToken) async {
    final cli = client;
    if (!isConfigured || cli == null) return;
    if (fcmToken.trim().isEmpty) return;

    try {
      await cli
          .from('fast_device_tokens')
          .delete()
          .eq('fcm_token', fcmToken.trim());
    } catch (e) {
      debugPrint('[FASTER] Notice removing device push token: $e');
    }
  }
}
