import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/api.dart';
import '../../core/files.dart';
import '../../core/format.dart';
import '../../core/lookups.dart';
import '../../core/revision.dart';
import '../../core/session.dart';
import '../../ui/fields.dart';
import '../../ui/form_kit.dart';
import '../../ui/icons.dart';
import '../../ui/kit.dart';
import '../../ui/widgets.dart';
import '../files/file_viewer.dart';
import '../home/home_screens.dart';
import '../incoming/incoming_screens.dart';
import '../profile/profile_screens.dart';
import '../submissions/submission_common.dart';

/// The employee file after hiring, shared by both agencies (D-EMP / S-PH):
/// the supply agency runs five procedures; the receiving agency confirms arrival
/// and tracks the 90-day guarantee. Each side sees the other's records read-only.

final employmentProvider = FutureProvider.autoDispose.family<Map<String, dynamic>, int>((ref, id) {
  ref.watch(dataRevisionProvider);
  return ref.read(apiProvider).get<Map<String, dynamic>>('/employments/$id');
});

final employmentActivityProvider = FutureProvider.autoDispose.family<List, int>((ref, id) async {
  ref.watch(dataRevisionProvider);
  final r = await ref.read(apiProvider).get<Map<String, dynamic>>('/employments/$id/activity');
  return r['data'] as List;
});

const procedureTypes = ['FINGERPRINT', 'MEDICAL', 'VISA', 'WORK_PERMIT', 'FLIGHT_TICKET'];

String procedureStatusLabel(String s) => switch (s) {
  'COMPLETED' => 'Completed',
  'IN_PROGRESS' => 'In progress',
  _ => 'Not started',
};

Tone procedureTone(String s) => switch (s) {
  'COMPLETED' => Tone.success,
  'IN_PROGRESS' => Tone.warning,
  _ => Tone.neutral,
};

IconData procedureIcon(String type) => switch (type) {
  'FINGERPRINT' => AppIcons.verify,
  'MEDICAL' => AppIcons.shield,
  'VISA' => AppIcons.personalCard,
  'WORK_PERMIT' => AppIcons.briefcase,
  _ => AppIcons.airplane,
};

/// The details each procedure records (stored as free fields on the procedure).
List<(String, String, bool)> procedureFields(String type) => switch (type) {
  'FINGERPRINT' => [('center', 'Fingerprint center', false), ('appointment', 'Appointment date', true), ('reference', 'Reference number', false)],
  'MEDICAL' => [('center', 'Medical center', false), ('examDate', 'Examination date', true), ('result', 'Result', false)],
  'VISA' => [('visaNumber', 'Visa number', false), ('issueDate', 'Issue date', true), ('expiryDate', 'Expiry date', true)],
  'WORK_PERMIT' => [('permitNumber', 'Permit number', false), ('issueDate', 'Issue date', true), ('expiryDate', 'Expiry date', true)],
  _ => [('airline', 'Airline', false), ('flightNumber', 'Flight number', false), ('departureDate', 'Departure date', true), ('arrivalAirport', 'Arrival airport', false)],
};

String arrivalLabel(String s) => switch (s) {
  'ARRIVED' => 'Arrived',
  'NOT_ARRIVED' => 'Didn’t arrive',
  _ => 'Awaiting arrival',
};

Tone arrivalTone(String s) => switch (s) {
  'ARRIVED' => Tone.success,
  'NOT_ARRIVED' => Tone.error,
  _ => Tone.warning,
};

String guaranteeLabel(Map g) => switch ('${g['outcome']}') {
  'ACTIVE' => 'Day ${g['day']} of ${g['totalDays'] ?? 90}',
  'COMPLETED' => 'Completed',
  'RETURNED' => 'Returned',
  _ => 'Starts on arrival',
};

Tone guaranteeTone(String s) => switch (s) {
  'ACTIVE' => Tone.brand,
  'COMPLETED' => Tone.success,
  'RETURNED' => Tone.error,
  _ => Tone.neutral,
};

String _side(Map e) => e['side'] == 'SUPPLY' ? 'supply' : 'demand';

// ───────────────────────────── List ─────────────────────────────

/// Hired employees, as a list with search and arrival / guarantee pills.
class EmploymentList extends ConsumerStatefulWidget {
  const EmploymentList({super.key, this.initialFilter, this.bottomPadding = 24});
  final String? initialFilter;
  final double bottomPadding;
  @override
  ConsumerState<EmploymentList> createState() => _EmploymentListState();
}

const _empFilters = [
  ('ALL', 'All'),
  ('AWAITING', 'Awaiting arrival'),
  ('ARRIVED', 'Arrived'),
  ('NOT_ARRIVED', 'Didn’t arrive'),
  ('ACTIVE', 'In guarantee'),
  ('COMPLETED', 'Guarantee done'),
  ('RETURNED', 'Returned'),
];

class _EmploymentListState extends ConsumerState<EmploymentList> {
  late String _filter = _empFilters.any((f) => f.$1 == widget.initialFilter) ? widget.initialFilter! : 'ALL';
  String _search = '';
  int? _total;

