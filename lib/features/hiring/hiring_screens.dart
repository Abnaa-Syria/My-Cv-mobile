import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/format.dart';
import '../../core/revision.dart';
import '../../core/session.dart';
import '../../ui/icons.dart';
import '../../ui/kit.dart';
import '../../ui/widgets.dart';
import '../candidates/candidate_common.dart';
import '../employments/employment_screens.dart';
import '../notifications/notification_screens.dart';

/// Receiving agency, D-HIR-1/2: selected candidates on their way to hiring, then hired employees.

final hiringCountsProvider = FutureProvider.autoDispose<Map>((ref) async {
  ref.watch(dataRevisionProvider);
  final r = await ref.read(apiProvider).get<Map<String, dynamic>>('/incoming/hiring', query: {'pageSize': 1});
  return r['counts'] as Map? ?? const {};
});

enum HiringView { selected, employees }

String hiringProgressLabel(String p) => switch (p) {
  'SPONSOR_PENDING' => 'Sponsor needed',
  'CONTRACT_PENDING' => 'Contract needed',
  'READY_TO_CONFIRM' => 'Ready to confirm',
  _ => 'Hired',
};

class HiringScreen extends ConsumerStatefulWidget {
  const HiringScreen({super.key, this.view, this.filter});
  final HiringView? view;
  final String? filter;
  @override
  ConsumerState<HiringScreen> createState() => _HiringScreenState();
}

class _HiringScreenState extends ConsumerState<HiringScreen> {
  late HiringView _view = widget.view ?? HiringView.selected;
  String _search = '';
  int? _total;

  @override
  void didUpdateWidget(HiringScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.view != null && (widget.view != oldWidget.view || widget.filter != oldWidget.filter)) setState(() => _view = widget.view!);
  }

  @override
  Widget build(BuildContext context) {
    final counts = ref.watch(hiringCountsProvider).value;
    final unread = ref.watch(unreadCountProvider).value ?? 0;
    final rev = ref.watch(dataRevisionProvider);
    final api = ref.read(apiProvider);
    int? n(String k) => counts == null ? null : (counts[k] as num?)?.toInt() ?? 0;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            TabHeader(
              title: 'Hiring',
              subtitle: 'From selection to the 90-day guarantee',
              trailing: SquareIconButton(icon: AppIcons.bell, tooltip: 'Notifications', dot: unread > 0, onTap: () => context.push('/notifications')),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    CountCell('Sponsor', n('SPONSOR_PENDING'), AppColors.warning, onTap: () => setState(() => _view = HiringView.selected)),
                    CountCell('Contract', n('CONTRACT_PENDING'), AppColors.primary, onTap: () => setState(() => _view = HiringView.selected)),
                    CountCell('To confirm', n('READY_TO_CONFIRM'), AppColors.success, onTap: () => setState(() => _view = HiringView.selected)),
                    CountCell('Hired', n('HIRED'), AppColors.info, onTap: () => setState(() => _view = HiringView.employees)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: SegmentedTabs<HiringView>(options: const [(HiringView.selected, 'Selected'), (HiringView.employees, 'Employees')], value: _view, onChanged: (v) => setState(() => _view = v)),
            ),
            const SizedBox(height: 14),
            Expanded(
              child: _view == HiringView.employees
                  ? EmploymentList(initialFilter: widget.filter)
                  : Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: SearchBox(hint: 'Search candidate name', onChanged: (v) => setState(() => _search = v)),
                        ),
                        const SizedBox(height: 6),
                        Expanded(
                          child: PagedList(
                            query: (_search, rev),
                            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                            onTotal: (t) => setState(() => _total = t),
                            fetch: (page) async =>
                                PageResult.fromJson(await api.get<Map<String, dynamic>>('/incoming/hiring', query: {'page': page, 'pageSize': 20, 'status': 'SELECTED', 'search': _search})),
                            header: Padding(
                              padding: const EdgeInsets.only(top: 6, bottom: 10),
                              child: Text(_total == null ? ' ' : '$_total selected · record the sponsor and contract', style: AppText.label.copyWith(color: AppColors.textSecondary)),
                            ),
                            itemBuilder: (_, s) => _SelectedCard(s: s),
                            empty: EmptyState(
                              icon: AppIcons.hiring,
                              title: _search.isNotEmpty ? 'No candidates match' : 'No one waiting for hiring',
                              message: _search.isNotEmpty ? 'Try another name.' : 'Candidates you select from reserved CVs appear here until hiring is confirmed.',
                              action: _search.isEmpty ? AppButton(label: 'Reserved CVs', icon: AppIcons.timer, expand: false, onPressed: () => context.go('/demand/incoming?status=RESERVED')) : null,
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SelectedCard extends StatelessWidget {
  const _SelectedCard({required this.s});
  final Map<String, dynamic> s;
  @override
  Widget build(BuildContext context) {
    final c = Map<String, dynamic>.from(s['candidate'] as Map);
    final p = '${s['hiringProgress']}';
    final done = switch (p) {
      'SPONSOR_PENDING' => 0,
      'CONTRACT_PENDING' => 1,
      'READY_TO_CONFIRM' => 2,
      _ => 3,
    };
    return AppCard(
      onTap: () => context.push('/demand/incoming/${s['id']}'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CandidatePhoto(candidateId: c['id'], photoDocId: c['photoDocumentId'], submissionId: s['id'], name: '${c['fullName']}', size: 46),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${c['fullName']}', style: AppText.h4, maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text(
                      '${c['professionTitle'] ?? ''} · ${s['supplyAgency']?['name'] ?? ''}',
                      style: AppText.bodySmall.copyWith(color: AppColors.textSecondary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              StatusChip(hiringProgressLabel(p), tone: p == 'READY_TO_CONFIRM' ? Tone.success : Tone.warning),
            ],
          ),
          const SizedBox(height: 14),
          StepBar(total: 3, done: done),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final (i, label) in const [(0, 'Sponsor'), (1, 'Contract'), (2, 'Confirm')])
                Expanded(
                  child: Text(
                    label,
                    textAlign: i == 0 ? TextAlign.start : (i == 2 ? TextAlign.end : TextAlign.center),
                    style: AppText.caption.copyWith(color: i < done ? AppColors.successFg : (i == done ? AppColors.primaryDark : AppColors.textTertiary)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          MetaItem(AppIcons.calendar, 'Received ${fmtDate(s['submittedAt'])}'),
        ],
      ),
    );
  }
}
