import 'package:flutter/material.dart';
import '../config/theme.dart';
import '../l10n/app_strings.dart';
import '../models/security_models.dart';
import '../services/api_service.dart';
import '../services/auth_session_service.dart';
import '../services/location_service.dart';
import '../widgets/action_report_modal.dart';
import '../widgets/app_button.dart';
import '../widgets/report_widgets.dart';
import '../widgets/security_action_confirm_dialog.dart';
import '../widgets/status_badge.dart';
import '../widgets/top_bar.dart';
import '../widgets/voice_note_recorder.dart';

typedef StudentDetailLoader = Future<Map<String, dynamic>?> Function(String registerNumber);
typedef MisbehaveReportSubmitter = Future<SecurityReportModel> Function(Map<String, dynamic> payload);

class IdentityResultScreen extends StatefulWidget {
  final FaceVerificationOutcome outcome;
  final String role;
  final UserSession? session;
  final VoidCallback onBack;
  final VoidCallback onScanNext;
  final VoidCallback onReturnHome;
  final VoidCallback? onSessionExpired;
  final StudentDetailLoader? studentLoader;
  final MisbehaveReportSubmitter? reportSubmitter;
  final DirectActionReportSubmitter? actionReportSubmitter;

  const IdentityResultScreen({
    Key? key,
    required this.outcome,
    required this.role,
    this.session,
    required this.onBack,
    required this.onScanNext,
    required this.onReturnHome,
    this.onSessionExpired,
    this.studentLoader,
    this.reportSubmitter,
    this.actionReportSubmitter,
  }) : super(key: key);

  @override
  State<IdentityResultScreen> createState() => _IdentityResultScreenState();
}

class _IdentityResultScreenState extends State<IdentityResultScreen> {
  late MatchedIdentity _identity;
  SecurityReportModel? _submittedReport;
  final String _clientSubmissionId = ApiService.generateClientSubmissionId();

  @override
  void initState() {
    super.initState();
    _identity = widget.outcome.matchedPerson ??
        const MatchedIdentity(
          personType: 'student',
          identifier: '—',
          name: 'Verified Person',
          initials: 'VP',
          department: '—',
          institute: kDefaultInstitution,
        );
    if (!_identity.isStaff && _identity.identifier.trim().isNotEmpty) {
      _hydrateStudentRecord(_identity.identifier);
    }
    LocationService.instance.fetchCampusLocations(
      primaryLocation: LocationService.instance.resolveDefaultCampusLocation(
        widget.session,
        role: widget.role,
      ),
    );
  }

  Future<void> _hydrateStudentRecord(String regNo) async {
    try {
      final data = widget.studentLoader != null
          ? await widget.studentLoader!(regNo)
          : await ApiService.getStudentByRegister(regNo);
      if (data != null && mounted) {
        setState(() {
          _identity = _identity.mergeStudentRecord(data);
        });
      }
    } catch (_) {
      // Retain matched person info from verify-face response if enrichment call fails.
    }
  }

