import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../config/theme.dart';
import '../l10n/app_strings.dart';
import '../models/security_models.dart';
import '../services/api_service.dart';
import 'app_button.dart';
import 'proof_photo_picker.dart';
import 'status_badge.dart';
import 'voice_comment_field.dart';
import 'voice_note_recorder.dart';

typedef ReportMutationHandler = Future<SecurityReportModel> Function(
  String reportId,
  String comments,
  String? proofPhoto,
  String? voiceNote,
);

StatusTone reportStatusTone(String status) {
  switch (status) {
    case 'ESCALATED TO CSO':
      return StatusTone.blue;
    case 'ACTION TAKEN':
      return StatusTone.green;
    case 'REVOKED':
      return StatusTone.red;
    default:
      return StatusTone.amber;
  }
}

class ResolvedNetworkOrMemoryImage extends StatelessWidget {
  final String? source;
  final double width;
  final double height;
  final double borderRadius;
  final Color? ringColor;
  final IconData fallbackIcon;

  const ResolvedNetworkOrMemoryImage({
    Key? key,
    required this.source,
    this.width = 58,
    this.height = 58,
    this.borderRadius = 12,
    this.ringColor,
    this.fallbackIcon = Icons.person_outline,
  }) : super(key: key);

  Uint8List? _tryDecodeBase64(String src) {
    if (src.startsWith('data:image/') && src.contains(',')) {
      try {
        return base64Decode(src.split(',').sublist(1).join(','));
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final cleaned = (source ?? '').trim();
    Widget inner;
    if (cleaned.isEmpty) {
      inner = Container(
        width: width,
        height: height,
        color: AppColors.grayBg,
        child: Icon(fallbackIcon, color: AppColors.gray, size: width * 0.48),
      );
    } else {
      final bytes = _tryDecodeBase64(cleaned);
      if (bytes != null) {
        inner = Image.memory(
          bytes,
          width: width,
          height: height,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _fallbackBox(),
        );
      } else {
        final resolvedUrl = ApiService.resolveMediaUrlSync(cleaned);
        inner = Image.network(
          resolvedUrl,
          width: width,
          height: height,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _fallbackBox(),
        );
      }
    }

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius + 2),
        border: Border.all(
          color: ringColor ?? AppColors.line,
          width: ringColor != null ? 3.0 : 1.0,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: inner,
      ),
    );
  }

  Widget _fallbackBox() {
    return Container(
      width: width,
      height: height,
      color: AppColors.grayBg,
      child: Icon(fallbackIcon, color: AppColors.gray, size: width * 0.48),
    );
  }
}

class ReportAlertCard extends StatelessWidget {
  final SecurityReportModel report;
  final VoidCallback onOpen;

