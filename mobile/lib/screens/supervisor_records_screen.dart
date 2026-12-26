import 'package:flutter/material.dart';
import '../config/theme.dart';
import '../l10n/app_strings.dart';
import '../models/security_models.dart';
import '../services/api_service.dart';
import '../services/auth_session_service.dart';
import '../widgets/report_widgets.dart';
import '../widgets/status_badge.dart';
import '../widgets/top_bar.dart';
import '../widgets/voice_note_recorder.dart';

typedef RecordsReportsLoader = Future<List<SecurityReportModel>> Function();
typedef RecordsAccessLogsLoader = Future<List<AccessAlertItem>> Function();
typedef WorklogSummaryLoader = Future<List<WorklogScanSummaryModel>> Function();

class SupervisorRecordsScreen extends StatefulWidget {
  final UserSession? session;
  final VoidCallback onBack;
  final RecordsReportsLoader? reportsLoader;
  final RecordsAccessLogsLoader? accessLogsLoader;
  final WorklogSummaryLoader? worklogLoader;
  final ReportMutationHandler? maintenanceHandler;
  final ReportMutationHandler? escalateHandler;

  const SupervisorRecordsScreen({
    Key? key,
    this.session,
    required this.onBack,
    this.reportsLoader,
    this.accessLogsLoader,
    this.worklogLoader,
    this.maintenanceHandler,
    this.escalateHandler,
  }) : super(key: key);

  @override
  State<SupervisorRecordsScreen> createState() =>
      _SupervisorRecordsScreenState();
}

class _SupervisorRecordsScreenState extends State<SupervisorRecordsScreen> {
  String _activeTab = 'misbehaviour'; // 'misbehaviour' | 'worklog'
  String _recordFilter = 'all'; // 'all' | 'misbehave' | 'unauthorised'
  String _locationFilter = 'all';
  String _fromDate = '';
  String _toDate = '';
  final _worklogSearchCtrl = TextEditingController();

  bool _loadingIncidents = true;
  bool _loadingWorklog = true;
  String? _incidentError;
  String? _worklogError;

  List<SecurityReportModel> _reports = [];
  List<AccessAlertItem> _unauthorizedLogs = [];
  List<WorklogScanSummaryModel> _worklogSummaries = [];

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  @override
  void dispose() {
    _worklogSearchCtrl.dispose();
    super.dispose();
  }

  bool _isUnauthorizedLog(AccessAlertItem item) {
    return item.verificationStatus == 'Unauthorized' ||
        item.reviewStatus == 'Unauthorised';
  }

  Future<void> _loadAll() async {
    await Future.wait([
      _loadIncidents(),
      _loadWorklog(),
    ]);
  }

  Future<void> _loadIncidents() async {
    setState(() {
      _loadingIncidents = true;
      _incidentError = null;
    });
    try {
      final results = await Future.wait([
        widget.reportsLoader != null
            ? widget.reportsLoader!()
            : ApiService.getReports().then(
                (rows) => rows.map(SecurityReportModel.fromJson).toList(),
              ),
        widget.accessLogsLoader != null
            ? widget.accessLogsLoader!()
            : ApiService.getAccessLogs(limit: 300).then(
                (rows) => rows
                    .whereType<Map<String, dynamic>>()
                    .map(AccessAlertItem.fromJson)
                    .where(_isUnauthorizedLog)
                    .toList(),
              ),
      ]);
      if (!mounted) return;
      setState(() {
        _reports = results[0] as List<SecurityReportModel>;
        _unauthorizedLogs = results[1] as List<AccessAlertItem>;
        _loadingIncidents = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _incidentError = e.toString().replaceFirst('Exception: ', '');
        _loadingIncidents = false;
      });
    }
  }

  Future<void> _loadWorklog() async {
    setState(() {
      _loadingWorklog = true;
      _worklogError = null;
    });
    try {
      final list = widget.worklogLoader != null
          ? await widget.worklogLoader!()
          : await ApiService.getWorklogScanSummary().then(
              (rows) => rows.map(WorklogScanSummaryModel.fromJson).toList(),
            );
      if (!mounted) return;
      setState(() {
        _worklogSummaries = list;
        _loadingWorklog = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _worklogError = e.toString().replaceFirst('Exception: ', '');
        _loadingWorklog = false;
      });
    }
  }

  String _extractDateIso(String raw) {
    final clean = raw.trim();
    if (clean.length >= 10 && RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(clean)) {
      return clean.substring(0, 10);
    }
    final parsed = DateTime.tryParse(clean);
    if (parsed != null) {
      final local = parsed.isUtc ? parsed.toLocal() : parsed;
      return '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
    }
    return '';
  }

