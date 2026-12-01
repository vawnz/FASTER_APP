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
    expect(find.text('FASTer: FAST Emergency Response'), findsOneWidget);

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

    expect(find.text('All rights reserved. FASTer'), findsOneWidget);
    expect(acceptBtn, findsOneWidget);
    expect(scrollTopBtn, findsOneWidget);

    // Tap Scroll to Top and verify we returned to top
    await tester.tap(scrollTopBtn);
    await tester.pumpAndSettle();
    expect(find.text('FASTer: FAST Emergency Response'), findsOneWidget);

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
    expect(find.text('Enter Student ID or Username'), findsOneWidget);
    expect(find.text('Enter Password'), findsOneWidget);
    expect(find.text('• Sign in using your Student ID or Username'), findsOneWidget);

    // 3. Verify validation when fields are empty, then enter credentials
    final logInButton = find.widgetWithText(ElevatedButton, 'LOG IN');
    expect(logInButton, findsOneWidget);
    await tester.tap(logInButton);
    await tester.pumpAndSettle();

    // Verify validation errors appear for empty inputs
    expect(find.text('Please enter your Student ID or Username.'), findsOneWidget);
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
    expect(find.text('Enter Student ID or Username'), findsOneWidget);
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
        'Email is not verified yet. Please click the verification link in your @cvsu.edu.ph inbox, then tap again.',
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

    // 5. Transmit a live distress signal from student to verify real-time Admin UI reflection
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

    // Verify live alert notification banner pops up
    expect(find.textContaining('LIVE DISTRESS ALERT'), findsOneWidget);
    expect(find.textContaining('Juan A. Dela Cruz'), findsWidgets);
    expect(find.textContaining('ComLab 1'), findsWidgets);

    // Tap VIEW ON MAP from alert notification
    await tester.tap(find.text('VIEW ON MAP'));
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
    expect(find.text('HQ DISPATCH'), findsOneWidget);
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
}