import 'package:flutter/material.dart';
import '../config/theme.dart';
import '../l10n/app_strings.dart';
import '../models/security_models.dart';
import '../services/api_service.dart';
import '../services/auth_session_service.dart';
import '../services/location_service.dart';
import '../widgets/action_report_modal.dart';
import '../widgets/app_button.dart';
import '../widgets/proof_photo_picker.dart';
import '../widgets/report_widgets.dart';
import '../widgets/security_action_confirm_dialog.dart';
import '../widgets/status_badge.dart';
import '../widgets/top_bar.dart';
import '../widgets/voice_comment_field.dart';
import '../widgets/voice_note_recorder.dart';
import 'identity_result_screen.dart';

typedef RegisterVerifyHandler = Future<FaceVerificationOutcome> Function({
  required String registerNumber,
  String? expectedIdentifier,
  String? imageBase64,
  required String locationBlock,
  required String guardName,
});

typedef UnauthorizedRecordHandler = Future<Map<String, dynamic>> Function({
  required String name,
  String? phoneNumber,
  required String locationBlock,
  required String guardName,
  String? notes,
  String? imageBase64,
  String? proofPhoto,
  String? voiceNote,
  String? logId,
});

class UnrecognizedResultScreen extends StatefulWidget {
  final FaceVerificationOutcome outcome;
  final String role;
  final UserSession? session;
  final VoidCallback onRetryScan;
  final VoidCallback onReturnHome;
  final ValueChanged<FaceVerificationOutcome> onVerifiedViaRegister;
  final VoidCallback? onOpenUnauthorizedForm;
  final VoidCallback? onSessionExpired;
  final RegisterVerifyHandler? registerVerifyHandler;
  final MisbehaveReportSubmitter? reportSubmitter;
  final DirectActionReportSubmitter? actionReportSubmitter;
  final UnauthorizedRecordHandler? unauthorizedSubmitter;

  const UnrecognizedResultScreen({
    Key? key,
    required this.outcome,
    this.role = 'security',
    this.session,
    required this.onRetryScan,
    required this.onReturnHome,
    required this.onVerifiedViaRegister,
    this.onOpenUnauthorizedForm,
    this.onSessionExpired,
    this.registerVerifyHandler,
    this.reportSubmitter,
    this.actionReportSubmitter,
    this.unauthorizedSubmitter,
  }) : super(key: key);

  @override
  State<UnrecognizedResultScreen> createState() => _UnrecognizedResultScreenState();
}

class _UnrecognizedResultScreenState extends State<UnrecognizedResultScreen> {
  final _registerController = TextEditingController();
  final _personNameController = TextEditingController();
  final _mobileController = TextEditingController();
  final _commentController = TextEditingController();

  bool _verifyingRegister = false;
  bool _registerNotVerified = false;
  String? _registerInputError;
  String _failedRegisterNo = '';

  String? _voiceNote;
  String? _proofPhoto;
  bool _isRecording = false;
  bool _recordedSuccess = false;
  String? _errorMessage;
  SecurityReportModel? _misbehaveReport;
  final String _misbehaveSubmissionId = ApiService.generateClientSubmissionId();

