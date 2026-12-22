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
import '../agencies/agency_screens.dart';
import '../candidates/candidate_common.dart';
import '../files/file_viewer.dart';
import '../home/home_screens.dart';
import '../notifications/notification_screens.dart';
import '../profile/profile_screens.dart';
import 'submission_common.dart';

final submissionSummaryProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) {
  ref.watch(dataRevisionProvider);
  return ref.read(apiProvider).get<Map<String, dynamic>>('/submissions/summary');
});

final submissionProvider = FutureProvider.autoDispose.family<Map<String, dynamic>, int>((ref, id) {
  ref.watch(dataRevisionProvider);
  return ref.read(apiProvider).get<Map<String, dynamic>>('/submissions/$id');
});

final submissionActivityProvider = FutureProvider.autoDispose.family<List, int>((ref, id) async {
  final r = await ref.read(apiProvider).get<Map<String, dynamic>>('/submissions/$id/activity');
  return r['data'] as List;
});

enum _View { all, byAgency }

/// S-SUB-1: every CV the agency has sent, as a list or grouped by receiving agency.
class SubmissionsScreen extends ConsumerStatefulWidget {
  const SubmissionsScreen({super.key, this.initialStatus});
  final String? initialStatus;
  @override
  ConsumerState<SubmissionsScreen> createState() => _SubmissionsScreenState();
}

class _SubmissionsScreenState extends ConsumerState<SubmissionsScreen> {
  _View _view = _View.all;