  const ReportAlertCard({
    Key? key,
    required this.report,
    required this.onOpen,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final isMisbehave = report.isMisbehave;
    final scanPhoto = report.resolvedScanPhotoSync();
    final hasPhoto = scanPhoto.isNotEmpty;
    final previewText = (report.csoComments ?? '').trim().isNotEmpty
        ? report.csoComments!.trim()
        : (report.supervisorComments ?? '').trim().isNotEmpty
            ? report.supervisorComments!.trim()
            : report.securityComments.trim().isNotEmpty
                ? report.securityComments.trim()
                : (report.maintenanceComments ?? '').trim().isNotEmpty
                    ? report.maintenanceComments!.trim()
                    : AppStrings.tr(
                        'Misbehave alert sent to Supervisor',
                        'மேற்பார்வையாளருக்கு அனுப்பப்பட்ட தவறான நடத்தை எச்சரிக்கை',
                      );

    final borderColor = isMisbehave ? const Color(0xFFEFC2C6) : const Color(0xFFB9CFF0);
    final leftAccentColor = isMisbehave ? AppColors.red : AppColors.blue;
    final cardBg = isMisbehave
        ? const Color(0xFFFFF9FA)
        : (report.isClosed ? Colors.white : const Color(0xFFF7FAFF));
    final badgeBg = isMisbehave ? AppColors.redBg : AppColors.blueLight;
    final badgeColor = isMisbehave ? AppColors.red : AppColors.blue;
    final ringCat = resolvePhotoDeviationCategory(
      isUnauthorized: !isMisbehave,
      accommodationType: report.authorisationDetails['residence_type']?.toString(),
      routeNumber: report.authorisationDetails['bus_route']?.toString(),
      transportationType:
          (report.authorisationDetails['bus_route']?.toString().trim().isNotEmpty ?? false)
              ? 'College Bus'
              : null,
    );

    return InkWell(
      onTap: onOpen,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(15),
          child: Container(
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: leftAccentColor, width: 3.5)),
            ),
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (hasPhoto)
                      Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: ResolvedNetworkOrMemoryImage(
                          source: scanPhoto,
                          width: 56,
                          height: 68,
                          borderRadius: 10,
                          ringColor: photoRingColorForCategory(ringCat),
                        ),
                      )
                    else
                      Container(
                        width: 40,
                        height: 40,
                        margin: const EdgeInsets.only(right: 12),
                        decoration: BoxDecoration(
                          color: badgeBg,
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Icon(
                          isMisbehave ? Icons.person_outline : Icons.shield_outlined,
                          color: badgeColor,
                          size: 20,
                        ),
                      ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${report.reportId} · ${isMisbehave ? AppStrings.tr('MISBEHAVE', 'தவறான நடத்தை') : AppStrings.tr('UNAUTHORISED', 'அனுமதியற்றது')}',
                            style: TextStyle(
                              color: badgeColor,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${report.personName}${(report.registerNumber ?? '').isNotEmpty ? ' (${report.registerNumber})' : ''}',
                            style: const TextStyle(
                              color: AppColors.text,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${report.mobileNumber} · ${AppStrings.tr('Reported by', 'அறிக்கை அளித்தவர்')}: ${report.reportedByName}',
                            style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '"$previewText"',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFF334155),
                              fontSize: 11.5,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(Icons.location_on_outlined, size: 13, color: AppColors.textMuted),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        report.locationBlock,
                        style: const TextStyle(
                          color: Color(0xFF526B8E),
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if ((report.voiceNote ?? '').trim().isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.blueLight,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.mic, size: 11, color: AppColors.blue),
                            const SizedBox(width: 3),
                            Text(
                              AppStrings.tr('Voice note', 'குரல் குறிப்பு'),
                              style: const TextStyle(
                                fontSize: 10,
                                color: AppColors.blue,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(Icons.access_time, size: 12, color: AppColors.textMuted),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        formatDisplayTimestamp(report.createdAt),
                        style: const TextStyle(color: AppColors.textMuted, fontSize: 10),
                      ),
                    ),
                    StatusBadge(
                      tone: reportStatusTone(report.status),
                      label: AppStrings.translateReviewStatus(report.status),
                    ),
                    const SizedBox(width: 6),
                    TextButton(
                      style: TextButton.styleFrom(
                        minimumSize: Size.zero,
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      ),
                      onPressed: onOpen,
                      child: Text(
                        AppStrings.tr('Open', 'திற'),
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> showReportDetailModal({
  required BuildContext context,
  required SecurityReportModel report,
  required String role,
  ValueChanged<SecurityReportModel>? onReportUpdated,
  ReportMutationHandler? maintenanceHandler,
  ReportMutationHandler? escalateHandler,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) {
      return _ReportDetailSheet(
        report: report,
        role: role,
        onReportUpdated: onReportUpdated,
        maintenanceHandler: maintenanceHandler,
        escalateHandler: escalateHandler,
      );
    },
  );
}

class _ReportDetailSheet extends StatefulWidget {
  final SecurityReportModel report;
  final String role;
  final ValueChanged<SecurityReportModel>? onReportUpdated;
  final ReportMutationHandler? maintenanceHandler;
  final ReportMutationHandler? escalateHandler;

  const _ReportDetailSheet({
    required this.report,
    required this.role,
    this.onReportUpdated,
    this.maintenanceHandler,
    this.escalateHandler,
  });

  @override
  State<_ReportDetailSheet> createState() => _ReportDetailSheetState();
}

class _ReportDetailSheetState extends State<_ReportDetailSheet> {
  late SecurityReportModel _currentReport;
  String? _actionMode; // 'maintenance' | 'escalate'
  final TextEditingController _actionController = TextEditingController();
  String? _actionProofPhoto;
  String? _actionVoiceNote;
  String? _actionError;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _currentReport = widget.report;
  }

  @override
  void dispose() {
    _actionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isMisbehave = _currentReport.isMisbehave;
    final details = _currentReport.authorisationDetails;
    final scanPhoto = _currentReport.resolvedScanPhotoSync();
    final proofPhoto = ApiService.resolveMediaUrlSync(_currentReport.proofPhoto);
    final showSeparateProof = proofPhoto.isNotEmpty && proofPhoto != scanPhoto;

    final canSupervisorEscalate =
        widget.role == 'supervisor' && _currentReport.status == 'PENDING REVIEW';
    final canSupervisorMaintenance = widget.role == 'supervisor' &&
        _currentReport.isMisbehave &&
        !_currentReport.isClosed;

    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      minChildSize: 0.5,
      expand: false,
      builder: (context, scrollController) {
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: isMisbehave ? AppColors.redBg : AppColors.blueLight,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(
                      Icons.description_outlined,
                      color: isMisbehave ? AppColors.red : AppColors.blue,
                      size: 19,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isMisbehave
                              ? AppStrings.tr('Misbehave', 'தவறான நடத்தை')
                              : AppStrings.tr('Unauthorised', 'அனுமதியற்றது'),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppColors.text,
                          ),
                        ),
                        Text(
                          '${_currentReport.reportId} · ${formatDisplayTimestamp(_currentReport.createdAt)}',
                          style: const TextStyle(
                              fontSize: 11, color: AppColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                  StatusBadge(
                    tone: reportStatusTone(_currentReport.status),
                    label: AppStrings.translateReviewStatus(_currentReport.status),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: AppColors.textMuted),
                    onPressed:
                        _isSubmitting ? null : () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.line),
            Expanded(
              child: ListView(
                controller: scrollController,
                padding: EdgeInsets.fromLTRB(
                  18,
                  18,
                  18,
                  MediaQuery.of(context).viewInsets.bottom + 24,
                ),
                children: [
                  _sectionBox(
                    title: AppStrings.tr('Incident Summary', 'சம்பவச் சுருக்கம்'),
                    child: Column(
                      children: [
                        _kv(AppStrings.tr('Person', 'நபர்'),
                            _currentReport.personName),
                        if ((_currentReport.registerNumber ?? '').isNotEmpty)
                          _kv(
                            AppStrings.tr('Register Number / ID', 'பதிவு எண் / ID'),
                            _currentReport.registerNumber!,
                          ),
                        if (_currentReport.mobileNumber.isNotEmpty)
                          _kv(AppStrings.tr('Mobile Number', 'கைபேசி எண்'),
                              _currentReport.mobileNumber),
                        _kv(AppStrings.tr('Location', 'இடம்'),
                            _currentReport.locationBlock),
                        _kv(
                          AppStrings.tr('Reported by', 'அறிக்கை அளித்தவர்'),
                          '${_currentReport.reportedByName} (${_currentReport.reportedByRole})',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  _sectionBox(
                    title: AppStrings.tr(
                        'Remarks & Attachments', 'குறிப்புகள் & இணைப்புகள்'),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_currentReport.securityComments.trim().isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Text(
                              _currentReport.securityComments,
                              style: const TextStyle(
                                  fontSize: 12.5, color: AppColors.text),
                            ),
                          ),
                        if ((_currentReport.voiceNote ?? '').trim().isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: VoiceNotePlayerCard(
                                source: _currentReport.voiceNote!),
                          ),
                        if (scanPhoto.isNotEmpty || showSeparateProof)
                          Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            children: [
                              if (scanPhoto.isNotEmpty)
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      AppStrings.tr('Scan Photo', 'ஸ்கேன் படம்'),
                                      style: const TextStyle(
                                          fontSize: 10,
                                          color: AppColors.textMuted),
                                    ),
                                    const SizedBox(height: 4),
                                    ResolvedNetworkOrMemoryImage(
                                      source: scanPhoto,
                                      width: 96,
                                      height: 112,
                                      borderRadius: 10,
                                    ),
                                  ],
                                ),
                              if (showSeparateProof)
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      AppStrings.tr(
                                          'Attached Image', 'இணைக்கப்பட்ட படம்'),
                                      style: const TextStyle(
                                          fontSize: 10,
                                          color: AppColors.textMuted),
                                    ),
                                    const SizedBox(height: 4),
                                    ResolvedNetworkOrMemoryImage(
                                      source: proofPhoto,
                                      width: 96,
                                      height: 112,
                                      borderRadius: 10,
                                    ),
                                  ],
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  if ((_currentReport.maintenanceComments ?? '')
                      .trim()
                      .isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _sectionBox(
                      title: isMisbehave
                          ? AppStrings.tr(
                              'Supervisor Notes', 'மேற்பார்வையாளர் குறிப்புகள்')
                          : AppStrings.tr(
                              'Maintenance Comments', 'பராமரிப்பு கருத்துகள்'),
                      bgColor: AppColors.blueLight,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_currentReport.maintenanceComments!,
                              style: const TextStyle(fontSize: 12.5)),
                          const SizedBox(height: 4),
                          Text(
                            '${_currentReport.maintenanceByName ?? ''} · ${formatDisplayTimestamp(_currentReport.maintenanceAt)}',
                            style: const TextStyle(
                                fontSize: 10.5, color: AppColors.textMuted),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if ((_currentReport.supervisorComments ?? '')
                      .trim()
                      .isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _sectionBox(
                      title: AppStrings.tr('Supervisor Escalation Comments',
                          'மேற்பார்வையாளர் கருத்துகள்'),
                      bgColor: AppColors.blueLight,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_currentReport.supervisorComments!,
                              style: const TextStyle(fontSize: 12.5)),
                          const SizedBox(height: 4),
                          Text(
                            '${_currentReport.supervisorName ?? ''} · ${formatDisplayTimestamp(_currentReport.escalatedAt ?? _currentReport.actionTakenAt)}',
                            style: const TextStyle(
                                fontSize: 10.5, color: AppColors.textMuted),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if ((_currentReport.csoComments ?? '').trim().isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _sectionBox(
                      title: AppStrings.tr('CSO Final Report', 'CSO இறுதி அறிக்கை'),
                      bgColor: AppColors.greenBg,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_currentReport.csoComments!,
                              style: const TextStyle(fontSize: 12.5)),
                          const SizedBox(height: 4),
                          Text(
                            '${_currentReport.csoName ?? ''} · ${formatDisplayTimestamp(_currentReport.actionTakenAt)}',
                            style: const TextStyle(
                                fontSize: 10.5, color: AppColors.textMuted),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if ((_currentReport.revocationReason ?? '')
                      .trim()
                      .isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _sectionBox(
                      title: AppStrings.tr(
                          'Revocation Reason', 'ரத்து செய்வதற்கான காரணம்'),
                      bgColor: AppColors.redBg,
                      child: Text(_currentReport.revocationReason!,
                          style: const TextStyle(fontSize: 12.5)),
                    ),
                  ],
                  if (details.isNotEmpty && isMisbehave) ...[
                    const SizedBox(height: 12),
                    _sectionBox(
                      title: AppStrings.tr('Person Details', 'நபர் விவரங்கள்'),
                      child: Column(
                        children: [
                          if (details['department'] != null)
                            _kv(AppStrings.tr('Department', 'துறை'),
                                '${details['department']}'),
                          if (details['year'] != null)
                            _kv(AppStrings.tr('Year', 'ஆண்டு'),
                                '${details['year']}'),
                          if (details['batch'] != null)
                            _kv(AppStrings.tr('Batch', 'தொகுதி'),
                                '${details['batch']}'),
                          if (details['residence_type'] != null)
                            _kv(
                              AppStrings.tr('Accommodation Type', 'தங்குமிட வகை'),
                              '${details['residence_type']}',
                            ),
                          if (details['hostel_name'] != null)
                            _kv(AppStrings.tr('Hostel Name', 'விடுதி பெயர்'),
                                '${details['hostel_name']}'),
                          if (details['bus_route'] != null)
                            _kv(AppStrings.tr('Bus Route', 'பேருந்து வழி'),
                                '${details['bus_route']}'),
                        ],
                      ),
                    ),
                  ],
                  if (_currentReport.history.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _sectionBox(
                      title: AppStrings.tr('Action History', 'நடவடிக்கை வரலாறு'),
                      child: Column(
                        children: _currentReport.history.map((h) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(Icons.history,
                                    size: 15, color: AppColors.blue),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${h.actionType} · ${h.actorName}',
                                        style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700),
                                      ),
                                      if (h.comments.trim().isNotEmpty)
                                        Text(h.comments,
                                            style: const TextStyle(
                                                fontSize: 11,
                                                color: AppColors.text)),
                                      Text(
                                        formatDisplayTimestamp(h.actionTimestamp),
                                        style: const TextStyle(
                                            fontSize: 10,
                                            color: AppColors.textMuted),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                  if (_actionMode != null) ...[
                    const SizedBox(height: 14),
                    _sectionBox(
                      title: _actionMode == 'escalate'
                          ? AppStrings.tr('Supervisor Escalation Comments *',
                              'மேற்பார்வையாளர் மேல்முறையீட்டு கருத்துகள் *')
                          : AppStrings.tr('Maintenance Comments *',
                              'பராமரிப்பு கருத்துகள் *'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          VoiceCommentField(
                            fieldId:
                                'report_action_${_currentReport.reportId}_$_actionMode',
                            controller: _actionController,
                            maxLines: 3,
                            hintText: _actionMode == 'escalate'
                                ? AppStrings.tr(
                                    'Enter mandatory comments before escalating (English or தமிழ்)...',
                                    'மேல்முறையீடு செய்யும் முன் கருத்துகளை உள்ளிடவும்...',
                                  )
                                : AppStrings.tr(
                                    'Enter maintenance / follow-up comments...',
                                    'பராமரிப்பு / பின்தொடர்தல் கருத்துகளை உள்ளிடவும்...',
                                  ),
                          ),
                          const SizedBox(height: 10),
                          VoiceNoteRecorder(
                            value: _actionVoiceNote,
                            onChangeValue: (val) =>
                                setState(() => _actionVoiceNote = val),
                            disabled: _isSubmitting,
                          ),
                          const SizedBox(height: 10),
                          ProofPhotoPicker(
                            photo: _actionProofPhoto,
                            onChangePhoto: (val) =>
                                setState(() => _actionProofPhoto = val),
                            disabled: _isSubmitting,
                          ),
                          if (_actionError != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              _actionError!,
                              style: const TextStyle(
                                  color: AppColors.redText, fontSize: 11.5),
                            ),
                          ],
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: AppButton(
                                  text: AppStrings.tr('Cancel', 'ரத்து செய்'),
                                  variant: ButtonVariant.secondary,
                                  onPressed: _isSubmitting
                                      ? null
                                      : () => setState(() {
                                            _actionMode = null;
                                            _actionError = null;
                                          }),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: AppButton(
                                  key: const ValueKey('report_action_submit_btn'),
                                  text: _isSubmitting
                                      ? AppStrings.tr('Submitting...',
                                          'சமர்ப்பிக்கப்படுகிறது...')
                                      : AppStrings.tr('Submit', 'சமர்ப்பி'),
                                  isLoading: _isSubmitting,
                                  onPressed: _isSubmitting
                                      ? null
                                      : () async {
                                          final comments =
                                              _actionController.text.trim();
                                          if (comments.isEmpty) {
                                            setState(() {
                                              _actionError = AppStrings.tr(
                                                'Mandatory comments are required before submitting.',
                                                'சமர்ப்பிக்கும் முன் கருத்துகள் கட்டாயம்.',
                                              );
                                            });
                                            return;
                                          }
                                          setState(() {
                                            _isSubmitting = true;
                                            _actionError = null;
                                          });
                                          try {
                                            final updated = _actionMode ==
                                                    'escalate'
                                                ? (widget.escalateHandler != null
                                                    ? await widget
                                                        .escalateHandler!(
                                                        _currentReport.reportId,
                                                        comments,
                                                        _actionProofPhoto,
                                                        _actionVoiceNote,
                                                      )
                                                    : SecurityReportModel
                                                        .fromJson(
                                                        await ApiService
                                                            .escalateReportToCso(
                                                          _currentReport.reportId,
                                                          comments: comments,
                                                          proofPhoto:
                                                              _actionProofPhoto,
                                                          voiceNote:
                                                              _actionVoiceNote,
                                                        ),
                                                      ))
                                                : (widget.maintenanceHandler !=
                                                        null
                                                    ? await widget
                                                        .maintenanceHandler!(
                                                        _currentReport.reportId,
                                                        comments,
                                                        _actionProofPhoto,
                                                        _actionVoiceNote,
                                                      )
                                                    : SecurityReportModel
                                                        .fromJson(
                                                        await ApiService
                                                            .recordMaintenanceReport(
                                                          _currentReport.reportId,
                                                          comments: comments,
                                                          proofPhoto:
                                                              _actionProofPhoto,
                                                          voiceNote:
                                                              _actionVoiceNote,
                                                        ),
                                                      ));
                                            if (!mounted) return;
                                            widget.onReportUpdated?.call(updated);
                                            setState(() {
                                              _currentReport = updated;
                                              _actionMode = null;
                                              _actionController.clear();
                                              _actionProofPhoto = null;
                                              _actionVoiceNote = null;
                                              _isSubmitting = false;
                                            });
                                          } catch (e) {
                                            if (!mounted) return;
                                            setState(() {
                                              _isSubmitting = false;
                                              _actionError = e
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
                  ] else if (canSupervisorEscalate ||
                      canSupervisorMaintenance) ...[
                    const SizedBox(height: 14),
                    if (canSupervisorMaintenance)
                      AppButton(
                        key: const ValueKey('report_maintenance_btn'),
                        text: AppStrings.tr(
                            'Maintenance', 'பராமரிப்பு / குறிப்பு'),
                        variant: ButtonVariant.secondary,
                        onPressed: () => setState(() {
                          _actionMode = 'maintenance';
                          _actionController.text =
                              _currentReport.maintenanceComments ?? '';
                          _actionProofPhoto = null;
                          _actionVoiceNote = null;
                          _actionError = null;
                        }),
                      ),
                    if (canSupervisorMaintenance && canSupervisorEscalate)
                      const SizedBox(height: 8),
                    if (canSupervisorEscalate)
                      AppButton(
                        key: const ValueKey('report_escalate_btn'),
                        text: AppStrings.tr(
                            'Escalate to CSO', 'CSO-வுக்கு மேல்முறையீடு செய்'),
                        onPressed: () => setState(() {
                          _actionMode = 'escalate';
                          _actionController.clear();
                          _actionProofPhoto = null;
                          _actionVoiceNote = null;
                          _actionError = null;
                        }),
                      ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

Widget _sectionBox({
  required String title,
  required Widget child,
  Color bgColor = Colors.white,
}) {
  return Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: bgColor,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AppColors.line),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title.toUpperCase(),
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            color: AppColors.navy,
            letterSpacing: 0.6,
          ),
        ),
        const SizedBox(height: 8),
        child,
      ],
    ),
  );
}

Widget _kv(String k, String v) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 120,
          child: Text(k, style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted)),
        ),
        Expanded(
          child: Text(
            v,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.text),
          ),
        ),
      ],
    ),
  );
}
