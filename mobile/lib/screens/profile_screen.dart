import 'package:flutter/material.dart';
import '../config/theme.dart';
import '../l10n/app_strings.dart';
import '../services/auth_session_service.dart';
import '../widgets/app_button.dart';
import '../widgets/status_badge.dart';
import '../widgets/top_bar.dart';

class ProfileScreen extends StatefulWidget {
  final String role;
  final String username;
  final String fullName;
  final UserSession? session;
  final VoidCallback onBack;
  final Future<void> Function() onLogout;

  const ProfileScreen({
    Key? key,
    required this.role,
    required this.username,
    required this.fullName,
    this.session,
    required this.onBack,
    required this.onLogout,
  }) : super(key: key);

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _loggingOut = false;

  Future<void> _handleLogout() async {
    if (_loggingOut) return;
    setState(() => _loggingOut = true);
    try {
      await widget.onLogout();
    } finally {
      if (mounted) {
        setState(() => _loggingOut = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final displayName = (widget.session?.fullName ?? '').trim().isNotEmpty
        ? widget.session!.fullName.trim()
        : widget.fullName;
    final phone = (widget.session?.phoneNumber ?? '').trim();
    final inst = widget.session?.institutionName ?? kDefaultInstitution;
    final scope = widget.session?.effectiveLocation ??
        (widget.role == 'supervisor' ? 'Main Campus' : 'Main Gate');
    final initials = widget.session?.initials ??
        (displayName.isNotEmpty ? displayName[0].toUpperCase() : 'U');
    final hideEmail = widget.role == 'security' || widget.role == 'supervisor';

    return Scaffold(
      appBar: TopBar(
        title: AppStrings.tr('Profile', 'சுயவிவரம்'),
        subtitle: AppStrings.tr('Account & access tools', 'கணக்கு & அணுகல் கருவிகள்'),
        onBack: widget.onBack,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.line),
              ),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF3F6FA),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Image.asset(
                      'assets/images/srm-trichy-emblem.png',
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => const Icon(Icons.shield, color: AppColors.navy),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppStrings.tr('AFFILIATED INSTITUTION', 'இணைக்கப்பட்ட நிறுவனம்'),
                          style: const TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            color: AppColors.blue,
                            letterSpacing: 0.6,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          AppStrings.tr('SRM GROUP OF INSTITUTIONS', 'எஸ்.ஆர்.எம் கல்வி நிறுவனக் குழுமம்'),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: AppColors.text,
                          ),
                        ),
                        Text(
                          AppStrings.tr('TRICHY', 'திருச்சி'),
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.line),
              ),
              child: Column(
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF2D72E6), Color(0xFF153C72)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(22),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      initials,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    displayName,
                    style: const TextStyle(
                      color: AppColors.text,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    AppStrings.translateRole(widget.role),
                    style: const TextStyle(
                      color: AppColors.blue,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  StatusBadge(
                    tone: StatusTone.green,
                    label: AppStrings.tr('Active session', 'செயலில் உள்ள அமர்வு'),
                  ),
                  const SizedBox(height: 16),
                  const Divider(color: AppColors.line),
                  const SizedBox(height: 10),
                  _infoRow(AppStrings.tr('Username', 'பயனர் பெயர்'), widget.username),
                  if (!hideEmail && (widget.session?.email ?? '').trim().isNotEmpty) ...[
                    const SizedBox(height: 8),
                    _infoRow(AppStrings.tr('Mail ID', 'மின்னஞ்சல்'), widget.session!.email!),
                  ],
                  if (phone.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    _infoRow(AppStrings.tr('Phone Number', 'தொலைபேசி எண்'), phone),
                  ],
                  const SizedBox(height: 8),
                  _infoRow(AppStrings.tr('Institution', 'நிறுவனம்'), inst),
                  const SizedBox(height: 8),
                  _infoRow(AppStrings.tr('Assigned Scope', 'ஒதுக்கப்பட்ட பகுதி'), scope),
                ],
              ),
            ),
            const SizedBox(height: 22),

            AppButton(
              text: _loggingOut
                  ? AppStrings.tr('Logging out...', 'வெளியேறுகிறது...')
                  : AppStrings.tr('Log out', 'வெளியேறு'),
              variant: ButtonVariant.danger,
              isLoading: _loggingOut,
              onPressed: _handleLogout,
              icon: const Icon(Icons.logout, size: 16, color: AppColors.redText),
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(color: AppColors.textMuted, fontSize: 11.5)),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: const TextStyle(
              color: AppColors.text,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}
