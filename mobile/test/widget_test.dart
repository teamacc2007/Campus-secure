import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:campus_secure/main.dart';
import 'package:campus_secure/services/api_service.dart';

void main() {
  testWidgets('CampusSecureApp renders login portal and mobile portal selector', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const CampusSecureApp());
    await tester.pumpAndSettle();

    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Security Portal'), findsOneWidget);
    expect(find.text('Campus Supervisor'), findsOneWidget);
    expect(find.text('Sign in securely'), findsOneWidget);

    await tester.tap(find.text('Campus Supervisor'));
    await tester.pump();
    expect(find.text('Supervisor ID or 10-digit mobile'), findsOneWidget);
  });

  test('ApiService defaults to live HTTPS backend and clears stale URLs', () async {
    SharedPreferences.setMockInitialValues({
      'api_base_url': 'http://10.11.48.236:8000/api/v1',
    });
    final resolved = await ApiService.getBaseUrl();
    expect(resolved, 'https://campus-secure.vercel.app/api/v1');
  });
}
