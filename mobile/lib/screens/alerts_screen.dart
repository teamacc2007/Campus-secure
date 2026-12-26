import 'package:flutter/material.dart';
import '../config/theme.dart';
import '../l10n/app_strings.dart';
import '../models/security_models.dart';
import '../services/api_service.dart';
import '../services/auth_session_service.dart';
import '../services/location_service.dart';
import '../widgets/app_button.dart';
import '../widgets/proof_photo_picker.dart';
import '../widgets/report_widgets.dart';
import '../widgets/status_badge.dart';
import '../widgets/top_bar.dart';
import '../widgets/voice_comment_field.dart';
import '../widgets/voice_note_recorder.dart';

typedef ReportsLoader = Future<List<SecurityReportModel>> Function();
typedef AccessAlertsLoader = Future<List<AccessAlertItem>> Function();
typedef AccessReviewSubmitter = Future<Map<String, dynamic>> Function(
  dynamic logId,
  String actionType,
  String reason,
  Map<String, dynamic> extraFields,
);

class AlertsScreen extends StatefulWidget {
  final String role;
  final UserSession? session;
  final VoidCallback onBack;
  final VoidCallback? onAlertsChanged;
  final ReportsLoader? reportsLoader;
  final AccessAlertsLoader? accessAlertsLoader;
  final AccessReviewSubmitter? reviewSubmitter;
  final ReportMutationHandler? maintenanceHandler;
  final ReportMutationHandler? escalateHandler;

  const AlertsScreen({
    Key? key,
    this.role = 'security',
    this.session,
    required this.onBack,
    this.onAlertsChanged,
    this.reportsLoader,
    this.accessAlertsLoader,
    this.reviewSubmitter,
    this.maintenanceHandler,
    this.escalateHandler,
  }) : super(key: key);

