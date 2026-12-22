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
import '../home/home_screens.dart';

/// Supply-side submission statuses in the order a CV moves through them.
const submissionStatuses = ['AVAILABLE', 'RESERVED', 'SELECTED', 'HIRED', 'REJECTED', 'EXPIRED', 'RELEASED'];

/// What a closed status means for the supply agency.
String submissionMeaning(String s) => switch (s) {
  'AVAILABLE' => 'Waiting for the receiving agency to reserve it',
  'RESERVED' => 'Being marketed for up to 72 hours',
  'SELECTED' => 'A sponsor was found; hiring is being recorded',
  'HIRED' => 'Hiring confirmed',
  'REJECTED' => 'Not selected. The candidate is available again',
  'EXPIRED' => 'Reservation ended without a decision. Available again',
  'RELEASED' => 'Released early by the agency. Available again',
  _ => '',
};

/// One sent CV: candidate, receiving agency, status and what's happening now.
class SubmissionCard extends StatelessWidget {
  const SubmissionCard({super.key, required this.s, this.showAgency = true});
  final Map<String, dynamic> s;
  final bool showAgency;
  @override
  Widget build(BuildContext context) {
    final c = Map<String, dynamic>.from(s['candidate'] as Map);
    final status = '${s['status']}';
    final reservation = s['reservation'] is Map ? s['reservation'] as Map : null;
    return AppCard(
      onTap: () => context.push('/supply/submissions/${s['id']}'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CandidatePhoto(candidateId: c['id'], photoDocId: c['photoDocumentId'], name: '${c['fullName']}', size: 46),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${c['fullName']}', style: AppText.h4, maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text(
                      '${c['professionTitle'] ?? ''} · ${c['code']}',
                      style: AppText.bodySmall.copyWith(color: AppColors.textSecondary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              StatusChip(submissionLabel(status), tone: submissionTone(status)),
            ],
          ),
          const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Divider(height: 1)),
          Row(
            children: [
              if (showAgency)
                Expanded(child: MetaItem(AppIcons.building, '${s['demandAgency']?['name'] ?? ''}'))
              else
                Expanded(child: MetaItem(AppIcons.send, 'Submitted ${fmtDate(s['submittedAt'])}')),
              const SizedBox(width: 8),
              if (status == 'RESERVED' && reservation != null)
                CountdownChip(until: reservation['expiresAt'])
              else
                Text(
                  s['closedAt'] != null ? 'Closed ${fmtDate(s['closedAt'])}' : (showAgency ? 'Sent ${fmtDate(s['submittedAt'])}' : ''),
                  style: AppText.bodySmall.copyWith(color: AppColors.textSecondary),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

final _recentByAgencyProvider = FutureProvider.autoDispose.family<List, int>((ref, agencyId) async {
  ref.watch(dataRevisionProvider);
  final r = await ref.read(apiProvider).get<Map<String, dynamic>>('/submissions', query: {'demandAgencyId': agencyId, 'pageSize': 3});
  return r['data'] as List;
});

/// The latest three CVs sent to one agency (agency details screen).
class RecentSubmissions extends ConsumerWidget {
  const RecentSubmissions({super.key, required this.demandAgencyId});
  final int demandAgencyId;
  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(_recentByAgencyProvider(demandAgencyId))
      .when(
        loading: () => const SkeletonCard(height: 110),
        error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(_recentByAgencyProvider(demandAgencyId))),
        data: (items) => items.isEmpty
            ? AppCard(
                child: Text('You haven’t sent any CVs to this agency yet.', style: AppText.body.copyWith(color: AppColors.textSecondary)),
              )
            : Column(
                children: [
                  for (final s in items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: SubmissionCard(s: Map<String, dynamic>.from(s as Map), showAgency: false),
                    ),
                ],
              ),
      );
}

/// Status pills shared by the submission lists.
List<(String, String)> submissionStatusOptions(Map? byStatus) => [
  ('ALL', 'All'),
  for (final s in submissionStatuses) (s, byStatus == null ? submissionLabel(s) : '${submissionLabel(s)} ${byStatus[s] ?? 0}'),
];

/// A list of submissions with search and status pills (all, or for one agency).
class SubmissionList extends ConsumerStatefulWidget {
  const SubmissionList({super.key, this.demandAgencyId, this.initialStatus, this.byStatus, this.bottomPadding = 110});
  final int? demandAgencyId;
  final String? initialStatus;
  final Map? byStatus;
  final double bottomPadding;
  @override
  ConsumerState<SubmissionList> createState() => _SubmissionListState();
}

class _SubmissionListState extends ConsumerState<SubmissionList> {
  late String _status = submissionStatuses.contains(widget.initialStatus) ? widget.initialStatus! : 'ALL';
  String _search = '';
  int? _total;

  @override
  void didUpdateWidget(SubmissionList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialStatus != oldWidget.initialStatus && widget.initialStatus != null) {
      setState(() => _status = submissionStatuses.contains(widget.initialStatus) ? widget.initialStatus! : 'ALL');
    }
  }

  @override
  Widget build(BuildContext context) {
    final rev = ref.watch(dataRevisionProvider);
    final api = ref.read(apiProvider);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: SearchBox(hint: 'Search candidate name or code', onChanged: (v) => setState(() => _search = v)),
        ),
        const SizedBox(height: 12),
        ChipFilterRow<String>(value: _status, onChanged: (v) => setState(() => _status = v), options: submissionStatusOptions(widget.byStatus)),
        const SizedBox(height: 6),
        Expanded(
          child: PagedList(
            query: (_status, _search, widget.demandAgencyId, rev),
            padding: EdgeInsets.fromLTRB(20, 4, 20, widget.bottomPadding),
            onTotal: (t) => setState(() => _total = t),
            fetch: (page) async => PageResult.fromJson(
              await api.get<Map<String, dynamic>>(
                '/submissions',
                query: {'page': page, 'pageSize': 20, if (_status != 'ALL') 'status': _status, 'search': _search, 'demandAgencyId': widget.demandAgencyId},
              ),
            ),
            header: Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 10),
              child: Text(
                _total == null ? ' ' : (_status == 'ALL' ? '$_total ${_total == 1 ? 'submission' : 'submissions'}' : '$_total · ${submissionMeaning(_status)}'),
                style: AppText.label.copyWith(color: AppColors.textSecondary),
              ),
            ),
            itemBuilder: (_, s) => SubmissionCard(s: s, showAgency: widget.demandAgencyId == null),
            empty: EmptyState(
              icon: AppIcons.submissions,
              title: _search.isNotEmpty ? 'No submissions match' : (_status == 'ALL' ? 'No CVs sent yet' : 'Nothing here'),
              message: _search.isNotEmpty
                  ? 'Try another name or code.'
                  : (_status == 'ALL' ? 'Submit a candidate’s CV to a receiving agency and follow it here.' : 'No submissions are ${submissionLabel(_status).toLowerCase()} right now.'),
              action: _status == 'ALL' && _search.isEmpty
                  ? AppButton(
                      label: 'Submit CVs',
                      icon: AppIcons.send,
                      expand: false,
                      onPressed: () => context.push(widget.demandAgencyId == null ? '/supply/submit' : '/supply/submit?agencyId=${widget.demandAgencyId}'),
                    )
                  : null,
            ),
          ),
        ),
      ],
    );
  }
}

