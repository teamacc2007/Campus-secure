import 'package:flutter/material.dart';
import '../config/theme.dart';
import '../services/language_service.dart';

class TopBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final String? subtitle;
  final VoidCallback? onBack;
  final Widget? action;
  final bool collegeBrand;
  final bool showLanguageSwitcher;

  const TopBar({
    Key? key,
    required this.title,
    this.subtitle,
    this.onBack,
    this.action,
    this.collegeBrand = true,
    this.showLanguageSwitcher = true,
  }) : super(key: key);

  @override
  Size get preferredSize => Size.fromHeight(collegeBrand ? 76.0 : 66.0);

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: LanguageService.instance,
      builder: (context, _) {
        final showLang = showLanguageSwitcher && LanguageService.instance.isBilingualPortal;

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(bottom: BorderSide(color: AppColors.line, width: 1)),
          ),
          child: SafeArea(
            bottom: false,
            child: Row(
              children: [
                if (onBack != null)
                  Container(
                    width: 38,
                    height: 38,
                    margin: const EdgeInsets.only(right: 12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: AppColors.line),
                    ),
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      icon: const Icon(Icons.arrow_back, size: 20, color: AppColors.text),
                      onPressed: onBack,
                    ),
                  )
                else if (collegeBrand)
                  Container(
                    width: 44,
                    height: 44,
                    margin: const EdgeInsets.only(right: 12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF123466).withOpacity(0.08),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: ClipOval(
                      child: Image.asset(
                        'assets/images/srm-trichy-emblem.png',
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => const Icon(Icons.shield, color: AppColors.navy),
                      ),
                    ),
                  ),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.navy,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.3,
                        ),
                      ),
                      if (subtitle != null)
                        Text(
                          subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF0D7A52),
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                    ],
                  ),
                ),
                if (showLang) ...[
                  const SizedBox(width: 6),
                  const _LanguageSwitcherPill(),
                ],
                if (action != null) action!,
              ],
            ),
          ),
        );
      },
    );
  }
}

class _LanguageSwitcherPill extends StatelessWidget {
  const _LanguageSwitcherPill();

  @override
  Widget build(BuildContext context) {
    final service = LanguageService.instance;
    final current = service.preferredLanguage;

    return Container(
      key: const ValueKey('portal_language_switcher'),
      height: 28,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F6FA),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _langOption(
            key: const ValueKey('lang_option_en'),
            label: 'EN',
            tooltip: 'English',
            selected: current == AppLanguage.english,
            onTap: () => service.setLanguage(AppLanguage.english),
          ),
          _langOption(
            key: const ValueKey('lang_option_ta'),
            label: 'தமிழ்',
            tooltip: 'தமிழ் (Tamil)',
            selected: current == AppLanguage.tamil,
            onTap: () => service.setLanguage(AppLanguage.tamil),
          ),
        ],
      ),
    );
  }

  Widget _langOption({
    required Key key,
    required String label,
    required String tooltip,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        key: key,
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: selected ? AppColors.navy : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : AppColors.textMuted,
            ),
          ),
        ),
      ),
    );
  }
}
