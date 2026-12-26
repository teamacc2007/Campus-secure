import 'package:flutter/material.dart';
import '../config/theme.dart';
import '../l10n/app_strings.dart';
import '../models/security_models.dart';
import '../services/api_service.dart';
import '../services/auth_session_service.dart';
import '../widgets/status_badge.dart';
import '../widgets/top_bar.dart';

typedef SupervisorReportsLoader = Future<List<SecurityReportModel>> Function();
typedef SupervisorGuardsLoader = Future<List<AssignedGuardModel>> Function();
typedef SupervisorLogsLoader = Future<List<AccessAlertItem>> Function();

class SupervisorHomeScreen extends StatefulWidget {
  final String fullName;
  final UserSession? session;
  final Function(String screen) onNavigate;
  final int alertCount;
  final SupervisorReportsLoader? reportsLoader;
  final SupervisorGuardsLoader? guardsLoader;
  final SupervisorLogsLoader? logsLoader;

  const SupervisorHomeScreen({
    Key? key,
    required this.fullName,
    this.session,
    required this.onNavigate,
    this.alertCount = 0,
    this.reportsLoader,
    this.guardsLoader,
    this.logsLoader,
  }) : super(key: key);

  @override
  State<SupervisorHomeScreen> createState() => _SupervisorHomeScreenState();
}

class _SupervisorHomeScreenState extends State<SupervisorHomeScreen> {
  bool _isLoading = true;
  String? _error;
  List<AssignedGuardModel> _guards = [];
  int _misbehaviourCount = 0;
  int _unauthorizedCount = 0;

  @override
  void initState() {
    super.initState();
    _loadDashboard();
  }

  Future<void> _loadDashboard() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final results = await Future.wait([
        widget.reportsLoader != null
            ? widget.reportsLoader!()
            : ApiService.getReports().then(
                (rows) => rows.map(SecurityReportModel.fromJson).toList(),
              ),
        widget.guardsLoader != null
            ? widget.guardsLoader!()
            : ApiService.getAssignedGuards().then(
                (rows) => rows
                    .whereType<Map<String, dynamic>>()
                    .map(AssignedGuardModel.fromJson)
                    .toList(),
              ),
        widget.logsLoader != null
            ? widget.logsLoader!()
            : ApiService.getAccessLogs(limit: 300).then(
                (rows) => rows
                    .whereType<Map<String, dynamic>>()
                    .map(AccessAlertItem.fromJson)
                    .toList(),
              ),
      ]);

      final reports = results[0] as List<SecurityReportModel>;
      final guards = results[1] as List<AssignedGuardModel>;
      final accessLogs = results[2] as List<AccessAlertItem>;

      final openReports = reports.where((r) => !r.isClosed).toList();
      final misCount = openReports.where((r) => r.isMisbehave).length;
      final unauthReportCount = openReports.where((r) => !r.isMisbehave).length;
      final pendingUnauthLogsCount = accessLogs
          .where(
            (l) =>
                (l.verificationStatus == 'Unauthorized' ||
                    l.reviewStatus == 'Unauthorised') &&
                l.isPending,
          )
          .length;

