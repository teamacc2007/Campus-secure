import 'package:flutter/material.dart';
import '../config/theme.dart';
import '../l10n/app_strings.dart';
import '../models/security_models.dart';
import '../services/api_service.dart';
import '../services/location_service.dart';
import 'app_button.dart';
import 'proof_photo_picker.dart';
import 'voice_comment_field.dart';
import 'voice_note_recorder.dart';

typedef DirectActionReportSubmitter = Future<SecurityReportModel> Function(
  Map<String, dynamic> payload,
);

Future<SecurityReportModel?> showSupervisorActionReportModal({
  required BuildContext context,
  String role = 'supervisor',
  String initialClassification = 'UNAUTHORISED',
  String initialPersonName = '',
  String initialRegisterNumber = '',
  String initialMobileNumber = '',
  String defaultLocation = 'Main Campus',
  String? capturedPhoto,
  DirectActionReportSubmitter? customSubmitter,
}) async {
  final locationOptions = <String>{
    if (defaultLocation.trim().isNotEmpty) defaultLocation.trim(),
    ...LocationService.instance.cachedLocations,
    ...kDefaultCampusLocations,
  }.toList();

  final actionController = TextEditingController();
  String selectedLocation =
      locationOptions.isNotEmpty ? locationOptions.first : 'Main Campus';
  String? voiceNote;
  String? proofPhoto;
  bool isSubmitting = false;
  String? submitError;
  final submissionId = ApiService.generateClientSubmissionId();
  SecurityReportModel? createdResult;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    isDismissible: false,
    enableDrag: false,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (sheetCtx) {
      return StatefulBuilder(
        builder: (ctx, setSheetState) {
          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 18,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: AppColors.redBg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.description_outlined, color: AppColors.red, size: 20),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppStrings.tr('Misbehave', 'தவறான நடத்தை'),
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: AppColors.text,
                              ),
                            ),
                            Text(
                              AppStrings.tr(
                                'Campus Supervisor Misbehave Record',
                                'வளாக மேற்பார்வையாளர் தவறான நடத்தை பதிவு',
                              ),
                              style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: AppColors.textMuted),
                        onPressed: isSubmitting ? null : () => Navigator.of(sheetCtx).pop(),
                      ),
                    ],
                  ),
                  if (initialPersonName.trim().isNotEmpty ||
                      initialRegisterNumber.trim().isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.line),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (initialPersonName.trim().isNotEmpty)
                            Text(
                              initialPersonName.trim(),
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppColors.text,
                              ),
                            ),
                          if (initialRegisterNumber.trim().isNotEmpty)
                            Text(
                              '${AppStrings.tr('ID', 'எண்')}: ${initialRegisterNumber.trim()}',
                              style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                            ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Text(
                    AppStrings.tr('Location / Gate', 'இடம் / வாயில்'),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF45546B),
                    ),
                  ),
                  const SizedBox(height: 5),
                  DropdownButtonFormField<String>(
                    value: selectedLocation,
                    isExpanded: true,
                    style: const TextStyle(fontSize: 12, color: AppColors.text),
                    decoration: InputDecoration(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(11),
                        borderSide: const BorderSide(color: AppColors.line),
                      ),
                    ),
                    items: locationOptions
                        .map(
                          (loc) => DropdownMenuItem(
                            value: loc,
                            child: Text(loc, overflow: TextOverflow.ellipsis),
                          ),
                        )
                        .toList(),
                    onChanged: isSubmitting
                        ? null
                        : (val) => setSheetState(
                              () => selectedLocation = val ?? selectedLocation,
                            ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '${AppStrings.tr('Report', 'அறிக்கை')} *',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF45546B),
                    ),
                  ),
                  const SizedBox(height: 5),
                  VoiceCommentField(
                    fieldId: 'action_report_taken_$role',
                    controller: actionController,
                    maxLines: 3,
                    hintText: AppStrings.tr(
                      'Enter the report details...',
                      'அறிக்கை விவரங்களை உள்ளிடவும்...',
                    ),
                  ),
                  const SizedBox(height: 12),
                  VoiceNoteRecorder(
                    value: voiceNote,
                    onChangeValue: (next) => setSheetState(() => voiceNote = next),
                    disabled: isSubmitting,
                  ),
                  const SizedBox(height: 12),
                  ProofPhotoPicker(
                    photo: proofPhoto,
                    onChangePhoto: (next) => setSheetState(() => proofPhoto = next),
                    disabled: isSubmitting,
                  ),
                  if (submitError != null && submitError!.trim().isNotEmpty) ...[
                    const SizedBox(height: 10),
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
                              submitError!,
                              style: const TextStyle(
                                color: AppColors.redText,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: AppButton(
                          text: AppStrings.tr('Cancel', 'ரத்து செய்'),
                          variant: ButtonVariant.secondary,
                          onPressed: isSubmitting ? null : () => Navigator.of(sheetCtx).pop(),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: AppButton(
                          key: const ValueKey('action_report_confirm_btn'),
                          text: isSubmitting
                              ? AppStrings.tr('Submitting...', 'சமர்ப்பிக்கப்படுகிறது...')
                              : AppStrings.tr('Confirm', 'உறுதி செய்'),
                          variant: ButtonVariant.danger,
                          isLoading: isSubmitting,
                          onPressed: isSubmitting
                              ? null
                              : () async {
                                  final cleanedAction = actionController.text.trim();
                                  if (cleanedAction.isEmpty) {
                                    setSheetState(() {
                                      submitError = AppStrings.tr(
                                        'Please enter the report details before submitting.',
                                        'சமர்ப்பிக்கும் முன் அறிக்கை விவரங்களை உள்ளிடவும்.',
                                      );
                                    });
                                    return;
                                  }

                                  setSheetState(() {
                                    isSubmitting = true;
                                    submitError = null;
                                  });

                                  try {
                                    final payload = <String, dynamic>{
                                      'classification': initialClassification,
                                      'person_name': initialPersonName.trim().isNotEmpty
                                          ? initialPersonName.trim()
                                          : 'Campus Incident / General',
                                      if (initialRegisterNumber.trim().isNotEmpty)
                                        'register_number': initialRegisterNumber.trim(),
                                      'mobile_number': initialMobileNumber.trim().isNotEmpty
                                          ? initialMobileNumber.trim()
                                          : 'Not provided',
                                      'location_block': selectedLocation.trim().isNotEmpty
                                          ? selectedLocation.trim()
                                          : defaultLocation,
                                      'action_taken': cleanedAction,
                                      if (proofPhoto != null && proofPhoto!.isNotEmpty)
                                        'proof_photo': proofPhoto,
                                      if (capturedPhoto != null && capturedPhoto.trim().isNotEmpty)
                                        'scan_photo': capturedPhoto,
                                      if (voiceNote != null && voiceNote!.isNotEmpty)
                                        'voice_note': voiceNote,
                                      'client_submission_id': submissionId,
                                    };

                                    createdResult = customSubmitter != null
                                        ? await customSubmitter(payload)
                                        : SecurityReportModel.fromJson(
                                            await ApiService.submitDirectActionReport(payload),
                                          );
                                    if (!sheetCtx.mounted) return;
                                    Navigator.of(sheetCtx).pop();
                                  } catch (e) {
                                    if (!sheetCtx.mounted) return;
                                    setSheetState(() {
                                      isSubmitting = false;
                                      submitError = e.toString().replaceFirst('Exception: ', '');
                                    });
                                  }
                                },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );

  actionController.dispose();
  return createdResult;
}