  @override
  void dispose() {
    _registerController.dispose();
    _personNameController.dispose();
    _mobileController.dispose();
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _verifyRegisterNumber() async {
    final trimmed = _registerController.text.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _registerInputError = AppStrings.tr(
          'Please enter Register No for verification.',
          'சரிபார்ப்புக்காக பதிவு எண்ணை உள்ளிடவும்.',
        );
      });
      return;
    }

    setState(() {
      _registerInputError = null;
      _verifyingRegister = true;
    });

    try {
      final loc = LocationService.instance.resolveDefaultCampusLocation(
        widget.session,
        role: widget.role,
      );
      final guardName = (widget.session?.fullName ?? '').trim().isNotEmpty
          ? widget.session!.fullName.trim()
          : 'Security Officer';
      final expectedId = widget.outcome.matchedPerson?.identifier;
      final capturedImg = widget.outcome.capturedImageDataUrl;

      final resOutcome = widget.registerVerifyHandler != null
          ? await widget.registerVerifyHandler!(
              registerNumber: trimmed.toUpperCase(),
              expectedIdentifier: expectedId,
              imageBase64: capturedImg.isNotEmpty ? capturedImg : null,
              locationBlock: loc,
              guardName: guardName,
            )
          : FaceVerificationOutcome.fromVerifyResponse(
              await ApiService.verifyFace(
                registerNumber: trimmed.toUpperCase(),
                expectedIdentifier: expectedId,
                imageBase64: capturedImg.isNotEmpty ? capturedImg : null,
                locationBlock: loc,
                guardName: guardName,
              ),
              capturedImageDataUrl: capturedImg,
              verifiedViaRegister: true,
            );

      if (!mounted) return;
      setState(() => _verifyingRegister = false);

      if (resOutcome.isAuthorized && resOutcome.matchedPerson != null) {
        widget.onVerifiedViaRegister(resOutcome);
      } else {
        setState(() {
          _failedRegisterNo = trimmed.toUpperCase();
          _registerNotVerified = true;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _verifyingRegister = false;
        _registerInputError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _openReportMisbehaveDialog() async {
    final defaultLocation = LocationService.instance.resolveDefaultCampusLocation(
      widget.session,
      role: widget.role,
    );
    await LocationService.instance.fetchCampusLocations(primaryLocation: defaultLocation);
    if (!mounted) return;
    final cleanName = _personNameController.text.trim().isNotEmpty
        ? _personNameController.text.trim()
        : AppStrings.tr('External Visitor', 'வெளி பார்வையாளர்');
    final cleanMobile = _mobileController.text.trim().isNotEmpty
        ? _mobileController.text.trim()
        : 'Not provided';

    if (widget.role == 'supervisor') {
      final created = await showSupervisorActionReportModal(
        context: context,
        role: 'supervisor',
        initialClassification: 'UNAUTHORISED',
        initialPersonName: cleanName,
        initialRegisterNumber: _failedRegisterNo,
        initialMobileNumber: cleanMobile,
        defaultLocation: defaultLocation,
        capturedPhoto: widget.outcome.capturedImageDataUrl,
        customSubmitter: widget.actionReportSubmitter,
      );
      if (created != null && mounted) {
        setState(() => _misbehaveReport = created);
      }
      return;
    }

    final locations = LocationService.instance.cachedLocations;

    await showSecurityActionConfirmDialog(
      context: context,
      title: AppStrings.tr('Confirm Misbehave Report', 'தவறான நடத்தை புகாரை உறுதி செய்'),
      message: AppStrings.tr(
        'Report this unverified person as Unauthorised / Misbehave and notify CSO, Manager, and Campus Supervisor.',
        'சரிபார்க்கப்படாத இந்த நபரை தவறான நடத்தை எனப் பதிவு செய்து CSO, மேலாளர் மற்றும் வளாக மேற்பார்வையாளருக்குத் தெரிவிக்கவும்.',
      ),
      summaryTitle: cleanName,
      summaryDetail: _failedRegisterNo.isNotEmpty
          ? '${AppStrings.tr('Entered Register No', 'உள்ளிடப்பட்ட பதிவு எண்')}: $_failedRegisterNo'
          : AppStrings.tr('Verification Required', 'சரிபார்ப்பு தேவை'),
      confirmLabel: AppStrings.tr('Confirm', 'உறுதி செய்'),
      locationOptions: locations,
      initialLocation: defaultLocation,
      showVoiceComment: true,
      showVoiceNote: true,
      showProofPhoto: true,
      onReauthenticate: widget.onSessionExpired,
      onSubmit: (result) async {
        try {
          final defaultObs = _failedRegisterNo.isNotEmpty
              ? 'Face match ${widget.outcome.similarityPct}%. Register No "$_failedRegisterNo" did not match database.'
              : 'Face match ${widget.outcome.similarityPct}%. Verification failed.';
          final payload = <String, dynamic>{
            'classification': 'UNAUTHORISED',
            'person_name': cleanName,
            'mobile_number': cleanMobile,
            if (_failedRegisterNo.isNotEmpty) 'register_number': _failedRegisterNo,
            'location_block': result.location.isNotEmpty ? result.location : defaultLocation,
            'comments': result.comment.isNotEmpty ? result.comment : defaultObs,
            if (result.proofPhoto != null && result.proofPhoto!.isNotEmpty)
              'proof_photo': result.proofPhoto,
            if (widget.outcome.capturedImageDataUrl.isNotEmpty)
              'scan_photo': widget.outcome.capturedImageDataUrl,
            if (result.voiceNote != null && result.voiceNote!.isNotEmpty)
              'voice_note': result.voiceNote,
            'notify_cso': true,
            'client_submission_id': _misbehaveSubmissionId,
          };

          final created = widget.reportSubmitter != null
              ? await widget.reportSubmitter!(payload)
              : SecurityReportModel.fromJson(await ApiService.submitSecurityReport(payload));

          if (mounted) {
            setState(() => _misbehaveReport = created);
          }
          return null;
        } on ApiException catch (e) {
          if (e.statusCode == 401) {
            return AppStrings.tr(
              'Your session expired or was signed out on this device. Please sign in again to submit this report.',
              'உங்கள் அமர்வு காலாவதியானது. புகாரைச் சமர்ப்பிக்க மீண்டும் உள்நுழையவும்.',
            );
          }
          return e.message;
        } catch (e) {
          return e.toString().replaceFirst('Exception: ', '');
        }
      },
    );
  }

  Future<void> _confirmUnauthorizedSubmission() async {
    final locInfo = await LocationService.instance.captureCurrentLocation(
      session: widget.session,
      role: widget.role,
    );
    if (!mounted) return;
    final guardName = (widget.session?.fullName ?? '').trim().isNotEmpty
        ? widget.session!.fullName.trim()
        : 'Security Officer';
    final displayName = _personNameController.text.trim().isNotEmpty
        ? _personNameController.text.trim()
        : 'External Visitor';

    await showSecurityActionConfirmDialog(
      context: context,
      title: AppStrings.tr('Confirm Unauthorized', 'அனுமதியற்றவர் என்பதை உறுதி செய்'),
      message: AppStrings.tr(
        'Are you sure you want to mark this person as Unauthorized and notify the CSO?',
        'இந்த நபரை அனுமதியற்றவர் எனப் பதிவு செய்து CSO-க்குத் தெரிவிக்க விரும்புகிறீர்களா?',
      ),
      summaryTitle: _personNameController.text.trim().isNotEmpty
          ? _personNameController.text.trim()
          : AppStrings.tr('External Visitor', 'வெளி பார்வையாளர்'),
      summaryDetail: locInfo.locationLabel,
      confirmLabel: AppStrings.tr('Confirm', 'உறுதி செய்'),
      onSubmit: (_) async {
        setState(() {
          _isRecording = true;
          _errorMessage = null;
        });
        try {
          final notesText = _commentController.text.trim().isNotEmpty
              ? _commentController.text.trim()
              : (_failedRegisterNo.isNotEmpty
                  ? 'Face match ${widget.outcome.similarityPct}%. Entered Register No "$_failedRegisterNo" did not match database. Marked Unauthorized by Security Officer at ${locInfo.locationLabel}.'
                  : 'Face match ${widget.outcome.similarityPct}%. Identity could not be verified by Security Officer at ${locInfo.locationLabel}.');

          if (widget.unauthorizedSubmitter != null) {
            await widget.unauthorizedSubmitter!(
              name: displayName,
              phoneNumber: _mobileController.text.trim().isNotEmpty
                  ? _mobileController.text.trim()
                  : null,
              locationBlock: locInfo.locationLabel,
              guardName: guardName,
              notes: notesText,
              imageBase64: widget.outcome.capturedImageDataUrl.isNotEmpty
                  ? widget.outcome.capturedImageDataUrl
                  : null,
              proofPhoto: _proofPhoto,
              voiceNote: _voiceNote,
              logId: widget.outcome.logId,
            );
          } else {
            await ApiService.recordUnauthorizedAccess(
              name: displayName,
              phoneNumber: _mobileController.text.trim().isNotEmpty
                  ? _mobileController.text.trim()
                  : null,
              locationBlock: locInfo.locationLabel,
              guardName: guardName,
              notes: notesText,
              imageBase64: widget.outcome.capturedImageDataUrl.isNotEmpty
                  ? widget.outcome.capturedImageDataUrl
                  : null,
              proofPhoto: _proofPhoto,
              voiceNote: _voiceNote,
              logId: widget.outcome.logId,
            );
          }
          if (mounted) {
            setState(() {
              _isRecording = false;
              _recordedSuccess = true;
            });
          }
          return null;
        } catch (e) {
          if (mounted) {
            setState(() {
              _isRecording = false;
              _errorMessage = e.toString().replaceFirst('Exception: ', '');
            });
          }
          return e.toString().replaceFirst('Exception: ', '');
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_misbehaveReport != null) {
      return MisbehaveForwardedView(
        report: _misbehaveReport!,
        role: widget.role,
        onScanNext: widget.onRetryScan,
        onReturnHome: widget.onReturnHome,
      );
    }

    if (_recordedSuccess) {
      return _buildUnauthorizedRecordedView();
    }

    final showRegisterVerify = widget.outcome.verificationRequired;
    final locLabel = LocationService.instance.resolveDefaultCampusLocation(
      widget.session,
      role: widget.role,
    );

    return Scaffold(
      appBar: TopBar(
        title: showRegisterVerify
            ? AppStrings.tr('Verification Required', 'சரிபார்ப்பு தேவை')
            : AppStrings.tr('Unauthorised / Face Not Matched', 'அனுமதியற்றவர் / முகம் பொருந்தவில்லை'),
        onBack: widget.onRetryScan,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Hero captured face preview
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.line),
              ),
              child: Column(
                children: [
                  ResolvedNetworkOrMemoryImage(
                    source: widget.outcome.capturedImageDataUrl,
                    width: 96,
                    height: 112,
                    borderRadius: 16,
                    ringColor: photoRingColorForCategory(PhotoDeviationCategory.unauthorised),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${AppStrings.tr('Captured at', 'எடுக்கப்பட்ட இடம்')} $locLabel',
                    style: const TextStyle(color: AppColors.textMuted, fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                  if (!showRegisterVerify) ...[
                    const SizedBox(height: 8),
                    StatusBadge(
                      tone: StatusTone.red,
                      label: AppStrings.tr(
                        'UNAUTHORISED · ENTRY DENIED',
                        'அனுமதியற்றவர் · நுழைவு மறுக்கப்பட்டது',
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Text(
                    showRegisterVerify && !_registerNotVerified
                        ? AppStrings.tr('Verification Required', 'சரிபார்ப்பு தேவை')
                        : AppStrings.tr(
                            'Unauthorised / Face Not Matched',
                            'அனுமதியற்றவர் / முகம் பொருந்தவில்லை',
                          ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.text,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (widget.outcome.similarityPct > 0) ...[
                    const SizedBox(height: 4),
                    Text(
                      '${AppStrings.tr('Similarity Score', 'பொருத்த மதிப்பெண்')}: ${widget.outcome.similarityPct}%',
                      style: const TextStyle(color: AppColors.textMuted, fontSize: 11.5),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),

            // 75–84% confidence band -> Request Register Number verification
            if (showRegisterVerify) ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.line),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      AppStrings.tr(
                        'Enter Register No for Verification',
                        'சரிபார்ப்புக்காக பதிவு எண்ணை உள்ளிடவும்',
                      ),
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF45546B),
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      key: const ValueKey('unrecognized_register_input'),
                      controller: _registerController,
                      textCapitalization: TextCapitalization.characters,
                      onChanged: (_) {
                        if (_registerInputError != null || _registerNotVerified) {
                          setState(() {
                            _registerInputError = null;
                            _registerNotVerified = false;
                          });
                        }
                      },
                      decoration: InputDecoration(
                        hintText: AppStrings.tr(
                          'Enter Register No for Verification',
                          'சரிபார்ப்புக்காக பதிவு எண்ணை உள்ளிடவும்',
                        ),
                        hintStyle: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(11),
                          borderSide: const BorderSide(color: AppColors.line),
                        ),
                      ),
                    ),
                    if (_registerInputError != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        _registerInputError!,
                        style: const TextStyle(color: AppColors.redText, fontSize: 11),
                      ),
                    ],
                    const SizedBox(height: 12),
                    AppButton(
                      key: const ValueKey('verify_register_btn'),
                      text: _verifyingRegister
                          ? AppStrings.tr('Verifying Register No...', 'பதிவு எண் சரிபார்க்கப்படுகிறது...')
                          : AppStrings.tr('Verify Register No', 'பதிவு எண்ணைச் சரிபார்'),
                      isLoading: _verifyingRegister,
                      onPressed: _verifyRegisterNumber,
                      icon: const Icon(Icons.badge_outlined, size: 17, color: Colors.white),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],

            if (!showRegisterVerify) ...[
              AppButton(
                text: AppStrings.tr('Scan next person', 'அடுத்த நபரை ஸ்கேன் செய்'),
                variant: ButtonVariant.secondary,
                onPressed: widget.onRetryScan,
                icon: const Icon(Icons.qr_code_scanner, size: 17, color: AppColors.blue),
              ),
              const SizedBox(height: 12),
            ],

            // Failed register verification alert + Report Misbehave
            if (_registerNotVerified) ...[
              Container(
                padding: const EdgeInsets.all(14),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: AppColors.redBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFF0C7CA)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.shield_outlined, color: AppColors.red, size: 22),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppStrings.tr(
                                  'UNAUTHORISED · DO NOT ALLOW ENTRY',
                                  'அனுமதியற்றவர் · நுழைவை அனுமதிக்க வேண்டாம்',
                                ),
                                style: const TextStyle(
                                  color: AppColors.red,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                AppStrings.tr(
                                  'Register No does not match — Marked as Unauthorised',
                                  'பதிவு எண் பொருந்தவில்லை — அனுமதியற்றவராகக் குறிக்கப்பட்டது',
                                ),
                                style: const TextStyle(
                                  color: AppColors.redText,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                AppStrings.tr(
                                  'Register No "$_failedRegisterNo" did not match any active record in the database. Entry is not allowed.',
                                  '"$_failedRegisterNo" என்ற பதிவு எண் தரவுத்தளத்தில் உள்ள எந்தச் செயலில் உள்ள பதிவுடனும் பொருந்தவில்லை. நுழைவு அனுமதிக்கப்படாது.',
                                ),
                                style: const TextStyle(color: Color(0xFF7F1D1D), fontSize: 11.5),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    AppButton(
                      key: const ValueKey('report_misbehave_btn'),
                      text: AppStrings.tr('Report Misbehave', 'தவறான நடத்தை புகார்'),
                      variant: ButtonVariant.danger,
                      onPressed: _openReportMisbehaveDialog,
                      icon: const Icon(Icons.warning_amber_rounded, size: 17, color: AppColors.redText),
                    ),
                    const SizedBox(height: 8),
                    AppButton(
                      text: AppStrings.tr('Scan next person', 'அடுத்த நபரை ஸ்கேன் செய்'),
                      variant: ButtonVariant.secondary,
                      onPressed: widget.onRetryScan,
                      icon: const Icon(Icons.qr_code_scanner, size: 17, color: AppColors.blue),
                    ),
                  ],
                ),
              ),
            ],

            // Unauthorized reporting panel matching React
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.line),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    AppStrings.tr(
                      'Unable to verify identity? Mark as Unauthorised (do not allow entry).',
                      'அடையாளத்தைச் சரிபார்க்க முடியவில்லையா? அனுமதியற்றவர் எனக் குறிக்கவும் (நுழைவை அனுமதிக்க வேண்டாம்).',
                    ),
                    style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
                  ),
                  if (widget.role == 'supervisor') ...[
                    const SizedBox(height: 14),
                    AppButton(
                      key: const ValueKey('supervisor_open_unauthorized_form_btn'),
                      text: AppStrings.tr('Unauthorized', 'அனுமதியற்றவர்'),
                      variant: ButtonVariant.danger,
                      onPressed: widget.onOpenUnauthorizedForm,
                      icon: const Icon(Icons.shield_outlined, size: 17, color: AppColors.redText),
                    ),
                  ] else ...[
                    const SizedBox(height: 12),
                    Text(
                      AppStrings.tr('Person Name', 'நபரின் பெயர்'),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF45546B),
                      ),
                    ),
                    const SizedBox(height: 5),
                    VoiceCommentField(
                      fieldId: 'unrecognized_person_name',
                      controller: _personNameController,
                      maxLines: 1,
                      hintText: AppStrings.tr('Enter person name (optional)', 'பெயரை உள்ளிடவும் (விருப்பம்)'),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      AppStrings.tr('Mobile Number', 'கைபேசி எண்'),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF45546B),
                      ),
                    ),
                    const SizedBox(height: 5),
                    TextField(
                      controller: _mobileController,
                      keyboardType: TextInputType.phone,
                      style: const TextStyle(fontSize: 12),
                      decoration: InputDecoration(
                        hintText: AppStrings.tr('Enter mobile number (optional)', 'கைபேசி எண்ணை உள்ளிடவும் (விருப்பம்)'),
                        hintStyle: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(11),
                          borderSide: const BorderSide(color: AppColors.line),
                        ),
                      ),
                    ),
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
                      fieldId: 'unrecognized_voice_comment',
                      controller: _commentController,
                      maxLines: 2,
                      hintText: AppStrings.tr(
                        'Speak or type security observation (English or தமிழ்)...',
                        'பாதுகாப்புக் கருத்தைப் பேசவும் அல்லது தட்டச்சு செய்யவும்...',
                      ),
                    ),
                    const SizedBox(height: 12),
                    VoiceNoteRecorder(
                      value: _voiceNote,
                      onChangeValue: (next) => setState(() => _voiceNote = next),
                      disabled: _isRecording,
                    ),
                    const SizedBox(height: 12),
                    ProofPhotoPicker(
                      photo: _proofPhoto,
                      onChangePhoto: (next) => setState(() => _proofPhoto = next),
                      disabled: _isRecording,
                    ),
                    if (_errorMessage != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        _errorMessage!,
                        style: const TextStyle(color: AppColors.redText, fontSize: 11.5),
                      ),
                    ],
                    const SizedBox(height: 14),
                    AppButton(
                      key: const ValueKey('unrecognized_mark_unauthorized_btn'),
                      text: _isRecording
                          ? AppStrings.tr('Recording...', 'பதிவு செய்யப்படுகிறது...')
                          : AppStrings.tr('Unauthorized', 'அனுமதியற்றவர்'),
                      variant: ButtonVariant.danger,
                      isLoading: _isRecording,
                      onPressed: _confirmUnauthorizedSubmission,
                      icon: const Icon(Icons.shield_outlined, size: 17, color: AppColors.redText),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUnauthorizedRecordedView() {
    return Scaffold(
      appBar: TopBar(
        title: AppStrings.tr('Unauthorized Event Recorded', 'அனுமதியற்ற நிகழ்வு பதிவு செய்யப்பட்டது'),
        subtitle: AppStrings.tr('CSO & SUPERVISOR NOTIFIED', 'CSO & மேற்பார்வையாளருக்குத் தெரிவிக்கப்பட்டது'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 78,
                height: 78,
                decoration: BoxDecoration(
                  color: AppColors.amberBg,
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFECD29F), width: 2),
                ),
                child: const Icon(Icons.shield_outlined, color: AppColors.amber, size: 38),
              ),
            ),
            const SizedBox(height: 14),
            Center(
              child: StatusBadge(
                tone: StatusTone.amber,
                label: AppStrings.tr('CSO & SUPERVISOR NOTIFIED', 'CSO & மேற்பார்வையாளருக்குத் தெரிவிக்கப்பட்டது'),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              AppStrings.tr('Unauthorized Event Recorded', 'அனுமதியற்ற நிகழ்வு பதிவு செய்யப்பட்டது'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.text, fontSize: 19, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              AppStrings.tr(
                'Chief Security Officer (CSO) and Campus Supervisor have been notified.',
                'தலைமைப் பாதுகாப்பு அதிகாரி (CSO) மற்றும் வளாக மேற்பார்வையாளருக்கு தகவல் அனுப்பப்பட்டது.',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 12.5),
            ),
            if ((_voiceNote ?? '').trim().isNotEmpty) ...[
              const SizedBox(height: 16),
              VoiceNotePlayerCard(
                source: _voiceNote!,
                title: AppStrings.tr('Shared Voice Note', 'பகிரப்பட்ட குரல் குறிப்பு'),
              ),
            ],
            const SizedBox(height: 26),
            AppButton(
              text: AppStrings.tr('Scan next person', 'அடுத்த நபரை ஸ்கேன் செய்'),
              onPressed: widget.onRetryScan,
              icon: const Icon(Icons.qr_code_scanner, size: 17, color: Colors.white),
            ),
            const SizedBox(height: 10),
            AppButton(
              text: AppStrings.tr('Return home', 'முகப்புக்குத் திரும்பு'),
              variant: ButtonVariant.secondary,
              onPressed: widget.onReturnHome,
            ),
          ],
        ),
      ),
    );
  }
}