  @override
  State<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends State<AlertsScreen> {
  List<SecurityReportModel> _reports = [];
  List<AccessAlertItem> _accessAlerts = [];
  String _reportFilter = 'all'; // all | reports (Misbehaviour) | alerts (Unauthorised)
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  bool _isMainGateScope(AccessAlertItem item) {
    final loc = item.locationBlock.trim().toLowerCase();
    return loc.contains('main gate') ||
        loc.contains('main entrance') ||
        loc.contains('gate 1');
  }

  bool _isUnauthorizedLog(AccessAlertItem item) {
    return item.verificationStatus == 'Unauthorized' ||
        item.reviewStatus == 'Unauthorised' ||
        item.reviewStatus == 'Pending Verification';
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      if (widget.role == 'security') {
        final results = await Future.wait([
          widget.reportsLoader != null
              ? widget.reportsLoader!()
              : ApiService.getReports().then(
                  (rows) => rows.map(SecurityReportModel.fromJson).toList(),
                ),
          widget.accessAlertsLoader != null
              ? widget.accessAlertsLoader!()
              : ApiService.getAccessLogs(
                  verificationStatus: 'Unauthorized',
                  limit: 200,
                ).then(
                  (rows) => rows
                      .whereType<Map<String, dynamic>>()
                      .map(AccessAlertItem.fromJson)
                      .toList(),
                ),
        ]);
        final loadedReports = results[0] as List<SecurityReportModel>;
        final loadedLogs = (results[1] as List<AccessAlertItem>)
            .where(_isMainGateScope)
            .toList();

        if (!mounted) return;
        setState(() {
          _reports = loadedReports;
          _accessAlerts = loadedLogs;
        });
      } else {
        // Campus Supervisor unified incident feed
        final results = await Future.wait([
          widget.reportsLoader != null
              ? widget.reportsLoader!()
              : ApiService.getReports().then(
                  (rows) => rows.map(SecurityReportModel.fromJson).toList(),
                ),
          widget.accessAlertsLoader != null
              ? widget.accessAlertsLoader!()
              : ApiService.getAccessLogs(limit: 300).then(
                  (rows) => rows
                      .whereType<Map<String, dynamic>>()
                      .map(AccessAlertItem.fromJson)
                      .where(_isUnauthorizedLog)
                      .toList(),
                ),
        ]);
        final loadedReports = results[0] as List<SecurityReportModel>;
        final loadedLogs = results[1] as List<AccessAlertItem>;

        if (!mounted) return;
        setState(() {
          _reports = loadedReports;
          _accessAlerts = loadedLogs;
        });
      }
      widget.onAlertsChanged?.call();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  bool _hasCsoFinalDecision(AccessAlertItem alert) {
    if (alert.reviewStatus == 'Revoked') return true;
    return alert.reviewActions.any((action) {
      final role = (action['actor_role'] ?? '').toString().toLowerCase();
      final num = (action['actorNumber'] ?? action['supervisor_id'] ?? '')
          .toString()
          .toUpperCase();
      return action['is_final_decision'] == true ||
          action['type'] == 'Revoked' ||
          role == 'cso' ||
          role == 'admin' ||
          num.startsWith('CSO-') ||
          num.startsWith('ADM-');
    });
  }

  bool _hasSupervisorReviewDecision(AccessAlertItem alert) {
    return alert.reviewActions.any((action) {
      final num = (action['actorNumber'] ?? action['supervisor_id'] ?? '')
          .toString()
          .toUpperCase();
      if (num == 'GUARD-AUTO') return false;
      final role = (action['actor_role'] ?? '').toString().toLowerCase();
      final isSup = role == 'supervisor' || num.startsWith('SUP-');
      final type = (action['type'] ?? '').toString();
      return isSup &&
          (type == 'Unauthorised' || type == 'Authorised' || type == 'Verified');
    });
  }

  bool _isValidPhoneNumber(String phone) {
    final cleaned = phone.trim().replaceAll(RegExp(r'[\s\-()]'), '');
    return RegExp(r'^(?:\+?91)?[6-9]\d{9}$').hasMatch(cleaned) ||
        RegExp(r'^\+?[1-9]\d{9,14}$').hasMatch(cleaned);
  }

  @override
  Widget build(BuildContext context) {
    final misbehaveCount = _reports.where((r) => r.isMisbehave).length;
    final unauthReportCount = _reports.length - misbehaveCount;
    final totalUnauthCount = unauthReportCount + _accessAlerts.length;
    final totalAllCount = misbehaveCount + totalUnauthCount;

    final entries = <_AlertFeedEntry>[];
    for (final r in _reports) {
      if (_reportFilter == 'alerts' && r.isMisbehave) continue;
      if (_reportFilter == 'reports' && !r.isMisbehave) continue;
      final parsedTs = DateTime.tryParse(r.createdAt)?.millisecondsSinceEpoch ?? 0;
      entries.add(
        _AlertFeedEntry.report(
          report: r,
          isPending: !r.isClosed,
          isMisbehave: r.isMisbehave,
          timestampMs: parsedTs,
        ),
      );
    }
    if (_reportFilter != 'reports') {
      for (final item in _accessAlerts) {
        final normalizedTs = item.timestamp.contains('T')
            ? item.timestamp
            : item.timestamp.replaceAll(' ', 'T');
        final parsedTs = DateTime.tryParse(normalizedTs)?.millisecondsSinceEpoch ?? 0;
        entries.add(
          _AlertFeedEntry.accessLog(
            alert: item,
            isPending: item.isPending,
            timestampMs: parsedTs,
          ),
        );
      }
    }

    entries.sort((a, b) {
      if (a.isPending != b.isPending) return a.isPending ? -1 : 1;
      if (a.isMisbehave != b.isMisbehave) return a.isMisbehave ? -1 : 1;
      return b.timestampMs.compareTo(a.timestampMs);
    });

    final subtitle = widget.role == 'supervisor'
        ? AppStrings.tr(
            'Misbehaviour & Unauthorized Incidents',
            'தவறான நடத்தை & அனுமதியற்ற நிகழ்வுகள்',
          )
        : AppStrings.tr(
            'Relevant to your assigned scope',
            'உங்கள் ஒதுக்கப்பட்ட பகுதிக்கு உரியது',
          );

    return Scaffold(
      appBar: TopBar(
        title: AppStrings.tr('Security alerts', 'பாதுகாப்பு எச்சரிக்கைகள்'),
        subtitle: subtitle,
        onBack: widget.onBack,
        action: TextButton(
          onPressed: _loadData,
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            minimumSize: const Size(0, 32),
          ),
          child: Text(
            AppStrings.tr('Mark read', 'படித்ததாகக் குறி'),
            style: const TextStyle(
              color: AppColors.blue,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _filterChip(
                    key: const ValueKey('alerts_filter_all'),
                    label: AppStrings.tr('All ($totalAllCount)', 'அனைத்தும் ($totalAllCount)'),
                    selected: _reportFilter == 'all',
                    onTap: () => setState(() => _reportFilter = 'all'),
                  ),
                  const SizedBox(width: 8),
                  _filterChip(
                    key: const ValueKey('alerts_filter_misbehaviour'),
                    label: AppStrings.tr('Misbehaviour ($misbehaveCount)', 'தவறான நடத்தை ($misbehaveCount)'),
                    selected: _reportFilter == 'reports',
                    onTap: () => setState(() => _reportFilter = 'reports'),
                  ),
                  const SizedBox(width: 8),
                  _filterChip(
                    key: const ValueKey('alerts_filter_unauthorised'),
                    label: AppStrings.tr('Unauthorised ($totalUnauthCount)', 'அனுமதியற்றவை ($totalUnauthCount)'),
                    selected: _reportFilter == 'alerts',
                    onTap: () => setState(() => _reportFilter = 'alerts'),
                  ),
                ],
              ),
            ),
          ),
          const Divider(height: 1, color: AppColors.line),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _error!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: AppColors.redText),
                              ),
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                onPressed: _loadData,
                                icon: const Icon(Icons.refresh, size: 16),
                                label: Text(AppStrings.tr('Retry', 'மீண்டும் முயற்சிக்கவும்')),
                              ),
                            ],
                          ),
                        ),
                      )
                    : entries.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.check_circle_outline, color: AppColors.green, size: 48),
                                const SizedBox(height: 12),
                                Text(
                                  AppStrings.tr('No Alerts Found', 'எச்சரிக்கைகள் எதுவும் இல்லை'),
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.text,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  AppStrings.tr(
                                    'No reports or unauthorized alerts in your scope.',
                                    'உங்கள் பகுதியில் அறிக்கைகள் அல்லது அனுமதியற்ற எச்சரிக்கைகள் இல்லை.',
                                  ),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                                ),
                              ],
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: _loadData,
                            child: ListView.separated(
                              padding: const EdgeInsets.all(16),
                              itemCount: entries.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 12),
                              itemBuilder: (context, idx) {
                                final entry = entries[idx];
                                if (entry.report != null) {
                                  final r = entry.report!;
                                  return ReportAlertCard(
                                    report: r,
                                    onOpen: () => showReportDetailModal(
                                      context: context,
                                      report: r,
                                      role: widget.role,
                                      maintenanceHandler: widget.maintenanceHandler,
                                      escalateHandler: widget.escalateHandler,
                                      onReportUpdated: (updated) {
                                        if (!mounted) return;
                                        setState(() {
                                          _reports = _reports
                                              .map((item) => item.reportId == updated.reportId ? updated : item)
                                              .toList();
                                        });
                                        widget.onAlertsChanged?.call();
                                      },
                                    ),
                                  );
                                }
                                final alert = entry.alert!;
                                return _buildAccessAlertCard(alert);
                              },
                            ),
                          ),
          ),
        ],
      ),
    );
  }

  Widget _filterChip({
    required Key key,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return ChoiceChip(
      key: key,
      label: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
          color: selected ? Colors.white : AppColors.text,
        ),
      ),
      selected: selected,
      selectedColor: AppColors.blue,
      backgroundColor: AppColors.surface,
      side: BorderSide(color: selected ? AppColors.blue : AppColors.line),
      onSelected: (_) => onTap(),
    );
  }

  Widget _buildAccessAlertCard(AccessAlertItem alert) {
    final photo = alert.rawPhoto;
    final hasPhoto = photo != null && photo.trim().isNotEmpty;
    final statusTone = alert.reviewStatus == 'Revoked'
        ? StatusTone.red
        : alert.reviewStatus == 'Pending Verification'
            ? StatusTone.amber
            : StatusTone.blue;

    return InkWell(
      onTap: () => _openAccessAlertDetail(alert),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          color: alert.isPending ? const Color(0xFFF7FAFF) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFB9CFF0)),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(15),
          child: Container(
            decoration: const BoxDecoration(
              border: Border(left: BorderSide(color: AppColors.blue, width: 3.5)),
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
                          source: photo,
                          width: 56,
                          height: 68,
                          borderRadius: 10,
                          ringColor: photoRingColorForCategory(PhotoDeviationCategory.unauthorised),
                        ),
                      )
                    else
                      Container(
                        width: 40,
                        height: 40,
                        margin: const EdgeInsets.only(right: 12),
                        decoration: BoxDecoration(
                          color: AppColors.blueLight,
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: const Icon(Icons.shield_outlined, color: AppColors.blue, size: 20),
                      ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppStrings.tr('UNAUTHORISED EVENT ALERT', 'அனுமதியற்ற நிகழ்வு எச்சரிக்கை'),
                            style: const TextStyle(
                              color: AppColors.blue,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            alert.name,
                            style: const TextStyle(
                              color: AppColors.text,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${alert.guardName} · ${alert.locationBlock}',
                            style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
                          ),
                          if (alert.flagReason.trim().isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              alert.flagReason,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11.5, color: Color(0xFF334155)),
                            ),
                          ],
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
                        formatDisplayTimestamp(alert.timestamp),
                        style: const TextStyle(color: AppColors.textMuted, fontSize: 10),
                      ),
                    ),
                    StatusBadge(
                      tone: statusTone,
                      label: AppStrings.translateReviewStatus(alert.reviewStatus),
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

  Future<void> _openAccessAlertDetail(AccessAlertItem initialAlert) async {
    AccessAlertItem alert = initialAlert;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (sheetCtx, setSheetState) {
            final photo = alert.rawPhoto;
            final proofPhoto = alert.proofPhoto;
            final hasSeparateProof =
                proofPhoto != null && proofPhoto.trim().isNotEmpty && proofPhoto != photo;
            final hasVoice = (alert.voiceNote ?? '').trim().isNotEmpty;

            final latestSupDecision = alert.reviewActions.reversed.firstWhere(
              (a) =>
                  (a['type'] == 'Unauthorised' || a['type'] == 'Revoked') &&
                  ((a['full_name'] ?? '').toString().isNotEmpty ||
                      (a['action_taken'] ?? '').toString().isNotEmpty ||
                      (a['address'] ?? '').toString().isNotEmpty),
              orElse: () => const <String, dynamic>{},
            );

            final visibleHistory = alert.reviewActions.where((a) {
              if (widget.role == 'supervisor') {
                final num = (a['actorNumber'] ?? '').toString();
                final reason = (a['reason'] ?? '').toString();
                if (num == 'GUARD-AUTO' || reason.startsWith('Face unrecognized')) {
                  return false;
                }
              }
              return true;
            }).toList();

            final canSupervisorVerify = widget.role == 'supervisor' &&
                !_hasCsoFinalDecision(alert) &&
                !_hasSupervisorReviewDecision(alert);

            return DraggableScrollableSheet(
              initialChildSize: 0.82,
              maxChildSize: 0.94,
              minChildSize: 0.5,
              expand: false,
              builder: (_, scrollCtrl) {
                return ListView(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: AppColors.blueLight,
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: const Icon(Icons.shield_outlined, color: AppColors.blue),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                alert.name,
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                              ),
                              Text(
                                '${alert.recordIdentifier} · ${formatDisplayTimestamp(alert.timestamp)}',
                                style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                              ),
                            ],
                          ),
                        ),
                        StatusBadge(
                          tone: alert.reviewStatus == 'Revoked'
                              ? StatusTone.red
                              : alert.isPending
                                  ? StatusTone.amber
                                  : StatusTone.blue,
                          label: AppStrings.translateReviewStatus(alert.reviewStatus),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.of(ctx).pop(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (photo != null && photo.trim().isNotEmpty) ...[
                      Center(
                        child: ResolvedNetworkOrMemoryImage(
                          source: photo,
                          width: 108,
                          height: 126,
                          borderRadius: 12,
                          ringColor: photoRingColorForCategory(PhotoDeviationCategory.unauthorised),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (hasSeparateProof) ...[
                      Text(
                        AppStrings.tr('PROOF PHOTOGRAPH', 'ஆதாரப் புகைப்படம்'),
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: AppColors.navy,
                        ),
                      ),
                      const SizedBox(height: 6),
                      ResolvedNetworkOrMemoryImage(
                        source: proofPhoto,
                        width: 96,
                        height: 112,
                        borderRadius: 10,
                      ),
                      const SizedBox(height: 12),
                    ],
                    _detailRow(
                      AppStrings.tr('Status', 'நிலை'),
                      AppStrings.translateReviewStatus(alert.reviewStatus),
                    ),
                    _detailRow(AppStrings.tr('Location', 'இடம்'), alert.locationBlock),
                    _detailRow(AppStrings.tr('Recorded by', 'பதிவு செய்தவர்'), alert.guardName),
                    if ((alert.phoneNumber ?? '').trim().isNotEmpty)
                      _detailRow(AppStrings.tr('Phone Number', 'தொலைபேசி எண்'), alert.phoneNumber!),
                    if (alert.flagReason.trim().isNotEmpty)
                      _detailRow(AppStrings.tr('Remarks', 'குறிப்பு'), alert.flagReason),
                    if (hasVoice) ...[
                      const SizedBox(height: 12),
                      VoiceNotePlayerCard(source: alert.voiceNote!),
                    ],
                    if (latestSupDecision.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF9FA),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFEFC2C6)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppStrings.tr('SUPERVISOR INCIDENT DETAILS', 'மேற்பார்வையாளர் சம்பவ விவரங்கள்'),
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: AppColors.red,
                              ),
                            ),
                            const SizedBox(height: 8),
                            if ((latestSupDecision['full_name'] ?? '').toString().isNotEmpty)
                              _detailRow(AppStrings.tr('Name', 'பெயர்'), '${latestSupDecision['full_name']}'),
                            if ((latestSupDecision['address'] ?? '').toString().isNotEmpty)
                              _detailRow(AppStrings.tr('Address', 'முகவரி'), '${latestSupDecision['address']}'),
                            if ((latestSupDecision['contact_number'] ?? '').toString().isNotEmpty)
                              _detailRow(AppStrings.tr('Contact number', 'தொலைபேசி எண்'), '${latestSupDecision['contact_number']}'),
                            if ((latestSupDecision['purpose'] ?? '').toString().isNotEmpty)
                              _detailRow(AppStrings.tr('Purpose', 'நோக்கம்'), '${latestSupDecision['purpose']}'),
                            if ((latestSupDecision['location'] ?? '').toString().isNotEmpty)
                              _detailRow(AppStrings.tr('Incident location', 'சம்பவ இடம்'), '${latestSupDecision['location']}'),
                            if ((latestSupDecision['action_taken'] ?? latestSupDecision['reason'] ?? '').toString().isNotEmpty)
                              _detailRow(
                                AppStrings.tr('Report', 'அறிக்கை'),
                                '${latestSupDecision['action_taken'] ?? latestSupDecision['reason']}',
                              ),
                          ],
                        ),
                      ),
                    ],
                    if (visibleHistory.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Text(
                        AppStrings.tr('ACTION HISTORY', 'நடவடிக்கை வரலாறு'),
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: AppColors.navy,
                        ),
                      ),
                      const SizedBox(height: 6),
                      ...visibleHistory.map((h) => Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(Icons.history, size: 15, color: AppColors.blue),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${h['type'] ?? ''} · ${h['actor'] ?? ''}',
                                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                                      ),
                                      if ((h['reason'] ?? '').toString().isNotEmpty)
                                        Text('${h['reason']}', style: const TextStyle(fontSize: 11)),
                                      if ((h['timestamp'] ?? '').toString().isNotEmpty)
                                        Text(
                                          '${h['timestamp']}',
                                          style: const TextStyle(fontSize: 10, color: AppColors.textMuted),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          )),
                    ],
                    if (widget.role == 'supervisor') ...[
                      const SizedBox(height: 16),
                      AppButton(
                        key: const ValueKey('supervisor_alert_unauthorized_btn'),
                        text: AppStrings.tr('Unauthorized', 'அனுமதியற்றது'),
                        variant: ButtonVariant.warning,
                        onPressed: canSupervisorVerify
                            ? () async {
                                final updated = await _openSupervisorVerificationDialog(alert);
                                if (updated != null && sheetCtx.mounted) {
                                  setSheetState(() => alert = updated);
                                }
                              }
                            : null,
                        icon: const Icon(Icons.shield_outlined, size: 17, color: AppColors.amberText),
                      ),
                    ],
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  Future<AccessAlertItem?> _openSupervisorVerificationDialog(
      AccessAlertItem alert) async {
    final defaultLabel = LocationService.instance.resolveDefaultCampusLocation(
      widget.session,
      role: widget.role,
    );
    final resolvedLocation = (alert.locationBlock.trim().isNotEmpty &&
            !['Not identified', 'Not available'].contains(alert.locationBlock))
        ? alert.locationBlock.trim()
        : defaultLabel;

    final now = DateTime.now();
    final incDate =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final incTime =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final incDateTime = '${incDate}T$incTime';

    AccessAlertItem? resultAlert;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (dialogCtx) {
        return _SupervisorVerificationSheet(
          alert: alert,
          session: widget.session,
          resolvedLocation: resolvedLocation,
          incDate: incDate,
          incTime: incTime,
          incDateTime: incDateTime,
          isValidPhoneNumber: _isValidPhoneNumber,
          reviewSubmitter: widget.reviewSubmitter,
          onSaved: (updated) {
            resultAlert = updated;
            if (mounted) {
              setState(() {
                _accessAlerts = _accessAlerts
                    .map((item) =>
                        item.recordIdentifier == alert.recordIdentifier
                            ? updated
                            : item)
                    .toList();
              });
              widget.onAlertsChanged?.call();
            }
          },
        );
      },
    );

    return resultAlert;
  }

  Widget _detailRow(String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
            child: Text(k, style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
          ),
          Expanded(
            child: Text(
              v,
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.text),
            ),
          ),
        ],
      ),
    );
  }
}