  @override
  void didUpdateWidget(SubmissionsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialStatus != oldWidget.initialStatus && widget.initialStatus != null) setState(() => _view = _View.all);
  }

  @override
  Widget build(BuildContext context) {
    final summary = ref.watch(submissionSummaryProvider).value;
    final unread = ref.watch(unreadCountProvider).value ?? 0;
    final counts = summary?['counts'] as Map?;
    int n(String k) => (counts?[k] as num?)?.toInt() ?? 0;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab-submissions',
        onPressed: () => context.push('/supply/submit'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
        icon: const Icon(AppIcons.send),
        label: Text('Submit CVs', style: AppText.button.copyWith(color: Colors.white)),
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            TabHeader(
              title: 'Submissions',
              subtitle: 'Follow every CV you’ve sent',
              trailing: SquareIconButton(icon: AppIcons.bell, tooltip: 'Notifications', dot: unread > 0, onTap: () => context.push('/notifications')),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    CountCell('Sent', counts == null ? null : n('all'), null),
                    CountCell('Reserved', counts == null ? null : n('reserved'), AppColors.warning),
                    CountCell('Selected', counts == null ? null : n('selected'), AppColors.success),
                    CountCell('Hired', counts == null ? null : n('hired'), AppColors.info, onTap: () => context.push('/supply/employments')),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: SegmentedTabs<_View>(options: const [(_View.all, 'All CVs'), (_View.byAgency, 'By agency')], value: _view, onChanged: (v) => setState(() => _view = v)),
            ),
            const SizedBox(height: 14),
            Expanded(
              child: _view == _View.all
                  ? SubmissionList(initialStatus: widget.initialStatus, byStatus: summary?['byStatus'] as Map?)
                  : _ByAgency(
                      summary: summary,
                      onRefresh: () async {
                        ref.invalidate(submissionSummaryProvider);
                        await ref.read(submissionSummaryProvider.future);
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// S-SUB-2: one card per receiving agency with how its CVs are doing.
class _ByAgency extends StatelessWidget {
  const _ByAgency({required this.summary, required this.onRefresh});
  final Map<String, dynamic>? summary;
  final Future<void> Function() onRefresh;
  @override
  Widget build(BuildContext context) {
    if (summary == null) {
      return ListView(padding: const EdgeInsets.symmetric(horizontal: 20), children: const [SkeletonCard(height: 130), SizedBox(height: 12), SkeletonCard(height: 130)]);
    }
    final rows = summary!['byAgency'] as List? ?? const [];
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 110),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          if (rows.isEmpty)
            const EmptyState(icon: AppIcons.agencies, title: 'No CVs sent yet', message: 'Agencies you send CVs to appear here with their results.')
          else
            for (final r in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _AgencyResultCard(r: Map<String, dynamic>.from(r as Map)),
              ),
        ],
      ),
    );
  }
}

class _AgencyResultCard extends StatelessWidget {
  const _AgencyResultCard({required this.r});
  final Map<String, dynamic> r;
  @override
  Widget build(BuildContext context) {
    final a = r['agency'] as Map;
    final by = r['byStatus'] as Map? ?? const {};
    final total = (r['total'] as num?)?.toInt() ?? 0;
    int n(String s) => (by[s] as num?)?.toInt() ?? 0;
    final closed = n('REJECTED') + n('EXPIRED') + n('RELEASED');
    final parts = [
      ('Waiting', n('AVAILABLE'), AppColors.primary),
      ('Reserved', n('RESERVED'), AppColors.warning),
      ('Selected', n('SELECTED'), AppColors.success),
      ('Hired', n('HIRED'), AppColors.info),
      ('Closed', closed, AppColors.textTertiary),
    ];
    return AppCard(
      onTap: () => context.push('/supply/agencies/${a['id']}/submissions?name=${Uri.encodeComponent('${a['name']}')}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AgencyMark('${a['name']}', size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Text('${a['name']}', style: AppText.h4, maxLines: 2, overflow: TextOverflow.ellipsis),
              ),
              Text('$total CV${total == 1 ? '' : 's'}', style: AppText.label.copyWith(color: AppColors.primaryDark)),
              const SizedBox(width: 4),
              const Icon(AppIcons.chevronRight, size: 18, color: AppColors.textTertiary),
            ],
          ),
          const SizedBox(height: 14),
          // Share of each status, with 2px gaps between segments.
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: SizedBox(
              height: 8,
              child: Row(
                children: [
                  for (final p in parts.where((p) => p.$2 > 0)) ...[
                    Expanded(
                      flex: p.$2,
                      child: Container(color: p.$3),
                    ),
                    const SizedBox(width: 2),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              for (final p in parts.where((p) => p.$2 > 0))
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(color: p.$3, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 5),
                    Text('${p.$1} ${p.$2}', style: AppText.bodySmall.copyWith(color: AppColors.textSecondary)),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// CVs sent to one agency (from "By agency" or the agency's page).
class AgencySubmissionsScreen extends StatelessWidget {
  const AgencySubmissionsScreen({super.key, required this.agencyId, this.name});
  final int agencyId;
  final String? name;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      bottom: false,
      child: Column(
        children: [
          PageTopBar(title: 'Submissions', subtitle: name),
          const SizedBox(height: 6),
          Expanded(child: SubmissionList(demandAgencyId: agencyId, bottomPadding: 24)),
        ],
      ),
    ),
  );
}

// ───────────────────────────── Detail ─────────────────────────────

/// S-SUB-3: where one submitted CV stands and what happens next.
class SubmissionDetailScreen extends ConsumerWidget {
  const SubmissionDetailScreen({super.key, required this.id});
  final int id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(submissionProvider(id));
    final s = async.value;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            PageTopBar(title: 'Submission Details', subtitle: s?['demandAgency']?['name'] as String?),
            Expanded(
              child: async.when(
                skipLoadingOnRefresh: true,
                loading: () => ListView(
                  padding: const EdgeInsets.all(20),
                  children: const [SkeletonCard(height: 80), SizedBox(height: 14), SkeletonCard(height: 130), SizedBox(height: 14), SkeletonCard(height: 180)],
                ),
                error: (e, _) => Center(
                  child: ErrorState(error: e, onRetry: () => ref.invalidate(submissionProvider(id))),
                ),
                data: (s) => RefreshIndicator(
                  onRefresh: () async {
                    ref.invalidate(submissionProvider(id));
                    await ref.read(submissionProvider(id).future);
                  },
                  child: _DetailBody(s: s),
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: s == null
          ? null
          : BottomActionBar(
              note: 'History is kept for every submission',
              noteIcon: AppIcons.lock,
              child: AppButton(label: 'View Recruitment Timeline', icon: AppIcons.task, onPressed: () => context.push('/supply/submissions/$id/timeline')),
            ),
    );
  }
}

class _DetailBody extends StatelessWidget {
  const _DetailBody({required this.s});
  final Map<String, dynamic> s;
  @override
  Widget build(BuildContext context) {
    final c = Map<String, dynamic>.from(s['candidate'] as Map);
    final status = '${s['status']}';
    final agency = s['demandAgency'] as Map? ?? const {};
    final agencyName = '${agency['name'] ?? 'The receiving agency'}';
    final photo = (c['documents'] as List? ?? const []).where((d) => d['type'] == 'PHOTO').firstOrNull;
    final r = s['reservation'] is Map ? s['reservation'] as Map : null;
    final decision = s['decision'] is Map ? s['decision'] as Map : null;
    final hiring = s['hiring'] as Map? ?? const {};
    final employmentId = hiring['employmentId'];
    final hiredAt = (s['timeline']?['stages'] as List? ?? const []).where((x) => x['key'] == 'HIRED').firstOrNull?['reachedAt'];

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      children: [
        const SectionHeader('Candidate'),
        AppCard(
          onTap: () => context.push('/supply/candidates/${c['id']}'),
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              CandidatePhoto(candidateId: c['id'], photoDocId: photo?['id'], name: '${c['fullName']}', size: 46),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${c['fullName']}', style: AppText.labelLarge, maxLines: 1, overflow: TextOverflow.ellipsis),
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
        ),
        const SizedBox(height: 12),
        RecruitmentProgressCard(s: s, supplySide: true),
        const SizedBox(height: 22),
        ...switch (status) {
          'RESERVED' when r != null && r['status'] == 'ACTIVE' => [
            const SectionHeader('Exclusive reservation'),
            CountdownPanel(startedAt: r['startedAt'], expiresAt: r['expiresAt'], title: 'Reservation ends in', subtitle: 'Reserved by $agencyName'),
            const SizedBox(height: 12),
            NoteBox(
              tone: Tone.warning,
              icon: AppIcons.lock,
              text: '$agencyName is marketing this CV to its clients. If they don’t select the candidate by ${fmtDateTime(r['expiresAt'])}, the CV comes back to you as Available.',
            ),
            const SizedBox(height: 22),
          ],
          'AVAILABLE' => [
            NoteBox(icon: AppIcons.clock, title: 'Waiting at $agencyName', text: 'Sent ${fmtDateTime(s['submittedAt'])}. They can reserve it for 72 hours to market it to their clients.'),
            const SizedBox(height: 22),
          ],
          'REJECTED' => [
            NoteBox(
              tone: Tone.error,
              icon: AppIcons.closeCircle,
              title: 'Not selected${decision?['decidedAt'] != null ? ' · ${fmtDate(decision!['decidedAt'])}' : ''}',
              text: [
                if (decision?['reason'] is Map) 'Reason: ${decision!['reason']['labelEn']}.',
                if ((decision?['notes'] as String?)?.isNotEmpty == true) '“${decision!['notes']}”',
                'The candidate is available again and can be sent to another agency.',
              ].join(' '),
            ),
            const SizedBox(height: 22),
          ],
          'EXPIRED' || 'RELEASED' => [
            NoteBox(
              icon: AppIcons.refresh,
              title: status == 'EXPIRED' ? 'Reservation expired' : 'Released by the agency',
              text: [
                if (r?['endedAt'] != null) 'Ended ${fmtDateTime(r!['endedAt'])}.',
                if ((r?['releaseReason'] as String?)?.isNotEmpty == true) 'Reason: ${r!['releaseReason']}.',
                'The candidate is back with you as Available.',
              ].join(' '),
            ),
            const SizedBox(height: 22),
          ],
          'SELECTED' => [const SectionHeader('Hiring'), HiringRecordsCard(hiring: hiring, hiredAt: hiredAt), const SizedBox(height: 22)],
          'HIRED' => [
            const SectionHeader('Hiring'),
            HiringRecordsCard(hiring: hiring, hiredAt: hiredAt),
            if (employmentId != null) ...[
              const SizedBox(height: 12),
              AppButton(label: 'Open post-hiring procedures', icon: AppIcons.task, kind: ButtonKind.secondary, onPressed: () => context.push('/supply/employments/$employmentId')),
            ],
            const SizedBox(height: 22),
          ],
          _ => const <Widget>[],
        },
        const SectionHeader('Receiving agency'),
        AppCard(
          onTap: agency['id'] == null ? null : () => context.push('/supply/agencies/${agency['id']}'),
          child: Row(
            children: [
              AgencyMark(agencyName, size: 54, solid: true),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(agencyName, style: AppText.h4, maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                        const SizedBox(width: 6),
                        const Icon(AppIcons.verify, size: 16, color: AppColors.primary),
                      ],
                    ),
                    Text('Receiving agency', style: AppText.bodySmall.copyWith(color: AppColors.textSecondary)),
                  ],
                ),
              ),
              const Icon(AppIcons.chevronRight, size: 18, color: AppColors.textTertiary),
            ],
          ),
        ),
        const SizedBox(height: 12),
        DetailCard(
          rows: [
            ('Submitted', fmtDateTime(s['submittedAt'])),
            if (r?['startedAt'] != null) ('Reserved', fmtDateTime(r!['startedAt'])),
            if (decision?['decidedAt'] != null) ('Decision', '${decision!['type'] == 'SELECTED' ? 'Selected' : 'Rejected'} · ${fmtDate(decision['decidedAt'])}'),
            if (s['closedAt'] != null) ('Closed', fmtDateTime(s['closedAt'])),
          ],
        ),
        const SizedBox(height: 22),
        const SectionHeader('CV sent'),
        AppCard(
          onTap: s['cv'] == null
              ? null
              : () => context.push(
                  '/file',
                  extra: FileRef(path: '/candidates/${c['id']}/cv/file', name: 'CV · ${c['fullName']}', mimeType: 'application/pdf', note: 'Latest version'),
                ),
          child: Row(
            children: [
              const IconBadge(AppIcons.document, size: 42),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s['cv'] == null ? 'CV not available' : 'CV · version ${s['cv']['version']}', style: AppText.labelLarge),
                    Text('Updates to the candidate regenerate it and notify the agency', style: AppText.bodySmall.copyWith(color: AppColors.textSecondary)),
                  ],
                ),
              ),
              if (s['cv'] != null) const Icon(AppIcons.eye, size: 20, color: AppColors.primaryDark),
            ],
          ),
        ),
      ],
    );
  }
}

// ───────────────────────────── Timeline ─────────────────────────────

/// S-SUB-4: every recruitment step with dates, then the full activity log.
class SubmissionTimelineScreen extends ConsumerWidget {
  const SubmissionTimelineScreen({super.key, required this.id});
  final int id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sub = ref.watch(submissionProvider(id));
    final activity = ref.watch(submissionActivityProvider(id));
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            PageTopBar(title: 'Recruitment Timeline', subtitle: sub.value?['candidate']?['fullName'] as String?),
            Expanded(
              child: sub.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(
                  child: ErrorState(error: e, onRetry: () => ref.invalidate(submissionProvider(id))),
                ),
                data: (s) => RecruitmentTimeline(
                  stages: recruitmentStages(s, supplySide: true),
                  supplySide: true,
                  activity: activity,
                  closedNote: closedStatuses.contains(s['status']) ? submissionMeaning('${s['status']}') : null,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
