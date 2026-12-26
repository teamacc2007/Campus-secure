import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../config/theme.dart';
import '../l10n/app_strings.dart';
import '../widgets/app_button.dart';
import '../widgets/status_badge.dart';

class SuccessScreen extends StatelessWidget {
  final VoidCallback onReturnHome;
  final VoidCallback onScanNext;
  final String? location;
  final String? confirmedBy;

  const SuccessScreen({
    Key? key,
    required this.onReturnHome,
    required this.onScanNext,
    this.location,
    this.confirmedBy,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final recordedTime = DateFormat('hh:mm a').format(now);
    final refCode =
        'ENT-${now.year}-${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}';
    final locText = (location != null && location!.trim().isNotEmpty) ? location!.trim() : 'Main Gate';
    final officerText =
        (confirmedBy != null && confirmedBy!.trim().isNotEmpty) ? confirmedBy!.trim() : 'Security Officer';

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 34),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 18),
              Center(
                child: Container(
                  width: 82,
                  height: 82,
                  decoration: BoxDecoration(
                    color: AppColors.greenBg,
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0xFFBCEBD5), width: 2),
                    boxShadow: const [
                      BoxShadow(color: Color(0x1A11865B), blurRadius: 20, offset: Offset(0, 8)),
                    ],
                  ),
                  child: const Icon(Icons.check, size: 42, color: AppColors.green),
                ),
              ),
              const SizedBox(height: 18),
              Center(
                child: StatusBadge(
                  tone: StatusTone.green,
                  label: AppStrings.tr('ENTRY RECORDED', 'நுழைவு பதிவு செய்யப்பட்டது'),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                AppStrings.tr('Person entered $locText', '$locText வழியாக நபர் நுழைந்தார்'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.text, fontSize: 20, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Text(
                AppStrings.tr(
                  'The identity, access decision, officer confirmation, and time have been added to the audit log.',
                  'அடையாளம், அனுமதி முடிவு, அதிகாரி உறுதிப்படுத்தல் மற்றும் நேரம் தணிக்கைப் பதிவில் சேர்க்கப்பட்டன.',
                ),
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textMuted, fontSize: 12, height: 1.45),
              ),
              const SizedBox(height: 24),

              // Exact React .success-receipt card
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.line),
                ),
                child: Column(
                  children: [
                    _receiptRow(
                      AppStrings.tr('Recorded at', 'பதிவு நேரம்'),
                      '$recordedTime · ${AppStrings.tr('Today', 'இன்று')}',
                    ),
                    _receiptRow(AppStrings.tr('Location', 'இடம்'), locText),
                    _receiptRow(AppStrings.tr('Confirmed by', 'உறுதி செய்தவர்'), officerText),
                    _receiptRow(AppStrings.tr('Log reference', 'பதிவு எண்'), refCode, isLast: true),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              AppButton(
                text: AppStrings.tr('Scan next person', 'அடுத்த நபரை ஸ்கேன் செய்'),
                onPressed: onScanNext,
                icon: const Icon(Icons.center_focus_strong_outlined, size: 17, color: Colors.white),
              ),
              const SizedBox(height: 10),
              AppButton(
                text: AppStrings.tr('Return to dashboard', 'முகப்புக்குத் திரும்பு'),
                variant: ButtonVariant.secondary,
                onPressed: onReturnHome,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _receiptRow(String label, String value, {bool isLast = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
      decoration: BoxDecoration(
        border: isLast ? null : const Border(bottom: BorderSide(color: AppColors.line)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: AppColors.textMuted, fontSize: 11.5)),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(color: AppColors.text, fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
