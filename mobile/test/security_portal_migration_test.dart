import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:campus_secure/models/security_models.dart';
import 'package:campus_secure/screens/alerts_screen.dart';
import 'package:campus_secure/screens/identity_result_screen.dart';
import 'package:campus_secure/screens/level_one_home_screen.dart';
import 'package:campus_secure/screens/profile_screen.dart';
import 'package:campus_secure/screens/unrecognized_result_screen.dart';
import 'package:campus_secure/services/auth_session_service.dart';
import 'package:campus_secure/services/language_service.dart';
import 'package:campus_secure/widgets/bottom_nav.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    LanguageService.instance.setActiveRole('security');
    await LanguageService.instance.setLanguage(AppLanguage.english);
    await AuthSessionService.instance.clearSession();
  });

  test('FaceVerificationOutcome applies exact 85% and 75% thresholds', () {
    final authorized = FaceVerificationOutcome.fromVerifyResponse(
      {
        'success': true,
        'is_recognized': true,
        'verification_status': 'Authorized',
        'similarity_score': 0.88,
        'matched_person': {
          'person_type': 'student',
          'identifier': '22MBBS041',
          'name': 'Arjun K',
          'department': 'MBBS',
          'year_roman': 'II',
          'institution_name': 'TSRMMCHRC',
          'residence_type': 'Hostel',
        },
      },
      capturedImageDataUrl: '',
    );
    expect(authorized.isAuthorized, isTrue);
    expect(authorized.verificationRequired, isFalse);
    expect(authorized.similarityPct, 88);

    final registerRequired = FaceVerificationOutcome.fromVerifyResponse(
      {
        'success': true,
        'is_recognized': false,
        'verification_status': 'Flagged',
        'similarity_score': 0.79,
        'matched_person': {
          'person_type': 'student',
          'identifier': '22MBBS041',
          'name': 'Arjun K',
          'department': 'MBBS',
        },
      },
      capturedImageDataUrl: '',
    );
    expect(registerRequired.isAuthorized, isFalse);
    expect(registerRequired.verificationRequired, isTrue);
    expect(registerRequired.similarityPct, 79);

    final unauthorized = FaceVerificationOutcome.fromVerifyResponse(
      {
        'success': true,
        'is_recognized': false,
        'verification_status': 'Unauthorized',
        'similarity_score': 0.62,
      },
      capturedImageDataUrl: '',
    );
    expect(unauthorized.isAuthorized, isFalse);
    expect(unauthorized.verificationRequired, isFalse);
    expect(unauthorized.similarityPct, 62);
  });

  testWidgets('Security Overview has 3 bottom nav tabs, header bell, and zero mock counters',
      (WidgetTester tester) async {
    const session = UserSession(
      role: 'security',
      username: 'security',
      fullName: 'R. Murugan',
      phoneNumber: '+91 9876543210',
      institutionName: 'Faculty of Engineering and Technology',
      workLocation: 'Main Gate',
      token: 'tok-123',
      timestamp: 1000,
    );

    final navigated = <String>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LevelOneHomeScreen(
            role: 'security',
            fullName: 'R. Murugan',
            session: session,
            alertCount: 3,
            onNavigate: navigated.add,
          ),
          bottomNavigationBar: AppBottomNav(
            role: 'security',
            activeScreen: 'home',
            alertCount: 3,
            onSelect: navigated.add,
          ),
        ),
      ),
    );

    expect(find.text('Security Portal'), findsOneWidget);
    expect(find.text('R. Murugan'), findsOneWidget);
    expect(find.text('Overview'), findsOneWidget);
    expect(find.text('Scan'), findsOneWidget);
    expect(find.text('Alerts'), findsOneWidget);
    expect(find.text('148'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('security_scan_person_btn')));
    await tester.pump();
    expect(navigated, contains('scan'));

    await tester.tap(find.byKey(const ValueKey('security_header_alerts_btn')));
    await tester.pump();
    expect(navigated, contains('alerts'));
  });

  testWidgets('Profile hides Mail ID for security and supervisor roles', (WidgetTester tester) async {
    const secSession = UserSession(
      role: 'security',
      username: 'sec1',
      fullName: 'S. Kumar',
      email: 'sec@example.com',
      phoneNumber: '9876543210',
      institutionName: 'FLABS',
      workLocation: 'Main Gate',
      token: 'tok',
      timestamp: 1000,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ProfileScreen(
          role: 'security',
          username: 'sec1',
          fullName: 'S. Kumar',
          session: secSession,
          onBack: () {},
          onLogout: () async {},
        ),
      ),
    );

    expect(find.text('S. Kumar'), findsOneWidget);
    expect(find.text('9876543210'), findsOneWidget);
    expect(find.text('sec@example.com'), findsNothing);
    expect(find.text('Mail ID'), findsNothing);
  });

  testWidgets('IdentityResultScreen hydrates student and submits Misbehave report',
      (WidgetTester tester) async {
    Map<String, dynamic>? submittedPayload;
    final outcome = const FaceVerificationOutcome(
      isUnusableCapture: false,
      isAuthorized: true,
      verificationRequired: false,
      similarityPct: 92,
      message: 'Matched Ananya S (92%)',
      capturedImageDataUrl: '',
      matchedPerson: MatchedIdentity(
        personType: 'student',
        identifier: '22IT001',
        name: 'Ananya S',
        initials: 'AS',
        department: 'Information Technology',
        yearRoman: 'III',
        batch: '2022–2026',
        institute: 'Faculty of Engineering and Technology',
        similarityPct: 92,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: IdentityResultScreen(
          outcome: outcome,
          role: 'security',
          onBack: () {},
          onScanNext: () {},
          onReturnHome: () {},
          studentLoader: (_) async => {
            'residence_type': 'Hostel',
            'hostel_name': 'Bharathi Hostel',
            'room_number': '204',
          },
          reportSubmitter: (payload) async {
            submittedPayload = payload;
            return SecurityReportModel(
              id: 1,
              reportId: 'RPT-2026-001',
              classification: 'AUTHORISED',
              personName: 'Ananya S',
              mobileNumber: '9999988888',
              registerNumber: '22IT001',
              locationBlock: payload['location_block'].toString(),
              securityComments: payload['comments'].toString(),
              reportedByName: 'Security Officer',
              reportedByRole: 'security',
              status: 'PENDING REVIEW',
              createdAt: '2026-12-26T10:00:00Z',
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Ananya S'), findsWidgets);
    expect(find.text('III IT'), findsOneWidget);
    expect(find.text('Bharathi Hostel'), findsOneWidget);
    expect(find.byKey(const ValueKey('identity_misbehave_btn')), findsOneWidget);
    expect(find.byKey(const ValueKey('identity_back_to_scan_btn')), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('identity_misbehave_btn')));
    await tester.tap(find.byKey(const ValueKey('identity_misbehave_btn')));
    await tester.pumpAndSettle();

    expect(find.text('Confirm Misbehave Report'), findsOneWidget);
    await tester.ensureVisible(find.text('Confirm'));
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();

    expect(submittedPayload?['classification'], 'AUTHORISED');
    expect(submittedPayload?['register_number'], '22IT001');
    expect(submittedPayload?['notify_cso'], isTrue);
    expect(find.text('Misbehaviour report forwarded'), findsWidgets);
    expect(find.text('RPT-2026-001'), findsOneWidget);
  });

  testWidgets('UnrecognizedResultScreen handles 75-84% register verification and Unauthorized confirmation',
      (WidgetTester tester) async {
    bool unauthorizedCalled = false;
    final lowOutcome = const FaceVerificationOutcome(
      isUnusableCapture: false,
      isAuthorized: false,
      verificationRequired: true,
      similarityPct: 78,
      message: 'Verification required for Karthik M (78%)',
      capturedImageDataUrl: '',
      matchedPerson: MatchedIdentity(
        personType: 'student',
        identifier: '22IT005',
        name: 'Karthik M',
        initials: 'KM',
        department: 'Information Technology',
        institute: 'Faculty of Engineering and Technology',
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: UnrecognizedResultScreen(
          outcome: lowOutcome,
          role: 'security',
          onRetryScan: () {},
          onReturnHome: () {},
          onVerifiedViaRegister: (_) {},
          registerVerifyHandler: ({
            required String registerNumber,
            String? expectedIdentifier,
            String? imageBase64,
            required String locationBlock,
            required String guardName,
          }) async {
            return const FaceVerificationOutcome(
              isUnusableCapture: false,
              isAuthorized: false,
              verificationRequired: false,
              similarityPct: 0,
              message: 'Mismatch',
              capturedImageDataUrl: '',
            );
          },
          unauthorizedSubmitter: ({
            required String name,
            String? phoneNumber,
            required String locationBlock,
            required String guardName,
            String? notes,
            String? imageBase64,
            String? proofPhoto,
            String? voiceNote,
            String? logId,
          }) async {
            unauthorizedCalled = true;
            return {'record_identifier': 'SEC-001'};
          },
        ),
      ),
    );

    await tester.ensureVisible(find.byKey(const ValueKey('unrecognized_register_input')));
    await tester.enterText(find.byKey(const ValueKey('unrecognized_register_input')), '22IT999');
    await tester.ensureVisible(find.byKey(const ValueKey('verify_register_btn')));
    await tester.tap(find.byKey(const ValueKey('verify_register_btn')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('report_misbehave_btn')), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('unrecognized_mark_unauthorized_btn')));
    await tester.tap(find.byKey(const ValueKey('unrecognized_mark_unauthorized_btn')));
    await tester.pumpAndSettle();

    expect(find.text('Confirm Unauthorized'), findsOneWidget);
    await tester.ensureVisible(find.text('Confirm'));
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();

    expect(unauthorizedCalled, isTrue);
    expect(find.text('Unauthorized Event Recorded'), findsWidgets);
  });

  testWidgets('Security AlertsScreen filters All, Misbehaviour, and Unauthorised reports cleanly',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AlertsScreen(
          role: 'security',
          onBack: () {},
          reportsLoader: () async => [
            const SecurityReportModel(
              id: 1,
              reportId: 'RPT-M-1',
              classification: 'AUTHORISED',
              personName: 'Student One',
              mobileNumber: '9876543210',
              registerNumber: '22IT001',
              locationBlock: 'Main Gate',
              securityComments: 'Misbehave note',
              reportedByName: 'Officer A',
              reportedByRole: 'security',
              status: 'PENDING REVIEW',
              createdAt: '2026-12-26T10:00:00Z',
            ),
            const SecurityReportModel(
              id: 2,
              reportId: 'RPT-U-2',
              classification: 'UNAUTHORISED',
              personName: 'Unknown Person',
              mobileNumber: '9123456789',
              locationBlock: 'Main Gate',
              securityComments: 'Unauthorised report note',
              reportedByName: 'Officer A',
              reportedByRole: 'security',
              status: 'PENDING REVIEW',
              createdAt: '2026-12-26T09:00:00Z',
            ),
          ],
          accessAlertsLoader: () async => [
            const AccessAlertItem(
              id: 10,
              recordIdentifier: 'SEC-10',
              personType: 'Unauthorized',
              name: 'Gate Intruder',
              identifierValue: 'UNREC-FACE',
              locationBlock: 'Main Gate',
              guardName: 'Officer A',
              verificationStatus: 'Unauthorized',
              reviewStatus: 'Pending Verification',
              flagReason: 'Unrecognized face',
              timestamp: '2026-12-26T08:00:00',
            ),
            const AccessAlertItem(
              id: 11,
              recordIdentifier: 'SEC-11',
              personType: 'Unauthorized',
              name: 'Hostel Trespasser',
              identifierValue: 'UNREC-FACE',
              locationBlock: 'Bharathi Hostel',
              guardName: 'Warden',
              verificationStatus: 'Unauthorized',
              reviewStatus: 'Pending Verification',
              flagReason: 'Hostel gate',
              timestamp: '2026-12-26T08:00:00',
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Hostel entry must be filtered out for security scope
    expect(find.text('Student One (22IT001)'), findsOneWidget);
    expect(find.text('Unknown Person'), findsOneWidget);
    expect(find.text('Gate Intruder'), findsOneWidget);
    expect(find.text('Hostel Trespasser'), findsNothing);

    await tester.ensureVisible(find.byKey(const ValueKey('alerts_filter_misbehaviour')));
    await tester.tap(find.byKey(const ValueKey('alerts_filter_misbehaviour')));
    await tester.pumpAndSettle();
    expect(find.text('Student One (22IT001)'), findsOneWidget);
    expect(find.text('Unknown Person'), findsNothing);
    expect(find.text('Gate Intruder'), findsNothing);

    await tester.ensureVisible(find.byKey(const ValueKey('alerts_filter_unauthorised')));
    await tester.tap(find.byKey(const ValueKey('alerts_filter_unauthorised')));
    await tester.pumpAndSettle();
    expect(find.text('Student One (22IT001)'), findsNothing);
    expect(find.text('Unknown Person'), findsOneWidget);
    expect(find.text('Gate Intruder'), findsOneWidget);
  });
}