// ───────────────────────────── Shared by both sides ─────────────────────────────

/// Who does a recruitment step, from the reader's side.
String ownerLabel(String? owner, {required bool supplySide}) => (owner == 'SUPPLY') == supplySide ? 'by your agency' : (supplySide ? 'by the receiving agency' : 'by the supply agency');

/// Recruitment stages as each side sees them: the receiving agency's view starts at the reservation.
List<Map<String, dynamic>> recruitmentStages(Map s, {required bool supplySide}) {
  final all = [for (final e in (s['timeline']?['stages'] as List? ?? const [])) Map<String, dynamic>.from(e as Map)];
  return supplySide ? all : all.where((x) => x['key'] != 'CANDIDATE_ADDED' && x['key'] != 'CV_SUBMITTED').toList();
}

const closedStatuses = ['REJECTED', 'EXPIRED', 'RELEASED'];

/// "Step X of N": the last step reached, what comes next and who does it.
class RecruitmentProgressCard extends StatelessWidget {
  const RecruitmentProgressCard({super.key, required this.s, required this.supplySide, this.onTap});
  final Map<String, dynamic> s;
  final bool supplySide;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final stages = recruitmentStages(s, supplySide: supplySide);
    final total = stages.length;
    final done = stages.where((x) => x['done'] == true).length;
    final status = '${s['status'] ?? ''}';
    final closed = closedStatuses.contains(status);
    final lastDone = stages.lastWhere((x) => x['done'] == true, orElse: () => const {});
    final nextIdx = stages.indexWhere((x) => x['done'] != true);
    final next = nextIdx == -1 ? null : stages[nextIdx];
    return AppCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('RECRUITMENT PROGRESS', style: AppText.overline.copyWith(color: AppColors.textSecondary)),
              ),
              Text(closed ? 'Closed' : 'Step $done of $total', style: AppText.label.copyWith(color: closed ? AppColors.textSecondary : AppColors.primaryDark)),
              if (onTap != null) ...[const SizedBox(width: 4), const Icon(AppIcons.chevronRight, size: 16, color: AppColors.textTertiary)],
            ],
          ),
          const SizedBox(height: 8),
          Text(closed ? (supplySide ? submissionLabel(status) : incomingLabel(status)) : (next == null ? 'All steps complete' : '${lastDone['label'] ?? 'Not reserved yet'}'), style: AppText.h4),
          const SizedBox(height: 12),
          StepBar(total: total, done: done),
          const SizedBox(height: 10),
          Text(
            closed
                ? (supplySide ? submissionMeaning(status) : incomingMeaning(status))
                : next == null
                ? 'The recruitment is complete.'
                : 'Next: ${next['label']} — ${ownerLabel(next['owner'] as String?, supplySide: supplySide)}',
            style: AppText.bodySmall.copyWith(color: AppColors.textSecondary, height: 1.5),
          ),
        ],
      ),
    );
  }
}