  Future<void> _openMisbehaveDialog() async {
    if (_submittedReport != null) return;
    final defaultLocation = LocationService.instance.resolveDefaultCampusLocation(
      widget.session,
      role: widget.role,
    );
    final scanPhoto = widget.outcome.capturedImageDataUrl.isNotEmpty
        ? widget.outcome.capturedImageDataUrl
        : (_identity.photoUrl ?? '');

    if (widget.role == 'supervisor') {
      final created = await showSupervisorActionReportModal(
        context: context,
        role: 'supervisor',
        initialClassification: 'AUTHORISED',
        initialPersonName: _identity.name,
        initialRegisterNumber: _identity.identifier,
        defaultLocation: defaultLocation,
        capturedPhoto: scanPhoto,
        customSubmitter: widget.actionReportSubmitter,
      );
      if (created != null && mounted) {
        setState(() {
          _submittedReport = created;
        });
      }
      return;
    }

    final locations = LocationService.instance.cachedLocations;

    await showSecurityActionConfirmDialog(
      context: context,
      title: AppStrings.tr('Confirm Misbehave Report', 'தவறான நடத்தை புகாரை உறுதி செய்'),
      message: AppStrings.tr(
        'Report this authorised person for Misbehaviour and notify CSO, Manager, and Campus Supervisor.',
        'இந்த நபரின் தவறான நடத்தையைப் பதிவு செய்து CSO, மேலாளர் மற்றும் வளாக மேற்பார்வையாளருக்குத் தெரிவிக்கவும்.',
      ),
      confirmLabel: AppStrings.tr('Confirm', 'உறுதி செய்'),
      locationOptions: locations,
      initialLocation: defaultLocation,
      showVoiceComment: true,
      showVoiceNote: true,
      showProofPhoto: true,
      onReauthenticate: widget.onSessionExpired,
      onSubmit: (result) async {
        try {
          final payload = <String, dynamic>{
            'classification': 'AUTHORISED',
            'register_number': _identity.identifier,
            'person_name': _identity.name,
            'location_block': result.location.isNotEmpty ? result.location : defaultLocation,
            'comments': result.comment,
            if (result.proofPhoto != null && result.proofPhoto!.isNotEmpty)
              'proof_photo': result.proofPhoto,
            if (scanPhoto.isNotEmpty) 'scan_photo': scanPhoto,
            if (result.voiceNote != null && result.voiceNote!.isNotEmpty)
              'voice_note': result.voiceNote,
            'notify_cso': true,
            'client_submission_id': _clientSubmissionId,
          };

          final report = widget.reportSubmitter != null
              ? await widget.reportSubmitter!(payload)
              : SecurityReportModel.fromJson(await ApiService.submitSecurityReport(payload));

          if (mounted) {
            setState(() {
              _submittedReport = report;
            });
          }
          return null;
        } on ApiException catch (e) {
          if (e.statusCode == 401) {
            return AppStrings.tr(
              'Your session expired or was signed out on this device. Please sign in again to submit this report.',
              'உங்கள் அமர்வு காலாவதியானது அல்லது வெளியேற்றப்பட்டது. புகாரைச் சமர்ப்பிக்க மீண்டும் உள்நுழையவும்.',
            );
          }
          return e.message;
        } catch (e) {
          return e.toString().replaceFirst('Exception: ', '');
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_submittedReport != null) {
      return MisbehaveForwardedView(
        report: _submittedReport!,
        role: widget.role,
        onScanNext: widget.onScanNext,
        onReturnHome: widget.onReturnHome,
      );
    }

    final displayPhoto = widget.outcome.capturedImageDataUrl.isNotEmpty
        ? widget.outcome.capturedImageDataUrl
        : (_identity.photoUrl ?? '');
    final photoCat = _identity.isStaff
        ? PhotoDeviationCategory.neutral
        : resolvePhotoDeviationCategory(
            accommodationType: _identity.accommodationType,
            transportationType: _identity.transportationType,
            routeNumber: _identity.routeNumber,
          );
    final ringColor = photoRingColorForCategory(photoCat);
    final categoryLabel = photoDeviationLabel(photoCat);
    final simPct = _identity.similarityPct > 0
        ? _identity.similarityPct
        : widget.outcome.similarityPct;
    final cleanYear = _identity.yearRoman.replaceAll(RegExp(r'year', caseSensitive: false), '').trim();
    final yearDept = [
      if (cleanYear.isNotEmpty) '$cleanYear Year',
      if (_identity.department.trim().isNotEmpty) _identity.department.trim(),
    ].join(' · ');

    return Scaffold(
      appBar: TopBar(
        title: AppStrings.tr('Identity verified', 'அடையாளம் சரிபார்க்கப்பட்டது'),
        subtitle: widget.role == 'security'
            ? AppStrings.tr('Authorised - Access Granted', 'அனுமதிக்கப்பட்டது - நுழைவு அனுமதி')
            : AppStrings.tr('Review before confirming', 'உறுதிப்படுத்தும் முன் சரிபார்க்கவும்'),
        onBack: widget.onBack,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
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
                    source: displayPhoto,
                    width: 96,
                    height: 112,
                    borderRadius: 16,
                    ringColor: ringColor,
                  ),
                  if (categoryLabel.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    StatusBadge(
                      tone: photoCat == PhotoDeviationCategory.transport
                          ? StatusTone.amber
                          : photoCat == PhotoDeviationCategory.hosteller
                              ? StatusTone.blue
                              : StatusTone.green,
                      label: categoryLabel,
                    ),
                  ],
                  const SizedBox(height: 10),
                  StatusBadge(
                    tone: StatusTone.green,
                    label: widget.outcome.verifiedViaRegister
                        ? AppStrings.tr(
                            'Authorised (Verified via Register No)',
                            'அங்கீகரிக்கப்பட்டது (பதிவு எண் மூலம் சரிபார்க்கப்பட்டது)',
                          )
                        : '${AppStrings.tr('Face Matched', 'முகப் பொருத்தம்')} $simPct% · ${AppStrings.tr('Authorised', 'அங்கீகரிக்கப்பட்டது')}',
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _identity.name,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.text,
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _identity.isStaff
                        ? AppStrings.tr('Staff', 'பணியாளர்')
                        : [
                            AppStrings.tr('Student', 'மாணவர்'),
                            if (cleanYear.isNotEmpty) AppStrings.translateYear('Year $cleanYear'),
                            if (_identity.batch.trim().isNotEmpty)
                              '${AppStrings.tr('Batch', 'தொகுதி')} ${_identity.batch.trim()}',
                          ].join(' · '),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.blueLight,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _identity.institute,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.blue,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Profile Details Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.line),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${_identity.institute.toUpperCase()} · ${AppStrings.tr('VERIFIED PROFILE', 'சரிபார்க்கப்பட்ட சுயவிவரம்')}',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: AppColors.navy,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Divider(height: 1, color: AppColors.line),
                  const SizedBox(height: 10),
                  if (_identity.isStaff) ...[
                    _detailRow(AppStrings.tr('Name', 'பெயர்'), _identity.name),
                    _detailRow(AppStrings.tr('Employee ID', 'பணியாளர் எண்'), _identity.identifier),
                    _detailRow(AppStrings.tr('Designation', 'பதவி'), _identity.designation ?? 'Staff'),
                    _detailRow(AppStrings.tr('Department', 'துறை'), _identity.department),
                    _detailRow(AppStrings.tr('Institute', 'நிறுவனம்'), _identity.institute),
                  ] else ...[
                    _detailRow(AppStrings.tr('Name', 'பெயர்'), _identity.name),
                    _detailRow(AppStrings.tr('Register Number', 'பதிவு எண்'), _identity.identifier),
                    _detailRow(AppStrings.tr('Class', 'வகுப்பு'), _identity.studentClass),
                    if (yearDept.isNotEmpty)
                      _detailRow(AppStrings.tr('Year & Department', 'ஆண்டு & துறை'), yearDept),
                    if (_identity.batch.trim().isNotEmpty)
                      _detailRow(AppStrings.tr('Batch', 'தொகுதி'), _identity.batch.trim()),
                    _detailRow(AppStrings.tr('Institute', 'நிறுவனம்'), _identity.institute),
                    _detailRow(
                      AppStrings.tr('Accommodation Type', 'தங்குமிட வகை'),
                      AppStrings.translateResidence(_identity.accommodationType),
                    ),
                    if (_identity.accommodationType == 'Hosteller') ...[
                      if ((_identity.hostelName ?? '').trim().isNotEmpty)
                        _detailRow(AppStrings.tr('Hostel Name', 'விடுதி பெயர்'), _identity.hostelName!),
                      if ((_identity.roomNumber ?? '').trim().isNotEmpty)
                        _detailRow(AppStrings.tr('Room Number', 'அறை எண்'), _identity.roomNumber!),
                    ] else ...[
                      if ((_identity.transportationType ?? '').trim().isNotEmpty)
                        _detailRow(AppStrings.tr('Mode of Transport', 'போக்குவரத்து வகை'), _identity.transportationType!),
                      if ((_identity.residentialAddress ?? '').trim().isNotEmpty)
                        _detailRow(AppStrings.tr('Location', 'இடம்'), _identity.residentialAddress!),
                      if ((_identity.boardingPoint ?? '').trim().isNotEmpty)
                        _detailRow(AppStrings.tr('Boarding Point', 'ஏறும் இடம்'), _identity.boardingPoint!),
                      if ((_identity.routeNumber ?? '').trim().isNotEmpty)
                        _detailRow(AppStrings.tr('Route Number', 'வழி எண்'), _identity.routeNumber!),
                    ],
                  ],
                ],
              ),
            ),

            const SizedBox(height: 18),

            // Security actions match React: Misbehave (red) + Back to Scan (secondary)
            AppButton(
              key: const ValueKey('identity_misbehave_btn'),
              text: AppStrings.tr('Misbehave', 'தவறான நடத்தை'),
              variant: ButtonVariant.danger,
              onPressed: _openMisbehaveDialog,
              icon: const Icon(Icons.shield_outlined, size: 17, color: AppColors.redText),
            ),
            const SizedBox(height: 10),
            AppButton(
              key: const ValueKey('identity_back_to_scan_btn'),
              text: AppStrings.tr('Back to Scan', 'மீண்டும் ஸ்கேன் செய்ய'),
              variant: ButtonVariant.secondary,
              onPressed: widget.onScanNext,
              icon: const Icon(Icons.qr_code_scanner, size: 17, color: AppColors.blue),
            ),
          ],
        ),
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                color: AppColors.text,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class MisbehaveForwardedView extends StatelessWidget {
  final SecurityReportModel report;
  final String role;
  final VoidCallback onScanNext;
  final VoidCallback onReturnHome;

  const MisbehaveForwardedView({
    Key? key,
    required this.report,
    required this.role,
    required this.onScanNext,
    required this.onReturnHome,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final remarks = report.csoComments ?? report.supervisorComments ?? report.securityComments;
    final hasVoiceNote = (report.voiceNote ?? '').trim().isNotEmpty;
    final isSupervisor = role == 'supervisor';

    return Scaffold(
      appBar: TopBar(
        title: AppStrings.tr('Misbehaviour report forwarded', 'தவறான நடத்தை புகார் அனுப்பப்பட்டது'),
        subtitle: AppStrings.tr('MISBEHAVIOUR REPORT LOGGED', 'தவறான நடத்தை புகார் பதிவு செய்யப்பட்டது'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 74,
                height: 74,
                decoration: BoxDecoration(
                  color: AppColors.amberBg,
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFECD29F), width: 2),
                ),
                child: const Icon(Icons.shield_outlined, color: AppColors.amber, size: 36),
              ),
            ),
            const SizedBox(height: 14),
            Center(
              child: StatusBadge(
                tone: StatusTone.amber,
                label: isSupervisor
                    ? AppStrings.tr('CSO & MANAGER NOTIFIED', 'CSO & மேலாளருக்குத் தெரிவிக்கப்பட்டது')
                    : AppStrings.tr(
                        'CSO, MANAGER & SUPERVISOR NOTIFIED',
                        'CSO, மேலாளர் & மேற்பார்வையாளருக்குத் தெரிவிக்கப்பட்டது',
                      ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              AppStrings.tr(
                'Misbehaviour report forwarded',
                'தவறான நடத்தை புகார் அனுப்பப்பட்டது',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.text,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              isSupervisor
                  ? AppStrings.tr(
                      'The misbehaviour report has been recorded and forwarded to the CSO and Manager.',
                      'தவறான நடத்தை புகார் CSO மற்றும் மேலாளருக்கு அனுப்பப்பட்டது.',
                    )
                  : AppStrings.tr(
                      'The misbehaviour report has been forwarded to the CSO, Manager, and Campus Supervisor.',
                      'தவறான நடத்தை புகார் CSO, மேலாளர் மற்றும் வளாக மேற்பார்வையாளர் ஆகியோருக்கு அனுப்பப்பட்டது.',
                    ),
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.line),
              ),
              child: Column(
                children: [
                  _receiptRow(AppStrings.tr('Report ID', 'புகார் எண்'), report.reportId),
                  _receiptRow(AppStrings.tr('Person', 'நபர்'), report.personName),
                  if ((report.registerNumber ?? '').isNotEmpty)
                    _receiptRow(AppStrings.tr('Register Number', 'பதிவு எண்'), report.registerNumber!)
                  else if (report.mobileNumber.isNotEmpty)
                    _receiptRow(AppStrings.tr('Mobile Number', 'கைபேசி எண்'), report.mobileNumber),
                  if (remarks.trim().isNotEmpty)
                    _receiptRow(AppStrings.tr('Remarks', 'குறிப்பு'), remarks),
                  _receiptRow(
                    AppStrings.tr('Forwarded to', 'அனுப்பப்பட்டவர்கள்'),
                    isSupervisor
                        ? AppStrings.tr('CSO & Manager', 'CSO & மேலாளர்')
                        : AppStrings.tr('CSO, Manager & Supervisor', 'CSO, மேலாளர் & மேற்பார்வையாளர்'),
                  ),
                ],
              ),
            ),
            if (hasVoiceNote) ...[
              const SizedBox(height: 14),
              VoiceNotePlayerCard(
                source: report.voiceNote!,
                title: AppStrings.tr('Shared Voice Note', 'பகிரப்பட்ட குரல் குறிப்பு'),
              ),
            ],
            const SizedBox(height: 24),
            AppButton(
              text: AppStrings.tr('Scan next person', 'அடுத்த நபரை ஸ்கேன் செய்'),
              onPressed: onScanNext,
              icon: const Icon(Icons.qr_code_scanner, size: 17, color: Colors.white),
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
    );
  }

  Widget _receiptRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.text),
            ),
          ),
        ],
      ),
    );
  }
}