  @override
  void didUpdateWidget(EmploymentList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialFilter != oldWidget.initialFilter && _empFilters.any((f) => f.$1 == widget.initialFilter)) setState(() => _filter = widget.initialFilter!);
  }

  @override
  Widget build(BuildContext context) {
    final rev = ref.watch(dataRevisionProvider);
    final api = ref.read(apiProvider);
    final q = {
      if (['AWAITING', 'ARRIVED', 'NOT_ARRIVED'].contains(_filter)) 'arrival': _filter,
      if (['ACTIVE', 'COMPLETED', 'RETURNED'].contains(_filter)) 'guarantee': _filter,
      'search': _search,
    };
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: SearchBox(hint: 'Search name or code', onChanged: (v) => setState(() => _search = v)),
        ),
        const SizedBox(height: 12),
        ChipFilterRow<String>(value: _filter, onChanged: (v) => setState(() => _filter = v), options: _empFilters),
        const SizedBox(height: 6),
        Expanded(
          child: PagedList(
            query: (q.toString(), rev),
            padding: EdgeInsets.fromLTRB(20, 4, 20, widget.bottomPadding),
            onTotal: (t) => setState(() => _total = t),
            fetch: (page) async => PageResult.fromJson(await api.get<Map<String, dynamic>>('/employments', query: {'page': page, 'pageSize': 20, ...q})),
            header: Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 10),
              child: Text(_total == null ? ' ' : '$_total ${_total == 1 ? 'employee' : 'employees'}', style: AppText.label.copyWith(color: AppColors.textSecondary)),
            ),
            itemBuilder: (_, e) => EmploymentCard(e: e),
            empty: EmptyState(
              icon: AppIcons.userTick,
              title: _search.isNotEmpty ? 'No employees match' : (_filter == 'ALL' ? 'No hired employees yet' : 'Nothing here'),
              message: _search.isNotEmpty ? 'Try another name or code.' : (_filter == 'ALL' ? 'Once hiring is confirmed, the employee file appears here.' : 'No employees in this group right now.'),
            ),
          ),
        ),
      ],
    );
  }
}

class EmploymentCard extends ConsumerWidget {
  const EmploymentCard({super.key, required this.e});
  final Map<String, dynamic> e;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final supply = ref.watch(sessionProvider).user?.isSupply ?? false;
    final c = e['candidate'] as Map;
    final other = supply ? e['demandAgency'] : e['supplyAgency'];
    final done = (e['proceduresCompleted'] as num?)?.toInt() ?? 0;
    final g = e['guarantee'] as Map? ?? const {};
    final arrival = '${e['arrivalStatus']}';
    return AppCard(
      onTap: () => context.push('/${supply ? 'supply' : 'demand'}/employments/${e['id']}'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              InitialsAvatar('${c['fullName']}', size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${c['fullName']}', style: AppText.h4, maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text(
                      '${c['professionTitle'] ?? ''} · ${other?['name'] ?? ''}',
                      style: AppText.bodySmall.copyWith(color: AppColors.textSecondary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              StatusChip(g['outcome'] == 'NOT_STARTED' ? arrivalLabel(arrival) : guaranteeLabel(g), tone: g['outcome'] == 'NOT_STARTED' ? arrivalTone(arrival) : guaranteeTone('${g['outcome']}')),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Text('Procedures', style: AppText.bodySmall.copyWith(color: AppColors.textSecondary)),
              const Spacer(),
              Text('$done of 5', style: AppText.labelSmall.copyWith(color: done == 5 ? AppColors.successFg : AppColors.ink)),
            ],
          ),
          const SizedBox(height: 6),
          StepBar(total: 5, done: done),
          const SizedBox(height: 10),
          MetaItem(AppIcons.calendar, 'Hired ${fmtDate(e['hiredAt'])}${e['arrivedAt'] != null ? ' · arrived ${fmtDate(e['arrivedAt'])}' : ''}'),
        ],
      ),
    );
  }
}

/// Supply side: hired employees and their procedures.
class EmploymentsScreen extends StatelessWidget {
  const EmploymentsScreen({super.key, this.filter});
  final String? filter;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      bottom: false,
      child: Column(
        children: [
          const PageTopBar(title: 'Hired Employees', subtitle: 'Procedures, arrival and guarantee'),
          const SizedBox(height: 6),
          Expanded(child: EmploymentList(initialFilter: filter)),
        ],
      ),
    ),
  );
}

// ───────────────────────────── Employee file ─────────────────────────────