/// Sponsor, contract and confirmation: the three hiring records. Rows can open their form.
class HiringRecordsCard extends StatelessWidget {
  const HiringRecordsCard({super.key, required this.hiring, this.hiredAt, this.onSponsor, this.onContract});
  final Map hiring;
  final dynamic hiredAt;
  final VoidCallback? onSponsor;
  final VoidCallback? onContract;
  @override
  Widget build(BuildContext context) {
    final sponsor = hiring['sponsor'] is Map ? hiring['sponsor'] as Map : null;
    final contract = hiring['contract'] is Map ? hiring['contract'] as Map : null;
    Widget row(String label, String? sub, Map? rec, VoidCallback? onTap) => Semantics(
      container: true,
      button: onTap != null,
      label: '$label: ${rec != null ? 'recorded' : 'pending'}',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              Icon(rec != null ? AppIconsBold.tickCircle : AppIcons.clock, size: 22, color: rec != null ? AppColors.success : AppColors.textTertiary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: AppText.label),
                    if (sub != null)
                      Text(
                        sub,
                        style: AppText.bodySmall.copyWith(color: AppColors.textSecondary),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
              Text(
                rec != null ? fmtDate(rec['recordedAt']) : (onTap != null ? 'Add' : 'Pending'),
                style: AppText.bodySmall.copyWith(color: rec != null ? AppColors.successFg : (onTap != null ? AppColors.primaryDark : AppColors.textSecondary)),
              ),
              if (onTap != null) ...[const SizedBox(width: 4), const Icon(AppIcons.chevronRight, size: 16, color: AppColors.textTertiary)],
            ],
          ),
        ),
      ),
    );
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Column(
        children: [
          row('Sponsor details', sponsor?['sponsorName'] as String?, sponsor, onSponsor),
          const Divider(),
          row('Employment contract', contract == null ? null : 'Ref. ${contract['contractReference']}', contract, onContract),
          const Divider(),
          row('Hiring confirmed', null, hiredAt != null ? {'recordedAt': hiredAt} : null, null),
        ],
      ),
    );
  }
}

