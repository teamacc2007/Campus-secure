import 'package:flutter/material.dart';
import 'config/theme.dart';
import 'models/security_models.dart';
import 'screens/alerts_screen.dart';
import 'screens/identity_result_screen.dart';
import 'screens/level_one_home_screen.dart';
import 'screens/login_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/scan_screen.dart';
import 'screens/supervisor_assignments_screen.dart';
import 'screens/supervisor_home_screen.dart';
import 'screens/supervisor_records_screen.dart';
import 'screens/unauthorized_form_screen.dart';
import 'screens/unrecognized_result_screen.dart';
import 'services/api_service.dart';
import 'services/auth_session_service.dart';
import 'services/language_service.dart';
import 'widgets/app_button.dart';
import 'widgets/bottom_nav.dart';
import 'widgets/top_bar.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LanguageService.instance.init();
  await AuthSessionService.instance.loadStoredSession();
  runApp(const CampusSecureApp());
}

class CampusSecureApp extends StatelessWidget {
  final VerifyFaceHandler? testVerifyHandler;

  const CampusSecureApp({Key? key, this.testVerifyHandler}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Campus Secure - SRM Trichy',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: MainNavigator(testVerifyHandler: testVerifyHandler),
    );
  }
}

class MainNavigator extends StatefulWidget {
  final VerifyFaceHandler? testVerifyHandler;

  const MainNavigator({Key? key, this.testVerifyHandler}) : super(key: key);

  @override
  State<MainNavigator> createState() => _MainNavigatorState();
}

class _MainNavigatorState extends State<MainNavigator> {
  UserSession? _session;
  String activeScreen = 'login';
  String? _loginNotice;

