import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:campus_secure/models/security_models.dart';
import 'package:campus_secure/screens/alerts_screen.dart';
import 'package:campus_secure/screens/identity_result_screen.dart';
import 'package:campus_secure/screens/supervisor_assignments_screen.dart';
import 'package:campus_secure/screens/supervisor_home_screen.dart';
import 'package:campus_secure/screens/supervisor_records_screen.dart';
import 'package:campus_secure/screens/unauthorized_form_screen.dart';
import 'package:campus_secure/services/auth_session_service.dart';
import 'package:campus_secure/services/language_service.dart';
import 'package:campus_secure/widgets/bottom_nav.dart';

void main() {
  const supSession = UserSession(
    role: 'supervisor',
    username: 'sup_rajesh',
    fullName: 'M. Rajesh',
    phoneNumber: '9876501234',
    institutionName: 'Faculty of Engineering and Technology',
    workLocation: 'Main Campus',
    token: 'sup-tok',
    timestamp: 1000,
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    LanguageService.instance.setActiveRole('supervisor');
    await LanguageService.instance.setLanguage(AppLanguage.english);
  });

  testWidgets('Supervisor bottom nav renders 5 tabs and home displays real API counts',
      (WidgetTester tester) async {
    final navigated = <String>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SupervisorHomeScreen(
            fullName: 'M. Rajesh',
            session: supSession,
            alertCount: 2,
            onNavigate: navigated.add,
            guardsLoader: () async => const [
              AssignedGuardModel(
                id: 1,
                guardCode: 'SG-01',
                name: 'G. Selvam',
                phone: '9876543210',
                institution: 'Faculty of Engineering and Technology',
                currentGate: 'Main Gate',
                shiftName: 'Morning',
                shiftStart: '08:00 AM',
                shiftEnd: '04:00 PM',
                status: 'On Duty',
                isActive: true,
              ),
              AssignedGuardModel(
                id: 2,
                guardCode: 'SG-02',
                name: 'P. Kumar',
                phone: '9876543211',
                institution: 'Faculty of Engineering and Technology',
                currentGate: 'Block A',
                shiftName: 'Evening',
                shiftStart: '04:00 PM',
                shiftEnd: '12:00 AM',
                status: 'Off Duty',
                isActive: false,
              ),
            ],
            reportsLoader: () async => const [
              SecurityReportModel(
                id: 1,
                reportId: 'RPT-1',
                classification: 'AUTHORISED',
                personName: 'Student A',
                mobileNumber: '9876543210',
                locationBlock: 'Main Gate',
                securityComments: 'Misbehave note',
                reportedByName: 'G. Selvam',
                reportedByRole: 'security',
                status: 'PENDING REVIEW',
                createdAt: '2026-12-26T09:00:00Z',
              ),
            ],
            logsLoader: () async => const [
              AccessAlertItem(
                id: 9,
                recordIdentifier: 'SEC-9',
                personType: 'Unauthorized',
                name: 'Unknown Visitor',
                identifierValue: 'UNREC-FACE',
                locationBlock: 'Main Gate',
                guardName: 'G. Selvam',
                verificationStatus: 'Unauthorized',
                reviewStatus: 'Pending Verification',
                flagReason: 'No match',
                timestamp: '2026-12-26T08:00:00Z',
              ),
            ],
          ),
          bottomNavigationBar: AppBottomNav(
            role: 'supervisor',
            activeScreen: 'home',
            alertCount: 2,
            onSelect: navigated.add,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Overview'), findsOneWidget);
    expect(find.text('Security'), findsOneWidget);
    expect(find.text('Scan'), findsOneWidget);
    expect(find.text('Records'), findsOneWidget);
    expect(find.text('Alerts'), findsOneWidget);

    expect(find.text('1 / 2'), findsOneWidget);
    expect(find.text('G. Selvam'), findsOneWidget);
    expect(find.text('Main Gate'), findsOneWidget);

    await tester.tap(find.text('Security'));
    await tester.tap(find.text('Scan'));
    await tester.tap(find.text('Records'));
    await tester.tap(find.text('Alerts'));
    await tester.pump();

    expect(navigated, containsAll(['assignments', 'scan', 'audit', 'alerts']));
  });

  testWidgets('SupervisorHomeScreen displays error and retry button on API failure',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SupervisorHomeScreen(
          fullName: 'M. Rajesh',
          session: supSession,
          onNavigate: (_) {},
          guardsLoader: () async => throw Exception('Network error'),
          reportsLoader: () async => const [],
          logsLoader: () async => const [],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Network error'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('SupervisorAssignmentsScreen is read-only without reassign buttons',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SupervisorAssignmentsScreen(
          onBack: () {},
          guardsLoader: () async => const [
            AssignedGuardModel(
              id: 1,
              guardCode: 'SG-101',
              name: 'G. Selvam',
              phone: '9876543210',
              institution: 'Faculty of Engineering and Technology',
              currentGate: 'Gate 1 Main Entrance',
              shiftName: 'Morning',
              shiftStart: '08:00 AM',
              shiftEnd: '04:00 PM',
              status: 'On Duty',
              isActive: true,
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('READ ONLY'), findsOneWidget);
    expect(find.text('G. Selvam'), findsOneWidget);
    expect(find.text('Gate 1 Main Entrance'), findsOneWidget);
    expect(find.text('Reassign'), findsNothing);
  });

  testWidgets('Supervisor IdentityResultScreen submits ActionReportModal to action-report flow',
      (WidgetTester tester) async {
    Map<String, dynamic>? capturedPayload;
    final outcome = const FaceVerificationOutcome(
      isUnusableCapture: false,
      isAuthorized: true,
      verificationRequired: false,
      similarityPct: 93,
      message: 'Matched Vikram R (93%)',
      capturedImageDataUrl: '',
      matchedPerson: MatchedIdentity(
        personType: 'student',
        identifier: '22IT010',
        name: 'Vikram R',
        initials: 'VR',
        department: 'Information Technology',
        yearRoman: 'III',
        institute: 'Faculty of Engineering and Technology',
        similarityPct: 93,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: IdentityResultScreen(
          outcome: outcome,
          role: 'supervisor',
          session: supSession,
          onBack: () {},
          onScanNext: () {},
          onReturnHome: () {},
          studentLoader: (_) async => null,
          actionReportSubmitter: (payload) async {
            capturedPayload = payload;
            return const SecurityReportModel(
              id: 5,
              reportId: 'RPT-ACT-5',
              classification: 'AUTHORISED',
              personName: 'Vikram R',
              mobileNumber: 'Not provided',
              registerNumber: '22IT010',
              locationBlock: 'Main Campus',
              securityComments: 'Direct report',
              reportedByName: 'M. Rajesh',
              reportedByRole: 'supervisor',
              status: 'ACTION TAKEN',
              supervisorComments: 'Issued warning at block entrance',
              createdAt: '2026-12-26T11:00:00Z',
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const ValueKey('identity_misbehave_btn')));
    await tester.tap(find.byKey(const ValueKey('identity_misbehave_btn')));
    await tester.pumpAndSettle();

    expect(find.text('Campus Supervisor Misbehave Record'), findsOneWidget);

    await tester.enterText(
      find.byType(TextField).last,
      'Issued warning at block entrance',
    );
    await tester.ensureVisible(find.byKey(const ValueKey('action_report_confirm_btn')));
    await tester.tap(find.byKey(const ValueKey('action_report_confirm_btn')));
    await tester.pumpAndSettle();

    expect(capturedPayload?['action_taken'], 'Issued warning at block entrance');
    expect(capturedPayload?['classification'], 'AUTHORISED');
    expect(find.text('CSO & MANAGER NOTIFIED'), findsOneWidget);
    expect(find.text('RPT-ACT-5'), findsOneWidget);
  });

  testWidgets('Supervisor UnauthorizedFormScreen submits and renders success confirmation',
      (WidgetTester tester) async {
    bool submitCalled = false;

    await tester.pumpWidget(
      MaterialApp(
        home: UnauthorizedFormScreen(
          role: 'supervisor',
          session: supSession,
          onBack: () {},
          onSuccess: () {},
          customSubmitter: ({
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
            submitCalled = true;
            return {'record_identifier': 'SEC-SUP-1'};
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const ValueKey('unauthorized_form_submit_btn')));
    await tester.tap(find.byKey(const ValueKey('unauthorized_form_submit_btn')));
    await tester.pumpAndSettle();

    expect(submitCalled, isTrue);
    expect(find.text('Unauthorized event recorded'), findsWidgets);
  });

  testWidgets('Supervisor AlertsScreen supports Unauthorized verification, Maintenance, and Escalate actions',
      (WidgetTester tester) async {
    String? reviewedActionType;
    String? escalatedReportId;

    await tester.pumpWidget(
      MaterialApp(
        home: AlertsScreen(
          role: 'supervisor',
          session: supSession,
          onBack: () {},
          reportsLoader: () async => const [
            SecurityReportModel(
              id: 20,
              reportId: 'RPT-SUP-20',
              classification: 'AUTHORISED',
              personName: 'Student Misbehave',
              mobileNumber: '9876543210',
              registerNumber: '22CS001',
              locationBlock: 'Main Gate',
              securityComments: 'Misbehave test',
              reportedByName: 'G. Selvam',
              reportedByRole: 'security',
              status: 'PENDING REVIEW',
              createdAt: '2026-12-26T10:30:00Z',
            ),
          ],
          accessAlertsLoader: () async => const [
            AccessAlertItem(
              id: 30,
              recordIdentifier: 'SEC-UNAUTH-30',
              personType: 'Unauthorized',
              name: 'External Visitor',
              identifierValue: 'UNREC-FACE',
              locationBlock: 'Block A',
              guardName: 'G. Selvam',
              verificationStatus: 'Unauthorized',
              reviewStatus: 'Pending Verification',
              flagReason: 'No valid ID card',
              timestamp: '2026-12-26T09:30:00Z',
            ),
          ],
          reviewSubmitter: (logId, actionType, reason, extraFields) async {
            reviewedActionType = actionType;
            return {
              'id': 30,
              'record_identifier': 'SEC-UNAUTH-30',
              'person_type': 'Unauthorized',
              'name': extraFields['full_name'] ?? 'External Visitor',
              'identifier_value': 'UNREC-FACE',
              'location_block': 'Block A',
              'guard_name': 'G. Selvam',
              'verification_status': 'Unauthorized',
              'review_status': 'Unauthorised',
              'flag_reason': 'No valid ID card',
              'timestamp': '2026-12-26T09:30:00Z',
              'review_actions': [
                {
                  'type': 'Unauthorised',
                  'actor': 'M. Rajesh',
                  'actorNumber': 'SUP-01',
                  'actor_role': 'supervisor',
                  'timestamp': '26/12/2026 12:00:00',
                  'reason': reason,
                  'full_name': extraFields['full_name'],
                }
              ],
            };
          },
          escalateHandler: (reportId, comments, _, __) async {
            escalatedReportId = reportId;
            return const SecurityReportModel(
              id: 20,
              reportId: 'RPT-SUP-20',
              classification: 'AUTHORISED',
              personName: 'Student Misbehave',
              mobileNumber: '9876543210',
              registerNumber: '22CS001',
              locationBlock: 'Main Gate',
              securityComments: 'Misbehave test',
              reportedByName: 'G. Selvam',
              reportedByRole: 'security',
              status: 'ESCALATED TO CSO',
              supervisorComments: 'Escalated to CSO for review',
              createdAt: '2026-12-26T10:30:00Z',
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Student Misbehave (22CS001)'), findsOneWidget);
    expect(find.text('External Visitor'), findsOneWidget);

    // 1. Test Report Maintenance & Escalate buttons
    await tester.tap(find.text('Student Misbehave (22CS001)'));
    await tester.pumpAndSettle();
    await tester.dragUntilVisible(
      find.byKey(const ValueKey('report_escalate_btn')),
      find.byType(ListView).last,
      const Offset(0, -150),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('report_maintenance_btn')), findsOneWidget);
    expect(find.byKey(const ValueKey('report_escalate_btn')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('report_escalate_btn')));
    await tester.pumpAndSettle();
    await tester.dragUntilVisible(
      find.byKey(const ValueKey('report_action_submit_btn')),
      find.byType(ListView).last,
      const Offset(0, -150),
    );
    await tester.enterText(find.byType(TextField).last, 'Escalated to CSO for review');
    await tester.ensureVisible(find.byKey(const ValueKey('report_action_submit_btn')));
    await tester.tap(find.byKey(const ValueKey('report_action_submit_btn')));
    await tester.pumpAndSettle();
    expect(escalatedReportId, 'RPT-SUP-20');

    // Close report detail sheet
    await tester.tap(find.byIcon(Icons.close).first);
    await tester.pumpAndSettle();

    // 2. Test Unauthorized Alert Verification dialog
    await tester.tap(find.text('External Visitor'));
    await tester.pumpAndSettle();
    await tester.dragUntilVisible(
      find.byKey(const ValueKey('supervisor_alert_unauthorized_btn')),
      find.byType(ListView).last,
      const Offset(0, -150),
    );
    await tester.tap(find.byKey(const ValueKey('supervisor_alert_unauthorized_btn')));
    await tester.pumpAndSettle();

    expect(find.text('Mark as unauthorized?'), findsOneWidget);
    final fields = find.byType(TextField);
    await tester.ensureVisible(fields.at(0));
    await tester.enterText(fields.at(0), 'Ramesh V');
    await tester.ensureVisible(fields.at(1));
    await tester.enterText(fields.at(1), '12 Anna Nagar, Trichy');
    await tester.ensureVisible(fields.at(2));
    await tester.enterText(fields.at(2), '9876543210');
    await tester.ensureVisible(fields.at(3));
    await tester.enterText(fields.at(3), 'Visitor inquiry');
    await tester.ensureVisible(fields.at(4));
    await tester.enterText(fields.at(4), 'Escorted out of campus');

    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();

    final confirmBtn = find.byKey(const ValueKey('verify_unauth_confirm_btn'));
    await tester.drag(find.byType(SingleChildScrollView).last, const Offset(0, -1000));
    await tester.pumpAndSettle();
    await tester.tap(confirmBtn);
    await tester.pumpAndSettle();

    expect(reviewedActionType, 'Unauthorised');
  });

  testWidgets('SupervisorRecordsScreen filters incidents and displays Worklog API counts',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SupervisorRecordsScreen(
          session: supSession,
          onBack: () {},
          reportsLoader: () async => const [
            SecurityReportModel(
              id: 1,
              reportId: 'RPT-101',
              classification: 'AUTHORISED',
              personName: 'Student X',
              mobileNumber: '9988776655',
              registerNumber: '22IT099',
              locationBlock: 'Main Gate',
              securityComments: 'Late entry issue',
              reportedByName: 'G. Selvam',
              reportedByRole: 'security',
              status: 'PENDING REVIEW',
              createdAt: '2026-12-26T10:00:00Z',
            ),
          ],
          accessLogsLoader: () async => const [
            AccessAlertItem(
              id: 2,
              recordIdentifier: 'SEC-202',
              personType: 'Unauthorized',
              name: 'Visitor Y',
              identifierValue: 'UNREC-FACE',
              locationBlock: 'Library',
              guardName: 'G. Selvam',
              verificationStatus: 'Unauthorized',
              reviewStatus: 'Pending Verification',
              flagReason: 'Unrecognized face',
              timestamp: '2026-12-26T09:00:00Z',
            ),
          ],
          worklogLoader: () async => const [
            WorklogScanSummaryModel(
              officerName: 'G. Selvam',
              authorized: 14,
              unauthorized: 3,
              misbehaviors: 1,
              scans: 18,
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Student X'), findsOneWidget);
    expect(find.text('Visitor Y'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('records_filter_misbehave')));
    await tester.tap(find.byKey(const ValueKey('records_filter_misbehave')));
    await tester.pumpAndSettle();
    expect(find.text('Student X'), findsOneWidget);
    expect(find.text('Visitor Y'), findsNothing);

    await tester.ensureVisible(find.byKey(const ValueKey('records_tab_worklog')));
    await tester.tap(find.byKey(const ValueKey('records_tab_worklog')));
    await tester.pumpAndSettle();
    expect(find.text('G. Selvam'), findsOneWidget);
    expect(find.text('18 Scans'), findsOneWidget);
  });
}