  List<_UnifiedRecord> get _allRecords {
    final rows = <_UnifiedRecord>[];
    for (final r in _reports) {
      rows.add(
        _UnifiedRecord.report(
          report: r,
          dateIso: _extractDateIso(r.createdAt),
          location: r.locationBlock,
        ),
      );
    }
    for (final log in _unauthorizedLogs) {
      rows.add(
        _UnifiedRecord.accessLog(
          log: log,
          dateIso: _extractDateIso(log.timestamp),
          location: log.locationBlock,
        ),
      );
    }
    rows.sort((a, b) => b.sortTs.compareTo(a.sortTs));
    return rows;
  }

  Future<void> _pickDate({required bool isFrom}) async {
    final now = DateTime.now();
    final initial = DateTime.tryParse(isFrom ? _fromDate : _toDate) ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
    );
    if (picked == null || !mounted) return;
    final iso =
        '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
    setState(() {
      if (isFrom) {
        _fromDate = iso;
        if (_toDate.isNotEmpty && _fromDate.compareTo(_toDate) > 0) {
          _toDate = _fromDate;
        }
      } else {
        _toDate = iso;
        if (_fromDate.isNotEmpty && _toDate.compareTo(_fromDate) < 0) {
          _fromDate = _toDate;
        }
      }
    });
  }

  void _resetFilters() {
    setState(() {
      _fromDate = '';
      _toDate = '';
      _locationFilter = 'all';
      _recordFilter = 'all';
      _worklogSearchCtrl.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final inst = widget.session?.institutionName ?? kDefaultInstitution;

    return Scaffold(
      appBar: TopBar(
        title: AppStrings.tr('Campus records', 'வளாகப் பதிவுகள்'),
        subtitle: '$inst · ${AppStrings.tr('Campus Supervisor scope', 'வளாக மேற்பார்வையாளர் வரம்பு')}',
        onBack: widget.onBack,
        action: IconButton(
          icon: const Icon(Icons.refresh, color: AppColors.blue, size: 20),
          onPressed: _loadAll,
        ),
      ),
      body: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Row(
              children: [
                Expanded(
                  child: _tabButton(
                    key: const ValueKey('records_tab_misbehaviour'),
                    label: AppStrings.tr('Misbehaviour / Unauthorised', 'தவறான நடத்தை / அனுமதியற்றவை'),
                    active: _activeTab == 'misbehaviour',
                    onTap: () => setState(() => _activeTab = 'misbehaviour'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _tabButton(
                    key: const ValueKey('records_tab_worklog'),
                    label: AppStrings.tr('Worklog', 'பணிப் பதிவு'),
                    active: _activeTab == 'worklog',
                    onTap: () => setState(() => _activeTab = 'worklog'),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.line),
          Expanded(
            child: _activeTab == 'misbehaviour'
                ? _buildIncidentsTab()
                : _buildWorklogTab(),
          ),
        ],
      ),
    );
  }

  Widget _tabButton({
    required Key key,
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: active ? AppColors.blue : AppColors.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: active ? AppColors.blue : AppColors.line),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: active ? Colors.white : AppColors.text,
          ),
        ),
      ),
    );
  }

  Widget _buildIncidentsTab() {
    if (_loadingIncidents) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_incidentError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_incidentError!, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.redText)),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _loadIncidents,
                icon: const Icon(Icons.refresh, size: 16),
                label: Text(AppStrings.tr('Retry', 'மீண்டும் முயற்சிக்கவும்')),
              ),
            ],
          ),
        ),
      );
    }

    final all = _allRecords;
    final locationOptions = all
        .map((r) => r.location.trim())
        .where((l) => l.isNotEmpty)
        .toSet()
        .toList()
      ..sort();

    final dateFiltered = all.where((r) {
      if (_fromDate.isNotEmpty && r.dateIso.isNotEmpty && r.dateIso.compareTo(_fromDate) < 0) {
        return false;
      }
      if (_toDate.isNotEmpty && r.dateIso.isNotEmpty && r.dateIso.compareTo(_toDate) > 0) {
        return false;
      }
      return true;
    }).toList();

    final locationFiltered = dateFiltered.where((r) {
      if (_locationFilter == 'all') return true;
      return r.location.trim().toLowerCase() == _locationFilter.trim().toLowerCase();
    }).toList();

    final misbehaveCount = locationFiltered.where((r) => r.isMisbehave).length;
    final unauthCount = locationFiltered.where((r) => !r.isMisbehave).length;

    final filtered = locationFiltered.where((r) {
      if (_recordFilter == 'misbehave') return r.isMisbehave;
      if (_recordFilter == 'unauthorised') return !r.isMisbehave;
      return true;
    }).toList();

    final effectiveLocValue = locationOptions.contains(_locationFilter) ? _locationFilter : 'all';

    return RefreshIndicator(
      onRefresh: _loadIncidents,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const ValueKey('records_from_date_btn'),
                        onPressed: () => _pickDate(isFrom: true),
                        icon: const Icon(Icons.calendar_today_outlined, size: 14),
                        label: Text(
                          _fromDate.isEmpty ? AppStrings.tr('From Date', 'முதல் தேதி') : _fromDate,
                          style: const TextStyle(fontSize: 11.5),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const ValueKey('records_to_date_btn'),
                        onPressed: () => _pickDate(isFrom: false),
                        icon: const Icon(Icons.calendar_today_outlined, size: 14),
                        label: Text(
                          _toDate.isEmpty ? AppStrings.tr('To Date', 'இறுதி தேதி') : _toDate,
                          style: const TextStyle(fontSize: 11.5),
                        ),
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('records_reset_btn'),
                      tooltip: AppStrings.tr('Reset', 'மீட்டமை'),
                      icon: const Icon(Icons.restart_alt, color: AppColors.blue),
                      onPressed: _resetFilters,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  key: const ValueKey('records_location_dropdown'),
                  value: effectiveLocValue,
                  isExpanded: true,
                  style: const TextStyle(fontSize: 12, color: AppColors.text),
                  decoration: InputDecoration(
                    labelText: AppStrings.tr('Location', 'இடம்'),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(11),
                      borderSide: const BorderSide(color: AppColors.line),
                    ),
                  ),
                  items: [
                    DropdownMenuItem(
                      value: 'all',
                      child: Text(AppStrings.tr('All Locations', 'அனைத்து இடங்கள்')),
                    ),
                    ...locationOptions.map(
                      (loc) => DropdownMenuItem(
                        value: loc,
                        child: Text(loc, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                  ],
                  onChanged: (val) => setState(() => _locationFilter = val ?? 'all'),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _chip(
                        key: const ValueKey('records_filter_all'),
                        label: AppStrings.tr(
                          'All (${locationFiltered.length})',
                          'அனைத்தும் (${locationFiltered.length})',
                        ),
                        selected: _recordFilter == 'all',
                        onTap: () => setState(() => _recordFilter = 'all'),
                      ),
                      const SizedBox(width: 8),
                      _chip(
                        key: const ValueKey('records_filter_misbehave'),
                        label: AppStrings.tr(
                          'Misbehave ($misbehaveCount)',
                          'தவறான நடத்தை ($misbehaveCount)',
                        ),
                        selected: _recordFilter == 'misbehave',
                        onTap: () => setState(() => _recordFilter = 'misbehave'),
                      ),
                      const SizedBox(width: 8),
                      _chip(
                        key: const ValueKey('records_filter_unauthorised'),
                        label: AppStrings.tr(
                          'Unauthorised ($unauthCount)',
                          'அனுமதியற்றவை ($unauthCount)',
                        ),
                        selected: _recordFilter == 'unauthorised',
                        onTap: () => setState(() => _recordFilter = 'unauthorised'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '${filtered.length} ${AppStrings.tr('results', 'முடிவுகள்')}',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: 8),
          if (filtered.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.line),
              ),
              child: Column(
                children: [
                  const Icon(Icons.receipt_long_outlined, size: 32, color: AppColors.textMuted),
                  const SizedBox(height: 8),
                  Text(
                    AppStrings.tr('No matching records', 'பொருந்தும் பதிவுகள் இல்லை'),
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    AppStrings.tr(
                      'Reset filters or choose another date period.',
                      'வடிகட்டிகளை மீட்டமைக்கவும் அல்லது வேறு தேதியைத் தேர்ந்தெடுக்கவும்.',
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                  ),
                ],
              ),
            )
          else
            ...filtered.map((rec) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _buildRecordCard(rec),
                )),
        ],
      ),
    );
  }

  Widget _chip({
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
          fontSize: 11,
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

  Widget _buildRecordCard(_UnifiedRecord rec) {
    final borderColor = rec.isMisbehave ? const Color(0xFFEFC2C6) : const Color(0xFFB9CFF0);
    return InkWell(
      onTap: () {
        if (rec.report != null) {
          showReportDetailModal(
            context: context,
            report: rec.report!,
            role: 'supervisor',
            maintenanceHandler: widget.maintenanceHandler,
            escalateHandler: widget.escalateHandler,
            onReportUpdated: (updated) {
              if (!mounted) return;
              setState(() {
                _reports = _reports
                    .map((item) => item.reportId == updated.reportId ? updated : item)
                    .toList();
              });
            },
          );
        } else if (rec.accessLog != null) {
          _openAccessRecordDetail(rec.accessLog!);
        }
      },
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: borderColor),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                StatusBadge(
                  tone: rec.isMisbehave ? StatusTone.red : StatusTone.blue,
                  label: rec.isMisbehave
                      ? AppStrings.tr('Misbehave', 'தவறான நடத்தை')
                      : AppStrings.tr('Unauthorised', 'அனுமதியற்றது'),
                ),
                const Spacer(),
                StatusBadge(tone: rec.statusTone, label: rec.statusLabel),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              rec.title,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.text),
            ),
            const SizedBox(height: 2),
            Text(
              '${rec.subId} · ${rec.reportedBy}',
              style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
            ),
            if (rec.details.trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                rec.details,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11.5, color: Color(0xFF334155)),
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.location_on_outlined, size: 13, color: AppColors.textMuted),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    rec.location,
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.navy),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  rec.displayTime,
                  style: const TextStyle(fontSize: 10, color: AppColors.textMuted),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openAccessRecordDetail(AccessAlertItem log) async {
    final photo = log.rawPhoto;
    final hasVoice = (log.voiceNote ?? '').trim().isNotEmpty;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(log.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                        Text(
                          '${log.recordIdentifier} · ${formatDisplayTimestamp(log.timestamp)}',
                          style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (photo != null && photo.trim().isNotEmpty) ...[
                Center(
                  child: ResolvedNetworkOrMemoryImage(
                    source: photo,
                    width: 100,
                    height: 116,
                    borderRadius: 12,
                    ringColor: photoRingColorForCategory(PhotoDeviationCategory.unauthorised),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              Text('${AppStrings.tr('Location', 'இடம்')}: ${log.locationBlock}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text('${AppStrings.tr('Guard', 'காவலர்')}: ${log.guardName}', style: const TextStyle(fontSize: 12.5)),
              if (log.flagReason.trim().isNotEmpty) ...[
                const SizedBox(height: 4),
                Text('${AppStrings.tr('Remarks', 'குறிப்பு')}: ${log.flagReason}', style: const TextStyle(fontSize: 12.5)),
              ],
              if (hasVoice) ...[
                const SizedBox(height: 10),
                VoiceNotePlayerCard(source: log.voiceNote!),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWorklogTab() {
    if (_loadingWorklog) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_worklogError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_worklogError!, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.redText)),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _loadWorklog,
                icon: const Icon(Icons.refresh, size: 16),
                label: Text(AppStrings.tr('Retry', 'மீண்டும் முயற்சிக்கவும்')),
              ),
            ],
          ),
        ),
      );
    }

    final q = _worklogSearchCtrl.text.trim().toLowerCase();
    final filtered = _worklogSummaries
        .where((w) => q.isEmpty || w.officerName.toLowerCase().contains(q))
        .toList();

    final totalScans = filtered.fold<int>(0, (sum, w) => sum + w.scans);
    final totalUnauth = filtered.fold<int>(0, (sum, w) => sum + w.unauthorized);
    final totalMisbehave = filtered.fold<int>(0, (sum, w) => sum + w.misbehaviors);

    return RefreshIndicator(
      onRefresh: _loadWorklog,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: _kpiBox(
                  AppStrings.tr('OFFICERS', 'அதிகாரிகள்'),
                  '${filtered.length}',
                  AppColors.navy,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _kpiBox(
                  AppStrings.tr('TOTAL SCANS', 'மொத்த ஸ்கேன்கள்'),
                  '$totalScans',
                  AppColors.blue,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _kpiBox(
                  AppStrings.tr('UNAUTHORISED', 'அனுமதியற்றவை'),
                  '$totalUnauth',
                  AppColors.amberText,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _kpiBox(
                  AppStrings.tr('MISBEHAVE', 'தவறான நடத்தை'),
                  '$totalMisbehave',
                  AppColors.redText,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _worklogSearchCtrl,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: AppStrings.tr('Search officer name...', 'அதிகாரி பெயரைத் தேடு...'),
              hintStyle: const TextStyle(fontSize: 12, color: AppColors.textMuted),
              prefixIcon: const Icon(Icons.search, size: 18),
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppColors.line),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (filtered.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.line),
              ),
              child: Column(
                children: [
                  const Icon(Icons.event_note_outlined, size: 32, color: AppColors.textMuted),
                  const SizedBox(height: 8),
                  Text(
                    AppStrings.tr('No worklog scan records yet', 'பணிப் பதிவு ஸ்கேன்கள் இன்னும் இல்லை'),
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            )
          else
            ...filtered.map((item) => Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.line),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              item.officerName,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: AppColors.text,
                              ),
                            ),
                          ),
                          StatusBadge(
                            tone: StatusTone.blue,
                            label: '${item.scans} ${AppStrings.tr('Scans', 'ஸ்கேன்கள்')}',
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          _countPill(
                            AppStrings.tr('Authorized', 'அங்கீகரிக்கப்பட்டவை'),
                            item.authorized,
                            AppColors.greenBg,
                            AppColors.green,
                          ),
                          const SizedBox(width: 6),
                          _countPill(
                            AppStrings.tr('Unauthorized', 'அனுமதியற்றவை'),
                            item.unauthorized,
                            AppColors.amberBg,
                            AppColors.amber,
                          ),
                          const SizedBox(width: 6),
                          _countPill(
                            AppStrings.tr('Misbehave', 'தவறான நடத்தை'),
                            item.misbehaviors,
                            AppColors.redBg,
                            AppColors.red,
                          ),
                        ],
                      ),
                    ],
                  ),
                )),
        ],
      ),
    );
  }

  Widget _kpiBox(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: color),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 8.5, fontWeight: FontWeight.w700, color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _countPill(String label, int value, Color bg, Color fg) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          children: [
            Text('$value', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: fg)),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 9, fontWeight: FontWeight.w600, color: fg),
            ),
          ],
        ),
      ),
    );
  }
}

