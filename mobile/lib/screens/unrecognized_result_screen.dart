import 'package:flutter/material.dart';
import '../config/theme.dart';
import '../l10n/app_strings.dart';
import '../widgets/top_bar.dart';
import '../widgets/app_button.dart';

class UnrecognizedResultScreen extends StatelessWidget {
  final VoidCallback onRetryScan;
  final VoidCallback onLogUnauthorized;
  final VoidCallback onEnterRegisterId;

  const UnrecognizedResultScreen({
    Key? key,
    required this.onRetryScan,
    required this.onLogUnauthorized,
    required this.onEnterRegisterId,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: TopBar(
        title: AppStrings.tr('VERIFICATION RESULT', 'சரிபார்ப்பு முடிவு'),
        subtitle: AppStrings.tr('Unrecognized Face', 'அடையாளம் காணப்படாத முகம்'),
        onBack: onRetryScan,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Warning Banner
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: AppColors.redBg,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFFF0C7CA)),
              ),
              child: Column(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFD5D8),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(Icons.warning_amber_rounded, color: AppColors.red, size: 28),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    AppStrings.tr('Identity Not Recognized', 'அடையாளம் காணப்படவில்லை'),
                    style: const TextStyle(color: AppColors.redText, fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    AppStrings.tr(
                      'The scanned face does not match any enrolled student or faculty record in the institution database.',
                      'ஸ்கேன் செய்யப்பட்ட முகம் நிறுவனத் தரவுத்தளத்தில் உள்ள எந்த மாணவர் அல்லது பணியாளர் பதிவுடனும் பொருந்தவில்லை.',
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Color(0xFF8B232C), fontSize: 11, height: 1.4),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            Text(
              AppStrings.tr('Recommended Security Procedures', 'பரிந்துரைக்கப்பட்ட பாதுகாப்பு நடவடிக்கைகள்'),
              style: const TextStyle(color: AppColors.text, fontSize: 13, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),

            // Option 1: Manual Register ID Lookup
            InkWell(
              onTap: onEnterRegisterId,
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
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: AppColors.blueLight,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.badge_outlined, color: AppColors.blue, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppStrings.tr('Verify by Register Number', 'பதிவு எண் மூலம் சரிபார்க்கவும்'),
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.text),
                          ),
                          Text(
                            AppStrings.tr(
                              'Ask for student physical ID card and verify number',
                              'மாணவரின் அடையாள அட்டையைக் கேட்டு எண்ணைச் சரிபார்க்கவும்',
                            ),
                            style: const TextStyle(fontSize: 10, color: AppColors.textMuted),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right, color: AppColors.textMuted),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),

            // Option 2: Log Unauthorized Attempt
            InkWell(
              onTap: onLogUnauthorized,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFF0C7CA)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFEAEC),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.security, color: AppColors.red, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppStrings.tr('Log Unauthorized Entry', 'அனுமதியற்ற நுழைவைப் பதிவு செய்க'),
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.redText),
                          ),
                          Text(
                            AppStrings.tr(
                              'Notify campus supervisor of security alert',
                              'பாதுகாப்பு எச்சரிக்கையை வளாக மேற்பார்வையாளருக்குத் தெரிவிக்கவும்',
                            ),
                            style: const TextStyle(fontSize: 10, color: AppColors.textMuted),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right, color: AppColors.red),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            AppButton(
              text: AppStrings.tr('Try Face Scan Again', 'மீண்டும் முக ஸ்கேன் முயற்சிக்கவும்'),
              variant: ButtonVariant.secondary,
              onPressed: onRetryScan,
              icon: const Icon(Icons.refresh, size: 16),
            ),
          ],
        ),
      ),
    );
  }
}