      if (!mounted) return;
      setState(() {
        _guards = guards;
        _misbehaviourCount = misCount;
        _unauthorizedCount = unauthReportCount + pendingUnauthLogsCount;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final displayName = (widget.session?.fullName ?? '').trim().isNotEmpty
        ? widget.session!.fullName.trim()
        : (widget.fullName.trim().isNotEmpty ? widget.fullName.trim() : 'Campus Supervisor');
    final inst = widget.session?.institutionName ?? kDefaultInstitution;
    final initials = widget.session?.initials ??
        (displayName.isNotEmpty ? displayName[0].toUpperCase() : 'CS');
    final activeGuardsCount = _guards.where((g) => g.isOnDuty).length;
    final totalGuardsCount = _guards.length;

    return Scaffold(
      appBar: TopBar(
        title: 'Campus Secure',
        subtitle: AppStrings.tr('Campus Supervisor Portal', 'வளாக மேற்பார்வையாளர் தளம்'),
        action: StatusBadge(
          tone: StatusTone.green,
          label: AppStrings.tr('Live', 'நேரலை'),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _loadDashboard,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Profile header matching React ProfileHead
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.line),
                ),
                child: Row(
                  children: [
                    InkWell(
                      key: const ValueKey('supervisor_profile_avatar_btn'),
                      onTap: () => widget.onNavigate('profile'),
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF2D72E6), Color(0xFF153C72)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          initials,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: InkWell(
                        onTap: () => widget.onNavigate('profile'),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.text,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Row(
                              children: [
                                const Icon(Icons.location_on_outlined, size: 12, color: AppColors.textMuted),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    inst,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: AppColors.textMuted,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: const Color(0xFFF3F6FA),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.line),
                          ),
                          child: IconButton(
                            key: const ValueKey('supervisor_header_alerts_btn'),
                            padding: EdgeInsets.zero,
                            tooltip: AppStrings.tr('Alerts', 'எச்சரிக்கைகள்'),
                            icon: const Icon(Icons.notifications_none, color: AppColors.navy, size: 20),
                            onPressed: () => widget.onNavigate('alerts'),
                          ),
                        ),
                        if (widget.alertCount > 0)
                          Positioned(
                            top: -4,
                            right: -4,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                              decoration: BoxDecoration(
                                color: AppColors.red,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                widget.alertCount > 99 ? '99+' : '${widget.alertCount}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 9,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Assigned Security Hero Card
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppColors.navy, Color(0xFF1F5DB3)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF153C72).withOpacity(0.18),
                      blurRadius: 20,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppStrings.tr('CAMPUS STATUS', 'வளாக நிலை'),
                            style: const TextStyle(
                              color: Color(0xFFBDD4F4),
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _isLoading ? '...' : '$activeGuardsCount / $totalGuardsCount',
                            key: const ValueKey('supervisor_guard_ratio'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            AppStrings.tr('Assigned Security', 'ஒதுக்கப்பட்ட பாதுகாப்பு'),
                            style: const TextStyle(color: Color(0xFFC9DAF3), fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.verified_user_outlined,
                      size: 52,
                      color: Colors.white.withOpacity(0.85),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              if (_isLoading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_error != null)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.redBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFF0C7CA)),
                  ),
                  child: Column(
                    children: [
                      Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppColors.redText, fontSize: 12),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: _loadDashboard,
                        icon: const Icon(Icons.refresh, size: 16),
                        label: Text(AppStrings.tr('Retry', 'மீண்டும் முயற்சிக்கவும்')),
                      ),
                    ],
                  ),
                )
              else ...[
                // 3 Dashboard Stat Cards
                Row(
                  children: [
                    Expanded(
                      child: _statCard(
                        key: const ValueKey('stat_security_on_duty'),
                        icon: Icons.people_outline,
                        iconBg: AppColors.blueLight,
                        iconColor: AppColors.blue,
                        value: '$activeGuardsCount',
                        label: AppStrings.tr('Security on duty', 'பணியில் உள்ள காவலர்கள்'),
                        onTap: () => widget.onNavigate('assignments'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _statCard(
                        key: const ValueKey('stat_misbehaviour'),
                        icon: Icons.warning_amber_rounded,
                        iconBg: AppColors.amberBg,
                        iconColor: AppColors.amber,
                        value: '$_misbehaviourCount',
                        label: AppStrings.tr('Misbehaviour', 'தவறான நடத்தை'),
                        onTap: () => widget.onNavigate('alerts'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _statCard(
                        key: const ValueKey('stat_unauthorized'),
                        icon: Icons.shield_outlined,
                        iconBg: AppColors.redBg,
                        iconColor: AppColors.red,
                        value: '$_unauthorizedCount',
                        label: AppStrings.tr('Unauthorised', 'அனுமதியற்றவை'),
                        onTap: () => widget.onNavigate('audit'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      AppStrings.tr('Block coverage', 'தொகுதி பாதுகாப்பு'),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.text,
                      ),
                    ),
                    TextButton(
                      key: const ValueKey('supervisor_view_coverage_btn'),
                      onPressed: () => widget.onNavigate('assignments'),
                      child: Text(
                        AppStrings.tr('View', 'பார்வை'),
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),

                if (_guards.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.line),
                    ),
                    child: Column(
                      children: [
                        const Icon(Icons.verified_user_outlined, color: AppColors.textMuted, size: 28),
                        const SizedBox(height: 8),
                        Text(
                          AppStrings.tr('No security assigned yet', 'பாதுகாப்பு ஒதுக்கீடு இல்லை'),
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.text,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          AppStrings.tr(
                            'Assigned guards created by CSO will appear here.',
                            'CSO உருவாக்கிய காவலர்கள் இங்கே தோன்றும்.',
                          ),
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                        ),
                      ],
                    ),
                  )
                else
                  Column(
                    children: _guards.map((g) {
                      final isBreak = g.status.trim().toLowerCase() == 'break';
                      final tone = !g.isOnDuty
                          ? StatusTone.red
                          : isBreak
                              ? StatusTone.amber
                              : StatusTone.green;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.line),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: AppColors.blueLight,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(Icons.location_on_outlined, color: AppColors.blue, size: 18),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    g.currentGate,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.text,
                                    ),
                                  ),
                                  Text(
                                    g.name,
                                    style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                                  ),
                                ],
                              ),
                            ),
                            StatusBadge(tone: tone, label: g.status),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _statCard({
    Key? key,
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String value,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(icon, color: iconColor, size: 17),
            ),
            const SizedBox(height: 10),
            Text(
              value,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: AppColors.text,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10.5,
                color: AppColors.textMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