class EmploymentScreen extends ConsumerWidget {
  const EmploymentScreen({super.key, required this.id});
  final int id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(employmentProvider(id));
    final e = async.value;
    final a = e?['actions'] as Map? ?? const {};
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            PageTopBar(title: 'Employee File', subtitle: e?['candidate']?['fullName'] as String?),
            Expanded(
              child: async.when(
                skipLoadingOnRefresh: true,
                loading: () => ListView(
                  padding: const EdgeInsets.all(20),
                  children: const [SkeletonCard(height: 150), SizedBox(height: 14), SkeletonCard(height: 90), SizedBox(height: 14), SkeletonCard(height: 300)],
                ),
                error: (err, _) => Center(
                  child: ErrorState(error: err, onRetry: () => ref.invalidate(employmentProvider(id))),
                ),
                data: (e) => RefreshIndicator(
                  onRefresh: () async {
                    ref.invalidate(employmentProvider(id));
                    await ref.read(employmentProvider(id).future);
                  },
                  child: _EmploymentBody(e: e),
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: e == null
          ? null
          : e['side'] == 'DEMAND' && a['canRecordArrival'] == true
          ? BottomActionBar(
              note: 'Confirming arrival starts the 90-day guarantee',
              noteIcon: AppIcons.shield,
              child: AppButton(label: 'Record Arrival', icon: AppIcons.airplane, onPressed: () => context.push('/demand/employments/$id/arrival')),
            )
          : e['side'] == 'DEMAND' && a['canAddFollowUp'] == true
          ? BottomActionBar(
              note: 'Guarantee ${guaranteeLabel(e['guarantee'] as Map).toLowerCase()}',
              noteIcon: AppIcons.shield,
              child: Row(
                children: [
                  Expanded(
                    child: AppButton(label: 'Record return', kind: ButtonKind.secondary, onPressed: () => context.push('/demand/employments/$id/return')),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: AppButton(label: 'Follow-up', icon: AppIcons.add, onPressed: () => context.push('/demand/employments/$id/follow-up')),
                  ),
                ],
              ),
            )
          : BottomActionBar(
              note: 'Every step is kept in the history',
              noteIcon: AppIcons.lock,
              child: AppButton(label: 'View Recruitment Timeline', icon: AppIcons.task, kind: ButtonKind.secondary, onPressed: () => context.push('/${_side(e)}/employments/$id/timeline')),
            ),
    );
  }
}

class _EmploymentBody extends StatelessWidget {
  const _EmploymentBody({required this.e});
  final Map<String, dynamic> e;
  @override
  Widget build(BuildContext context) {
    final id = e['id'];
    final supply = e['side'] == 'SUPPLY';
    final side = _side(e);
    final c = e['candidate'] as Map;
    final other = '${(supply ? e['demandAgency'] : e['supplyAgency'])?['name'] ?? ''}';
    final procs = [for (final p in (e['procedures'] as List? ?? const [])) Map<String, dynamic>.from(p as Map)];
    final done = (e['proceduresCompleted'] as num?)?.toInt() ?? 0;
    final arrival = e['arrival'] as Map? ?? const {};
    final g = e['guarantee'] as Map? ?? const {};
    final followUps = g['followUps'] as List? ?? const [];
    final ret = g['return'] is Map ? g['return'] as Map : null;
    final arrivalStatus = '${arrival['status']}';
    final outcome = '${g['outcome']}';

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      children: [
        HeroCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  InitialsAvatar('${c['fullName']}', size: 64),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${c['fullName']}', style: AppText.h2),
                        Text('${c['professionTitle'] ?? ''} · ${c['code']}', style: AppText.body.copyWith(color: AppColors.textSecondary)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 16,
                runSpacing: 6,
                children: [
                  if (c['nationality'] is Map) MetaItem(AppIcons.location, '${c['nationality']['nameEn']}'),
                  MetaItem(AppIcons.userTick, 'Hired ${fmtDate(e['hiredAt'])}'),
                  MetaItem(AppIcons.building, supply ? 'With $other' : 'From $other'),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            _Tile(label: 'Procedures', value: '$done / 5', tone: done == 5 ? Tone.success : Tone.brand, icon: AppIcons.task),
            const SizedBox(width: 10),
            _Tile(
              label: 'Arrival',
              value: switch (arrivalStatus) {
                'ARRIVED' => 'Arrived',
                'NOT_ARRIVED' => 'Not arrived',
                _ => 'Awaiting',
              },
              tone: arrivalTone(arrivalStatus),
              icon: AppIcons.airplane,
            ),
            const SizedBox(width: 10),
            _Tile(
              label: 'Guarantee',
              value: switch (outcome) {
                'ACTIVE' => 'Day ${g['day']}',
                'COMPLETED' => 'Completed',
                'RETURNED' => 'Returned',
                _ => 'Not started',
              },
              tone: guaranteeTone(outcome),
              icon: AppIcons.shield,
            ),
          ],
        ),
        const SizedBox(height: 22),
        SectionHeader(supply ? 'Post-hiring procedures' : 'Procedures by $other'),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(
            children: [
              for (var i = 0; i < procs.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                _ProcedureRow(p: procs[i], onTap: () => context.push('/$side/employments/$id/procedures/${procs[i]['type']}')),
              ],
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          supply ? 'Tap a step to update its status, details and document. $other is notified of each change.' : '$other updates these steps. The medical report stays private to them.',
          style: AppText.bodySmall.copyWith(color: AppColors.textTertiary),
        ),
        const SizedBox(height: 22),
        const SectionHeader('Arrival'),
        switch (arrivalStatus) {
          'ARRIVED' => NoteBox(
            tone: Tone.success,
            icon: AppIcons.tickCircle,
            title: 'Arrived ${fmtDate(arrival['arrivedAt'])}',
            text: [
              if ((arrival['notes'] as String?)?.isNotEmpty == true) '“${arrival['notes']}”',
              'Recorded ${fmtDateTime(arrival['recordedAt'])}${arrival['recordedBy'] is Map ? ' by ${arrival['recordedBy']['fullName']}' : ''}. Arrival is locked once confirmed.',
            ].join(' '),
          ),
          'NOT_ARRIVED' => NoteBox(
            tone: Tone.error,
            icon: AppIcons.danger,
            title: 'Didn’t arrive',
            text: [
              if ((arrival['notes'] as String?)?.isNotEmpty == true) '“${arrival['notes']}”',
              supply ? '$other can update this when the employee arrives.' : 'Update it when the employee arrives; the guarantee starts that day.',
            ].join(' '),
          ),
          _ => NoteBox(
            icon: AppIcons.airplane,
            title: 'Awaiting arrival',
            text: supply ? '$other confirms arrival when the employee lands. The 90-day guarantee starts that day.' : 'Confirm arrival when the employee lands. The 90-day guarantee starts that day.',
          ),
        },
        const SizedBox(height: 22),
        const SectionHeader('90-day guarantee'),
        if (outcome == 'ACTIVE')
          _GuaranteeCard(g: g)
        else if (outcome == 'COMPLETED')
          NoteBox(tone: Tone.success, icon: AppIcons.shield, title: 'Guarantee completed', text: 'Ran from ${fmtDate(g['start'])} to ${fmtDate(g['end'])} without a return.')
        else if (outcome == 'RETURNED' && ret != null)
          NoteBox(
            tone: Tone.error,
            icon: AppIcons.refresh,
            title: 'Returned on day ${ret['dayNumber']} · ${fmtDate(ret['returnDate'])}',
            text: [
              'Reason: ${ret['reason']?['labelEn'] ?? ret['reasonText'] ?? '—'}${ret['reason'] != null && ret['reasonText'] != null ? ' (${ret['reasonText']})' : ''}.',
              if ((ret['notes'] as String?)?.isNotEmpty == true) '“${ret['notes']}”',
              'The app records returns only; no financial action is taken.',
            ].join(' '),
          )
        else
          NoteBox(icon: AppIcons.clock, text: 'The guarantee starts on the arrival date and runs for 90 days.'),
        if (followUps.isNotEmpty) ...[
          const SizedBox(height: 22),
          SectionHeader('Follow-ups (${followUps.length})'),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(
              children: [
                for (var i = 0; i < followUps.length; i++) ...[if (i > 0) const Divider(height: 1), _FollowUpRow(f: followUps[i] as Map)],
              ],
            ),
          ),
        ],
        const SizedBox(height: 22),
        const SectionHeader('Hiring records'),
        if (e['sponsor'] is Map) SponsorCard(sponsor: e['sponsor'] as Map),
        if (e['contract'] is Map) ...[const SizedBox(height: 12), ContractCard(contract: e['contract'] as Map, filePath: '/employments/$id/contract/file')],
        const SizedBox(height: 22),
        RecruitmentProgressCard(s: {...e, 'status': 'HIRED'}, supplySide: supply, onTap: () => context.push('/$side/employments/$id/timeline')),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.label, required this.value, required this.tone, required this.icon});
  final String label;
  final String value;
  final Tone tone;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Expanded(
    child: Semantics(
      label: '$label: $value',
      excludeSemantics: true,
      child: AppCard(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IconBadge(icon, tone: tone, size: 34),
            const SizedBox(height: 10),
            Text(value, style: AppText.labelLarge, maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(label, style: AppText.caption.copyWith(color: AppColors.textSecondary)),
          ],
        ),
      ),
    ),
  );
}

