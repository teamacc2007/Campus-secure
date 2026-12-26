import 'package:flutter/material.dart';
import '../config/theme.dart';
import '../l10n/app_strings.dart';
import 'app_button.dart';
import 'proof_photo_picker.dart';
import 'voice_comment_field.dart';
import 'voice_note_recorder.dart';

class SecurityActionConfirmResult {
  final String location;
  final String comment;
  final String? voiceNote;
  final String? proofPhoto;

  const SecurityActionConfirmResult({
    required this.location,
    required this.comment,
    this.voiceNote,
    this.proofPhoto,
  });
}

Future<void> showSecurityActionConfirmDialog({
  required BuildContext context,
  required String title,
  required String message,
  String summaryTitle = '',
  String summaryDetail = '',
  required String confirmLabel,
  List<String> locationOptions = const [],
  String initialLocation = 'Main Gate',
  bool showVoiceComment = false,
  String initialComment = '',
  String? commentPlaceholder,
  bool showVoiceNote = false,
  bool showProofPhoto = false,
  Future<String?> Function(SecurityActionConfirmResult result)? onSubmit,
  VoidCallback? onReauthenticate,
}) async {
  final commentController = TextEditingController(text: initialComment);
  final uniqueLocations = <String>{
    if (initialLocation.trim().isNotEmpty) initialLocation.trim(),
    ...locationOptions.where((e) => e.trim().isNotEmpty),
  }.toList();
  String selectedLocation = uniqueLocations.isNotEmpty ? uniqueLocations.first : 'Main Gate';
  String? voiceNote;
  String? proofPhoto;
  bool busy = false;
  String? errorText;
  bool authExpired = false;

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
              top: 20,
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
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: AppColors.redBg,
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: const Icon(Icons.shield_outlined, color: AppColors.red, size: 22),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: AppColors.text,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              message,
                              style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (summaryTitle.trim().isNotEmpty) ...[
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
                          Text(
                            summaryTitle,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.text,
                            ),
                          ),
                          if (summaryDetail.trim().isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              summaryDetail,
                              style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  if (uniqueLocations.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      AppStrings.tr('Location', 'இடம்'),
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
                      items: uniqueLocations
                          .map(
                            (loc) => DropdownMenuItem(
                              value: loc,
                              child: Text(loc, overflow: TextOverflow.ellipsis),
                            ),
                          )
                          .toList(),
                      onChanged: busy
                          ? null
                          : (val) => setSheetState(() => selectedLocation = val ?? selectedLocation),
                    ),
                  ],
                  if (showVoiceComment) ...[
                    const SizedBox(height: 12),
                    Text(
                      AppStrings.tr('Voice / Text Comment', 'குரல் / உரை கருத்து'),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF45546B),
                      ),
                    ),
                    const SizedBox(height: 5),
                    VoiceCommentField(
                      fieldId: 'security_confirm_voice_comment',
                      controller: commentController,
                      maxLines: 3,
                      hintText: commentPlaceholder ??
                          AppStrings.tr(
                            'Speak or type security observation (English or தமிழ்)...',
                            'பாதுகாப்புக் கருத்தைப் பேசவும் அல்லது தட்டச்சு செய்யவும்...',
                          ),
                    ),
                  ],
                  if (showVoiceNote) ...[
                    const SizedBox(height: 12),
                    VoiceNoteRecorder(
                      value: voiceNote,
                      onChangeValue: (next) => setSheetState(() => voiceNote = next),
                      disabled: busy,
                    ),
                  ],
                  if (showProofPhoto) ...[
                    const SizedBox(height: 12),
                    ProofPhotoPicker(
                      photo: proofPhoto,
                      onChangePhoto: (next) => setSheetState(() => proofPhoto = next),
                      disabled: busy,
                    ),
                  ],
                  if (errorText != null && errorText!.trim().isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.redBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFF0C7CA)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.warning_amber_rounded, color: AppColors.redText, size: 16),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  errorText!,
                                  style: const TextStyle(
                                    color: AppColors.redText,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (authExpired && onReauthenticate != null) ...[
                            const SizedBox(height: 6),
                            TextButton(
                              onPressed: () {
                                Navigator.of(sheetCtx).pop();
                                onReauthenticate();
                              },
                              child: Text(
                                AppStrings.tr('Sign in again', 'மீண்டும் உள்நுழையவும்'),
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ],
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
                          onPressed: busy ? null : () => Navigator.of(sheetCtx).pop(),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: AppButton(
                          text: busy
                              ? AppStrings.tr('Submitting...', 'சமர்ப்பிக்கிறது...')
                              : confirmLabel,
                          variant: ButtonVariant.danger,
                          isLoading: busy,
                          onPressed: busy
                              ? null
                              : () async {
                                  setSheetState(() {
                                    busy = true;
                                    errorText = null;
                                    authExpired = false;
                                  });
                                  final res = SecurityActionConfirmResult(
                                    location: selectedLocation,
                                    comment: commentController.text.trim(),
                                    voiceNote: voiceNote,
                                    proofPhoto: proofPhoto,
                                  );
                                  if (onSubmit == null) {
                                    Navigator.of(sheetCtx).pop();
                                    return;
                                  }
                                  final err = await onSubmit(res);
                                  if (!sheetCtx.mounted) return;
                                  if (err == null) {
                                    Navigator.of(sheetCtx).pop();
                                  } else {
                                    setSheetState(() {
                                      busy = false;
                                      errorText = err;
                                      authExpired = err.toLowerCase().contains('session') ||
                                          err.toLowerCase().contains('sign in');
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

  commentController.dispose();
}
