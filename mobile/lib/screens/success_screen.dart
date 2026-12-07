import 'package:flutter/material.dart';
import '../config/theme.dart';
import '../l10n/app_strings.dart';
import '../widgets/top_bar.dart';
import '../widgets/app_button.dart';

class SuccessScreen extends StatelessWidget {
  final VoidCallback onReturnHome;
  final VoidCallback onScanNext;

  const SuccessScreen({
    Key? key,
    required this.onReturnHome,
    required this.onScanNext,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: TopBar(
        title: AppStrings.tr('CAMPUS ACCESS', 'வளாக நுழைவு'),
        subtitle: AppStrings.tr('Entry Logged', 'நுழைவு பதிவு செய்யப்பட்டது'),
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: AppColors.greenBg,
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFBCEBD5), width: 2),
              ),
              child: const Icon(Icons.check, size: 44, color: AppColors.green),
            ),
            const SizedBox(height: 20),
            Text(
              AppStrings.tr('Entry Recorded Successfully', 'நுழைவு வெற்றிகரமாகப் பதிவு செய்யப்பட்டது'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.text, fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              AppStrings.tr(
                'Access granted and logged into institution real-time records.',
                'அனுமதி வழங்கப்பட்டு நிறுவன நேரலைப் பதிவுகளில் சேமிக்கப்பட்டது.',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
            const SizedBox(height: 36),

            AppButton(
              text: AppStrings.tr('Scan Next Person', 'அடுத்த நபரை ஸ்கேன் செய்க'),
              onPressed: onScanNext,
              icon: const Icon(Icons.qr_code_scanner, size: 16, color: Colors.white),
            ),
            const SizedBox(height: 12),
            AppButton(
              text: AppStrings.tr('Return to Home', 'முகப்புக்குத் திரும்புக'),
              variant: ButtonVariant.secondary,
              onPressed: onReturnHome,
            ),
          ],
        ),
      ),
    );
  }
}