class _ProcedureRow extends StatelessWidget {
  const _ProcedureRow({required this.p, required this.onTap});
  final Map<String, dynamic> p;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final status = '${p['status']}';
    final doc = p['document'] is Map ? p['document'] as Map : null;
    return Semantics(
      container: true,
      button: true,
      label: '${p['label']}: ${procedureStatusLabel(status)}',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              IconBadge(procedureIcon('${p['type']}'), tone: procedureTone(status), size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${p['label']}', style: AppText.label),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            p['statusDate'] != null && status != 'NOT_STARTED' ? '${procedureStatusLabel(status)} · ${fmtDate(p['statusDate'])}' : procedureStatusLabel(status),
                            style: AppText.bodySmall.copyWith(color: AppColors.textSecondary),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (doc != null) ...[const SizedBox(width: 6), Icon(doc['restricted'] == true ? AppIcons.lock : AppIcons.document, size: 14, color: AppColors.textTertiary)],
                      ],
                    ),
                  ],
                ),
              ),
              Icon(
                status == 'COMPLETED' ? AppIconsBold.tickCircle : (status == 'IN_PROGRESS' ? AppIcons.timer : AppIcons.emptyCircle),
                size: 22,
                color: status == 'COMPLETED' ? AppColors.success : (status == 'IN_PROGRESS' ? AppColors.warning : AppColors.textTertiary),
              ),
              const SizedBox(width: 6),
              const Icon(AppIcons.chevronRight, size: 16, color: AppColors.textTertiary),
            ],
          ),
        ),
      ),
    );
  }
}

class _GuaranteeCard extends StatelessWidget {
  const _GuaranteeCard({required this.g});
  final Map g;
  @override
  Widget build(BuildContext context) {
    final day = (g['day'] as num?)?.toInt() ?? 1;
    final total = (g['totalDays'] as num?)?.toInt() ?? 90;
    final left = (total - day).clamp(0, total);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('Day $day of $total', style: AppText.h3)),
              StatusChip('$left days left', tone: left <= 7 ? Tone.warning : Tone.brand),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(value: day / total, minHeight: 8, backgroundColor: AppColors.border, color: AppColors.primary),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: MetaItem(AppIcons.calendar, 'Started ${fmtDate(g['start'])}')),
              Text('Ends ${fmtDate(g['end'])}', style: AppText.bodySmall.copyWith(color: AppColors.textSecondary)),
            ],
          ),
        ],
      ),
    );
  }
}

