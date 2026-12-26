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
      return _SupervisorActionReportSheet(
        role: role,
        initialClassification: initialClassification,
        initialPersonName: initialPersonName,
        initialRegisterNumber: initialRegisterNumber,
        initialMobileNumber: initialMobileNumber,
        defaultLocation: defaultLocation,
        capturedPhoto: capturedPhoto,
        customSubmitter: customSubmitter,
        onCreated: (report) => createdResult = report,
      );
    },
  );

  return createdResult;
}

class _SupervisorActionReportSheet extends StatefulWidget {
  final String role;
  final String initialClassification;
  final String initialPersonName;
  final String initialRegisterNumber;
  final String initialMobileNumber;
  final String defaultLocation;
  final String? capturedPhoto;
  final DirectActionReportSubmitter? customSubmitter;
  final ValueChanged<SecurityReportModel> onCreated;

  const _SupervisorActionReportSheet({
    required this.role,
    required this.initialClassification,
    required this.initialPersonName,
    required this.initialRegisterNumber,
    required this.initialMobileNumber,
    required this.defaultLocation,
    required this.capturedPhoto,
    required this.customSubmitter,
    required this.onCreated,
  });

  @override
  State<_SupervisorActionReportSheet> createState() =>
      _SupervisorActionReportSheetState();
}

class _SupervisorActionReportSheetState
    extends State<_SupervisorActionReportSheet> {
  final TextEditingController _actionController = TextEditingController();
  late final List<String> _locationOptions;
  late String _selectedLocation;
  late final String _submissionId;
  String? _voiceNote;
  String? _proofPhoto;
  bool _isSubmitting = false;
  String? _submitError;

  @override
  void initState() {
    super.initState();
    _locationOptions = <String>{
      if (widget.defaultLocation.trim().isNotEmpty)
        widget.defaultLocation.trim(),
      ...LocationService.instance.cachedLocations,
      ...kDefaultCampusLocations,
    }.toList();
    _selectedLocation =
        _locationOptions.isNotEmpty ? _locationOptions.first : 'Main Campus';
    _submissionId = ApiService.generateClientSubmissionId();
  }

  @override
  void dispose() {
    _actionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 18,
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
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: AppColors.redBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.description_outlined,
                      color: AppColors.red, size: 20),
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
                        style: const TextStyle(
                            fontSize: 11, color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: AppColors.textMuted),
                  onPressed:
                      _isSubmitting ? null : () => Navigator.of(context).pop(),
                ),
              ],
            ),
            if (widget.initialPersonName.trim().isNotEmpty ||
                widget.initialRegisterNumber.trim().isNotEmpty) ...[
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
                    if (widget.initialPersonName.trim().isNotEmpty)
                      Text(
                        widget.initialPersonName.trim(),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.text,
                        ),
                      ),
                    if (widget.initialRegisterNumber.trim().isNotEmpty)
                      Text(
                        '${AppStrings.tr('ID', 'எண்')}: ${widget.initialRegisterNumber.trim()}',
                        style: const TextStyle(
                            fontSize: 11, color: AppColors.textMuted),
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
              items: _locationOptions
                  .map(
                    (loc) => DropdownMenuItem(
                      value: loc,
                      child: Text(loc, overflow: TextOverflow.ellipsis),
                    ),
                  )
                  .toList(),
              onChanged: _isSubmitting
                  ? null
                  : (val) => setState(
                        () => _selectedLocation = val ?? _selectedLocation,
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
              fieldId: 'action_report_taken_${widget.role}',
              controller: _actionController,
              maxLines: 3,
              hintText: AppStrings.tr(
                'Enter the report details...',
                'அறிக்கை விவரங்களை உள்ளிடவும்...',
              ),
            ),
            const SizedBox(height: 12),
            VoiceNoteRecorder(
              value: _voiceNote,
              onChangeValue: (next) => setState(() => _voiceNote = next),
              disabled: _isSubmitting,
            ),
            const SizedBox(height: 12),
            ProofPhotoPicker(
              photo: _proofPhoto,
              onChangePhoto: (next) => setState(() => _proofPhoto = next),
              disabled: _isSubmitting,
            ),
            if (_submitError != null && _submitError!.trim().isNotEmpty) ...[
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
                    const Icon(Icons.warning_amber_rounded,
                        color: AppColors.redText, size: 16),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _submitError!,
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
                    onPressed: _isSubmitting
                        ? null
                        : () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppButton(
                    key: const ValueKey('action_report_confirm_btn'),
                    text: _isSubmitting
                        ? AppStrings.tr(
                            'Submitting...', 'சமர்ப்பிக்கப்படுகிறது...')
                        : AppStrings.tr('Confirm', 'உறுதி செய்'),
                    variant: ButtonVariant.danger,
                    isLoading: _isSubmitting,
                    onPressed: _isSubmitting
                        ? null
                        : () async {
                            final cleanedAction = _actionController.text.trim();
                            if (cleanedAction.isEmpty) {
                              setState(() {
                                _submitError = AppStrings.tr(
                                  'Please enter the report details before submitting.',
                                  'சமர்ப்பிக்கும் முன் அறிக்கை விவரங்களை உள்ளிடவும்.',
                                );
                              });
                              return;
                            }

                            setState(() {
                              _isSubmitting = true;
                              _submitError = null;
                            });

                            try {
                              final payload = <String, dynamic>{
                                'classification': widget.initialClassification,
                                'person_name':
                                    widget.initialPersonName.trim().isNotEmpty
                                        ? widget.initialPersonName.trim()
                                        : 'Campus Incident / General',
                                if (widget.initialRegisterNumber
                                    .trim()
                                    .isNotEmpty)
                                  'register_number':
                                      widget.initialRegisterNumber.trim(),
                                'mobile_number': widget.initialMobileNumber
                                        .trim()
                                        .isNotEmpty
                                    ? widget.initialMobileNumber.trim()
                                    : 'Not provided',
                                'location_block':
                                    _selectedLocation.trim().isNotEmpty
                                        ? _selectedLocation.trim()
                                        : widget.defaultLocation,
                                'action_taken': cleanedAction,
                                if (_proofPhoto != null &&
                                    _proofPhoto!.isNotEmpty)
                                  'proof_photo': _proofPhoto,
                                if (widget.capturedPhoto != null &&
                                    widget.capturedPhoto!.trim().isNotEmpty)
                                  'scan_photo': widget.capturedPhoto,
                                if (_voiceNote != null &&
                                    _voiceNote!.isNotEmpty)
                                  'voice_note': _voiceNote,
                                'client_submission_id': _submissionId,
                              };

                              final created = widget.customSubmitter != null
                                  ? await widget.customSubmitter!(payload)
                                  : SecurityReportModel.fromJson(
                                      await ApiService.submitDirectActionReport(
                                          payload),
                                    );
                              widget.onCreated(created);
                              if (!mounted) return;
                              Navigator.of(context).pop();
                            } catch (e) {
                              if (!mounted) return;
                              setState(() {
                                _isSubmitting = false;
                                _submitError = e
                                    .toString()
                                    .replaceFirst('Exception: ', '');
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
