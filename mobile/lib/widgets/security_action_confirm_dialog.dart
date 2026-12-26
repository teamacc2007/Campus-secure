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
      return _SecurityActionConfirmSheet(
        title: title,
        message: message,
        summaryTitle: summaryTitle,
        summaryDetail: summaryDetail,
        confirmLabel: confirmLabel,
        locationOptions: locationOptions,
        initialLocation: initialLocation,
        showVoiceComment: showVoiceComment,
        initialComment: initialComment,
        commentPlaceholder: commentPlaceholder,
        showVoiceNote: showVoiceNote,
        showProofPhoto: showProofPhoto,
        onSubmit: onSubmit,
        onReauthenticate: onReauthenticate,
      );
    },
  );
}

class _SecurityActionConfirmSheet extends StatefulWidget {
  final String title;
  final String message;
  final String summaryTitle;
  final String summaryDetail;
  final String confirmLabel;
  final List<String> locationOptions;
  final String initialLocation;
  final bool showVoiceComment;
  final String initialComment;
  final String? commentPlaceholder;
  final bool showVoiceNote;
  final bool showProofPhoto;
  final Future<String?> Function(SecurityActionConfirmResult result)? onSubmit;
  final VoidCallback? onReauthenticate;

  const _SecurityActionConfirmSheet({
    required this.title,
    required this.message,
    required this.summaryTitle,
    required this.summaryDetail,
    required this.confirmLabel,
    required this.locationOptions,
    required this.initialLocation,
    required this.showVoiceComment,
    required this.initialComment,
    required this.commentPlaceholder,
    required this.showVoiceNote,
    required this.showProofPhoto,
    this.onSubmit,
    this.onReauthenticate,
  });

  @override
  State<_SecurityActionConfirmSheet> createState() =>
      _SecurityActionConfirmSheetState();
}

class _SecurityActionConfirmSheetState
    extends State<_SecurityActionConfirmSheet> {
  late final TextEditingController _commentController;
  late final List<String> _uniqueLocations;
  late String _selectedLocation;
  String? _voiceNote;
  String? _proofPhoto;
  bool _busy = false;
  String? _errorText;
  bool _authExpired = false;

  @override
  void initState() {
    super.initState();
    _commentController = TextEditingController(text: widget.initialComment);
    _uniqueLocations = <String>{
      if (widget.initialLocation.trim().isNotEmpty)
        widget.initialLocation.trim(),
      ...widget.locationOptions.where((e) => e.trim().isNotEmpty),
    }.toList();
    _selectedLocation =
        _uniqueLocations.isNotEmpty ? _uniqueLocations.first : 'Main Gate';
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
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
                  child: const Icon(Icons.shield_outlined,
                      color: AppColors.red, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppColors.text,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        widget.message,
                        style: const TextStyle(
                            fontSize: 11, color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (widget.summaryTitle.trim().isNotEmpty) ...[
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
                      widget.summaryTitle,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text,
                      ),
                    ),
                    if (widget.summaryDetail.trim().isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        widget.summaryDetail,
                        style: const TextStyle(
                            fontSize: 11, color: AppColors.textMuted),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            if (_uniqueLocations.isNotEmpty) ...[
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
                value: _selectedLocation,
                isExpanded: true,
                style: const TextStyle(fontSize: 12, color: AppColors.text),
                decoration: InputDecoration(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(11),
                    borderSide: const BorderSide(color: AppColors.line),
                  ),
                ),
                items: _uniqueLocations
                    .map(
                      (loc) => DropdownMenuItem(
                        value: loc,
                        child: Text(loc, overflow: TextOverflow.ellipsis),
                      ),
                    )
                    .toList(),
                onChanged: _busy
                    ? null
                    : (val) => setState(
                        () => _selectedLocation = val ?? _selectedLocation),
              ),
            ],
            if (widget.showVoiceComment) ...[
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
                controller: _commentController,
                maxLines: 3,
                hintText: widget.commentPlaceholder ??
                    AppStrings.tr(
                      'Speak or type security observation (English or தமிழ்)...',
                      'பாதுகாப்புக் கருத்தைப் பேசவும் அல்லது தட்டச்சு செய்யவும்...',
                    ),
              ),
            ],
            if (widget.showVoiceNote) ...[
              const SizedBox(height: 12),
              VoiceNoteRecorder(
                value: _voiceNote,
                onChangeValue: (next) => setState(() => _voiceNote = next),
                disabled: _busy,
              ),
            ],
            if (widget.showProofPhoto) ...[
              const SizedBox(height: 12),
              ProofPhotoPicker(
                photo: _proofPhoto,
                onChangePhoto: (next) => setState(() => _proofPhoto = next),
                disabled: _busy,
              ),
            ],
            if (_errorText != null && _errorText!.trim().isNotEmpty) ...[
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
                        const Icon(Icons.warning_amber_rounded,
                            color: AppColors.redText, size: 16),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _errorText!,
                            style: const TextStyle(
                              color: AppColors.redText,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_authExpired && widget.onReauthenticate != null) ...[
                      const SizedBox(height: 6),
                      TextButton(
                        onPressed: () {
                          Navigator.of(context).pop();
                          widget.onReauthenticate!();
                        },
                        child: Text(
                          AppStrings.tr('Sign in again', 'மீண்டும் உள்நுழையவும்'),
                          style: const TextStyle(
                              fontSize: 11, fontWeight: FontWeight.w700),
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
                    onPressed:
                        _busy ? null : () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppButton(
                    text: _busy
                        ? AppStrings.tr('Submitting...', 'சமர்ப்பிக்கிறது...')
                        : widget.confirmLabel,
                    variant: ButtonVariant.danger,
                    isLoading: _busy,
                    onPressed: _busy
                        ? null
                        : () async {
                            setState(() {
                              _busy = true;
                              _errorText = null;
                              _authExpired = false;
                            });
                            final res = SecurityActionConfirmResult(
                              location: _selectedLocation,
                              comment: _commentController.text.trim(),
                              voiceNote: _voiceNote,
                              proofPhoto: _proofPhoto,
                            );
                            if (widget.onSubmit == null) {
                              Navigator.of(context).pop();
                              return;
                            }
                            final err = await widget.onSubmit!(res);
                            if (!mounted) return;
                            if (err == null) {
                              Navigator.of(context).pop();
                            } else {
                              setState(() {
                                _busy = false;
                                _errorText = err;
                                _authExpired =
                                    err.toLowerCase().contains('session') ||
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
  }
}