class _FollowUpRow extends StatelessWidget {
  const _FollowUpRow({required this.f});
  final Map f;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 44,
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(color: AppColors.brandSoft, borderRadius: BorderRadius.circular(AppRadius.sm)),
          child: Column(
            children: [
              Text('DAY', style: AppText.overline.copyWith(color: AppColors.primaryDark, fontSize: 9)),
              Text('${f['dayNumber']}', style: AppText.labelLarge.copyWith(color: AppColors.primaryDark)),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${f['note']}', style: AppText.body.copyWith(height: 1.5)),
              const SizedBox(height: 4),
              Text('${fmtDateTime(f['recordedAt'])}${f['recordedBy'] is Map ? ' · ${f['recordedBy']['fullName']}' : ''}', style: AppText.bodySmall.copyWith(color: AppColors.textSecondary)),
            ],
          ),
        ),
      ],
    ),
  );
}

// ───────────────────────────── Procedure ─────────────────────────────

/// S-PH-2/3 (supply edits) and D-EMP-2 (receiving agency views) one procedure.
class ProcedureScreen extends ConsumerStatefulWidget {
  const ProcedureScreen({super.key, required this.id, required this.type});
  final int id;
  final String type;
  @override
  ConsumerState<ProcedureScreen> createState() => _ProcedureScreenState();
}