class _SupervisorVerificationSheet extends StatefulWidget {
  final AccessAlertItem alert;
  final UserSession? session;
  final String resolvedLocation;
  final String incDate;
  final String incTime;
  final String incDateTime;
  final bool Function(String phone) isValidPhoneNumber;
  final AccessReviewSubmitter? reviewSubmitter;
  final ValueChanged<AccessAlertItem> onSaved;

  const _SupervisorVerificationSheet({
    required this.alert,
    required this.session,
    required this.resolvedLocation,
    required this.incDate,
    required this.incTime,
    required this.incDateTime,
    required this.isValidPhoneNumber,
    required this.reviewSubmitter,
    required this.onSaved,
  });

  @override
  State<_SupervisorVerificationSheet> createState() =>
      _SupervisorVerificationSheetState();
}

class _SupervisorVerificationSheetState
    extends State<_SupervisorVerificationSheet> {
  late final TextEditingController _nameCtrl;
  final TextEditingController _addressCtrl = TextEditingController();
  late final TextEditingController _contactCtrl;
  final TextEditingController _purposeCtrl = TextEditingController();
  final TextEditingController _reportCtrl = TextEditingController();

  String? _voiceNote;
  String? _proofPhoto;
  String? _nameErr;
  String? _addressErr;
  String? _contactErr;
  String? _purposeErr;
  String? _reportErr;
  String? _apiError;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(
      text: (widget.alert.name.trim().isNotEmpty &&
              !RegExp(r'unrecogni[sz]ed|unknown|external visitor',
                      caseSensitive: false)
                  .hasMatch(widget.alert.name))
          ? widget.alert.name.trim()
          : '',
    );
    _contactCtrl = TextEditingController(text: widget.alert.phoneNumber ?? '');
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _addressCtrl.dispose();
    _contactCtrl.dispose();
    _purposeCtrl.dispose();
    _reportCtrl.dispose();
    super.dispose();
  }

  Widget _fieldLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: Color(0xFF45546B),
        ),
      ),
    );
  }

  Widget _errText(String msg) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(
        msg,
        style: const TextStyle(
          color: AppColors.redText,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final alert = widget.alert;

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
                  child: const Icon(Icons.shield_outlined,
                      color: AppColors.red, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppStrings.tr('Mark as unauthorized?',
                            'அனுமதியற்றதாகக் குறிக்கவா?'),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppColors.text,
                        ),
                      ),
                      Text(
                        AppStrings.tr(
                          'Enter the incident details before confirming this unauthorized event.',
                          'இந்த அனுமதியற்ற நிகழ்வை உறுதிப்படுத்தும் முன் விவரங்களைப் பதிவு செய்யவும்.',
                        ),
                        style: const TextStyle(
                            fontSize: 11, color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.line),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(alert.name,
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w700)),
                  Text(
                    '${widget.resolvedLocation} · ${widget.incDate} ${widget.incTime} (${AppStrings.tr('Auto-captured', 'தானியங்கி பதிவு')})',
                    style: const TextStyle(
                        fontSize: 11, color: AppColors.textMuted),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _fieldLabel('${AppStrings.tr('Name', 'பெயர்')} *'),
            VoiceCommentField(
              fieldId: 'verify_unauth_name_${alert.recordIdentifier}',
              controller: _nameCtrl,
              maxLines: 1,
              hintText: AppStrings.tr('Enter name', 'பெயரை உள்ளிடவும்'),
            ),
            if (_nameErr != null) _errText(_nameErr!),
            const SizedBox(height: 10),
            _fieldLabel('${AppStrings.tr('Address', 'முகவரி')} *'),
            VoiceCommentField(
              fieldId: 'verify_unauth_address_${alert.recordIdentifier}',
              controller: _addressCtrl,
              maxLines: 2,
              hintText: AppStrings.tr(
                  'Enter complete address', 'முழு முகவரியை உள்ளிடவும்'),
            ),
            if (_addressErr != null) _errText(_addressErr!),
            const SizedBox(height: 10),
            _fieldLabel('${AppStrings.tr('Contact Number', 'தொலைபேசி எண்')} *'),
            TextField(
              key: const ValueKey('verify_unauth_contact_input'),
              controller: _contactCtrl,
              keyboardType: TextInputType.phone,
              onChanged: (_) => setState(() => _contactErr = null),
              style: const TextStyle(fontSize: 12),
              decoration: InputDecoration(
                hintText: AppStrings.tr(
                    'Enter contact number', 'தொடர்பு எண்ணை உள்ளிடவும்'),
                hintStyle:
                    const TextStyle(fontSize: 11, color: AppColors.textMuted),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(11)),
              ),
            ),
            if (_contactErr != null) _errText(_contactErr!),
            const SizedBox(height: 10),
            _fieldLabel('${AppStrings.tr('Purpose', 'நோக்கம்')} *'),
            VoiceCommentField(
              fieldId: 'verify_unauth_purpose_${alert.recordIdentifier}',
              controller: _purposeCtrl,
              maxLines: 1,
              hintText: AppStrings.tr('Enter purpose', 'நோக்கத்தை உள்ளிடவும்'),
            ),
            if (_purposeErr != null) _errText(_purposeErr!),
            const SizedBox(height: 10),
            _fieldLabel('${AppStrings.tr('Report', 'அறிக்கை')} *'),
            VoiceCommentField(
              fieldId: 'verify_unauth_report_${alert.recordIdentifier}',
              controller: _reportCtrl,
              maxLines: 2,
              hintText:
                  AppStrings.tr('Enter the report...', 'அறிக்கையை உள்ளிடவும்...'),
            ),
            if (_reportErr != null) _errText(_reportErr!),
            const SizedBox(height: 10),
            VoiceNoteRecorder(
              value: _voiceNote,
              onChangeValue: (v) => setState(() => _voiceNote = v),
              disabled: _isSubmitting,
            ),
            const SizedBox(height: 10),
            ProofPhotoPicker(
              photo: _proofPhoto,
              onChangePhoto: (p) => setState(() => _proofPhoto = p),
              disabled: _isSubmitting,
            ),
            if (_apiError != null) ...[
              const SizedBox(height: 10),
              _errText(_apiError!),
            ],
            const SizedBox(height: 14),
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
                    key: const ValueKey('verify_unauth_confirm_btn'),
                    text: _isSubmitting
                        ? AppStrings.tr(
                            'Confirming...', 'உறுதிப்படுத்தப்படுகிறது...')
                        : AppStrings.tr('Confirm', 'உறுதி செய்'),
                    variant: ButtonVariant.warning,
                    isLoading: _isSubmitting,
                    onPressed: _isSubmitting
                        ? null
                        : () async {
                            final nErr = _nameCtrl.text.trim().isEmpty
                                ? AppStrings.tr(
                                    'Name is required.', 'பெயர் கட்டாயம்.')
                                : null;
                            final aErr = _addressCtrl.text.trim().isEmpty
                                ? AppStrings.tr(
                                    'Address is required.', 'முகவரி கட்டாயம்.')
                                : null;
                            String? cErr;
                            if (_contactCtrl.text.trim().isEmpty) {
                              cErr = AppStrings.tr(
                                  'Contact number is required.',
                                  'தொடர்பு எண் கட்டாயம்.');
                            } else if (!widget
                                .isValidPhoneNumber(_contactCtrl.text)) {
                              cErr = AppStrings.tr(
                                'Please enter a valid 10-digit mobile or international number.',
                                'சரியான 10 இலக்க கைபேசி எண்ணை உள்ளிடவும்.',
                              );
                            }
                            final pErr = _purposeCtrl.text.trim().isEmpty
                                ? AppStrings.tr(
                                    'Purpose is required.', 'நோக்கம் கட்டாயம்.')
                                : null;
                            final rErr = _reportCtrl.text.trim().isEmpty
                                ? AppStrings.tr(
                                    'Report is required.', 'அறிக்கை கட்டாயம்.')
                                : null;

                            if (nErr != null ||
                                aErr != null ||
                                cErr != null ||
                                pErr != null ||
                                rErr != null) {
                              setState(() {
                                _nameErr = nErr;
                                _addressErr = aErr;
                                _contactErr = cErr;
                                _purposeErr = pErr;
                                _reportErr = rErr;
                              });
                              return;
                            }

                            setState(() {
                              _isSubmitting = true;
                              _apiError = null;
                              _nameErr = _addressErr = _contactErr =
                                  _purposeErr = _reportErr = null;
                            });

                            final supName =
                                (widget.session?.fullName ?? '').trim().isNotEmpty
                                    ? widget.session!.fullName.trim()
                                    : 'Campus Supervisor';
                            final supId =
                                (widget.session?.username ?? '').trim().isNotEmpty
                                    ? widget.session!.username
                                        .trim()
                                        .toUpperCase()
                                    : 'SUP-01';
                            final targetId = alert.recordIdentifier.isNotEmpty
                                ? alert.recordIdentifier
                                : '${alert.id ?? ''}';
                            final reportText = _reportCtrl.text.trim();

                            final extraFields = <String, dynamic>{
                              'action_taken': reportText,
                              'full_name': _nameCtrl.text.trim(),
                              'address': _addressCtrl.text.trim(),
                              'contact_number': _contactCtrl.text.trim(),
                              'purpose': _purposeCtrl.text.trim(),
                              'location': widget.resolvedLocation,
                              'incident_date': widget.incDate,
                              'incident_time': widget.incTime,
                              'incident_datetime': widget.incDateTime,
                              'supervisor_id': supId,
                              'supervisor_name': supName,
                              'event_id': targetId,
                              'name': alert.name,
                              'location_block': alert.locationBlock,
                              'guard_name': alert.guardName,
                              if (_proofPhoto != null && _proofPhoto!.isNotEmpty)
                                'proof_photo': _proofPhoto,
                              if (_voiceNote != null && _voiceNote!.isNotEmpty)
                                'voice_note': _voiceNote,
                            };

                            try {
                              final savedJson = widget.reviewSubmitter != null
                                  ? await widget.reviewSubmitter!(
                                      targetId,
                                      'Unauthorised',
                                      reportText,
                                      extraFields,
                                    )
                                  : await ApiService.reviewAccessLog(
                                      targetId,
                                      'Unauthorised',
                                      reportText,
                                      extraFields: extraFields,
                                    );
                              final updated =
                                  AccessAlertItem.fromJson(savedJson);
                              widget.onSaved(updated);
                              if (!mounted) return;
                              Navigator.of(context).pop();
                            } catch (e) {
                              if (!mounted) return;
                              setState(() {
                                _isSubmitting = false;
                                _apiError = e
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

class _AlertFeedEntry {
  final SecurityReportModel? report;
  final AccessAlertItem? alert;
  final bool isPending;
  final bool isMisbehave;
  final int timestampMs;

  const _AlertFeedEntry._({
    this.report,
    this.alert,
    required this.isPending,
    required this.isMisbehave,
    required this.timestampMs,
  });

  factory _AlertFeedEntry.report({
    required SecurityReportModel report,
    required bool isPending,
    required bool isMisbehave,
    required int timestampMs,
  }) =>
      _AlertFeedEntry._(
        report: report,
        isPending: isPending,
        isMisbehave: isMisbehave,
        timestampMs: timestampMs,
      );

  factory _AlertFeedEntry.accessLog({
    required AccessAlertItem alert,
    required bool isPending,
    required int timestampMs,
  }) =>
      _AlertFeedEntry._(
        alert: alert,
        isPending: isPending,
        isMisbehave: false,
        timestampMs: timestampMs,
      );
}
