import 'package:flutter/material.dart';
import '../config/theme.dart';
import '../l10n/app_strings.dart';
import '../widgets/top_bar.dart';
import '../widgets/app_button.dart';
import '../widgets/status_badge.dart';

class ProfileScreen extends StatelessWidget {
  final String role;
  final String username;
  final String fullName;
  final VoidCallback onBack;
  final VoidCallback onLogout;

  const ProfileScreen({
    Key? key,
    required this.role,
    required this.username,
    required this.fullName,
    required this.onBack,
    required this.onLogout,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: TopBar(
        title: AppStrings.tr('USER PROFILE', 'பயனர் சுயவிவரம்'),
        subtitle: AppStrings.tr('Security Credentials & Access Scope', 'பாதுகாப்பு சான்றுகள் & அணுகல் வரம்பு'),
        onBack: onBack,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
        child: Column(
          children: [
            // Avatar & Name Card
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
                    child: Center(
                      child: Text(
                        fullName.isNotEmpty ? fullName[0] : 'U',
                        style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    fullName,
                    style: const TextStyle(color: AppColors.text, fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    AppStrings.translateRole(role),
                    style: const TextStyle(color: AppColors.blue, fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  StatusBadge(
                    tone: StatusTone.green,
                    label: AppStrings.tr('ACTIVE SESSION', 'செயலில் உள்ள அமர்வு'),
                  ),
                  const SizedBox(height: 16),
                  const Divider(color: AppColors.line),
                  const SizedBox(height: 12),

                  _infoRow(AppStrings.tr('Username', 'பயனர் பெயர்'), username),
                  const SizedBox(height: 8),
                  _infoRow(
                    AppStrings.tr('Institution', 'நிறுவனம்'),
                    AppStrings.tr(
                      'SRM GROUP OF INSTITUTION TRICHY',
                      'எஸ்.ஆர்.எம் கல்வி நிறுவனக் குழுமம், திருச்சி',
                    ),
                  ),
                  const SizedBox(height: 8),
                  _infoRow(AppStrings.tr('Campus Code', 'வளாகக் குறியீடு'), 'SRM-TRICHY-01'),
                  const SizedBox(height: 8),
                  _infoRow(
                    AppStrings.tr('Access Zone', 'அணுகல் மண்டலம்'),
                    AppStrings.tr('Main Campus & Hospital Gates', 'முதன்மை வளாகம் & மருத்துவமனை வாயில்கள்'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Logout Button
            AppButton(
              text: AppStrings.tr('Sign Out of Portal', 'தளத்திலிருந்து வெளியேறு'),
              variant: ButtonVariant.danger,
              onPressed: onLogout,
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
        Text(label, style: const TextStyle(color: AppColors.textMuted, fontSize: 11)),
        Text(value, style: const TextStyle(color: AppColors.text, fontSize: 11, fontWeight: FontWeight.w700)),
      ],
    );
  }
}
