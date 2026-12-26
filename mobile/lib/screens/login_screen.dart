import 'package:flutter/material.dart';
import '../config/theme.dart';
import '../services/api_service.dart';
import '../services/auth_session_service.dart';
import '../widgets/app_button.dart';

class LoginScreen extends StatefulWidget {
  final ValueChanged<UserSession> onLoginSuccess;
  final VoidCallback onForgotPassword;
  final String? noticeMessage;

  const LoginScreen({
    Key? key,
    required this.onLoginSuccess,
    required this.onForgotPassword,
    this.noticeMessage,
  }) : super(key: key);

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  String _selectedPortalHint = 'security';
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;
  String? _errorMessage;
  bool _obscurePassword = true;

  static const List<Map<String, dynamic>> _mobilePortals = [
    {
      'id': 'security',
      'title': 'Security Portal',
      'desc': 'Gate scan & incident log',
      'icon': Icons.shield_outlined,
    },
    {
      'id': 'supervisor',
      'title': 'Campus Supervisor',
      'desc': 'Alerts & guard oversight',
      'icon': Icons.analytics_outlined,
    },
  ];

  Future<void> _handleLogin() async {
    if (_isLoading) return;
    final username = _usernameController.text.trim();
    final password = _passwordController.text;
    if (username.isEmpty) {
      setState(() => _errorMessage = 'Please enter your Employee ID, username, or mobile number.');
      return;
    }
    if (password.isEmpty) {
      setState(() => _errorMessage = 'Please enter your password.');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final res = await ApiService.login(username, password);
      final session = UserSession.fromLoginResponse(res);
      await AuthSessionService.instance.saveSession(session);
      if (!mounted) return;
      widget.onLoginSuccess(session);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activeNotice = (_errorMessage != null && _errorMessage!.trim().isNotEmpty)
        ? _errorMessage
        : widget.noticeMessage;

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF0D2F60), Color(0xFF154589), Color(0xFFF5F7FB)],
            stops: [0.0, 0.29, 0.292],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 58,
                      height: 58,
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF05142C).withOpacity(0.35),
                            blurRadius: 18,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: ClipOval(
                        child: Image.asset(
                          'assets/images/srm-trichy-emblem.png',
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => const Icon(Icons.shield, color: AppColors.navy, size: 30),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'OFFICIAL INSTITUTION PORTAL',
                            style: TextStyle(
                              color: Color(0xFF5CE3A6),
                              fontSize: 8.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'SRM GROUP OF INSTITUTIONS',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.3,
                            ),
                          ),
                          Text(
                            'TRICHY · Campus Secure',
                            style: TextStyle(
                              color: Color(0xFFD0E2FC),
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF112644).withOpacity(0.12),
                        blurRadius: 36,
                        offset: const Offset(0, 14),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'OFFICIAL ACCESS',
                        style: TextStyle(
                          color: AppColors.blue,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Sign in',
                        style: TextStyle(
                          color: AppColors.text,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Mobile application for Security Personnel and Campus Supervisors',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 11.5,
                        ),
                      ),
                      const SizedBox(height: 14),

                      Row(
                        children: _mobilePortals.map((portal) {
                          final isSelected = _selectedPortalHint == portal['id'];
                          return Expanded(
                            child: Padding(
                              padding: EdgeInsets.only(
                                right: portal['id'] == 'security' ? 5 : 0,
                                left: portal['id'] == 'supervisor' ? 5 : 0,
                              ),
                              child: InkWell(
                                onTap: () {
                                  setState(() {
                                    _selectedPortalHint = portal['id'] as String;
                                    _errorMessage = null;
                                  });
                                },
                                borderRadius: BorderRadius.circular(14),
                                child: Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: isSelected ? const Color(0xFFF0F6FF) : Colors.white,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: isSelected ? const Color(0xFF7DA8EE) : AppColors.line,
                                      width: isSelected ? 1.5 : 1.0,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Icon(
                                        portal['icon'] as IconData,
                                        size: 18,
                                        color: isSelected ? AppColors.blue : AppColors.textMuted,
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        portal['title'] as String,
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.text,
                                        ),
                                      ),
                                      Text(
                                        portal['desc'] as String,
                                        style: const TextStyle(
                                          fontSize: 9.5,
                                          color: AppColors.textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 16),

                      const Text(
                        'Employee ID / Mobile Number',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF45546B)),
                      ),
                      const SizedBox(height: 5),
                      TextField(
                        key: const ValueKey('login_username_input'),
                        controller: _usernameController,
                        textInputAction: TextInputAction.next,
                        style: const TextStyle(fontSize: 13),
                        decoration: InputDecoration(
                          hintText: _selectedPortalHint == 'supervisor'
                              ? 'Supervisor ID or 10-digit mobile'
                              : 'Security ID or 10-digit mobile',
                          hintStyle: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(11),
                            borderSide: const BorderSide(color: Color(0xFFDBE2EB)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(11),
                            borderSide: const BorderSide(color: Color(0xFF6D9AE8), width: 1.5),
                          ),
                          filled: true,
                          fillColor: const Color(0xFFFBFCFE),
                        ),
                      ),
                      const SizedBox(height: 12),

                      const Text(
                        'Password',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF45546B)),
                      ),
                      const SizedBox(height: 5),
                      TextField(
                        key: const ValueKey('login_password_input'),
                        controller: _passwordController,
                        obscureText: _obscurePassword,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _handleLogin(),
                        style: const TextStyle(fontSize: 13),
                        decoration: InputDecoration(
                          hintText: 'Enter password',
                          hintStyle: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(11),
                            borderSide: const BorderSide(color: Color(0xFFDBE2EB)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(11),
                            borderSide: const BorderSide(color: Color(0xFF6D9AE8), width: 1.5),
                          ),
                          filled: true,
                          fillColor: const Color(0xFFFBFCFE),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscurePassword ? Icons.visibility_off : Icons.visibility,
                              size: 18,
                              color: const Color(0xFF728198),
                            ),
                            onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),

                      if (activeNotice != null && activeNotice.trim().isNotEmpty) ...[
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.redBg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFF0C7CA)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.warning_amber_rounded, color: AppColors.redText, size: 16),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  activeNotice,
                                  style: const TextStyle(
                                    color: AppColors.redText,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],

                      AppButton(
                        key: const ValueKey('login_submit_btn'),
                        text: 'Sign in securely',
                        onPressed: _handleLogin,
                        isLoading: _isLoading,
                        icon: const Icon(Icons.lock_outline, size: 16, color: Colors.white),
                      ),
                      const SizedBox(height: 12),

                      Center(
                        child: TextButton(
                          onPressed: widget.onForgotPassword,
                          child: const Text(
                            'Forgot password? Contact Administrator',
                            style: TextStyle(
                              color: AppColors.blue,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
