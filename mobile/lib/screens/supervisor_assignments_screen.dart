import 'package:flutter/material.dart';
import '../config/theme.dart';
import '../l10n/app_strings.dart';
import '../models/security_models.dart';
import '../services/api_service.dart';
import '../widgets/status_badge.dart';
import '../widgets/top_bar.dart';

typedef AssignedGuardsFetcher = Future<List<AssignedGuardModel>> Function();

class SupervisorAssignmentsScreen extends StatefulWidget {
  final VoidCallback onBack;
  final AssignedGuardsFetcher? guardsLoader;

  const SupervisorAssignmentsScreen({
    Key? key,
    required this.onBack,
    this.guardsLoader,
  }) : super(key: key);

  @override
  State<SupervisorAssignmentsScreen> createState() =>
      _SupervisorAssignmentsScreenState();
}

class _SupervisorAssignmentsScreenState
    extends State<SupervisorAssignmentsScreen> {
  bool _isLoading = true;
  String? _error;
  List<AssignedGuardModel> _guards = [];

  @override
  void initState() {
    super.initState();
    _loadGuards();
  }

  Future<void> _loadGuards() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final list = widget.guardsLoader != null
          ? await widget.guardsLoader!()
          : await ApiService.getAssignedGuards().then(
              (rows) => rows
                  .whereType<Map<String, dynamic>>()
                  .map(AssignedGuardModel.fromJson)
                  .toList(),
            );
      if (!mounted) return;
      setState(() {
        _guards = list;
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
    final activeCount = _guards.where((g) => g.isOnDuty).length;

    return Scaffold(
      appBar: TopBar(
        title: AppStrings.tr('Security Coverage', 'பாதுகாப்பு ஒதுக்கீடு'),
        subtitle: AppStrings.tr(
          'Read-only assigned personnel directory',
          'பார்வைக்கு மட்டும் · ஒதுக்கப்பட்ட காவலர்கள்',
        ),
        onBack: widget.onBack,
        action: IconButton(
          icon: const Icon(Icons.refresh, color: AppColors.blue, size: 20),
          onPressed: _loadGuards,
        ),
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            color: Colors.white,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  AppStrings.tr(
                    'Active: $activeCount / ${_guards.length} Guards',
                    'பணியில்: $activeCount / ${_guards.length} காவலர்கள்',
                  ),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navy,
                  ),
                ),
                StatusBadge(
                  tone: StatusTone.blue,
                  label: AppStrings.tr('READ ONLY', 'பார்வை மட்டும்'),
                ),
              ],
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
                                onPressed: _loadGuards,
                                icon: const Icon(Icons.refresh, size: 16),
                                label: Text(AppStrings.tr('Retry', 'மீண்டும் முயற்சிக்கவும்')),
                              ),
                            ],
                          ),
                        ),
                      )
                    : _guards.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(Icons.people_outline, size: 46, color: AppColors.textMuted),
                                  const SizedBox(height: 10),
                                  Text(
                                    AppStrings.tr('No block assignments yet', 'தொகுதி ஒதுக்கீடுகள் இல்லை'),
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.text,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    AppStrings.tr(
                                      'Security guards assigned by CSO will appear here.',
                                      'CSO ஒதுக்கிய காவலர்கள் இங்கே தோன்றும்.',
                                    ),
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: _loadGuards,
                            child: ListView.separated(
                              padding: const EdgeInsets.all(16),
                              itemCount: _guards.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 10),
                              itemBuilder: (context, idx) {
                                final guard = _guards[idx];
                                final isBreak = guard.status.trim().toLowerCase() == 'break';
                                final tone = !guard.isOnDuty
                                    ? StatusTone.red
                                    : isBreak
                                        ? StatusTone.amber
                                        : StatusTone.green;
                                final shiftWindow = (guard.shiftStart.isNotEmpty && guard.shiftEnd.isNotEmpty)
                                    ? '${guard.shiftName} · ${guard.shiftStart} – ${guard.shiftEnd}'
                                    : guard.shiftName;

                                return Container(
                                  padding: const EdgeInsets.all(15),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(color: AppColors.line),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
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
                                            child: const Icon(Icons.security_outlined, color: AppColors.blue, size: 20),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  guard.name,
                                                  style: const TextStyle(
                                                    fontSize: 14.5,
                                                    fontWeight: FontWeight.w800,
                                                    color: AppColors.text,
                                                  ),
                                                ),
                                                if (guard.guardCode.trim().isNotEmpty)
                                                  Text(
                                                    guard.guardCode,
                                                    style: const TextStyle(
                                                      fontSize: 11,
                                                      color: AppColors.textMuted,
                                                      fontWeight: FontWeight.w600,
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                          StatusBadge(tone: tone, label: guard.status),
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      const Divider(height: 1, color: AppColors.line),
                                      const SizedBox(height: 8),
                                      _metaRow(
                                        Icons.location_on_outlined,
                                        AppStrings.tr('Assigned Block', 'ஒதுக்கப்பட்ட பகுதி'),
                                        guard.currentGate,
                                      ),
                                      const SizedBox(height: 5),
                                      _metaRow(
                                        Icons.schedule,
                                        AppStrings.tr('Shift', 'ஷிப்ட்'),
                                        shiftWindow,
                                      ),
                                      if (guard.phone.trim().isNotEmpty) ...[
                                        const SizedBox(height: 5),
                                        _metaRow(
                                          Icons.phone_outlined,
                                          AppStrings.tr('Contact', 'தொலைபேசி'),
                                          guard.phone,
                                        ),
                                      ],
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
          ),
        ],
      ),
    );
  }

  Widget _metaRow(IconData icon, String label, String value) {
    return Row(
      children: [
        Icon(icon, size: 14, color: AppColors.textMuted),
        const SizedBox(width: 6),
        Text(
          '$label: ',
          style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: AppColors.text,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
