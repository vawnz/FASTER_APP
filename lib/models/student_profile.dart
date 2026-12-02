enum StakeholderType { student, faculty, staff }

extension StakeholderTypeMeta on StakeholderType {
  String get label {
    switch (this) {
      case StakeholderType.student:
        return 'Student';
      case StakeholderType.faculty:
        return 'Faculty';
      case StakeholderType.staff:
        return 'Staff';
    }
  }

  String get dbRole {
    switch (this) {
      case StakeholderType.student:
        return 'STUDENT';
      case StakeholderType.faculty:
        return 'FACULTY';
      case StakeholderType.staff:
        return 'STAFF';
    }
  }

  int get requiredIdLength => this == StakeholderType.student ? 9 : 10;

  bool get isNumericOnly => this == StakeholderType.student;

  String get idHint {
    switch (this) {
      case StakeholderType.student:
        return 'Enter Student ID (e.g. 202601234)';
      case StakeholderType.faculty:
        return 'Enter Faculty ID (max 10 chars)';
      case StakeholderType.staff:
        return 'Enter Staff ID (max 10 chars)';
    }
  }

  String get idConstraintNote {
    switch (this) {
      case StakeholderType.student:
        return 'Student ID: 9 digits ONLY';
      case StakeholderType.faculty:
        return 'Faculty ID: up to 10 characters';
      case StakeholderType.staff:
        return 'Staff ID: up to 10 characters';
    }
  }

  String get affiliationHint {
    switch (this) {
      case StakeholderType.student:
        return 'Select Degree Program';
      case StakeholderType.faculty:
        return 'Select Department';
      case StakeholderType.staff:
        return 'Select Staff Category';
    }
  }

  String get affiliationErrorText {
    switch (this) {
      case StakeholderType.student:
        return 'Please select your degree program.';
      case StakeholderType.faculty:
        return 'Please select your department.';
      case StakeholderType.staff:
        return 'Please select your staff category.';
    }
  }

  List<String> get affiliationOptions {
    switch (this) {
      case StakeholderType.student:
        return kStudentPrograms;
      case StakeholderType.faculty:
        return kFacultyDepartments;
      case StakeholderType.staff:
        return kStaffCategories;
    }
  }

  /// Validates an ID against this stakeholder's exact constraint.
  /// Returns null if valid, or a user-facing error message if invalid.
  String? validateId(String rawId) {
    final trimmed = rawId.trim();
    if (trimmed.isEmpty) {
      return 'Please enter your $label ID.';
    }
    if (trimmed.contains(' ')) {
      return '$label ID must not include spaces.';
    }
    if (this == StakeholderType.student) {
      if (!RegExp(r'^\d{9}$').hasMatch(trimmed)) {
        return 'Student ID must be exactly 9 digits (BIGINT).';
      }
    } else {
      if (trimmed.length > 10) {
        return '$label ID must be at most 10 characters (VARCHAR).';
      }
      if (!RegExp(r'^[A-Za-z0-9_-]{1,10}$').hasMatch(trimmed)) {
        return '$label ID must be 1–10 characters (letters, numbers, - or _).';
      }
    }
    return null;
  }
}

class StudentProfile {
  final String studentId;
  final String firstName;
  final String middleInitial;
  final String lastName;
  final String program;
  final String yearLevel;
  final String section;
  final String username;
  final String email;
  final String phoneNumber;
  final String userRole;

  const StudentProfile({
    required this.studentId,
    required this.firstName,
    required this.middleInitial,
    required this.lastName,
    required this.program,
    required this.yearLevel,
    required this.section,
    required this.username,
    this.email = '',
    this.phoneNumber = 'N/A',
    this.userRole = 'STUDENT',
  });

  String get fullName {
    final mi = middleInitial.trim();
    if (mi.isEmpty || mi.toUpperCase() == 'N/A' || mi.toUpperCase() == 'NA') {
      return '$firstName $lastName';
    }
    final formattedMi = mi.endsWith('.') ? mi : '$mi.';
    return '$firstName $formattedMi $lastName';
  }

  Map<String, dynamic> toMap() {
    return {
      'student_id': studentId,
      'first_name': firstName,
      'middle_initial': middleInitial,
      'last_name': lastName,
      'program': program,
      'year_level': yearLevel,
      'section': section,
      'username': username,
      'email': email,
      'phone_number': phoneNumber,
      'user_role': userRole,
      'created_at': DateTime.now().toIso8601String(),
    };
  }
}

const List<String> kStudentPrograms = [
  '(BSCS) Bachelor of Science in Computer Science',
  '(BSIT) Bachelor of Science in Information Technology',
  '(BSED-MATH) Bachelor of Secondary Education - Major in Mathematics',
  '(BSED-ENGLISH) Bachelor of Secondary Education - Major in English',
  '(BSED-ECED) Bachelor of Early Childhood Education',
  '(BSHM) Bachelor of Science in Hospitality Management',
  '(BSBA) Bachelor of Science in Business Administration',
];

const List<String> kFacultyDepartments = [
  'IT/ CS',
  'TELDAS',
  'BA/BM',
  'HM',
  'Admin Office',
];

const List<String> kStaffCategories = [
  'Registrar',
  'Security',
  'Medical',
  'Cashier',
  'Library',
  'School Keeper',
  'Management Information System (MIS)',
  'Canteen',
];

const List<String> kYearLevels = [
  '1st Year',
  '2nd Year',
  '3rd Year',
  '4th Year',
  'Other',
];

const List<String> kSections = [
  'IRREGULAR',
  'Section A',
  'Section B',
  'Section C',
  'Section D',
  'Section E',
  'Section F',
  'Section G',
  'Section H',
  'Other',
];

/// Default initial profile for student session before authentication.
const StudentProfile kDefaultStudentProfile = StudentProfile(
  studentId: '202601234',
  firstName: 'Juan',
  middleInitial: 'A',
  lastName: 'Dela Cruz',
  program: '(BSCS) Bachelor of Science in Computer Science',
  yearLevel: '4th Year',
  section: 'Section A',
  username: 'juandelacruz',
  email: 'juandelacruz@cvsu.edu.ph',
  phoneNumber: '09123456789',
  userRole: 'STUDENT',
);

/// Active logged-in student profile session.
/// This global session variable holds the authenticated user's profile across screens
/// and is dynamically overwritten when a student or admin logs in or registers.
StudentProfile currentStudent = kDefaultStudentProfile;