class _UnifiedRecord {
  final SecurityReportModel? report;
  final AccessAlertItem? accessLog;
  final bool isMisbehave;
  final String title;
  final String subId;
  final String reportedBy;
  final String location;
  final String details;
  final String statusLabel;
  final StatusTone statusTone;
  final String dateIso;
  final String displayTime;
  final int sortTs;

  const _UnifiedRecord._({
    this.report,
    this.accessLog,
    required this.isMisbehave,
    required this.title,
    required this.subId,
    required this.reportedBy,
    required this.location,
    required this.details,
    required this.statusLabel,
    required this.statusTone,
    required this.dateIso,
    required this.displayTime,
    required this.sortTs,
  });

  factory _UnifiedRecord.report({
    required SecurityReportModel report,
    required String dateIso,
    required String location,
  }) {
    final details = (report.csoComments ?? '').trim().isNotEmpty
        ? report.csoComments!.trim()
        : (report.supervisorComments ?? '').trim().isNotEmpty
            ? report.supervisorComments!.trim()
            : report.securityComments.trim().isNotEmpty
                ? report.securityComments.trim()
                : (report.maintenanceComments ?? '').trim();
    final ts = DateTime.tryParse(report.createdAt)?.millisecondsSinceEpoch ?? 0;
    return _UnifiedRecord._(
      report: report,
      isMisbehave: report.isMisbehave,
      title: report.personName,
      subId: report.registerNumber ?? report.reportId,
      reportedBy: report.reportedByName,
      location: location,
      details: details,
      statusLabel: report.status,
      statusTone: reportStatusTone(report.status),
      dateIso: dateIso,
      displayTime: formatDisplayTimestamp(report.createdAt),
      sortTs: ts,
    );
  }

  factory _UnifiedRecord.accessLog({
    required AccessAlertItem log,
    required String dateIso,
    required String location,
  }) {
    final ts = DateTime.tryParse(
          log.timestamp.contains('T') ? log.timestamp : log.timestamp.replaceAll(' ', 'T'),
        )?.millisecondsSinceEpoch ??
        0;
    final tone = log.reviewStatus == 'Revoked'
        ? StatusTone.red
        : log.isPending
            ? StatusTone.amber
            : StatusTone.blue;
    return _UnifiedRecord._(
      accessLog: log,
      isMisbehave: false,
      title: log.name,
      subId: log.recordIdentifier,
      reportedBy: log.guardName,
      location: location,
      details: log.flagReason,
      statusLabel: log.reviewStatus == 'Pending Verification'
          ? 'Unauthorised'
          : log.reviewStatus,
      statusTone: tone,
      dateIso: dateIso,
      displayTime: formatDisplayTimestamp(log.timestamp),
      sortTs: ts,
    );
  }
}
