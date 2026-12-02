import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:faster/main.dart';
import 'package:faster/supabase_service.dart';
import 'package:faster/services/firebase_email_auth_service.dart';
import 'package:faster/modules/map/campus_map_data.dart';

void main() {
  Future<void> acceptTermsAndConditions(WidgetTester tester) async {
    expect(find.byType(TermsAndConditionsScreen), findsOneWidget);
    expect(find.text('Terms & Conditions'), findsOneWidget);
    final acceptBtn = find.byKey(const ValueKey('tos_accept_button'));
    await tester.scrollUntilVisible(
      acceptBtn,
      400.0,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(acceptBtn);
    await tester.pumpAndSettle();
  }

  testWidgets('Terms & Conditions cannot be skipped, supports Scroll to Top, and unlocks Sign Up on Accept',
      (WidgetTester tester) async {
    await tester.pumpWidget(const CardApp());
    await tester.pump(const Duration(milliseconds: 3000));
    await tester.pumpAndSettle();

    // Tap "Create an Account?" -> opens mandatory Terms & Conditions
    await tester.tap(find.text('Create an Account?'));
    await tester.pumpAndSettle();

    expect(find.byType(TermsAndConditionsScreen), findsOneWidget);
    expect(find.text('Terms & Conditions'), findsOneWidget);
    expect(find.text('FAST-ER: FAST Emergency Response'), findsOneWidget);

    // Declining/closing returns to Log In (cannot skip ToS)
    await tester.tap(find.byKey(const ValueKey('tos_decline_button')));
    await tester.pumpAndSettle();
    expect(find.byType(TermsAndConditionsScreen), findsNothing);
    expect(find.text('LOG IN'), findsNWidgets(2));
    expect(find.text('SIGN UP'), findsNothing);

    // Open ToS again, scroll to bottom, test Scroll to Top, then Accept & Continue
    await tester.tap(find.text('Create an Account?'));
    await tester.pumpAndSettle();

    final acceptBtn = find.byKey(const ValueKey('tos_accept_button'));
    final scrollTopBtn = find.byKey(const ValueKey('tos_scroll_top_button'));
    await tester.scrollUntilVisible(
      scrollTopBtn,
      400.0,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    expect(find.text('All rights reserved. FAST-ER'), findsOneWidget);
    expect(acceptBtn, findsOneWidget);
    expect(scrollTopBtn, findsOneWidget);

    // Tap Scroll to Top and verify we returned to top
    await tester.tap(scrollTopBtn);
    await tester.pumpAndSettle();
    expect(find.text('FAST-ER: FAST Emergency Response'), findsOneWidget);

    // Scroll back down and tap Accept & Continue -> enters Sign Up Step 1
    await acceptTermsAndConditions(tester);
    expect(find.text('SIGN UP'), findsOneWidget);
    expect(find.text('Create an Account (Step 1 of 3)'), findsOneWidget);
  });

  testWidgets('Splash -> Login -> Home -> Profile -> Sign Out flow',
      (WidgetTester tester) async {
    await tester.pumpWidget(const CardApp());

    // 1. Initial state: Splash animation with new FASTER logo (3000ms)
    expect(find.byType(AuthSplashScreen), findsOneWidget);
    expect(find.byType(ResQLogo), findsWidgets);

    // 2. Advance animation by 3000ms to complete splash and transition into Login page
    await tester.pump(const Duration(milliseconds: 3000));
    await tester.pumpAndSettle();

    // Verify Login page elements from Figma
    expect(find.text('LOG IN'), findsNWidgets(2)); // Header title and button
    expect(find.text('Log In to Existing Account'), findsOneWidget);
    expect(find.text('Enter your ID, Username or Email.'), findsOneWidget);
    expect(find.text('Enter Password'), findsOneWidget);
    expect(find.text('• Sign in using your Student ID or Username'), findsOneWidget);

    // 3. Verify validation when fields are empty, then enter credentials
    final logInButton = find.widgetWithText(ElevatedButton, 'LOG IN');
    expect(logInButton, findsOneWidget);
    await tester.tap(logInButton);
    await tester.pumpAndSettle();

    // Verify validation errors appear for empty inputs
    expect(
      find.text('Please enter your ID (Student, Faculty, Staff), Username, or Email.'),
      findsOneWidget,
    );
    expect(find.text('Please enter your password.'), findsOneWidget);

    // Enter user credentials (fields are now initially blank)
    final textFields = find.byType(TextField);
    await tester.enterText(textFields.at(0), '202601234');
    await tester.enterText(textFields.at(1), 'resqPass2026');
    await tester.pumpAndSettle();

    // Tap LOG IN with entered credentials
    await tester.tap(logInButton);

    // Settle transition to HomePage
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    // Verify HomePage is displayed
    expect(find.byType(HomePage), findsOneWidget);

    // 4. Navigate to Profile page
    final profileTab = find.text('MY PROFILE');
    expect(profileTab, findsOneWidget);
    await tester.tap(profileTab);
    await tester.pumpAndSettle();

    // Verify Profile page elements and Sign Out button
    expect(find.text('My Profile'), findsOneWidget);
    expect(find.text('Test A. Ccount'), findsOneWidget);
    expect(find.text('CvSU Email'), findsOneWidget);
    expect(find.text('Campus'), findsOneWidget);
    // Settings tile removed in favor of direct theme switch
    expect(find.text('Settings'), findsNothing);
    expect(find.text('Dark Mode'), findsOneWidget);
    final signOutTile = find.widgetWithText(ListTile, 'Sign Out');
    expect(signOutTile, findsOneWidget);
    expect(find.byIcon(Icons.logout), findsOneWidget);

    // 5. Tap Sign Out and verify it leads back to the Log In screen
    await tester.tap(signOutTile);
    await tester.pumpAndSettle();

    expect(find.byType(AuthSplashScreen), findsOneWidget);
    expect(find.text('LOG IN'), findsNWidgets(2));
    expect(find.text('Enter your ID, Username or Email.'), findsOneWidget);
  });

  testWidgets('Sign Up module verifies all required student fields, dropdown options, and CvSU email submission',
      (WidgetTester tester) async {
    await tester.pumpWidget(const CardApp());
    await tester.pump(const Duration(milliseconds: 3000));
    await tester.pumpAndSettle();

    // Tap "Create an Account?"
    final createAccountLink = find.text('Create an Account?');
    expect(createAccountLink, findsOneWidget);
    await tester.tap(createAccountLink);
    await tester.pumpAndSettle();

    // Accept mandatory Terms & Conditions before Sign Up
    await acceptTermsAndConditions(tester);

    // Verify Sign Up page header and title
    expect(find.text('SIGN UP'), findsOneWidget);
    expect(find.text('Create an Account (Step 1 of 3)'), findsOneWidget);

    // Verify required form fields in Phase 1
    expect(find.text('Enter Student ID (e.g. 202601234)'), findsOneWidget);
    expect(find.text('First Name'), findsOneWidget);
    expect(find.text('M.I. / N/A'), findsOneWidget);
    expect(find.text('Last Name'), findsOneWidget);
    expect(find.text('Student Username'), findsOneWidget);
    expect(find.text('Student Password'), findsOneWidget);

    // Verify Dropdown placeholders/hints
    expect(find.text('Select Degree Program'), findsOneWidget);
    expect(find.text('Year Level'), findsOneWidget);
    expect(find.text('Section'), findsOneWidget);

    // Enter user credentials for Phase 1
    final signUpFields = find.byType(TextField);
    // Student ID
    await tester.ensureVisible(signUpFields.at(0));
    await tester.enterText(signUpFields.at(0), '202601234');

    // First Name
    await tester.ensureVisible(signUpFields.at(1));
    await tester.enterText(signUpFields.at(1), 'Juan');

    // M.I. - enter N/A
    await tester.ensureVisible(signUpFields.at(2));
    await tester.enterText(signUpFields.at(2), 'N/A');
    await tester.pumpAndSettle();

    // Last Name
    await tester.ensureVisible(signUpFields.at(3));
    await tester.enterText(signUpFields.at(3), 'Dela Cruz');

    // Username and Password
    await tester.ensureVisible(signUpFields.at(4));
    await tester.enterText(signUpFields.at(4), 'juandelacruz');

    await tester.ensureVisible(signUpFields.at(5));
    await tester.enterText(signUpFields.at(5), 'resqPass2026');
    await tester.pumpAndSettle();

    // Select Program dropdown (with horizontal scrolling)
    final programDropdown = find.text('Select Degree Program');
    await tester.ensureVisible(programDropdown);
    await tester.tap(programDropdown, warnIfMissed: false);
    await tester.pumpAndSettle();
    await tester.tap(find.text('(BSCS) Bachelor of Science in Computer Science').last);
    await tester.pumpAndSettle();

    // Select Year Level dropdown
    final yearDropdown = find.text('Year Level');
    await tester.ensureVisible(yearDropdown);
    await tester.tap(yearDropdown, warnIfMissed: false);
    await tester.pumpAndSettle();
    await tester.tap(find.text('4th Year').last);
    await tester.pumpAndSettle();

    // Select Section dropdown
    final sectionDropdown = find.text('Section');
    await tester.ensureVisible(sectionDropdown);
    await tester.tap(sectionDropdown, warnIfMissed: false);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Section A').last);
    await tester.pumpAndSettle();

    // Advance to Phase 2: Phone Verification
    final continueBtn = find.widgetWithText(ElevatedButton, 'CONTINUE TO VERIFICATION');
    expect(continueBtn, findsOneWidget);
    await tester.ensureVisible(continueBtn);
    await tester.tap(continueBtn);
    await tester.pumpAndSettle();

    // Phase 2 assertions: CvSU Email verification
    expect(find.text('CvSU Email (Step 2 of 3)'), findsOneWidget);

    final emailField = find.byType(TextField);
    expect(emailField, findsOneWidget);
    await tester.enterText(emailField, 'juandelacruz@cvsu.edu.ph');
    await tester.pumpAndSettle();

    // Advance to Phase 3: Waiting for Email Verification UI
    FirebaseEmailAuthService.clearTestVerificationState();
    final sendEmailBtn = find.widgetWithText(ElevatedButton, 'SEND VERIFICATION EMAIL');
    expect(sendEmailBtn, findsOneWidget);
    await tester.tap(sendEmailBtn);
    await tester.pumpAndSettle();

    expect(find.text('Verify Email (Step 3 of 3)'), findsOneWidget);
    expect(find.text("Waiting for 'juandelacruz' to verify email"), findsOneWidget);
    expect(find.text('juandelacruz@cvsu.edu.ph'), findsOneWidget);

    // Simulate user clicking the Firebase verification link in their CvSU inbox
    FirebaseEmailAuthService.markTestEmailVerified('juandelacruz@cvsu.edu.ph');

    // Complete Sign Up by tapping "I'VE VERIFIED MY EMAIL"
    final verifiedBtn = find.widgetWithText(ElevatedButton, "I'VE VERIFIED MY EMAIL");
    expect(verifiedBtn, findsOneWidget);
    await tester.tap(verifiedBtn);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();

    // Verify it proceeds to HomePage
    expect(find.byType(HomePage), findsOneWidget);
    expect(currentStudent.email, 'juandelacruz@cvsu.edu.ph');
  });

  testWidgets('Verifies no back arrow in headers, Other options for Year/Section, and CvSU email validation constraints',
      (WidgetTester tester) async {
    await tester.pumpWidget(const CardApp());
    await tester.pump(const Duration(milliseconds: 3000));
    await tester.pumpAndSettle();

    // 1. Verify no back arrow in Login header
    expect(find.byIcon(Icons.arrow_back_ios_new), findsNothing);

    // Switch to Sign Up (accept mandatory Terms & Conditions first)
    await tester.tap(find.text('Create an Account?'));
    await tester.pumpAndSettle();
    await acceptTermsAndConditions(tester);

    // Verify no back arrow in Sign Up header
    expect(find.byIcon(Icons.arrow_back_ios_new), findsNothing);

    // 1. Student ID
    final signUpFields = find.byType(TextField);
    await tester.ensureVisible(signUpFields.at(0));
    await tester.enterText(signUpFields.at(0), '202654321');

    // 2. Select Program dropdown
    final programDropdown = find.text('Select Degree Program');
    await tester.ensureVisible(programDropdown);
    await tester.tap(programDropdown, warnIfMissed: false);
    await tester.pumpAndSettle();
    await tester.tap(find.text('(BSIT) Bachelor of Science in Information Technology').last);
    await tester.pumpAndSettle();

    // 3. First Name, M.I., Last Name
    await tester.ensureVisible(signUpFields.at(1));
    await tester.enterText(signUpFields.at(1), 'Maria');
    await tester.ensureVisible(signUpFields.at(2));
    await tester.enterText(signUpFields.at(2), 'C');
    await tester.ensureVisible(signUpFields.at(3));
    await tester.enterText(signUpFields.at(3), 'Santos');

    // Select 'Other' in Year Level dropdown
    await tester.ensureVisible(find.text('Year Level'));
    await tester.tap(find.text('Year Level'), warnIfMissed: false);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Other').last);
    await tester.pumpAndSettle();

    // Verify custom Year input field appears with 1-char hint
    expect(find.text('Year (1 char)'), findsOneWidget);
    final otherYearField = find.widgetWithText(TextField, 'Year (1 char)');
    await tester.enterText(otherYearField, '5');

    // Select Section dropdown
    await tester.ensureVisible(find.text('Section'));
    await tester.tap(find.text('Section'), warnIfMissed: false);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Section B').last);
    await tester.pumpAndSettle();

    // Fill username and password
    final usernameField = find.widgetWithText(TextField, 'Student Username');
    await tester.ensureVisible(usernameField);
    await tester.enterText(usernameField, 'mariasantos');

    final passwordField = find.widgetWithText(TextField, 'Student Password');
    await tester.ensureVisible(passwordField);
    await tester.enterText(passwordField, 'mariaspass123');
    await tester.pumpAndSettle();

    // Advance to Phase 2
    final continueBtn = find.widgetWithText(ElevatedButton, 'CONTINUE TO VERIFICATION');
    await tester.ensureVisible(continueBtn);
    await tester.tap(continueBtn);
    await tester.pumpAndSettle();

    // Phase 2: Test CvSU email validation constraints
    FirebaseEmailAuthService.clearTestVerificationState();
    final emailField = find.byType(TextField);
    final sendEmailBtn = find.widgetWithText(ElevatedButton, 'SEND VERIFICATION EMAIL');

    // Constraint 1: Must end with @cvsu.edu.ph
    await tester.enterText(emailField, 'maria.santos@gmail.com');
    await tester.tap(sendEmailBtn);
    await tester.pumpAndSettle();
    expect(find.text('Must end with @cvsu.edu.ph'), findsOneWidget);

    // Constraint 2: Must have a valid local part before @cvsu.edu.ph
    await tester.enterText(emailField, '@cvsu.edu.ph');
    await tester.tap(sendEmailBtn);
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid @cvsu.edu.ph email address.'), findsOneWidget);

    // Constraint 3: Must not contain spaces
    await tester.enterText(emailField, 'maria santos@cvsu.edu.ph');
    await tester.tap(sendEmailBtn);
    await tester.pumpAndSettle();
    expect(find.text('Email address must not include spaces.'), findsOneWidget);

    // Valid @cvsu.edu.ph email -> advances to Phase 3 (Waiting for username to verify email)
    await tester.enterText(emailField, 'maria.santos@cvsu.edu.ph');
    await tester.tap(sendEmailBtn);
    await tester.pumpAndSettle();
    expect(find.text('Verify Email (Step 3 of 3)'), findsOneWidget);
    expect(find.text("Waiting for 'mariasantos' to verify email"), findsOneWidget);

    // Phase 3: Tapping "I'VE VERIFIED MY EMAIL" before clicking the link must be rejected
    final verifyBtn = find.widgetWithText(ElevatedButton, "I'VE VERIFIED MY EMAIL");
    await tester.tap(verifyBtn);
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Email is not verified yet. Please click the verification link in your email inbox, then tap again.',
      ),
      findsOneWidget,
    );

    // Simulate user verifying via email link and tapping "I'VE VERIFIED MY EMAIL"
    FirebaseEmailAuthService.markTestEmailVerified('maria.santos@cvsu.edu.ph');
    await tester.tap(verifyBtn);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();

    // Verify HomePage
    expect(find.byType(HomePage), findsOneWidget);
    expect(currentStudent.email, 'maria.santos@cvsu.edu.ph');
  });

  test('Second Floor Blueprint room hit-testing for all sectors', () {
    // Left Wing
    expect(secondRoomAt(0.12, 0.14), 'FIRE EXIT (Top-Left)');
    expect(secondRoomAt(0.12, 0.24), 'ROOM 220');
    expect(secondRoomAt(0.12, 0.35), 'ROOM 219');
    expect(secondRoomAt(0.12, 0.50), 'ROOM 218');
    expect(secondRoomAt(0.12, 0.70), 'ROOM 217 / READING ROOM');

    // Hallways
    expect(secondRoomAt(0.20, 0.30), 'Second Floor Hallway');
    expect(secondRoomAt(0.50, 0.61), 'Second Floor Hallway');

    // Library area
    expect(secondRoomAt(0.28, 0.20), 'LIBRARY EXTENSION');
    expect(secondRoomAt(0.30, 0.45), 'LIBRARY');

    // North row
    expect(secondRoomAt(0.42, 0.48), 'ROOM 211');
    expect(secondRoomAt(0.49, 0.48), 'ROOM 209');
    expect(secondRoomAt(0.56, 0.48), 'ROOM 207');
    expect(secondRoomAt(0.63, 0.48), 'FIRE EXIT (Central / Middle)');
    expect(secondRoomAt(0.70, 0.48), 'ROOM 205');
    expect(secondRoomAt(0.77, 0.48), 'ROOM 203');
    expect(secondRoomAt(0.84, 0.48), 'ROOM 202');
    expect(secondRoomAt(0.92, 0.48), 'MEN\'S CR');

    // South row
    expect(secondRoomAt(0.25, 0.72), 'DEPT.');
    expect(secondRoomAt(0.36, 0.72), 'ROOM 214');
    expect(secondRoomAt(0.43, 0.72), 'ROOM 213');
    expect(secondRoomAt(0.50, 0.72), 'ROOM 212');
    expect(secondRoomAt(0.57, 0.72), 'ROOM 210');
    expect(secondRoomAt(0.65, 0.72), 'ROOM 208');
    expect(secondRoomAt(0.74, 0.72), 'ROOM 206');
    expect(secondRoomAt(0.82, 0.72), 'ROOM 204');
    expect(secondRoomAt(0.92, 0.72), 'FIRE EXIT (Bottom-Right)');

    // Off Boundaries
    expect(isSecondOffBoundaries(0.02, 0.50), isTrue);
    expect(isSecondOffBoundaries(0.98, 0.50), isTrue);
    expect(secondRoomAt(0.02, 0.50), 'Off Boundaries');
  });

  testWidgets('MapHomePage verifies removal of center-pin button, modernized search with real-time predictions and tracking',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: MapHomePage(),
        ),
      ),
    );

    // 1. Verify center-pin button is completely removed
    expect(find.byIcon(Icons.my_location), findsNothing);

    // Verify PIN LOCATION box, radio buttons, and px badges are completely removed
    expect(find.text('PIN LOCATION'), findsNothing);
    expect(find.text('ROOMS'), findsNothing);
    expect(find.text('INDOOR'), findsNothing);
    expect(find.text('OUTDOOR'), findsNothing);

    // Verify student map does NOT expose AdminHeatMapPainter (distress signals are admin-only)
    final customPaints = tester.widgetList<CustomPaint>(find.byType(CustomPaint));
    expect(customPaints.any((cp) => cp.painter.runtimeType.toString() == 'AdminHeatMapPainter'), isFalse);

    // 2. Verify modernized search button exists on the upper right
    final searchBtn = find.text('Search Location');
    expect(searchBtn, findsOneWidget);
    expect(find.byIcon(Icons.search_rounded), findsOneWidget);

    // 3. Tap search button to open blurred search overlay
    await tester.tap(searchBtn);
    await tester.pumpAndSettle();

    // Verify search overlay and search input field with BackdropFilter
    expect(find.byType(BackdropFilter), findsOneWidget);
    expect(find.text('Where are you? (e.g. Room 107, Library, FAST)...'), findsOneWidget);

    // 4. Test real-time prediction by typing "Central"
    final searchInput = find.byType(TextField);
    await tester.enterText(searchInput, 'Central');
    await tester.pumpAndSettle();

    expect(find.text('FIRE EXIT (Central / Middle)'), findsOneWidget);

    // 5. Select the location and verify automatic floor switch & tracking
    await tester.tap(find.text('FIRE EXIT (Central / Middle)'));
    await tester.pumpAndSettle();

    // Verify search overlay dismissed and 2nd Floor tracking active
    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.text('FIRE EXIT (Central / Middle)'), findsOneWidget);
    expect(find.text('Climbing up Central Staircase • 2nd Floor'), findsOneWidget);

    // 6. Test searching for a Ground Floor room from 2nd floor
    await tester.tap(find.text('Search Location'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'FAST Office');
    await tester.pumpAndSettle();

    expect(find.text('FAST OFFICE'), findsOneWidget);
    await tester.tap(find.text('FAST OFFICE'));
    await tester.pumpAndSettle();

    // Verify switched to Ground Floor and tracking FAST Office
    expect(find.text('FAST OFFICE'), findsOneWidget);
    expect(find.text('Dispatch from FAST Office • Ground Floor'), findsOneWidget);
  });

  test('First Floor Blueprint room hit-testing for all sectors', () {
    // Far Left Wing
    expect(groundRoomAt(0.12, 0.17), 'SERVICE / STAIRS');
    expect(groundRoomAt(0.12, 0.30), 'HM LABORATORY COLD KITCHEN');
    expect(groundRoomAt(0.12, 0.50), 'HM LABORATORY HOT KITCHEN');
    expect(groundRoomAt(0.12, 0.70), 'INVENTORY ROOM');

    // Top Region
    expect(groundRoomAt(0.30, 0.18), 'HM DEPARTMENT');
    expect(groundRoomAt(0.30, 0.30), 'AIHMS OFFICE');
    expect(groundRoomAt(0.40, 0.32), 'TERRACE');
    expect(groundRoomAt(0.52, 0.20), 'GARDEN');
    expect(groundRoomAt(0.66, 0.15), 'FAST OFFICE');
    expect(groundRoomAt(0.75, 0.15), 'JMA OFFICE');
    expect(groundRoomAt(0.80, 0.15), 'ROTC OFFICE');
    expect(groundRoomAt(0.86, 0.15), 'CSG OFFICE');
    expect(groundRoomAt(0.70, 0.28), 'CANTEEN DINING AREA');
    expect(groundRoomAt(0.86, 0.28), 'CANTEEN KITCHEN');

    // Middle Region
    expect(groundRoomAt(0.25, 0.51), 'IT / CS DEPARTMENT');
    expect(groundRoomAt(0.34, 0.43), 'EL CHABACANO');
    expect(groundRoomAt(0.34, 0.54), 'MIS');
    expect(groundRoomAt(0.41, 0.43), 'CR');
    expect(groundRoomAt(0.43, 0.50), 'REGISTRAR');
    expect(groundRoomAt(0.43, 0.58), 'CASHIER');
    expect(groundRoomAt(0.53, 0.50), 'LOBBY');
    expect(groundRoomAt(0.64, 0.59), 'ROOM 108');
    expect(groundRoomAt(0.72, 0.51), 'ROOM 107 COM LAB');
    expect(groundRoomAt(0.82, 0.51), 'RDE OFFICE');
    expect(groundRoomAt(0.91, 0.51), 'WOMEN\'S CR');

    // Bottom Region
    expect(groundRoomAt(0.20, 0.71), 'JPCS OFFICE');
    expect(groundRoomAt(0.20, 0.83), 'GAD OFFICE');
    expect(groundRoomAt(0.24, 0.78), 'OSAS');
    expect(groundRoomAt(0.31, 0.78), 'ROOM 119 COM LAB');
    expect(groundRoomAt(0.37, 0.78), 'ACCRE. OFFICE');
    expect(groundRoomAt(0.43, 0.71), 'GUIDANCE');
    expect(groundRoomAt(0.43, 0.83), 'DEAN\'S OFFICE');
    expect(groundRoomAt(0.53, 0.78), 'FIRE EXIT');
    expect(groundRoomAt(0.63, 0.78), 'ROOM 109 COM LAB');
    expect(groundRoomAt(0.72, 0.78), 'ROOM 106 COM LAB');
    expect(groundRoomAt(0.82, 0.78), 'ROOM 104 COM LAB');
    expect(groundRoomAt(0.91, 0.73), 'ELEC. ROOM');
    expect(groundRoomAt(0.92, 0.87), 'GUARD HOUSE');

    // Off Boundaries (Black area walls & outside canvas)
    expect(isGroundOffBoundaries(0.01, 0.50), isTrue);
    expect(isGroundOffBoundaries(0.50, 0.01), isTrue);
    expect(isGroundOffBoundaries(0.99, 0.50), isTrue);
    expect(isGroundOffBoundaries(0.50, 0.98), isTrue);
    expect(isGroundOffBoundaries(-0.05, 0.50), isTrue);
    expect(isGroundOffBoundaries(1.05, 0.50), isTrue);

    expect(groundRoomAt(0.01, 0.50), 'Off Boundaries');
    expect(groundRoomAt(0.50, 0.01), 'Off Boundaries');
    expect(groundRoomAt(0.99, 0.50), 'Off Boundaries');
    expect(groundRoomAt(0.50, 0.98), 'Off Boundaries');

    // Designated emergency exit doors at the bottom are accessible
    expect(isGroundOffBoundaries(0.18, 0.98), isFalse);
    expect(isGroundOffBoundaries(0.72, 0.98), isFalse);
    expect(isGroundOffBoundaries(0.84, 0.98), isFalse);
  });

  testWidgets('ProfilePage verifies direct theme toggle between light and dark mode without settings tile',
      (WidgetTester tester) async {
    // Start with dark mode
    appThemeMode.value = ThemeMode.dark;

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ProfilePage(),
        ),
      ),
    );

    // 1. Verify Profile page and theme toggle switch is in Dark Mode
    expect(find.text('My Profile'), findsOneWidget);
    expect(find.text('Dark Mode'), findsOneWidget);
    expect(appThemeMode.value, ThemeMode.dark);
    // Verify Settings tile is removed
    expect(find.text('Settings'), findsNothing);

    // 2. Toggle the switch to Light Mode
    final themeSwitch = find.byType(Switch);
    expect(themeSwitch, findsOneWidget);
    await tester.tap(themeSwitch);
    await tester.pumpAndSettle();

    // Verify appThemeMode switched to light
    expect(appThemeMode.value, ThemeMode.light);
    expect(find.text('Light Mode'), findsOneWidget);

    // 3. Toggle back to Dark Mode
    await tester.tap(themeSwitch);
    await tester.pumpAndSettle();

    expect(appThemeMode.value, ThemeMode.dark);
    expect(find.text('Dark Mode'), findsOneWidget);
  });

  testWidgets('Log In / Sign Up navigation executes short fade animation and assigns STUDENT user_role',
      (WidgetTester tester) async {
    await tester.pumpWidget(const CardApp());
    await tester.pump(const Duration(milliseconds: 3000));
    await tester.pumpAndSettle();

    // Verify initial state is Log In
    expect(find.text('LOG IN'), findsNWidgets(2));
    expect(find.text('Create an Account?'), findsOneWidget);

    // Tap "Create an Account?" to open Terms & Conditions
    await tester.tap(find.text('Create an Account?'));

    // Mid-animation check: FadeTransition is active during transition
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(FadeTransition), findsWidgets);

    // Settle transition and accept mandatory Terms & Conditions
    await tester.pumpAndSettle();
    await acceptTermsAndConditions(tester);

    // Verify Sign Up page is active
    expect(find.text('SIGN UP'), findsOneWidget);
    // Tap "Log into Existing Account?" to navigate back to Log In
    final logInLink = find.text('Log into Existing Account?');
    await tester.ensureVisible(logInLink);
    await tester.tap(logInLink);

    // Mid-animation check: FadeTransition is active during reverse transition
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(FadeTransition), findsWidgets);

    // Settle reverse transition
    await tester.pumpAndSettle();

    // Verify back on Log In page
    expect(find.text('LOG IN'), findsNWidgets(2));

    // Verify that Supabase sign up rejects non-@cvsu.edu.ph email
    final invalidRes = await SupabaseService.signUp(
      studentId: '202699998',
      firstName: 'Maria',
      middleInitial: 'S',
      lastName: 'Clara',
      program: '(BSCS) Bachelor of Science in Computer Science',
      yearLevel: '1st Year',
      section: 'Section A',
      username: 'mariaclara_invalid',
      password: 'password123',
      email: 'maria.clara@gmail.com',
    );
    expect(invalidRes.isSuccess, isFalse);

    // Verify that Supabase sign up creates profile with user_role 'STUDENT' and @cvsu.edu.ph email
    final authRes = await SupabaseService.signUp(
      studentId: '202699999',
      firstName: 'Maria',
      middleInitial: 'S',
      lastName: 'Clara',
      program: '(BSCS) Bachelor of Science in Computer Science',
      yearLevel: '1st Year',
      section: 'Section A',
      username: 'mariaclara',
      password: 'password123',
      email: 'maria.clara@cvsu.edu.ph',
    );

    expect(authRes.isSuccess, isTrue);
    expect(authRes.student?.userRole, 'STUDENT');
    expect(authRes.student?.email, 'maria.clara@cvsu.edu.ph');
  });

  testWidgets('Admin UI: Special credentials admin00/admin1234 login, 3 tabs navigation, heat map monitoring, history data, and profile functions',
      (WidgetTester tester) async {
    await tester.pumpWidget(const CardApp());
    await tester.pump(const Duration(milliseconds: 3000));
    await tester.pumpAndSettle();

    // 1. Log in using special sample admin credentials
    final textFields = find.byType(TextField);
    await tester.enterText(textFields.at(0), 'admin00');
    await tester.enterText(textFields.at(1), 'admin1234');
    await tester.pumpAndSettle();

    final logInButton = find.widgetWithText(ElevatedButton, 'LOG IN');
    await tester.tap(logInButton);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    // Verify AdminMainScreen is displayed
    expect(find.byType(AdminMainScreen), findsOneWidget);
    expect(find.text('FAST'), findsWidgets);
    expect(find.text('OFFICER PORTAL'), findsOneWidget);
    // Verify upper right refresh button was removed from header (as requested)
    expect(find.byIcon(Icons.refresh_rounded), findsNothing);

    // 2. Verify 3 navigation options (HOME, HISTORY, PROFILE)
    expect(find.text('HOME'), findsOneWidget);
    expect(find.text('HISTORY'), findsOneWidget);
    expect(find.text('PROFILE'), findsOneWidget);

    // 3. HOME Tab: Verify Live Monitoring & Heat Map features
    expect(find.text('LIVE EMERGENCY MONITORING'), findsOneWidget);
    expect(find.text('GROUND FLOOR'), findsOneWidget);
    expect(find.text('SECOND FLOOR'), findsOneWidget);
    expect(find.text('Heat Map'), findsOneWidget);
    expect(find.text('Live Beacons'), findsOneWidget);

    // Switch to Second Floor
    await tester.tap(find.text('SECOND FLOOR'));
    await tester.pumpAndSettle();
    expect(find.textContaining('2nd Floor'), findsWidgets);

    // Switch back to Ground Floor
    await tester.tap(find.text('GROUND FLOOR'));
    await tester.pumpAndSettle();

    // 4. HISTORY Tab: Initially 0 mock samples
    await tester.tap(find.text('HISTORY'));
    await tester.pumpAndSettle();

    expect(find.byType(AdminHistoryTab), findsOneWidget);
    expect(find.text('Distress History'), findsOneWidget);
    expect(find.textContaining('No emergency records found'), findsOneWidget);

    // 5. Transmit a live distress signal from student to verify Admin native push notification
    PushNotificationService.resetForTest();
    await DistressSyncService.sendDistressSignal(
      studentId: '202600816',
      studentName: 'Juan A. Dela Cruz',
      program: '(BSCS) Bachelor of Science in Computer Science',
      yearLevel: '3rd Year',
      phoneNumber: '09123456789',
      roomName: 'ComLab 1',
      floor: 0,
      posX: 0.28,
      posY: 0.16,
      emergencyType: 'Medical Emergency',
    );
    await tester.pumpAndSettle();

    // Verify old in-app floating alert banner is completely replaced by native push notification
    expect(find.textContaining('LIVE DISTRESS ALERT'), findsNothing);
    expect(PushNotificationService.testNotificationLog.length, 1);
    final adminPush = PushNotificationService.testNotificationLog.first;
    expect(adminPush.target, 'admin');
    expect(adminPush.eventType, 'distress');
    expect(adminPush.title, contains('DISTRESS SIGNAL'));
    expect(adminPush.body, contains('Juan A. Dela Cruz'));
    expect(adminPush.body, contains('ComLab 1'));

    // Navigate to HOME tab and verify beacon is displayed on HOME map tab
    await tester.tap(find.text('HOME'));
    await tester.pumpAndSettle();

    // Verify beacon is now displayed on HOME map tab
    expect(find.textContaining('ComLab 1'), findsWidgets);

    // Return to HISTORY Tab and verify populated record with all required fields
    await tester.tap(find.text('HISTORY'));
    await tester.pumpAndSettle();

    // - Student Complete Name (from fast_stud_record)
    expect(find.text('Juan A. Dela Cruz'), findsOneWidget);
    // - Student ID
    expect(find.text('Student ID: 202600816'), findsOneWidget);
    // - Program & Year Level
    expect(find.textContaining('(BSCS) Bachelor of Science in Computer Science • 3rd Year'), findsOneWidget);
    // - user_reqtime
    expect(find.textContaining('2026-'), findsWidgets);

    // Resolve signal and verify history reflects RESOLVED status
    await DistressSyncService.resolveDistressSignal('202600816');
    await tester.pumpAndSettle();
    expect(find.text('RESOLVED'), findsWidgets);

    // Verify clear history delete button beside refresh button in History page
    final deleteHistoryBtn = find.byIcon(Icons.delete_outline_rounded);
    expect(deleteHistoryBtn, findsOneWidget);
    await tester.tap(deleteHistoryBtn);
    await tester.pumpAndSettle();

    // Verify confirmation dialog
    expect(find.text('Clear History?'), findsOneWidget);
    final confirmClearBtn = find.widgetWithText(ElevatedButton, 'CLEAR HISTORY');
    expect(confirmClearBtn, findsOneWidget);
    await tester.tap(confirmClearBtn);
    await tester.pumpAndSettle();

    // Verify history records are cleared
    expect(find.textContaining('No emergency records found'), findsOneWidget);

    // 6. PROFILE Tab: Navigate and verify functions
    await tester.tap(find.text('PROFILE'));
    await tester.pumpAndSettle();

    expect(find.byType(AdminProfileTab), findsOneWidget);
    expect(find.text('Officer Profile'), findsOneWidget);
    expect(find.text('FAST Officer'), findsOneWidget);
    expect(find.text('Admin Account'), findsOneWidget);
    expect(find.text('@admin00 • ID: admin00'), findsOneWidget);
    expect(find.text('Mobile Number'), findsOneWidget);
    expect(find.text('Campus'), findsOneWidget);
    // Settings function removed per instruction
    expect(find.text('Settings'), findsNothing);
    expect(find.text('Dark Mode'), findsOneWidget);

    // Verify Sign Out
    final signOutTile = find.widgetWithText(ListTile, 'Sign Out');
    expect(signOutTile, findsOneWidget);
    await tester.tap(signOutTile);
    await tester.pumpAndSettle();

    // Verify returned to Login Screen
    expect(find.byType(AuthSplashScreen), findsOneWidget);
    expect(find.text('LOG IN'), findsNWidgets(2));
  });

  test('Multi-response clustering logic and callout response count verification', () {
    // 1. Single response in a room
    final singleSignal = [
      DistressSignal(
        id: 'DS-1',
        studentId: '202600001',
        studentName: 'Student One',
        program: 'BSCS',
        yearLevel: '1st Year',
        phoneNumber: '09123456789',
        floor: 0,
        roomName: 'LOBBY',
        position: const Offset(0.5, 0.5),
        emergencyType: 'Medical',
        urgency: DistressUrgency.critical,
        status: DistressStatus.active,
        reqTime: '10:00',
      ),
    ];
    final clusterSingle = computeLocationClusters(singleSignal, 0);
    expect(clusterSingle.length, 1);
    expect(clusterSingle.first.count, 1);
    expect(clusterSingle.first.pulseColor, const Color(0xFF00BF63)); // Green for 1
    expect((clusterSingle.first.signals.first as DistressSignal).studentName, 'Student One');

    // 2. Multiple simultaneous responses in the same room (2 responses)
    final twoSignals = [
      ...singleSignal,
      DistressSignal(
        id: 'DS-2',
        studentId: '202600002',
        studentName: 'Student Two',
        program: 'BSIT',
        yearLevel: '2nd Year',
        phoneNumber: '09987654321',
        floor: 0,
        roomName: 'LOBBY',
        position: const Offset(0.52, 0.51),
        emergencyType: 'Fire',
        urgency: DistressUrgency.critical,
        status: DistressStatus.active,
        reqTime: '10:02',
      ),
    ];
    final clusterTwo = computeLocationClusters(twoSignals, 0);
    expect(clusterTwo.length, 1);
    expect(clusterTwo.first.count, 2);
    expect(clusterTwo.first.pulseColor, const Color(0xFFFF715F)); // Orange for 2
    final names = clusterTwo.first.signals.map((s) => (s as DistressSignal).studentName).toList();
    expect(names, containsAll(['Student One', 'Student Two']));

    // 3. Three or more simultaneous responses in the same room (3+ responses)
    final threeSignals = [
      ...twoSignals,
      DistressSignal(
        id: 'DS-3',
        studentId: '202600003',
        studentName: 'Student Three',
        program: 'BSCS',
        yearLevel: '3rd Year',
        phoneNumber: '09111222333',
        floor: 0,
        roomName: 'LOBBY',
        position: const Offset(0.51, 0.49),
        emergencyType: 'Earthquake',
        urgency: DistressUrgency.critical,
        status: DistressStatus.active,
        reqTime: '10:03',
      ),
    ];
    final clusterThree = computeLocationClusters(threeSignals, 0);
    expect(clusterThree.length, 1);
    expect(clusterThree.first.count, 3);
    expect(clusterThree.first.pulseColor, const Color(0xFFE50914)); // Red for 3+
  });

  testWidgets('PseudoLoadingScreen displays 1000ms themed loading circle in both Light & Dark mode',
      (WidgetTester tester) async {
    // 1. Dark Mode
    appThemeMode.value = ThemeMode.dark;
    await tester.pumpWidget(
      const MaterialApp(
        home: PseudoLoadingScreen(
          destination: Scaffold(body: Center(child: Text('Destination Ready'))),
          message: 'Loading Dark...',
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(const ValueKey('pseudo_loading_indicator')), findsOneWidget);
    expect(find.text('Loading Dark...'), findsOneWidget);
    expect(find.text('Destination Ready'), findsNothing);

    // Still showing at 800ms (total elapsed 1000ms triggers transition)
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Destination Ready'), findsNothing);

    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpAndSettle();
    expect(find.text('Destination Ready'), findsOneWidget);

    // 2. Light Mode
    appThemeMode.value = ThemeMode.light;
    await tester.pumpWidget(
      const MaterialApp(
        key: ValueKey('light_pseudo_loading_app'),
        home: PseudoLoadingScreen(
          destination: Scaffold(body: Center(child: Text('Light Done'))),
          message: 'Loading Light...',
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(const ValueKey('pseudo_loading_indicator')), findsOneWidget);
    expect(find.text('Loading Light...'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 900));
    await tester.pumpAndSettle();
    expect(find.text('Light Done'), findsOneWidget);

    // Restore default dark theme
    appThemeMode.value = ThemeMode.dark;
  });

  testWidgets('User status interface (Waiting -> On the way -> Resolved), resolved confirmation modal, and push notifications work end-to-end',
      (WidgetTester tester) async {
    DistressSyncService.resetUserFeedbackForSession();
    PushNotificationService.resetForTest();
    currentStudent = kDefaultStudentProfile;

    await tester.pumpWidget(
      const MaterialApp(
        home: HomePage(),
      ),
    );
    await tester.pumpAndSettle();

    // Initially no status interface
    expect(find.text('Waiting for F.A.S.T.'), findsNothing);
    expect(find.text('F.A.S.T. is on the way'), findsNothing);
    expect(find.text('F.A.S.T. resolved the issue.'), findsNothing);

    // 1. User sends a distress signal -> status shows "Waiting for F.A.S.T." & no admin push on user's own session
    await DistressSyncService.sendDistressSignal(
      studentId: currentStudent.studentId,
      studentName: currentStudent.fullName,
      program: currentStudent.program,
      yearLevel: currentStudent.yearLevel,
      phoneNumber: currentStudent.phoneNumber,
      roomName: 'ROOM 107 COM LAB',
      floor: 0,
      posX: 0.70,
      posY: 0.45,
      emergencyType: 'Emergency Distress Call',
    );
    await tester.pumpAndSettle();

    expect(find.text('Waiting for F.A.S.T.'), findsOneWidget);
    expect(find.text('SIGNAL SENT'), findsOneWidget);
    expect(
      PushNotificationService.testNotificationLog.where((n) => n.target == 'admin'),
      isEmpty,
    );

    // 2. Admin taps DISPATCH TEAM -> status updates to "F.A.S.T. is on the way" + User push fires
    await DistressSyncService.dispatchDistressSignal(currentStudent.studentId);
    await tester.pumpAndSettle();

    expect(find.text('F.A.S.T. is on the way'), findsOneWidget);
    expect(find.text('DISPATCHED'), findsOneWidget);
    final dispatchedNotifs = PushNotificationService.testNotificationLog
        .where((n) => n.target == 'user' && n.eventType == 'dispatched')
        .toList();
    expect(dispatchedNotifs.length, 1);
    expect(dispatchedNotifs.first.title, 'F.A.S.T. is on the way');
    expect(dispatchedNotifs.first.body, contains('ROOM 107 COM LAB'));

    // 3. Admin taps RESOLVE -> status updates to "F.A.S.T. resolved the issue.",
    //    confirmation dialog pops up, AND User push fires
    await DistressSyncService.resolveDistressSignal(currentStudent.studentId);
    await tester.pumpAndSettle();

    expect(find.text('F.A.S.T. resolved the issue.'), findsWidgets);
    expect(find.byKey(const ValueKey('user_resolved_confirmation_dialog')), findsOneWidget);
    expect(find.text('Confirm Resolution'), findsOneWidget);
    expect(find.byKey(const ValueKey('confirm_resolved_btn')), findsOneWidget);
    expect(find.byKey(const ValueKey('still_need_help_btn')), findsOneWidget);

    final resolvedNotifs = PushNotificationService.testNotificationLog
        .where((n) => n.target == 'user' && n.eventType == 'resolved')
        .toList();
    expect(resolvedNotifs.length, 1);
    expect(resolvedNotifs.first.title, 'F.A.S.T. resolved the issue.');
    expect(resolvedNotifs.first.body, contains('ROOM 107 COM LAB'));

    // 4. User confirms resolution -> dialog closes and status banner clears
    await tester.tap(find.byKey(const ValueKey('confirm_resolved_btn')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('user_resolved_confirmation_dialog')), findsNothing);
    expect(find.text('F.A.S.T. resolved the issue.'), findsNothing);

    // 5. Verify compact fallback status parsing (cross-device sync when distress_loc column is not yet added)
    final compactParsed = DistressSignal.fromMap({
      'id': '315',
      'stud_id': 202413221,
      'stud_name': 'Allyson Apolonio',
      'stud_program': 'BSIT',
      'user_role': 'STUDENT',
      'stud_status': 'ACTIVE DISTRESS|0|ROOM 107 COM LAB',
    });
    expect(compactParsed.status, DistressStatus.active);
    expect(compactParsed.userRole, 'STUDENT');
    expect(compactParsed.roomName, 'ROOM 107 COM LAB');
    expect(compactParsed.floor, 0);
    expect(compactParsed.position.dx, closeTo(0.7195, 0.01));
  });

  testWidgets('Stakeholder options enforce Student (9-digit, Faculty (10-char VARCHAR + Departments), and Staff (10-char VARCHAR + Categories)',
      (WidgetTester tester) async {
    // Unit-level constraint verification
    expect(StakeholderType.student.validateId('20260123'), isNotNull); // 8 digits rejected
    expect(StakeholderType.student.validateId('2026012345'), isNotNull); // 10 digits rejected
    expect(StakeholderType.student.validateId('20260123A'), isNotNull); // non-numeric rejected
    expect(StakeholderType.student.validateId('202601234'), isNull); // 9 digits

    // Faculty & Staff IDs allow 1..10 characters (10 max, no spaces)
    expect(StakeholderType.faculty.validateId(''), isNotNull); // empty rejected
    expect(StakeholderType.faculty.validateId('FAC 2026'), isNotNull); // spaces rejected
    expect(StakeholderType.faculty.validateId('FAC20260011'), isNotNull); // 11 chars (> max 10) rejected
    expect(StakeholderType.faculty.validateId('FAC01'), isNull); // 5 chars valid
    expect(StakeholderType.faculty.validateId('123456'), isNull); // 6 digits valid
    expect(StakeholderType.faculty.validateId('FAC2026001'), isNull); // 10 chars (max) valid

    expect(StakeholderType.staff.validateId('STF20260011'), isNotNull); // 11 chars (> max 10) rejected
    expect(StakeholderType.staff.validateId('STF01'), isNull); // 5 chars valid
    expect(StakeholderType.staff.validateId('STF2026001'), isNull); // 10 chars (max) valid

    // Verify toNumericDbId NEVER exceeds PostgreSQL 32-bit INTEGER max (2,147,483,647)
    for (final testId in ['202601234', 'FAC01', 'FAC2026001', 'STF-99', '9876543210']) {
      final dbId = SupabaseService.toNumericDbId(testId);
      expect(dbId, isNotNull);
      expect(dbId! <= 2147483647, isTrue, reason: '$testId produced $dbId (> int32 max)');
      expect(dbId > 0, isTrue);
    }

    // Verify DistressSignal & EmergencyHistoryRecord parse separated `user_role` and `distress_loc`
    final parsedSignal = DistressSignal.fromMap({
      'id': '42',
      'stud_id': 1234567890,
      'stud_name': 'Elena M. Reyes',
      'stud_program': 'IT/ CS',
      'stud_yrlevel': 'Faculty',
      'user_role': 'FACULTY',
      'distress_loc': '{"floor":1,"room":"LIBRARY","x":0.27,"y":0.44,"type":"Medical","phone":"09123456789"}',
      'stud_status': 'ACTIVE DISTRESS',
    });
    expect(parsedSignal.userRole, 'FACULTY');
    expect(parsedSignal.roomName, 'LIBRARY');
    expect(parsedSignal.floor, 1);
    expect(parsedSignal.position.dx, closeTo(0.27, 0.001));

    final parsedHistory = EmergencyHistoryRecord.fromMap({
      'id': '42',
      'stud_id': 1234567890,
      'stud_name': 'Elena M. Reyes',
      'user_role': 'FACULTY',
      'distress_loc': '{"floor":1,"room":"LIBRARY","x":0.27,"y":0.44,"type":"Medical"}',
      'stud_status': 'RESOLVED',
    });
    expect(parsedHistory.roomName, 'LIBRARY');
    expect(parsedHistory.floor, 1);
    expect(parsedHistory.emergencyCategory, 'Medical');

    // Verify exact Department & Staff Category lists
    expect(
      kFacultyDepartments,
      equals(['IT/ CS', 'TELDAS', 'BA/BM', 'HM', 'Admin Office']),
    );
    expect(
      kStaffCategories,
      equals([
        'Registrar',
        'Security',
        'Medical',
        'Cashier',
        'Library',
        'School Keeper',
        'Management Information System (MIS)',
        'Canteen',
      ]),
    );

    // Service-level signup verification for Faculty & Staff (any valid email allowed; Students remain @cvsu.edu.ph only)
    final studentGmailVerify = await FirebaseEmailAuthService.sendVerificationEmail(
      email: 'student.test@gmail.com',
      password: 'password123',
      stakeholderType: StakeholderType.student,
    );
    expect(studentGmailVerify.isSuccess, isFalse);

    final facultyGmailVerify = await FirebaseEmailAuthService.sendVerificationEmail(
      email: 'elena.reyes@gmail.com',
      password: 'password123',
      stakeholderType: StakeholderType.faculty,
    );
    expect(facultyGmailVerify.isSuccess, isTrue);

    final staffYahooVerify = await FirebaseEmailAuthService.sendVerificationEmail(
      email: 'roberto.cruz@yahoo.com',
      password: 'password123',
      stakeholderType: StakeholderType.staff,
    );
    expect(staffYahooVerify.isSuccess, isTrue);

    final facRes = await SupabaseService.signUp(
      studentId: 'FAC2026001',
      firstName: 'Elena',
      middleInitial: 'M',
      lastName: 'Reyes',
      program: 'IT/ CS',
      yearLevel: 'Faculty',
      section: 'N',
      username: 'prof_elena',
      password: 'password123',
      email: 'elena.reyes@gmail.com',
      stakeholderType: StakeholderType.faculty,
    );
    expect(facRes.isSuccess, isTrue);
    expect(facRes.student?.userRole, 'FACULTY');
    expect(facRes.student?.studentId, 'FAC2026001');
    expect(facRes.student?.program, 'IT/ CS');
    expect(facRes.student?.email, 'elena.reyes@gmail.com');

    final staffRes = await SupabaseService.signUp(
      studentId: 'STF2026001',
      firstName: 'Roberto',
      middleInitial: 'G',
      lastName: 'Cruz',
      program: 'Management Information System (MIS)',
      yearLevel: 'Staff',
      section: 'N',
      username: 'staff_roberto',
      password: 'password123',
      email: 'roberto.cruz@yahoo.com',
      stakeholderType: StakeholderType.staff,
    );
    expect(staffRes.isSuccess, isTrue);
    expect(staffRes.student?.userRole, 'STAFF');
    expect(staffRes.student?.studentId, 'STF2026001');
    expect(staffRes.student?.program, 'Management Information System (MIS)');
    expect(staffRes.student?.email, 'roberto.cruz@yahoo.com');

    // UI verification: switching stakeholder selector updates ID hint, dropdown options, & hides Year/Section
    await tester.pumpWidget(const CardApp());
    await tester.pump(const Duration(milliseconds: 3000));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Create an Account?'));
    await tester.pumpAndSettle();
    await acceptTermsAndConditions(tester);

    expect(find.byKey(const ValueKey('stakeholder_student')), findsOneWidget);
    expect(find.byKey(const ValueKey('stakeholder_faculty')), findsOneWidget);
    expect(find.byKey(const ValueKey('stakeholder_staff')), findsOneWidget);
    expect(find.text('• Student ID: 9 digits ONLY'), findsOneWidget);
    expect(find.text('Select Degree Program'), findsOneWidget);
    expect(find.text('Year Level'), findsOneWidget);
    expect(find.text('Student Username'), findsOneWidget);
    expect(find.text('Student Password'), findsOneWidget);

    // Switch to Faculty -> Departments dropdown & Faculty credentials labels
    await tester.tap(find.byKey(const ValueKey('stakeholder_faculty')));
    await tester.pumpAndSettle();
    expect(find.text('• Faculty ID: up to 10 characters'), findsOneWidget);
    expect(find.text('Enter Faculty ID (max 10 chars)'), findsOneWidget);
    expect(find.text('Select Department'), findsOneWidget);
    expect(find.text('Year Level'), findsNothing);
    expect(find.text('Faculty Username'), findsOneWidget);
    expect(find.text('Faculty Password'), findsOneWidget);

    await tester.tap(find.text('Select Department'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('IT/ CS'), findsWidgets);
    expect(find.text('TELDAS'), findsWidgets);
    expect(find.text('BA/BM'), findsWidgets);
    expect(find.text('HM'), findsWidgets);
    expect(find.text('Admin Office'), findsWidgets);
    await tester.tap(find.text('IT/ CS').last);
    await tester.pumpAndSettle();

    // Switch to Staff -> Staff Categories dropdown & Staff credentials labels
    await tester.tap(find.byKey(const ValueKey('stakeholder_staff')));
    await tester.pumpAndSettle();
    expect(find.text('• Staff ID: up to 10 characters'), findsOneWidget);
    expect(find.text('Enter Staff ID (max 10 chars)'), findsOneWidget);
    expect(find.text('Select Staff Category'), findsOneWidget);
    expect(find.text('Year Level'), findsNothing);
    expect(find.text('Staff Username'), findsOneWidget);
    expect(find.text('Staff Password'), findsOneWidget);

    await tester.tap(find.text('Select Staff Category'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('Registrar'), findsWidgets);
    expect(find.text('Security'), findsWidgets);
    expect(find.text('Medical'), findsWidgets);
    expect(find.text('Cashier'), findsWidgets);
    expect(find.text('Library'), findsWidgets);
    expect(find.text('School Keeper'), findsWidgets);
    await tester.scrollUntilVisible(
      find.text('Canteen'),
      120.0,
      scrollable: find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .last,
    );
    await tester.pumpAndSettle();
    expect(find.text('Management Information System (MIS)'), findsWidgets);
    expect(find.text('Canteen'), findsWidgets);
    await tester.tap(find.text('Canteen').last);
    await tester.pumpAndSettle();
  });

  testWidgets('Forgot Password dialog closes cleanly without controller disposal crash & Sign Up rejects password identical to username',
      (WidgetTester tester) async {
    await tester.pumpWidget(const CardApp());
    await tester.pump(const Duration(milliseconds: 3000));
    await tester.pumpAndSettle();

    // 1. Open Forgot Password dialog, validate malformed email rejection, then submit valid email
    await tester.tap(find.text('Forgot Password?'));
    await tester.pumpAndSettle();
    expect(find.text('Reset Password'), findsOneWidget);

    final emailField = find.byKey(const ValueKey('forgot_password_email_field'));
    final sendBtn = find.byKey(const ValueKey('forgot_password_send_btn'));

    await tester.enterText(emailField, 'not-an-email');
    await tester.tap(sendBtn);
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid email address.'), findsOneWidget);

    await tester.enterText(emailField, 'juandelacruz@cvsu.edu.ph');
    await tester.tap(sendBtn);
    await tester.pumpAndSettle();

    // Dialog dismissed cleanly with zero framework assertion errors & SnackBar visible
    expect(find.text('Reset Password'), findsNothing);
    expect(
      find.textContaining('Password reset email sent to juandelacruz@cvsu.edu.ph'),
      findsOneWidget,
    );

    // 2. Service-level check: exact username cannot be used as password
    final samePwdRes = await SupabaseService.signUp(
      studentId: '202611111',
      firstName: 'Test',
      middleInitial: 'A',
      lastName: 'User',
      program: '(BSCS) Bachelor of Science in Computer Science',
      yearLevel: '1st Year',
      section: 'Section A',
      username: 'sameuser123',
      password: 'sameuser123',
      email: 'test.same@cvsu.edu.ph',
    );
    expect(samePwdRes.isSuccess, isFalse);
    expect(samePwdRes.errorMessage, 'Password cannot be the same as your username.');

    // 3. UI check on Sign Up Step 1: exact username typed cannot be used as password
    await tester.tap(find.text('Create an Account?'));
    await tester.pumpAndSettle();
    await acceptTermsAndConditions(tester);

    final usernameField = find.widgetWithText(TextField, 'Student Username');
    final passwordField = find.widgetWithText(TextField, 'Student Password');
    await tester.ensureVisible(usernameField);
    await tester.enterText(usernameField, 'myusername99');
    await tester.ensureVisible(passwordField);
    await tester.enterText(passwordField, 'myusername99');

    final continueBtn = find.widgetWithText(ElevatedButton, 'CONTINUE TO VERIFICATION');
    await tester.ensureVisible(continueBtn);
    await tester.tap(continueBtn);
    await tester.pumpAndSettle();

    expect(find.text('Password cannot be the same as your username.'), findsOneWidget);
    expect(find.text('• Password cannot be identical to your username'), findsOneWidget);
  });
}