class _ProcedureScreenState extends ConsumerState<ProcedureScreen> {
  String? _status;
  DateTime? _statusDate;
  final Map<String, TextEditingController> _text = {};
  final Map<String, DateTime?> _dates = {};
  final _note = TextEditingController();
  bool _loaded = false, _dirty = false, _saving = false, _uploading = false;

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    _note.dispose();
    super.dispose();
  }

  void _fill(Map p) {
    if (_loaded) return;
    _loaded = true;
    _status = '${p['status']}';
    _statusDate = dayOf(p['statusDate']);
    final details = p['details'] is Map ? p['details'] as Map : const {};
    for (final (key, _, isDate) in procedureFields(widget.type)) {
      if (isDate) {
        _dates[key] = dayOf(details[key]);
      } else {
        _text[key] = TextEditingController(text: details[key] == null ? '' : '${details[key]}');
      }
    }
  }

  Future<void> _save(Map p) async {
    final details = <String, dynamic>{
      for (final (key, _, isDate) in procedureFields(widget.type))
        key: isDate ? (_dates[key] == null ? null : apiDay(_dates[key]!)) : (_text[key]!.text.trim().isEmpty ? null : _text[key]!.text.trim()),
    };
    setState(() => _saving = true);
    final ok = await runAction(
      context,
      ref,
      (api) => api.patch('/employments/${widget.id}/procedures/${widget.type}', {
        if (_status != p['status']) 'status': _status,
        if (_statusDate != null) 'statusDate': apiDay(_statusDate!),
        'details': details,
        if (_note.text.trim().isNotEmpty) 'note': _note.text.trim(),
      }),
      done: '${p['label']} updated',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok != null) {
      _dirty = false;
      context.pop();
    }
  }

  Future<void> _upload(Map p) async {
    final f = await pickAndUpload(context, ref.read(apiProvider), title: '${p['label']} document');
    if (f == null || !mounted) return;
    setState(() => _uploading = true);
    await runAction(context, ref, (api) => api.post('/employments/${widget.id}/procedures/${widget.type}/documents', {'fileId': f.id}), done: 'Document uploaded');
    if (mounted) setState(() => _uploading = false);
  }

  @override
  Widget build(BuildContext context) {
    final e = ref.watch(employmentProvider(widget.id)).value;
    final p = (e?['procedures'] as List? ?? const []).cast<Map>().where((x) => x['type'] == widget.type).firstOrNull;
    if (e == null || p == null) {
      return Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              const PageTopBar(title: 'Procedure'),
              Expanded(child: Center(child: ref.watch(employmentProvider(widget.id)).hasError ? const Text('Couldn’t load this procedure.') : const CircularProgressIndicator())),
            ],
          ),
        ),
      );
    }
    final supply = e['side'] == 'SUPPLY';
    return supply ? _edit(e, p) : _view(e, p);
  }

  Widget _documentCard(Map e, Map p, {required bool supply}) {
    final doc = p['document'] is Map ? p['document'] as Map : null;
    final history = p['history'] as List? ?? const [];
    final path = '/employments/${widget.id}/procedures/${widget.type}/documents';
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(
        children: [
          if (doc == null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Row(
                children: [
                  const IconBadge(AppIcons.document, tone: Tone.neutral, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text('No document yet', style: AppText.body.copyWith(color: AppColors.textSecondary)),
                  ),
                ],
              ),
            )
          else if (doc['restricted'] == true)
            const FileRow(title: 'Medical report', subtitle: 'Private to the supply agency', locked: true)
          else
            FileRow(
              title: '${doc['file']?['originalName'] ?? 'Document'}',
              subtitle: 'Uploaded ${fmtDate(doc['createdAt'])}${doc['access'] == 'RESTRICTED' ? ' · private' : ''}',
              file: doc['file'] as Map?,
              onOpen: () => context.push(
                '/file',
                extra: FileRef(path: '$path/${doc['id']}/file', name: '${p['label']}', mimeType: '${doc['file']?['mimeType'] ?? ''}', note: supply ? null : 'View only'),
              ),
            ),
          if (supply && history.isNotEmpty)
            for (final h in history) ...[
              const Divider(height: 1),
              FileRow(
                title: '${h['file']?['originalName'] ?? 'Earlier version'}',
                subtitle: 'Replaced · uploaded ${fmtDate(h['createdAt'])}',
                file: h['file'] as Map?,
                onOpen: () => context.push(
                  '/file',
                  extra: FileRef(path: '$path/${h['id']}/file', name: '${p['label']} (earlier)', mimeType: '${h['file']?['mimeType'] ?? ''}'),
                ),
              ),
            ],
          if (supply) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: AppButton(
                label: doc == null ? 'Upload document' : 'Replace document',
                icon: AppIcons.documentUpload,
                kind: ButtonKind.secondary,
                small: true,
                loading: _uploading,
                onPressed: _uploading ? null : () => _upload(p),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _notes(Map p) {
    final notes = p['notes'] as List? ?? const [];
    if (notes.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 22),
        const SectionHeader('Notes'),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(
            children: [
              for (var i = 0; i < notes.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(AppIcons.note, size: 18, color: AppColors.textSecondary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${notes[i]['body']}', style: AppText.body.copyWith(height: 1.5)),
                            const SizedBox(height: 2),
                            Text('${notes[i]['author']?['fullName'] ?? ''} · ${fmtDateTime(notes[i]['createdAt'])}', style: AppText.bodySmall.copyWith(color: AppColors.textSecondary)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// Receiving agency: what the supply agency recorded.
  Widget _view(Map e, Map p) {
    final status = '${p['status']}';
    final details = p['details'] is Map ? p['details'] as Map : null;
    final fields = procedureFields(widget.type);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            PageTopBar(title: '${p['label']}', subtitle: e['candidate']?['fullName'] as String?),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                children: [
                  AppCard(
                    child: Row(
                      children: [
                        IconBadge(procedureIcon(widget.type), tone: procedureTone(status), size: 44),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${p['label']}', style: AppText.h4),
                              Text(p['statusDate'] == null ? 'Not started yet' : 'Since ${fmtDate(p['statusDate'])}', style: AppText.bodySmall.copyWith(color: AppColors.textSecondary)),
                            ],
                          ),
                        ),
                        StatusChip(procedureStatusLabel(status), tone: procedureTone(status)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  const SectionHeader('Details'),
                  if (widget.type == 'MEDICAL')
                    NoteBox(icon: AppIcons.lock, text: 'Medical details and the report stay private to the supply agency. You see only whether the check is complete.')
                  else
                    DetailCard(
                      rows: [for (final (key, label, isDate) in fields) (label, details?[key] == null ? null : (isDate ? fmtDate(dayOf(details![key])?.toIso8601String()) : '${details![key]}'))],
                    ),
                  const SizedBox(height: 22),
                  const SectionHeader('Document'),
                  _documentCard(e, p, supply: false),
                  _notes(p),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Supply agency: change the status, details and document.
  Widget _edit(Map e, Map p) {
    _fill(p);
    final now = DateTime.now();
    return FormPage(
      title: '${p['label']}',
      subtitle: e['candidate']?['fullName'] as String?,
      dirty: _dirty,
      saving: _saving,
      submitLabel: 'Save Changes',
      submitIcon: AppIcons.tickCircle,
      note: '${e['demandAgency']?['name'] ?? 'The receiving agency'} is notified when the status changes',
      noteIcon: AppIcons.bell,
      onSubmit: () => _save(p),
      children: [
        const SectionHeader('Status'),
        SegmentedTabs<String>(
          options: const [('NOT_STARTED', 'Not started'), ('IN_PROGRESS', 'In progress'), ('COMPLETED', 'Completed')],
          value: _status ?? 'NOT_STARTED',
          onChanged: (v) => setState(() {
            _status = v;
            _statusDate = v == p['status'] ? dayOf(p['statusDate']) : DateTime(now.year, now.month, now.day);
            _dirty = true;
          }),
        ),
        const SizedBox(height: 14),
        DateField(
          label: 'Status date',
          value: _statusDate,
          first: DateTime(now.year - 2),
          last: now,
          helper: 'When this step started or was completed',
          onChanged: (v) => setState(() {
            _statusDate = v;
            _dirty = true;
          }),
        ),
        const SizedBox(height: 22),
        const SectionHeader('Details'),
        for (final (key, label, isDate) in procedureFields(widget.type)) ...[
          if (isDate)
            DateField(
              label: label,
              value: _dates[key],
              first: DateTime(now.year - 2),
              last: DateTime(now.year + 5),
              onChanged: (v) => setState(() {
                _dates[key] = v;
                _dirty = true;
              }),
            )
          else
            AppTextField(label: label, controller: _text[key], maxLength: 500, onChanged: (_) => setState(() => _dirty = true)),
          const SizedBox(height: 14),
        ],
        if (widget.type == 'MEDICAL') ...[
          NoteBox(tone: Tone.warning, icon: AppIcons.lock, text: 'Medical details and the report stay private: the receiving agency only sees whether the check is complete.'),
          const SizedBox(height: 14),
        ],
        AppTextField(label: 'Add a note', hint: 'Optional · only your agency sees notes', controller: _note, maxLines: 3, maxLength: 2000, onChanged: (_) => setState(() => _dirty = true)),
        const SizedBox(height: 22),
        const SectionHeader('Document'),
        _documentCard(e, p, supply: true),
        _notes(p),
      ],
    );
  }
}

// ───────────────────────────── Arrival, follow-up, return ─────────────────────────────

/// D-EMP-3: confirm the employee arrived (starts the guarantee) or record that they didn't.
class ArrivalScreen extends ConsumerStatefulWidget {
  const ArrivalScreen({super.key, required this.id});
  final int id;
  @override
  ConsumerState<ArrivalScreen> createState() => _ArrivalScreenState();
}

class _ArrivalScreenState extends ConsumerState<ArrivalScreen> {
  bool _arrived = true;
  DateTime? _date = DateTime.now();
  final _notes = TextEditingController();
  bool _saving = false, _dirty = false;
  Map<String, String> _errors = {};

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _submit(Map e) async {
    final errors = <String, String>{
      if (_arrived && _date == null) 'arrivedAt': 'Choose the arrival date',
      if (!_arrived && _notes.text.trim().isEmpty) 'notes': 'Add a note about why the employee didn’t arrive',
    };
    setState(() => _errors = errors);
    if (errors.isNotEmpty) return;
    if (_arrived) {
      final ok = await confirmDialog(
        context,
        title: 'Confirm arrival on ${fmtDate(_date!.toIso8601String())}?',
        message: 'The 90-day guarantee starts on this date. Arrival can’t be changed once confirmed.',
        confirmLabel: 'Confirm arrival',
      );
      if (!ok || !mounted) return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(apiProvider).post('/employments/${widget.id}/arrival', {
        'status': _arrived ? 'ARRIVED' : 'NOT_ARRIVED',
        if (_arrived) 'arrivedAt': apiMoment(_date!, notBefore: parseDate(e['hiredAt'])),
        if (_notes.text.trim().isNotEmpty) 'notes': _notes.text.trim(),
      });
      ref.read(dataRevisionProvider.notifier).bump();
      ref.invalidate(homeProvider);
      if (!mounted) return;
      _dirty = false;
      showToast(context, _arrived ? 'Arrival confirmed. The guarantee has started.' : 'Recorded that the employee didn’t arrive');
      context.pop();
    } on ApiException catch (err) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errors = err.fieldErrors;
      });
      if (err.fieldErrors.isEmpty) showToast(context, err.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = ref.watch(employmentProvider(widget.id)).value;
    final hired = parseDate(e?['hiredAt']);
    return FormPage(
      title: 'Record Arrival',
      subtitle: e?['candidate']?['fullName'] as String?,
      dirty: _dirty,
      saving: _saving,
      submitLabel: _arrived ? 'Confirm Arrival' : 'Save',
      submitIcon: _arrived ? AppIcons.tickCircle : null,
      onSubmit: e == null ? null : () => _submit(e),
      children: [
        SegmentedTabs<bool>(
          options: const [(true, 'Arrived'), (false, 'Didn’t arrive')],
          value: _arrived,
          onChanged: (v) => setState(() {
            _arrived = v;
            _dirty = true;
            _errors = {};
          }),
        ),
        const SizedBox(height: 18),
        if (_arrived) ...[
          DateField(
            label: 'Arrival date',
            required: true,
            value: _date,
            first: hired == null ? DateTime.now().subtract(const Duration(days: 365)) : DateTime(hired.year, hired.month, hired.day),
            last: DateTime.now(),
            error: _errors['arrivedAt'],
            onChanged: (v) => setState(() {
              _date = v;
              _dirty = true;
              _errors.remove('arrivedAt');
            }),
          ),
          const SizedBox(height: 14),
          NoteBox(tone: Tone.success, icon: AppIcons.shield, text: 'The 90-day guarantee starts on this date and the supply agency is notified. This can’t be undone.'),
          const SizedBox(height: 14),
        ] else ...[
          NoteBox(tone: Tone.warning, icon: AppIcons.info, text: 'The supply agency is notified. You can confirm arrival later if the employee lands.'),
          const SizedBox(height: 14),
        ],
        AppTextField(
          label: 'Notes',
          required: !_arrived,
          hint: _arrived ? 'Optional' : 'What happened?',
          controller: _notes,
          maxLines: 4,
          maxLength: 2000,
          error: _errors['notes'],
          onChanged: (_) => setState(() {
            _dirty = true;
            _errors.remove('notes');
          }),
        ),
      ],
    );
  }
}

/// D-EMP-4: a dated note during the guarantee.
class FollowUpScreen extends ConsumerStatefulWidget {
  const FollowUpScreen({super.key, required this.id});
  final int id;
  @override
  ConsumerState<FollowUpScreen> createState() => _FollowUpScreenState();
}

class _FollowUpScreenState extends ConsumerState<FollowUpScreen> {
  final _note = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_note.text.trim().isEmpty) return setState(() => _error = 'Write a note');
    setState(() => _saving = true);
    final ok = await runAction(context, ref, (api) => api.post('/employments/${widget.id}/follow-ups', {'note': _note.text.trim()}), done: 'Follow-up added');
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok != null) {
      _note.clear();
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = ref.watch(employmentProvider(widget.id)).value;
    final g = e?['guarantee'] as Map?;
    return FormPage(
      title: 'Add Follow-up',
      subtitle: e?['candidate']?['fullName'] as String?,
      dirty: _note.text.isNotEmpty,
      saving: _saving,
      submitLabel: 'Save Follow-up',
      submitIcon: AppIcons.note,
      onSubmit: _submit,
      children: [
        if (g != null) NoteBox(icon: AppIcons.shield, text: 'Guarantee day ${g['day']} of ${g['totalDays'] ?? 90}. The note is saved with today’s day number.'),
        const SizedBox(height: 18),
        AppTextField(
          label: 'How is it going?',
          required: true,
          hint: 'E.g. settled in well, sponsor satisfied',
          controller: _note,
          maxLines: 6,
          maxLength: 2000,
          error: _error,
          onChanged: (_) => setState(() => _error = null),
        ),
      ],
    );
  }
}

/// D-EMP-5: the employee returned during the guarantee. Recorded only; no money moves in the app.
class ReturnScreen extends ConsumerStatefulWidget {
  const ReturnScreen({super.key, required this.id});
  final int id;
  @override
  ConsumerState<ReturnScreen> createState() => _ReturnScreenState();
}

class _ReturnScreenState extends ConsumerState<ReturnScreen> {
  DateTime? _date = DateTime.now();
  int? _reason;
  final _reasonText = TextEditingController();
  final _notes = TextEditingController();
  bool _saving = false, _dirty = false;
  Map<String, String> _errors = {};

  @override
  void dispose() {
    _reasonText.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _submit(Map e, List<LookupItem> reasons) async {
    final other = reasons.where((r) => r.id == _reason).firstOrNull?.label == 'Other';
    final errors = <String, String>{
      if (_date == null) 'returnDate': 'Choose the return date',
      if (_reason == null) 'returnReasonId': 'Choose a reason',
      if (other && _reasonText.text.trim().isEmpty) 'reasonText': 'Describe the reason',
    };
    setState(() => _errors = errors);
    if (errors.isNotEmpty) return;
    final ok = await confirmDialog(
      context,
      title: 'Record the return?',
      message: 'This ends the guarantee for ${e['candidate']?['fullName']} and notifies the supply agency. It can only be corrected by the platform team.',
      confirmLabel: 'Record return',
      danger: true,
    );
    if (!ok || !mounted) return;
    setState(() => _saving = true);
    final g = e['guarantee'] as Map? ?? const {};
    try {
      await ref.read(apiProvider).post('/employments/${widget.id}/return', {
        'returnDate': apiMoment(_date!, notBefore: parseDate(g['start'])),
        'returnReasonId': _reason,
        if (_reasonText.text.trim().isNotEmpty) 'reasonText': _reasonText.text.trim(),
        if (_notes.text.trim().isNotEmpty) 'notes': _notes.text.trim(),
      });
      ref.read(dataRevisionProvider.notifier).bump();
      ref.invalidate(homeProvider);
      if (!mounted) return;
      _dirty = false;
      showToast(context, 'Return recorded. The guarantee has ended.');
      context.pop();
    } on ApiException catch (err) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errors = err.fieldErrors;
      });
      if (err.fieldErrors.isEmpty) showToast(context, err.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = ref.watch(employmentProvider(widget.id)).value;
    final reasons = ref.watch(lookupsProvider).value?.returnReasons ?? const <LookupItem>[];
    final g = e?['guarantee'] as Map? ?? const {};
    final start = parseDate(g['start']);
    final other = reasons.where((r) => r.id == _reason).firstOrNull?.label == 'Other';
    return FormPage(
      title: 'Record Return',
      subtitle: e?['candidate']?['fullName'] as String?,
      dirty: _dirty,
      saving: _saving,
      danger: true,
      submitLabel: 'Record Return',
      submitIcon: AppIcons.refresh,
      onSubmit: e == null ? null : () => _submit(e, reasons),
      children: [
        NoteBox(tone: Tone.warning, icon: AppIcons.info, text: 'Use this when the employee leaves or is sent back within the 90-day guarantee. The app only records it; no financial action is taken.'),
        const SizedBox(height: 18),
        DateField(
          label: 'Return date',
          required: true,
          value: _date,
          first: start == null ? DateTime.now().subtract(const Duration(days: 90)) : DateTime(start.year, start.month, start.day),
          last: DateTime.now(),
          error: _errors['returnDate'],
          onChanged: (v) => setState(() {
            _date = v;
            _dirty = true;
            _errors.remove('returnDate');
          }),
        ),
        const SizedBox(height: 14),
        SelectField(
          label: 'Reason',
          required: true,
          icon: AppIcons.flag,
          items: reasons,
          value: _reason,
          error: _errors['returnReasonId'],
          onChanged: (v) => setState(() {
            _reason = v;
            _dirty = true;
            _errors.remove('returnReasonId');
          }),
        ),
        if (other || _reasonText.text.isNotEmpty) ...[
          const SizedBox(height: 14),
          AppTextField(
            label: 'Describe the reason',
            required: other,
            controller: _reasonText,
            maxLength: 190,
            error: _errors['reasonText'],
            onChanged: (_) => setState(() {
              _dirty = true;
              _errors.remove('reasonText');
            }),
          ),
        ],
        const SizedBox(height: 14),
        AppTextField(label: 'Notes', hint: 'Optional', controller: _notes, maxLines: 4, maxLength: 2000, error: _errors['notes'], onChanged: (_) => setState(() => _dirty = true)),
      ],
    );
  }
}

// ───────────────────────────── Timeline ─────────────────────────────

class EmploymentTimelineScreen extends ConsumerWidget {
  const EmploymentTimelineScreen({super.key, required this.id});
  final int id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = ref.watch(employmentProvider(id));
    final activity = ref.watch(employmentActivityProvider(id));
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            PageTopBar(title: 'Recruitment Timeline', subtitle: e.value?['candidate']?['fullName'] as String?),
            Expanded(
              child: e.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) => Center(
                  child: ErrorState(error: err, onRetry: () => ref.invalidate(employmentProvider(id))),
                ),
                data: (e) => RecruitmentTimeline(
                  stages: recruitmentStages(e, supplySide: e['side'] == 'SUPPLY'),
                  supplySide: e['side'] == 'SUPPLY',
                  activity: activity,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