  FaceVerificationOutcome? _currentOutcome;
  int _securityAlertCount = 0;
  int _supervisorAlertCount = 0;

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    final stored = AuthSessionService.instance.current ??
        await AuthSessionService.instance.loadStoredSession();
    if (!mounted) return;
    if (stored != null) {
      LanguageService.instance.setActiveRole(stored.role);
      setState(() {
        _session = stored;
        activeScreen = 'home';
      });
      if (stored.role == 'security') {
        _refreshSecurityAlertCount();
      } else if (stored.role == 'supervisor') {
        _refreshSupervisorAlertCount();
      }
      final refreshed = await AuthSessionService.instance.hydrateFromBackend();
      if (!mounted) return;
      if (refreshed == null) {
        LanguageService.instance.setActiveRole('');
        setState(() {
          _session = null;
          activeScreen = 'login';
          _loginNotice = AuthSessionService.instance.expiredNotice ??
              'Your session expired. Please sign in again.';
        });
      } else {
        setState(() => _session = refreshed);
      }
    }
  }

  Future<void> _refreshSecurityAlertCount() async {
    try {
      final results = await Future.wait([
        ApiService.getReports().then(
          (rows) => rows.map(SecurityReportModel.fromJson).toList(),
        ),
        ApiService.getAccessLogs(verificationStatus: 'Unauthorized', limit: 200).then(
          (rows) => rows
              .whereType<Map<String, dynamic>>()
              .map(AccessAlertItem.fromJson)
              .where((item) {
            final loc = item.locationBlock.trim().toLowerCase();
            return loc.contains('main gate') ||
                loc.contains('main entrance') ||
                loc.contains('gate 1');
          }).toList(),
        ),
      ]);
      final reports = results[0] as List<SecurityReportModel>;
      final logs = results[1] as List<AccessAlertItem>;
      final pendingReports = reports.where((r) => !r.isClosed).length;
      final pendingLogs = logs.where((l) => l.isPending).length;
      if (mounted) {
        setState(() => _securityAlertCount = pendingReports + pendingLogs);
      }
    } catch (_) {}
  }

  Future<void> _refreshSupervisorAlertCount() async {
    try {
      final results = await Future.wait([
        ApiService.getReports().then(
          (rows) => rows.map(SecurityReportModel.fromJson).toList(),
        ),
        ApiService.getAccessLogs(limit: 300).then(
          (rows) => rows
              .whereType<Map<String, dynamic>>()
              .map(AccessAlertItem.fromJson)
              .where((item) =>
                  item.verificationStatus == 'Unauthorized' ||
                  item.reviewStatus == 'Unauthorised' ||
                  item.reviewStatus == 'Pending Verification')
              .toList(),
        ),
      ]);
      final reports = results[0] as List<SecurityReportModel>;
      final logs = results[1] as List<AccessAlertItem>;
      final pendingReports = reports.where((r) => !r.isClosed).length;
      final pendingLogs = logs.where((l) => l.isPending).length;
      if (mounted) {
        setState(() => _supervisorAlertCount = pendingReports + pendingLogs);
      }
    } catch (_) {}
  }

  void _onLoginSuccess(UserSession session) {
    LanguageService.instance.setActiveRole(session.role);
    setState(() {
      _session = session;
      _loginNotice = null;
      activeScreen = 'home';
    });
    if (session.role == 'security') {
      _refreshSecurityAlertCount();
    } else if (session.role == 'supervisor') {
      _refreshSupervisorAlertCount();
    }
  }

  Future<void> _onLogout({String? notice}) async {
    await ApiService.logout();
    await AuthSessionService.instance.clearSession(notice: notice);
    LanguageService.instance.setActiveRole('');
    if (!mounted) return;
    setState(() {
      _session = null;
      _currentOutcome = null;
      _securityAlertCount = 0;
      _supervisorAlertCount = 0;
      _loginNotice = notice;
      activeScreen = 'login';
    });
  }

  String get _currentRole => _session?.role ?? 'security';
  String get _currentUsername => _session?.username ?? '';
  String get _currentFullName =>
      _session?.fullName ??
      (_currentRole == 'supervisor' ? 'Campus Supervisor' : 'Security Officer');

  bool get _isSupportedMobileRole =>
      _currentRole == 'security' || _currentRole == 'supervisor';

  Widget _buildWebOnlyPortalNotice() {
    return Scaffold(
      appBar: TopBar(
        title: 'Campus Secure Web Portal',
        subtitle: _currentRole.toUpperCase(),
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.desktop_windows_outlined, size: 52, color: AppColors.navy),
            const SizedBox(height: 16),
            const Text(
              'Use the Web Portal for this Role',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.text),
            ),
            const SizedBox(height: 8),
            const Text(
              'This native Android app is scoped exclusively to the Security Portal and Campus Supervisor Portal. All other portals run on the Campus Secure web application.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: AppColors.textMuted, height: 1.45),
            ),
            const SizedBox(height: 24),
            AppButton(
              text: 'Sign out',
              variant: ButtonVariant.danger,
              onPressed: () => _onLogout(),
              icon: const Icon(Icons.logout, size: 17, color: AppColors.redText),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildScreenContent() {
    if (activeScreen == 'login' || _session == null) {
      return LoginScreen(
        onLoginSuccess: _onLoginSuccess,
        noticeMessage: _loginNotice,
        onForgotPassword: () {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Please contact System Administrator at admin@srmtrichy.edu.in to reset credentials.',
              ),
            ),
          );
        },
      );
    }

    if (!_isSupportedMobileRole) {
      return _buildWebOnlyPortalNotice();
    }

    // Security Portal Navigation (Phase 2 preserved untouched)
    if (_currentRole == 'security') {
      switch (activeScreen) {
        case 'scan':
          return ScanScreen(
            role: 'security',
            session: _session,
            verifyHandler: widget.testVerifyHandler,
            onBack: () => setState(() => activeScreen = 'home'),
            onOutcome: (outcome) {
              setState(() {
                _currentOutcome = outcome;
                activeScreen = outcome.isAuthorized ? 'identity' : 'unrecognized';
              });
            },
          );
        case 'identity':
          if (_currentOutcome == null || _currentOutcome!.matchedPerson == null) {
            return LevelOneHomeScreen(
              role: 'security',
              fullName: _currentFullName,
              session: _session,
              alertCount: _securityAlertCount,
              onNavigate: (s) => setState(() => activeScreen = s),
            );
          }
          return IdentityResultScreen(
            outcome: _currentOutcome!,
            role: 'security',
            session: _session,
            onBack: () => setState(() {
              activeScreen = _currentOutcome!.verifiedViaRegister ? 'unrecognized' : 'scan';
            }),
            onScanNext: () => setState(() {
              _currentOutcome = null;
              activeScreen = 'scan';
            }),
            onReturnHome: () {
              _refreshSecurityAlertCount();
              setState(() {
                _currentOutcome = null;
                activeScreen = 'home';
              });
            },
            onSessionExpired: () => _onLogout(
              notice: 'Your session expired or was signed out. Please sign in again.',
            ),
          );
        case 'unrecognized':
          return UnrecognizedResultScreen(
            outcome: _currentOutcome ??
                const FaceVerificationOutcome(
                  isUnusableCapture: false,
                  isAuthorized: false,
                  verificationRequired: false,
                  similarityPct: 0,
                  message: 'Face not matched',
                  capturedImageDataUrl: '',
                ),
            role: 'security',
            session: _session,
            onRetryScan: () => setState(() {
              _currentOutcome = null;
              activeScreen = 'scan';
            }),
            onReturnHome: () {
              _refreshSecurityAlertCount();
              setState(() {
                _currentOutcome = null;
                activeScreen = 'home';
              });
            },
            onVerifiedViaRegister: (verifiedOutcome) {
              setState(() {
                _currentOutcome = verifiedOutcome;
                activeScreen = 'identity';
              });
            },
            onSessionExpired: () => _onLogout(
              notice: 'Your session expired or was signed out. Please sign in again.',
            ),
          );
        case 'alerts':
          return AlertsScreen(
            role: 'security',
            session: _session,
            onBack: () => setState(() => activeScreen = 'home'),
            onAlertsChanged: _refreshSecurityAlertCount,
          );
        case 'profile':
          return ProfileScreen(
            role: 'security',
            username: _currentUsername,
            fullName: _currentFullName,
            session: _session,
            onBack: () => setState(() => activeScreen = 'home'),
            onLogout: () => _onLogout(),
          );
        case 'home':
        default:
          return LevelOneHomeScreen(
            role: 'security',
            fullName: _currentFullName,
            session: _session,
            alertCount: _securityAlertCount,
            onNavigate: (s) => setState(() => activeScreen = s),
          );
      }
    }

    // Campus Supervisor Portal Navigation (Phase 3)
    switch (activeScreen) {
      case 'assignments':
        return SupervisorAssignmentsScreen(
          onBack: () => setState(() => activeScreen = 'home'),
        );
      case 'scan':
        return ScanScreen(
          role: 'supervisor',
          session: _session,
          verifyHandler: widget.testVerifyHandler,
          onBack: () => setState(() => activeScreen = 'home'),
          onOutcome: (outcome) {
            setState(() {
              _currentOutcome = outcome;
              if (outcome.isAuthorized) {
                activeScreen = 'identity';
              } else if (outcome.verificationRequired) {
                activeScreen = 'unrecognized';
              } else {
                activeScreen = 'unauthorised';
              }
            });
          },
        );
      case 'identity':
        if (_currentOutcome == null || _currentOutcome!.matchedPerson == null) {
          return SupervisorHomeScreen(
            fullName: _currentFullName,
            session: _session,
            alertCount: _supervisorAlertCount,
            onNavigate: (s) => setState(() => activeScreen = s),
          );
        }
        return IdentityResultScreen(
          outcome: _currentOutcome!,
          role: 'supervisor',
          session: _session,
          onBack: () => setState(() {
            activeScreen = _currentOutcome!.verifiedViaRegister ? 'unrecognized' : 'scan';
          }),
          onScanNext: () => setState(() {
            _currentOutcome = null;
            activeScreen = 'scan';
          }),
          onReturnHome: () {
            _refreshSupervisorAlertCount();
            setState(() {
              _currentOutcome = null;
              activeScreen = 'home';
            });
          },
          onSessionExpired: () => _onLogout(
            notice: 'Your session expired or was signed out. Please sign in again.',
          ),
        );
      case 'unrecognized':
        return UnrecognizedResultScreen(
          outcome: _currentOutcome ??
              const FaceVerificationOutcome(
                isUnusableCapture: false,
                isAuthorized: false,
                verificationRequired: false,
                similarityPct: 0,
                message: 'Face not matched',
                capturedImageDataUrl: '',
              ),
          role: 'supervisor',
          session: _session,
          onRetryScan: () => setState(() {
            _currentOutcome = null;
            activeScreen = 'scan';
          }),
          onReturnHome: () {
            _refreshSupervisorAlertCount();
            setState(() {
              _currentOutcome = null;
              activeScreen = 'home';
            });
          },
          onVerifiedViaRegister: (verifiedOutcome) {
            setState(() {
              _currentOutcome = verifiedOutcome;
              activeScreen = 'identity';
            });
          },
          onOpenUnauthorizedForm: () => setState(() => activeScreen = 'unauthorised'),
          onSessionExpired: () => _onLogout(
            notice: 'Your session expired or was signed out. Please sign in again.',
          ),
        );
      case 'unauthorised':
        return UnauthorizedFormScreen(
          role: 'supervisor',
          session: _session,
          capturedPhoto: _currentOutcome?.capturedImageDataUrl,
          logId: _currentOutcome?.logId,
          onBack: () => setState(() {
            if (_currentOutcome?.verificationRequired == true) {
              activeScreen = 'unrecognized';
            } else {
              activeScreen = 'scan';
            }
          }),
          onScanNext: () {
            _refreshSupervisorAlertCount();
            setState(() {
              _currentOutcome = null;
              activeScreen = 'scan';
            });
          },
          onSuccess: () {
            _refreshSupervisorAlertCount();
            setState(() {
              _currentOutcome = null;
              activeScreen = 'home';
            });
          },
        );
      case 'audit':
      case 'logs':
        return SupervisorRecordsScreen(
          session: _session,
          onBack: () => setState(() => activeScreen = 'home'),
        );
      case 'alerts':
        return AlertsScreen(
          role: 'supervisor',
          session: _session,
          onBack: () => setState(() => activeScreen = 'home'),
          onAlertsChanged: _refreshSupervisorAlertCount,
        );
      case 'profile':
        return ProfileScreen(
          role: 'supervisor',
          username: _currentUsername,
          fullName: _currentFullName,
          session: _session,
          onBack: () => setState(() => activeScreen = 'home'),
          onLogout: () => _onLogout(),
        );
      case 'home':
      default:
        return SupervisorHomeScreen(
          fullName: _currentFullName,
          session: _session,
          alertCount: _supervisorAlertCount,
          onNavigate: (s) => setState(() => activeScreen = s),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final showNav = activeScreen != 'login' &&
        activeScreen != 'profile' &&
        activeScreen != 'alerts' &&
        _session != null &&
        _isSupportedMobileRole;
    final badgeCount = _currentRole == 'supervisor'
        ? _supervisorAlertCount
        : (_currentRole == 'security' ? _securityAlertCount : 0);

    return ListenableBuilder(
      listenable: LanguageService.instance,
      builder: (context, _) {
        final isLogin = activeScreen == 'login' || _session == null;
        final content = _buildScreenContent();

        return Scaffold(
          backgroundColor: isLogin ? const Color(0xFF0D2F60) : const Color(0xFFE8EDF4),
          body: isLogin
              ? content
              : Center(
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 430),
                    decoration: const BoxDecoration(
                      color: AppColors.surface,
                      boxShadow: [
                        BoxShadow(
                          color: Color(0x24122746),
                          blurRadius: 45,
                          offset: Offset(0, 0),
                        ),
                      ],
                    ),
                    child: content,
                  ),
                ),
          bottomNavigationBar: showNav
              ? Center(
                  heightFactor: 1.0,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 430),
                    child: AppBottomNav(
                      role: _currentRole,
                      activeScreen: activeScreen,
                      alertCount: badgeCount,
                      onSelect: (screen) {
                        setState(() {
                          activeScreen = screen;
                        });
                      },
                    ),
                  ),
                )
              : null,
        );
      },
    );
  }
}