/// Every recruitment step with its date, then the activity log.
class RecruitmentTimeline extends StatelessWidget {
  const RecruitmentTimeline({super.key, required this.stages, required this.supplySide, required this.activity, this.closedNote});
  final List<Map<String, dynamic>> stages;
  final bool supplySide;
  final AsyncValue<List> activity;
  final String? closedNote;
  @override
  Widget build(BuildContext context) {
    final firstOpen = stages.indexWhere((x) => x['done'] != true);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
      children: [
        if (closedNote != null) ...[NoteBox(icon: AppIcons.info, title: 'This submission is closed', text: closedNote!), const SizedBox(height: 16)],
        AppCard(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Column(
            children: [for (var i = 0; i < stages.length; i++) StageRow(stage: stages[i], isLast: i == stages.length - 1, isCurrent: closedNote == null && i == firstOpen, supplySide: supplySide)],
          ),
        ),
        const SizedBox(height: 22),
        const SectionHeader('Activity'),
        activity.when(
          loading: () => const SkeletonCard(height: 140),
          error: (e, _) => Text('Couldn’t load the activity.', style: AppText.body.copyWith(color: AppColors.textSecondary)),
          data: (items) => ActivityList(items: items),
        ),
      ],
    );
  }
}

class StageRow extends StatelessWidget {
  const StageRow({super.key, required this.stage, required this.isLast, required this.isCurrent, required this.supplySide});
  final Map<String, dynamic> stage;
  final bool isLast;
  final bool isCurrent;
  final bool supplySide;
  @override
  Widget build(BuildContext context) {
    final done = stage['done'] == true;
    final color = done ? AppColors.success : (isCurrent ? AppColors.primary : AppColors.border);
    final who = ownerLabel(stage['owner'] as String?, supplySide: supplySide);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: done ? AppColors.success : (isCurrent ? AppColors.brandSoft : Colors.white),
                  shape: BoxShape.circle,
                  border: Border.all(color: color, width: 2),
                ),
                child: done ? const Icon(Icons.check_rounded, size: 16, color: Colors.white) : null,
              ),
              if (!isLast)
                Expanded(
                  child: Container(width: 2, margin: const EdgeInsets.symmetric(vertical: 2), color: done ? AppColors.success : AppColors.border),
                ),
            ],
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 18, top: 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${stage['label']}', style: AppText.label.copyWith(color: done || isCurrent ? AppColors.ink : AppColors.textSecondary)),
                  const SizedBox(height: 2),
                  Text(
                    done ? '${fmtDateTime(stage['reachedAt'])} · $who' : (isCurrent ? 'Next · $who' : 'Not reached yet'),
                    style: AppText.bodySmall.copyWith(color: isCurrent ? AppColors.primaryDark : AppColors.textSecondary),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────────── Receiving side wording ─────────────────────────────

String incomingLabel(String s) => s == 'AVAILABLE' ? 'Available' : submissionLabel(s);

String incomingMeaning(String s) => switch (s) {
  'AVAILABLE' => 'Not reserved yet. Reserve it to market it for 72 hours',
  'RESERVED' => 'Reserved for marketing',
  'SELECTED' => 'Selected; record the sponsor and contract',
  'HIRED' => 'Hiring confirmed',
  'REJECTED' => 'Rejected. The CV went back to the supply agency',
  'EXPIRED' => 'The reservation expired. The CV went back to the supply agency',
  'RELEASED' => 'Released early. The CV went back to the supply agency',
  _ => '',
};
