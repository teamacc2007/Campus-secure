import 'package:flutter/material.dart';
import '../config/theme.dart';
import '../l10n/app_strings.dart';
import '../services/auth_session_service.dart';
import '../widgets/status_badge.dart';
import '../widgets/top_bar.dart';

class LevelOneHomeScreen extends StatelessWidget {
  final String role;
  final String fullName;
  final UserSession? session;
  final Function(String screen) onNavigate;
  final int alertCount;

  const LevelOneHomeScreen({
    Key? key,
    required this.role,
    required this.fullName,
    this.session,
    required this.onNavigate,
    this.alertCount = 0,
  }) : super(key: key);

  String _getPortalSubtitle() {
    if (role == 'staff') {
      return AppStrings.tr('Staff Portal', 'பணியாளர் தளம்');
    }
    return AppStrings.tr('Security Portal', 'பாதுகாப்பு தளம்');
  }

  String _getScopeText() {
    final inst = session?.institutionName.trim().isNotEmpty == true
        ? session!.institutionName
        : kDefaultInstitution;
    if (role == 'staff') {
      return 'Block A · $inst';
    }
    final gate = (session?.workLocation ?? '').trim().isNotEmpty
        ? session!.workLocation!.trim()
        : 'Main Gate';
    return AppStrings.tr('$gate · $inst', '${AppStrings.translateGate(gate)} · $inst');
  }

  String _initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((e) => e.isNotEmpty)
        .map((e) => e[0].toUpperCase())
        .toList();
    if (parts.isNotEmpty) return parts.take(2).join();
    return 'SG';
  }

  @override
  Widget build(BuildContext context) {
    final displayName = (session?.fullName ?? '').trim().isNotEmpty
        ? session!.fullName.trim()
        : (fullName.trim().isNotEmpty ? fullName.trim() : 'Security Officer');

    return Scaffold(
      appBar: TopBar(
        title: 'Campus Secure',
        subtitle: _getPortalSubtitle(),
        action: StatusBadge(
          tone: StatusTone.green,
          label: AppStrings.tr('On duty', 'பணியில்'),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Profile header matching React ProfileHead
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.line),
              ),
              child: Row(
                children: [
                  InkWell(
                    key: const ValueKey('security_profile_avatar_btn'),
                    onTap: () => onNavigate('profile'),
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF2D72E6), Color(0xFF153C72)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        _initials(displayName),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: InkWell(
                      onTap: () => onNavigate('profile'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.text,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              const Icon(Icons.location_on_outlined, size: 12, color: AppColors.textMuted),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  _getScopeText(),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF3F6FA),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.line),
                        ),
                        child: IconButton(
                          key: const ValueKey('security_header_alerts_btn'),
                          padding: EdgeInsets.zero,
                          tooltip: AppStrings.tr('Alerts', 'எச்சரிக்கைகள்'),
                          icon: const Icon(Icons.notifications_none, color: AppColors.navy, size: 20),
                          onPressed: () => onNavigate('alerts'),
                        ),
                      ),
                      if (alertCount > 0)
                        Positioned(
                          top: -4,
                          right: -4,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: AppColors.red,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              alertCount > 99 ? '99+' : '$alertCount',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),

            Text(
              AppStrings.tr('Verify a person', 'நபரைச் சரிபார்க்கவும்'),
              style: const TextStyle(
                color: AppColors.text,
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 10),

            // Primary Scan Action matching React LevelOneHome
            InkWell(
              key: const ValueKey('security_scan_person_btn'),
              onTap: () => onNavigate('scan'),
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF2A6EE6), Color(0xFF174CA9)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.blue.withOpacity(0.24),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.16),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(Icons.qr_code_scanner, color: Colors.white, size: 28),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppStrings.tr('Scan person', 'நபரை ஸ்கேன் செய்'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            AppStrings.tr(
                              'Capture face and verify campus identity',
                              'முகத்தைப் பதிவு செய்து வளாக அடையாளத்தைச் சரிபார்க்கவும்',
                            ),
                            style: const TextStyle(
                              color: Color(0xFFCADCF8),
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right, color: Colors.white),
                  ],
                ),
              ),
            ),

            if (role == 'staff') ...[
              const SizedBox(height: 20),
              const Text(
                'Assigned operations',
                style: TextStyle(color: AppColors.text, fontSize: 14, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              _staffOpCard(
                title: 'Entries log',
                subtitle: 'View only records within your assigned scope',
                icon: Icons.access_time,
                onTap: () => onNavigate('logs'),
              ),
              const SizedBox(height: 10),
              _staffOpCard(
                title: 'Security alerts',
                subtitle: 'Review and raise relevant alerts',
                icon: Icons.warning_amber_rounded,
                onTap: () => onNavigate('alerts'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _staffOpCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.line),
        ),
        child: Row(
          children: [
            Icon(icon, color: AppColors.blue),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                  Text(subtitle, style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}
