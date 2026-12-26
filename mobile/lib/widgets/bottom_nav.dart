import 'package:flutter/material.dart';
import '../config/theme.dart';
import '../l10n/app_strings.dart';
import '../services/language_service.dart';

class BottomNavItem {
  final String id;
  final String label;
  final IconData icon;
  final int badgeCount;

  const BottomNavItem({
    required this.id,
    required this.label,
    required this.icon,
    this.badgeCount = 0,
  });
}

class AppBottomNav extends StatelessWidget {
  final String role;
  final String activeScreen;
  final Function(String) onSelect;
  final int alertCount;

  const AppBottomNav({
    Key? key,
    required this.role,
    required this.activeScreen,
    required this.onSelect,
    this.alertCount = 0,
  }) : super(key: key);

  List<BottomNavItem> _getMenuItems() {
    switch (role) {
      case 'security':
        return [
          const BottomNavItem(id: 'home', label: 'Overview', icon: Icons.shield_outlined),
          const BottomNavItem(id: 'scan', label: 'Scan', icon: Icons.center_focus_strong_outlined),
          BottomNavItem(
            id: 'alerts',
            label: 'Alerts',
            icon: Icons.notifications_none,
            badgeCount: alertCount,
          ),
        ];
      case 'staff':
        return const [
          BottomNavItem(id: 'home', label: 'Faculty', icon: Icons.badge_outlined),
          BottomNavItem(id: 'scan', label: 'Verify', icon: Icons.qr_code_scanner),
          BottomNavItem(id: 'logs', label: 'Activity', icon: Icons.history),
          BottomNavItem(id: 'profile', label: 'Profile', icon: Icons.person_outline),
        ];
      case 'supervisor':
        return [
          const BottomNavItem(id: 'home', label: 'Overview', icon: Icons.shield_outlined),
          const BottomNavItem(id: 'assignments', label: 'Security', icon: Icons.people_outline),
          const BottomNavItem(id: 'scan', label: 'Scan', icon: Icons.center_focus_strong_outlined),
          const BottomNavItem(id: 'audit', label: 'Records', icon: Icons.receipt_long_outlined),
          BottomNavItem(
            id: 'alerts',
            label: 'Alerts',
            icon: Icons.notifications_none,
            badgeCount: alertCount,
          ),
        ];
      case 'access':
      case 'access-supervisor':
        return const [
          BottomNavItem(id: 'visitor-pass', label: 'Passes', icon: Icons.confirmation_number_outlined),
          BottomNavItem(id: 'pass-records', label: 'Records', icon: Icons.receipt_long_outlined),
          BottomNavItem(id: 'access-notifications', label: 'Alerts', icon: Icons.notifications_none),
          BottomNavItem(id: 'profile', label: 'Profile', icon: Icons.person_outline),
        ];
      default:
        return const [
          BottomNavItem(id: 'home', label: 'Overview', icon: Icons.home_outlined),
          BottomNavItem(id: 'profile', label: 'Profile', icon: Icons.person_outline),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: LanguageService.instance,
      builder: (context, _) {
        final items = _getMenuItems();

        return Container(
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.98),
            border: const Border(top: BorderSide(color: AppColors.line, width: 1)),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0F172A).withOpacity(0.06),
                blurRadius: 20,
                offset: const Offset(0, -6),
              ),
            ],
          ),
          child: SafeArea(
            top: false,
            child: Container(
              height: 70,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: items.map((item) {
                  final isActive = activeScreen == item.id;
                  final color = isActive ? AppColors.blue : const Color(0xFF8A97A8);
                  final label = AppStrings.translateNavLabel(role, item.id, item.label);

                  return Expanded(
                    child: InkWell(
                      onTap: () => onSelect(item.id),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Icon(item.icon, size: 22, color: color),
                              if (item.badgeCount > 0)
                                Positioned(
                                  top: -5,
                                  right: -10,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                    decoration: BoxDecoration(
                                      color: AppColors.red,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      item.badgeCount > 99 ? '99+' : '${item.badgeCount}',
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
                          const SizedBox(height: 4),
                          Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: color,
                              fontSize: 10,
                              fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
        );
      },
    );
  }
}
