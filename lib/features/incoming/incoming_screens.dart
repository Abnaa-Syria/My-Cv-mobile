import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/lookups.dart';
import '../../core/revision.dart';
import '../../core/session.dart';
import '../../ui/fields.dart';
import '../../ui/form_kit.dart';
import '../../ui/icons.dart';
import '../../ui/kit.dart';
import '../../ui/widgets.dart';
import '../agencies/agency_screens.dart';
import '../candidates/candidate_common.dart';
import '../candidates/candidate_detail.dart';
import '../files/file_viewer.dart';
import '../home/home_screens.dart';
import '../notifications/notification_screens.dart';
import '../profile/profile_screens.dart';
import '../submissions/submission_common.dart';

/// Receiving agency: CVs sent to the agency, the 72-hour reservation, the decision and the hiring records.

final incomingSummaryProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) {
  ref.watch(dataRevisionProvider);
  return ref.read(apiProvider).get<Map<String, dynamic>>('/incoming/summary');
});

final incomingProvider = FutureProvider.autoDispose.family<Map<String, dynamic>, int>((ref, id) {
  ref.watch(dataRevisionProvider);
  return ref.read(apiProvider).get<Map<String, dynamic>>('/incoming/$id');
});

final incomingActivityProvider = FutureProvider.autoDispose.family<List, int>((ref, id) async {
  ref.watch(dataRevisionProvider);
  final r = await ref.read(apiProvider).get<Map<String, dynamic>>('/incoming/$id/activity');
  return r['data'] as List;
});

/// List tabs. "MINE" = reserved by me; "RETURNED" = expired or released.
const _tabs = ['ALL', 'AVAILABLE', 'RESERVED', 'MINE', 'SELECTED', 'HIRED', 'REJECTED', 'RETURNED'];

String _tabLabel(String t) => switch (t) {
  'ALL' => 'All',
  'MINE' => 'My reservations',
  'RETURNED' => 'Returned',
  _ => incomingLabel(t),
};

// ───────────────────────────── List ─────────────────────────────

/// D-INC-1: every CV sent to the agency, newest first, with search, status and filters.
class IncomingScreen extends ConsumerStatefulWidget {
  const IncomingScreen({super.key, this.initialStatus, this.focusSearch = false});
  final String? initialStatus;
  final bool focusSearch;
  @override
  ConsumerState<IncomingScreen> createState() => _IncomingScreenState();
}

class _IncomingScreenState extends ConsumerState<IncomingScreen> {
  late String _tab = _tabs.contains(widget.initialStatus) ? widget.initialStatus! : 'ALL';
  String _search = '';
  int? _supplyAgencyId;
  int? _nationalityId;
  int? _total;

  @override
  void didUpdateWidget(IncomingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialStatus != oldWidget.initialStatus && widget.initialStatus != null && _tabs.contains(widget.initialStatus)) {
      setState(() => _tab = widget.initialStatus!);
    }
  }

  Map<String, dynamic> get _query => {
    if (_tab == 'MINE') ...{'status': 'RESERVED', 'mine': 'true'},
    if (_tab == 'RETURNED') 'status': 'EXPIRED,RELEASED',
    if (!['ALL', 'MINE', 'RETURNED'].contains(_tab)) 'status': _tab,
    'search': _search,
    'supplyAgencyId': _supplyAgencyId,
    'nationalityId': _nationalityId,
  };

  Future<void> _filters(List<LookupItem> agencies, List<LookupItem> countries) async {
    final r = await showModalBottomSheet<(int?, int?)>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (_) => _FilterSheet(agencies: agencies, countries: countries, agencyId: _supplyAgencyId, nationalityId: _nationalityId),
    );
    if (r != null) {
      setState(() {
        _supplyAgencyId = r.$1;
        _nationalityId = r.$2;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final summary = ref.watch(incomingSummaryProvider).value;
    final lookups = ref.watch(lookupsProvider).value;
    final unread = ref.watch(unreadCountProvider).value ?? 0;
    final rev = ref.watch(dataRevisionProvider);
    final counts = summary?['counts'] as Map?;
    int? n(String k) => counts == null ? null : (counts[k] as num?)?.toInt() ?? 0;
    final agencies = [for (final a in (summary?['supplyAgencies'] as List? ?? const [])) LookupItem((a['id'] as num).toInt(), '${a['name']}')];
    final active = (_supplyAgencyId != null ? 1 : 0) + (_nationalityId != null ? 1 : 0);
    final api = ref.read(apiProvider);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            TabHeader(
              title: 'Incoming CVs',
              subtitle: 'CVs supply agencies sent you',
              trailing: SquareIconButton(icon: AppIcons.bell, tooltip: 'Notifications', dot: unread > 0, onTap: () => context.push('/notifications')),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    CountCell('Available', n('AVAILABLE'), AppColors.primary, onTap: () => setState(() => _tab = 'AVAILABLE')),
                    CountCell('Reserved', n('RESERVED'), AppColors.warning, onTap: () => setState(() => _tab = 'RESERVED')),
                    CountCell('Selected', n('SELECTED'), AppColors.success, onTap: () => setState(() => _tab = 'SELECTED')),
                    CountCell('Hired', n('HIRED'), AppColors.info, onTap: () => setState(() => _tab = 'HIRED')),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Expanded(
                    child: SearchBox(hint: 'Search name, code or profession', autofocus: widget.focusSearch, onChanged: (v) => setState(() => _search = v)),
                  ),
                  const SizedBox(width: 10),
                  FilterButton(solid: true, active: active, onTap: () => _filters(agencies, lookups?.countries ?? const [])),
                ],
              ),
            ),
            const SizedBox(height: 12),
            ChipFilterRow<String>(
              value: _tab,
              onChanged: (v) => setState(() => _tab = v),
              options: [
                for (final t in _tabs)
                  (
                    t,
                    switch (t) {
                      'ALL' => counts == null ? 'All' : 'All ${n('all')}',
                      'MINE' || 'RETURNED' => _tabLabel(t),
                      _ => counts == null ? _tabLabel(t) : '${_tabLabel(t)} ${n(t)}',
                    },
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Expanded(
              child: PagedList(
                query: (_query.toString(), rev),
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                onTotal: (t) => setState(() => _total = t),
                fetch: (page) async => PageResult.fromJson(await api.get<Map<String, dynamic>>('/incoming', query: {'page': page, 'pageSize': 20, ..._query})),
                header: Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 10),
                  child: Text(
                    _total == null
                        ? ' '
                        : (_tab == 'ALL'
                              ? '$_total active ${_total == 1 ? 'CV' : 'CVs'}'
                              : '$_total · ${_tab == 'MINE'
                                    ? 'Reserved by you'
                                    : _tab == 'RETURNED'
                                    ? 'Went back to the supply agency'
                                    : incomingMeaning(_tab)}'),
                    style: AppText.label.copyWith(color: AppColors.textSecondary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                itemBuilder: (_, s) => IncomingCard(s: s),
                empty: EmptyState(
                  icon: AppIcons.incoming,
                  title: _search.isNotEmpty || active > 0 ? 'No CVs match' : (_tab == 'ALL' ? 'No CVs yet' : 'Nothing here'),
                  message: _search.isNotEmpty || active > 0
                      ? 'Try another search or clear the filters.'
                      : (_tab == 'ALL' ? 'When a supply agency sends you a CV, it shows up here and you get a notification.' : 'No CVs in “${_tabLabel(_tab)}” right now.'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.agencies, required this.countries, this.agencyId, this.nationalityId});
  final List<LookupItem> agencies;
  final List<LookupItem> countries;
  final int? agencyId;
  final int? nationalityId;
  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late int? _agency = widget.agencyId;
  late int? _nationality = widget.nationalityId;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.paddingOf(context).bottom),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text('Filters', style: AppText.h3)),
            TextLink('Clear all', onTap: () => setState(() => _agency = _nationality = null), icon: null),
          ],
        ),
        const SizedBox(height: 16),
        SelectField(label: 'Supply agency', icon: AppIcons.building, hint: 'Any agency', items: widget.agencies, value: _agency, allowClear: true, onChanged: (v) => setState(() => _agency = v)),
        const SizedBox(height: 14),
        SelectField(
          label: 'Nationality',
          icon: AppIcons.globe,
          hint: 'Any nationality',
          items: widget.countries,
          value: _nationality,
          allowClear: true,
          onChanged: (v) => setState(() => _nationality = v),
        ),
        const SizedBox(height: 22),
        AppButton(label: 'Show results', onPressed: () => Navigator.of(context).pop((_agency, _nationality))),
      ],
    ),
  );
}

/// One received CV: candidate, supply agency, status and the reservation clock.
class IncomingCard extends StatelessWidget {
  const IncomingCard({super.key, required this.s});
  final Map<String, dynamic> s;
  @override
  Widget build(BuildContext context) {
    final c = Map<String, dynamic>.from(s['candidate'] as Map);
    final status = '${s['status']}';
    final r = s['reservation'] is Map ? s['reservation'] as Map : null;
    final sub = [
      if (c['professionTitle'] != null) '${c['professionTitle']}',
      if (c['yearsOfExperience'] != null) '${c['yearsOfExperience']} yrs',
      if (c['nationality'] is Map) '${c['nationality']['nameEn']}',
    ].join(' · ');
    return AppCard(
      onTap: () => context.push('/demand/incoming/${s['id']}'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CandidatePhoto(candidateId: c['id'], photoDocId: closedStatuses.contains(status) ? null : c['photoDocumentId'], submissionId: s['id'], name: '${c['fullName']}', size: 46),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${c['fullName']}', style: AppText.h4, maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text(
                      sub,
                      style: AppText.bodySmall.copyWith(color: AppColors.textSecondary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              StatusChip(incomingLabel(status), tone: submissionTone(status)),
            ],
          ),
          const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Divider(height: 1)),
          Row(
            children: [
              if (status == 'RESERVED' && r != null)
                Expanded(child: MetaItem(AppIcons.lock, r['isMine'] == true ? 'Reserved by you' : 'Reserved by ${r['reservedBy']?['fullName'] ?? 'a colleague'}'))
              else
                Expanded(child: MetaItem(AppIcons.building, '${s['supplyAgency']?['name'] ?? ''}')),
              const SizedBox(width: 8),
              if (status == 'RESERVED' && r != null)
                CountdownChip(until: r['expiresAt'])
              else
                Text(s['closedAt'] != null ? 'Closed ${fmtDate(s['closedAt'])}' : 'Received ${fmtDate(s['submittedAt'])}', style: AppText.bodySmall.copyWith(color: AppColors.textSecondary)),
            ],
          ),
        ],
      ),
    );
  }
}

// ───────────────────────────── Detail ─────────────────────────────

Future<void> reserveCv(BuildContext context, WidgetRef ref, Map s) async {
  final c = s['candidate'] as Map;
  final ok = await confirmDialog(
    context,
    title: 'Reserve ${c['fullName']}?',
    message:
        'You get 72 hours to market this CV to your clients. Nobody else can reserve it meanwhile. '
        'Select or reject the candidate before the time runs out, or the CV goes back to ${s['supplyAgency']?['name'] ?? 'the supply agency'}.',
    confirmLabel: 'Reserve for 72 hours',
  );
  if (!ok || !context.mounted) return;
  await runAction(context, ref, (api) => api.post('/incoming/${s['id']}/reserve'), done: 'Reserved for 72 hours. The clock is running.');
}

Future<void> confirmHiring(BuildContext context, WidgetRef ref, Map s) async {
  final c = s['candidate'] as Map;
  final ok = await confirmDialog(
    context,
    title: 'Confirm hiring of ${c['fullName']}?',
    message:
        'This opens the employee file. ${s['supplyAgency']?['name'] ?? 'The supply agency'} then runs the post-hiring procedures '
        '(fingerprint, medical check, visa, work permit and flight ticket). The sponsor and contract can’t be changed afterwards.',
    confirmLabel: 'Confirm hiring',
  );
  if (!ok || !context.mounted) return;
  final r = await runAction(context, ref, (api) => api.post<Map<String, dynamic>>('/incoming/${s['id']}/confirm-hiring'), done: 'Hiring confirmed. The employee file is open.');
  if (r != null && context.mounted) context.push('/demand/employments/${r['employmentId']}');
}

/// D-INC-2: one received CV with everything needed to reserve, decide and record the hiring.
class IncomingDetailScreen extends ConsumerWidget {
  const IncomingDetailScreen({super.key, required this.id});
  final int id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(incomingProvider(id));
    final s = async.value;
    final actions = s?['actions'] as Map? ?? const {};
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            PageTopBar(
              title: 'CV Details',
              subtitle: s?['supplyAgency']?['name'] as String?,
              trailing: actions['canRelease'] == true ? MoreMenu(items: [('Release reservation', AppIcons.refresh, () => context.push('/demand/incoming/$id/release'), true)]) : null,
            ),
            Expanded(
              child: async.when(
                skipLoadingOnRefresh: true,
                loading: () => ListView(
                  padding: const EdgeInsets.all(20),
                  children: const [SkeletonCard(height: 170), SizedBox(height: 14), SkeletonCard(height: 130), SizedBox(height: 14), SkeletonCard(height: 200)],
                ),
                error: (e, _) => Center(
                  child: ErrorState(error: e, onRetry: () => ref.invalidate(incomingProvider(id))),
                ),
                data: (s) => RefreshIndicator(
                  onRefresh: () async {
                    ref.invalidate(incomingProvider(id));
                    await ref.read(incomingProvider(id).future);
                  },
                  child: _IncomingBody(s: s),
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: s == null ? null : _IncomingBar(s: s),
    );
  }
}

class _IncomingBar extends ConsumerWidget {
  const _IncomingBar({required this.s});
  final Map<String, dynamic> s;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = s['id'];
    final status = '${s['status']}';
    final a = s['actions'] as Map? ?? const {};
    final r = s['reservation'] is Map ? s['reservation'] as Map : null;
    final hiring = s['hiring'] as Map? ?? const {};
    final timeline = AppButton(label: 'View Recruitment Timeline', icon: AppIcons.task, kind: ButtonKind.secondary, onPressed: () => context.push('/demand/incoming/$id/timeline'));
    return switch (status) {
      'AVAILABLE' when a['canReserve'] == true => BottomActionBar(
        note: 'Exclusive to you for 72 hours',
        noteIcon: AppIcons.timer,
        child: AppButton(label: 'Reserve CV', icon: AppIcons.timerStart, onPressed: () => reserveCv(context, ref, s)),
      ),
      'RESERVED' when a['canDecide'] == true => BottomActionBar(
        note: 'Decide before ${fmtDateTime(r?['expiresAt'])}',
        noteIcon: AppIcons.timer,
        child: Row(
          children: [
            Expanded(
              child: AppButton(label: 'Reject', kind: ButtonKind.secondary, onPressed: () => context.push('/demand/incoming/$id/decision?type=reject')),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppButton(label: 'Select', icon: AppIcons.tickCircle, onPressed: () => context.push('/demand/incoming/$id/decision?type=select')),
            ),
          ],
        ),
      ),
      'RESERVED' => BottomActionBar(note: 'Reserved by ${r?['reservedBy']?['fullName'] ?? 'a colleague'}', noteIcon: AppIcons.lock, child: timeline),
      'SELECTED' => BottomActionBar(
        note: a['canConfirmHiring'] == true ? 'Sponsor and contract are recorded' : 'Record the sponsor and the contract first',
        noteIcon: a['canConfirmHiring'] == true ? AppIcons.tickCircle : AppIcons.info,
        child: AppButton(label: 'Confirm Hiring', icon: AppIcons.userTick, onPressed: a['canConfirmHiring'] == true ? () => confirmHiring(context, ref, s) : null),
      ),
      'HIRED' when hiring['employmentId'] != null => BottomActionBar(
        note: 'Arrival, guarantee and procedures',
        noteIcon: AppIcons.shield,
        child: AppButton(label: 'Open Employee File', icon: AppIcons.personalCard, onPressed: () => context.push('/demand/employments/${hiring['employmentId']}')),
      ),
      _ => BottomActionBar(note: 'History is kept for every CV', noteIcon: AppIcons.lock, child: timeline),
    };
  }
}

class _IncomingBody extends StatelessWidget {
  const _IncomingBody({required this.s});
  final Map<String, dynamic> s;
  @override
  Widget build(BuildContext context) {
    final id = s['id'];
    final c = Map<String, dynamic>.from(s['candidate'] as Map);
    final status = '${s['status']}';
    final closed = closedStatuses.contains(status);
    final supply = '${s['supplyAgency']?['name'] ?? 'The supply agency'}';
    final r = s['reservation'] is Map ? s['reservation'] as Map : null;
    final decision = s['decision'] is Map ? s['decision'] as Map : null;
    final hiring = s['hiring'] as Map? ?? const {};
    final a = s['actions'] as Map? ?? const {};
    final skills = [for (final x in (c['skills'] as List? ?? const [])) '$x'];
    final docs = [for (final d in (c['documents'] as List? ?? const [])) Map<String, dynamic>.from(d as Map)];
    final photo = docs.where((d) => d['type'] == 'PHOTO').firstOrNull;
    final hiredAt = recruitmentStages(s, supplySide: false).where((x) => x['key'] == 'HIRED').firstOrNull?['reachedAt'];
    final canEditHiring = a['canRecordHiring'] == true;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      children: [
        HeroCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CandidatePhoto(candidateId: c['id'], photoDocId: closed ? null : photo?['id'], submissionId: id, name: '${c['fullName']}', size: 72),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${c['fullName']}', style: AppText.h2),
                        Text('${c['professionTitle'] ?? ''}', style: AppText.body.copyWith(color: AppColors.textSecondary)),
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
                  if (c['yearsOfExperience'] != null) MetaItem(AppIcons.briefcase, '${c['yearsOfExperience']} yrs experience'),
                  if (c['dateOfBirth'] != null) MetaItem(AppIcons.calendar, '${ageFrom(c['dateOfBirth'])} years old'),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.75), borderRadius: BorderRadius.circular(AppRadius.md)),
                child: Row(
                  children: [
                    Expanded(
                      child: Text('CV status', style: AppText.body.copyWith(color: AppColors.textSecondary)),
                    ),
                    StatusChip(incomingLabel(status), tone: submissionTone(status)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        ...switch (status) {
          'AVAILABLE' => [
            NoteBox(
              icon: AppIcons.timerStart,
              title: 'Available to reserve',
              text: 'Reserve it to market it to your clients for 72 hours. Nobody else can reserve it meanwhile, and you decide whether to select the candidate.',
            ),
            const SizedBox(height: 22),
          ],
          'RESERVED' when r != null && r['status'] == 'ACTIVE' => [
            SectionHeader(r['isMine'] == true ? 'Your reservation' : 'Reservation'),
            CountdownPanel(
              startedAt: r['startedAt'],
              expiresAt: r['expiresAt'],
              title: 'Reservation ends in',
              subtitle: r['isMine'] == true ? 'Reserved by you' : 'Reserved by ${r['reservedBy']?['fullName'] ?? 'a colleague'}',
            ),
            const SizedBox(height: 12),
            NoteBox(
              tone: Tone.warning,
              icon: AppIcons.info,
              text: a['canDecide'] == true
                  ? 'Select the candidate when a client agrees to sponsor them, or reject the CV. Without a decision by ${fmtDateTime(r['expiresAt'])}, it goes back to $supply.'
                  : 'Only ${r['reservedBy']?['fullName'] ?? 'the employee who reserved it'} can select, reject or release this CV under your agency’s rules.',
            ),
            const SizedBox(height: 22),
          ],
          'SELECTED' || 'HIRED' => [
            const SectionHeader('Hiring records'),
            HiringRecordsCard(
              hiring: hiring,
              hiredAt: hiredAt,
              onSponsor: canEditHiring ? () => context.push('/demand/incoming/$id/sponsor') : null,
              onContract: canEditHiring ? () => context.push('/demand/incoming/$id/contract') : null,
            ),
            const SizedBox(height: 12),
            if (status == 'SELECTED')
              NoteBox(
                tone: a['canConfirmHiring'] == true ? Tone.success : Tone.info,
                icon: a['canConfirmHiring'] == true ? AppIcons.tickCircle : AppIcons.info,
                text: a['canConfirmHiring'] == true
                    ? 'Both records are in. Confirm hiring to open the employee file.'
                    : 'Selected ${fmtDate(decision?['decidedAt'])}. Record the sponsor and the employment contract, then confirm hiring.',
              ),
            if (hiring['sponsor'] is Map) ...[const SizedBox(height: 12), SponsorCard(sponsor: hiring['sponsor'] as Map)],
            if (hiring['contract'] is Map) ...[const SizedBox(height: 12), ContractCard(contract: hiring['contract'] as Map, filePath: '/incoming/$id/contract/file')],
            const SizedBox(height: 22),
          ],
          'REJECTED' => [
            NoteBox(
              tone: Tone.error,
              icon: AppIcons.closeCircle,
              title: 'Rejected · ${fmtDate(decision?['decidedAt'])}',
              text: [
                if (decision?['reason'] is Map) 'Reason: ${decision!['reason']['labelEn']}.',
                if ((decision?['notes'] as String?)?.isNotEmpty == true) '“${decision!['notes']}”',
                if (decision?['decidedBy'] is Map) 'By ${decision!['decidedBy']['fullName']}.',
                'The CV went back to $supply.',
              ].join(' '),
            ),
            const SizedBox(height: 22),
          ],
          'EXPIRED' || 'RELEASED' => [
            NoteBox(
              icon: AppIcons.refresh,
              title: status == 'EXPIRED' ? 'Reservation expired' : 'Released early',
              text: [
                if (r?['endedAt'] != null) 'Ended ${fmtDateTime(r!['endedAt'])}.',
                if (status == 'RELEASED' && r?['releasedBy'] is Map) 'By ${r!['releasedBy']['fullName']}.',
                if ((r?['releaseReason'] as String?)?.isNotEmpty == true) 'Reason: ${r!['releaseReason']}.',
                'The CV went back to $supply and its files are no longer available.',
              ].join(' '),
            ),
            const SizedBox(height: 22),
          ],
          _ => const <Widget>[],
        },
        RecruitmentProgressCard(s: s, supplySide: false, onTap: () => context.push('/demand/incoming/$id/timeline')),
        const SizedBox(height: 22),
        const SectionHeader('Candidate information'),
        DetailCard(
          rows: [
            ('Candidate code', '${c['code']}'),
            ('Profession', c['professionTitle'] as String?),
            ('Experience', c['yearsOfExperience'] == null ? null : '${c['yearsOfExperience']} years'),
            ('Nationality', c['nationality']?['nameEn'] as String?),
            ('Residence', c['residenceCountry']?['nameEn'] as String?),
            ('Date of birth', c['dateOfBirth'] == null ? null : '${fmtDate(c['dateOfBirth'])} · ${ageFrom(c['dateOfBirth'])} yrs'),
          ],
        ),
        if (skills.isNotEmpty || (c['qualifications'] as String?)?.isNotEmpty == true) ...[
          const SizedBox(height: 22),
          const SectionHeader('Skills & qualifications'),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (skills.isNotEmpty) TagWrap(skills),
                if (skills.isNotEmpty && (c['qualifications'] as String?)?.isNotEmpty == true) const SizedBox(height: 14),
                if ((c['qualifications'] as String?)?.isNotEmpty == true) Text('${c['qualifications']}', style: AppText.body.copyWith(height: 1.6)),
              ],
            ),
          ),
        ],
        if (!closed) ...[
          const SizedBox(height: 22),
          const SectionHeader('CV & documents'),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(
              children: [
                FileRow(
                  title: s['cv'] == null ? 'CV not available yet' : 'CV · version ${s['cv']['version']}',
                  subtitle: s['cv'] == null ? 'The supply agency is generating it' : 'Download it to share with your clients',
                  file: const {'mimeType': 'application/pdf'},
                  onOpen: s['cv'] == null
                      ? null
                      : () => context.push(
                          '/file',
                          extra: FileRef(path: '/incoming/$id/cv/file', name: 'CV · ${c['fullName']}', mimeType: 'application/pdf', note: 'Version ${s['cv']['version']}'),
                        ),
                ),
                for (final d in docs.where((d) => d['type'] != 'PHOTO')) ...[
                  const Divider(height: 1),
                  FileRow(
                    title: documentTypeLabel(d),
                    file: d['file'] as Map?,
                    onOpen: () => context.push(
                      '/file',
                      extra: FileRef(path: '/incoming/$id/documents/${d['id']}/file', name: documentTypeLabel(d), mimeType: '${d['file']?['mimeType'] ?? ''}', note: 'View only'),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text('Documents are view-only. Contact with the candidate goes through the supply agency.', style: AppText.bodySmall.copyWith(color: AppColors.textTertiary)),
        ],
        const SizedBox(height: 22),
        const SectionHeader('Supply agency'),
        AppCard(
          child: Row(
            children: [
              AgencyMark(supply, size: 48, solid: true),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(supply, style: AppText.h4, maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text('Sent ${fmtDateTime(s['submittedAt'])}', style: AppText.bodySmall.copyWith(color: AppColors.textSecondary)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        DetailCard(
          rows: [
            ('Received', fmtDateTime(s['submittedAt'])),
            if (r?['startedAt'] != null) ('Reserved', '${fmtDateTime(r!['startedAt'])}${r['reservedBy'] is Map ? ' · ${r['reservedBy']['fullName']}' : ''}'),
            if (decision?['decidedAt'] != null) ('Decision', '${decision!['type'] == 'SELECTED' ? 'Selected' : 'Rejected'} · ${fmtDate(decision['decidedAt'])}'),
            if (s['closedAt'] != null) ('Closed', fmtDateTime(s['closedAt'])),
          ],
        ),
      ],
    );
  }
}

/// Sponsor record, read-only.
class SponsorCard extends StatelessWidget {
  const SponsorCard({super.key, required this.sponsor});
  final Map sponsor;
  @override
  Widget build(BuildContext context) => DetailCard(
    title: 'Sponsor',
    rows: [
      ('Name', sponsor['sponsorName'] as String?),
      ('ID number', sponsor['sponsorIdNumber'] as String?),
      ('Date of birth', sponsor['sponsorDob'] == null ? null : fmtDate(dayOf(sponsor['sponsorDob'])?.toIso8601String())),
      ('Phone', sponsor['contactPhone'] as String?),
      if ((sponsor['notes'] as String?)?.isNotEmpty == true) ('Notes', sponsor['notes'] as String?),
    ],
  );
}

/// Contract record, read-only, with its document.
class ContractCard extends StatelessWidget {
  const ContractCard({super.key, required this.contract, required this.filePath});
  final Map contract;
  final String filePath;
  @override
  Widget build(BuildContext context) {
    final doc = contract['document'] is Map ? contract['document'] as Map : null;
    return Column(
      children: [
        DetailCard(
          title: 'Employment contract',
          rows: [
            ('Reference', contract['contractReference'] as String?),
            ('Contract date', contract['contractDate'] == null ? null : fmtDate(dayOf(contract['contractDate'])?.toIso8601String())),
            ('Position', contract['position'] as String?),
            if ((contract['notes'] as String?)?.isNotEmpty == true) ('Notes', contract['notes'] as String?),
          ],
        ),
        if (doc != null) ...[
          const SizedBox(height: 8),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            child: FileRow(
              title: 'Contract document',
              file: doc,
              onOpen: () => context.push(
                '/file',
                extra: FileRef(path: filePath, name: 'Contract · ${contract['contractReference']}', mimeType: '${doc['mimeType'] ?? ''}'),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

// ───────────────────────────── Decision & release ─────────────────────────────

/// D-DEC-1/2: select the candidate, or reject with a reason.
class DecisionScreen extends ConsumerStatefulWidget {
  const DecisionScreen({super.key, required this.id, required this.select});
  final int id;
  final bool select;
  @override
  ConsumerState<DecisionScreen> createState() => _DecisionScreenState();
}

class _DecisionScreenState extends ConsumerState<DecisionScreen> {
  final _notes = TextEditingController();
  int? _reason;
  bool _saving = false;
  Map<String, String> _errors = {};

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _submit(List<LookupItem> reasons) async {
    final other = reasons.where((r) => r.id == _reason).firstOrNull?.label == 'Other';
    final errors = <String, String>{
      if (!widget.select && _reason == null) 'rejectionReasonId': 'Choose a reason',
      if (!widget.select && other && _notes.text.trim().isEmpty) 'notes': 'Tell the supply agency why',
    };
    setState(() => _errors = errors);
    if (errors.isNotEmpty) return;
    setState(() => _saving = true);
    try {
      await ref.read(apiProvider).post('/incoming/${widget.id}/decision', {
        'type': widget.select ? 'SELECTED' : 'REJECTED',
        if (!widget.select) 'rejectionReasonId': _reason,
        if (_notes.text.trim().isNotEmpty) 'notes': _notes.text.trim(),
      });
      ref.read(dataRevisionProvider.notifier).bump();
      ref.invalidate(homeProvider);
      if (!mounted) return;
      showToast(context, widget.select ? 'Candidate selected. Record the sponsor and contract next.' : 'CV rejected. It went back to the supply agency.');
      context.pop();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errors = e.fieldErrors;
      });
      if (e.fieldErrors.isEmpty) showToast(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(incomingProvider(widget.id)).value;
    final reasons = ref.watch(lookupsProvider).value?.rejectionReasons ?? const <LookupItem>[];
    final c = s?['candidate'] as Map?;
    final supply = '${s?['supplyAgency']?['name'] ?? 'the supply agency'}';
    return FormPage(
      title: widget.select ? 'Select Candidate' : 'Reject CV',
      subtitle: c?['fullName'] as String?,
      dirty: _reason != null || _notes.text.isNotEmpty,
      saving: _saving,
      danger: !widget.select,
      submitLabel: widget.select ? 'Confirm Selection' : 'Reject CV',
      submitIcon: widget.select ? AppIcons.tickCircle : AppIcons.closeCircle,
      note: widget.select ? '$supply is notified right away' : 'Your reservation ends now',
      noteIcon: AppIcons.bell,
      onSubmit: () => _submit(reasons),
      children: [
        if (c != null) _CandidateStrip(s: s!),
        const SizedBox(height: 18),
        if (widget.select) ...[
          NoteBox(
            tone: Tone.success,
            icon: AppIcons.task,
            title: 'What happens next',
            text: '1. Record the sponsor’s details.\n2. Record the employment contract.\n3. Confirm hiring to open the employee file.\nThe reservation clock stops once you select.',
          ),
          const SizedBox(height: 18),
          AppTextField(label: 'Notes for the supply agency', hint: 'Optional', controller: _notes, maxLines: 4, maxLength: 2000, error: _errors['notes'], onChanged: (_) => setState(() {})),
        ] else ...[
          RequiredLabel('Why isn’t this candidate a fit?'),
          const SizedBox(height: 8),
          ChoiceList(
            items: [for (final r in reasons) (r.id, r.label)],
            value: _reason,
            onChanged: (v) => setState(() {
              _reason = v;
              _errors.remove('rejectionReasonId');
            }),
          ),
          if (_errors['rejectionReasonId'] != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(_errors['rejectionReasonId']!, style: AppText.bodySmall.copyWith(color: AppColors.error)),
            ),
          const SizedBox(height: 18),
          AppTextField(
            label: 'Notes for the supply agency',
            hint: reasons.where((r) => r.id == _reason).firstOrNull?.label == 'Other' ? 'Required for “Other”' : 'Optional',
            required: reasons.where((r) => r.id == _reason).firstOrNull?.label == 'Other',
            controller: _notes,
            maxLines: 4,
            maxLength: 2000,
            error: _errors['notes'],
            onChanged: (_) => setState(() => _errors.remove('notes')),
          ),
          const SizedBox(height: 14),
          NoteBox(tone: Tone.warning, icon: AppIcons.refresh, text: 'The CV goes back to $supply as Available, and they see the reason you choose.'),
        ],
      ],
    );
  }
}

class _CandidateStrip extends StatelessWidget {
  const _CandidateStrip({required this.s});
  final Map s;
  @override
  Widget build(BuildContext context) {
    final c = s['candidate'] as Map;
    final photo = (c['documents'] as List? ?? const []).where((d) => d['type'] == 'PHOTO').firstOrNull;
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          CandidatePhoto(candidateId: c['id'], photoDocId: photo?['id'], submissionId: s['id'], name: '${c['fullName']}', size: 46),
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
          if (s['reservation'] is Map && s['status'] == 'RESERVED') CountdownChip(until: s['reservation']['expiresAt']),
        ],
      ),
    );
  }
}

/// D-RES-3: hand the CV back before the 72 hours are up.
class ReleaseScreen extends ConsumerStatefulWidget {
  const ReleaseScreen({super.key, required this.id});
  final int id;
  @override
  ConsumerState<ReleaseScreen> createState() => _ReleaseScreenState();
}

class _ReleaseScreenState extends ConsumerState<ReleaseScreen> {
  final _reason = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _saving = true);
    final ok = await runAction(
      context,
      ref,
      (api) => api.post('/incoming/${widget.id}/release', {if (_reason.text.trim().isNotEmpty) 'reason': _reason.text.trim()}),
      done: 'Reservation released. The CV went back to the supply agency.',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok != null) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(incomingProvider(widget.id)).value;
    final supply = '${s?['supplyAgency']?['name'] ?? 'the supply agency'}';
    return FormPage(
      title: 'Release Reservation',
      subtitle: s?['candidate']?['fullName'] as String?,
      dirty: _reason.text.isNotEmpty,
      saving: _saving,
      danger: true,
      submitLabel: 'Release CV',
      submitIcon: AppIcons.refresh,
      onSubmit: _submit,
      children: [
        if (s != null) _CandidateStrip(s: s),
        const SizedBox(height: 18),
        NoteBox(
          tone: Tone.warning,
          icon: AppIcons.info,
          title: 'Release this CV early?',
          text: 'Use this when your clients aren’t interested. The CV goes back to $supply as Available right away, and you lose access to its files.',
        ),
        const SizedBox(height: 18),
        AppTextField(label: 'Reason', hint: 'Optional · shared with the supply agency', controller: _reason, maxLines: 4, maxLength: 1000, onChanged: (_) => setState(() {})),
      ],
    );
  }
}

// ───────────────────────────── Hiring records ─────────────────────────────

/// D-HIR-3: the sponsor who will employ the candidate.
class SponsorFormScreen extends ConsumerStatefulWidget {
  const SponsorFormScreen({super.key, required this.id});
  final int id;
  @override
  ConsumerState<SponsorFormScreen> createState() => _SponsorFormScreenState();
}

class _SponsorFormScreenState extends ConsumerState<SponsorFormScreen> {
  final _name = TextEditingController();
  final _idNumber = TextEditingController();
  final _phone = TextEditingController();
  final _notes = TextEditingController();
  DateTime? _dob;
  bool _loaded = false, _dirty = false, _saving = false;
  Map<String, String> _errors = {};

  @override
  void dispose() {
    for (final c in [_name, _idNumber, _phone, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  void _fill(Map? sp) {
    if (_loaded) return;
    _loaded = true;
    if (sp == null) return;
    _name.text = '${sp['sponsorName'] ?? ''}';
    _idNumber.text = '${sp['sponsorIdNumber'] ?? ''}';
    _phone.text = '${sp['contactPhone'] ?? ''}';
    _notes.text = '${sp['notes'] ?? ''}';
    _dob = dayOf(sp['sponsorDob']);
  }

  void _edited(String f) => setState(() {
    _dirty = true;
    _errors.remove(f);
  });

  Future<void> _submit() async {
    final errors = <String, String>{
      if (_name.text.trim().length < 2) 'sponsorName': 'Enter the sponsor’s name',
      if (_phone.text.trim().isNotEmpty && !RegExp(r'^\+?[0-9 ()-]{6,20}$').hasMatch(_phone.text.trim())) 'contactPhone': 'Enter a valid phone number',
    };
    setState(() => _errors = errors);
    if (errors.isNotEmpty) return;
    setState(() => _saving = true);
    String? opt(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    try {
      await ref.read(apiProvider).put('/incoming/${widget.id}/sponsor', {
        'sponsorName': _name.text.trim(),
        'sponsorIdNumber': opt(_idNumber),
        'sponsorDob': _dob == null ? null : apiDay(_dob!),
        'contactPhone': opt(_phone),
        'notes': opt(_notes),
      });
      ref.read(dataRevisionProvider.notifier).bump();
      ref.invalidate(homeProvider);
      if (!mounted) return;
      _dirty = false;
      showToast(context, 'Sponsor details saved');
      context.pop();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errors = e.fieldErrors;
      });
      if (e.fieldErrors.isEmpty) showToast(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(incomingProvider(widget.id)).value;
    if (s != null) _fill(s['hiring']?['sponsor'] as Map?);
    final editing = s?['hiring']?['sponsor'] is Map;
    final now = DateTime.now();
    return FormPage(
      title: editing ? 'Edit Sponsor' : 'Sponsor Details',
      subtitle: s?['candidate']?['fullName'] as String?,
      dirty: _dirty,
      saving: _saving,
      submitLabel: 'Save Sponsor',
      submitIcon: AppIcons.tickCircle,
      note: 'Step 1 of 2 before confirming hiring',
      noteIcon: AppIcons.task,
      onSubmit: s == null ? null : _submit,
      children: [
        NoteBox(icon: AppIcons.shield, text: 'The client who will employ the candidate. The supply agency sees these details to prepare the visa.'),
        const SizedBox(height: 18),
        AppTextField(label: 'Sponsor name', required: true, icon: AppIcons.profile, controller: _name, error: _errors['sponsorName'], maxLength: 190, onChanged: (_) => _edited('sponsorName')),
        const SizedBox(height: 14),
        AppTextField(
          label: 'ID number',
          hint: 'National ID or iqama',
          icon: AppIcons.personalCard,
          controller: _idNumber,
          error: _errors['sponsorIdNumber'],
          maxLength: 60,
          onChanged: (_) => _edited('sponsorIdNumber'),
        ),
        const SizedBox(height: 14),
        DateField(
          label: 'Date of birth',
          value: _dob,
          first: DateTime(now.year - 100),
          last: DateTime(now.year - 18, now.month, now.day),
          error: _errors['sponsorDob'],
          onChanged: (v) => setState(() {
            _dob = v;
            _dirty = true;
          }),
        ),
        const SizedBox(height: 14),
        AppTextField(
          label: 'Contact phone',
          hint: '+966 5x xxx xxxx',
          icon: AppIcons.call,
          controller: _phone,
          keyboardType: TextInputType.phone,
          error: _errors['contactPhone'],
          onChanged: (_) => _edited('contactPhone'),
        ),
        const SizedBox(height: 14),
        AppTextField(label: 'Notes', hint: 'Optional', controller: _notes, maxLines: 4, maxLength: 2000, error: _errors['notes'], onChanged: (_) => _edited('notes')),
      ],
    );
  }
}

/// D-HIR-4: the employment contract and its signed copy.
class ContractFormScreen extends ConsumerStatefulWidget {
  const ContractFormScreen({super.key, required this.id});
  final int id;
  @override
  ConsumerState<ContractFormScreen> createState() => _ContractFormScreenState();
}

class _ContractFormScreenState extends ConsumerState<ContractFormScreen> {
  final _ref = TextEditingController();
  final _position = TextEditingController();
  final _notes = TextEditingController();
  DateTime? _date;
  dynamic _file; // UploadedFile
  Map? _existingDoc;
  bool _loaded = false, _dirty = false, _saving = false;
  Map<String, String> _errors = {};

  @override
  void dispose() {
    for (final c in [_ref, _position, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  void _fill(Map s) {
    if (_loaded) return;
    _loaded = true;
    final ct = s['hiring']?['contract'] as Map?;
    _position.text = '${s['candidate']?['professionTitle'] ?? ''}';
    if (ct == null) return;
    _ref.text = '${ct['contractReference'] ?? ''}';
    _position.text = '${ct['position'] ?? ''}';
    _notes.text = '${ct['notes'] ?? ''}';
    _date = dayOf(ct['contractDate']);
    _existingDoc = ct['document'] as Map?;
  }

  void _edited(String f) => setState(() {
    _dirty = true;
    _errors.remove(f);
  });

  Future<void> _submit() async {
    final errors = <String, String>{if (_ref.text.trim().isEmpty) 'contractReference': 'Enter the contract reference'};
    setState(() => _errors = errors);
    if (errors.isNotEmpty) return;
    setState(() => _saving = true);
    String? opt(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    try {
      await ref.read(apiProvider).put('/incoming/${widget.id}/contract', {
        'contractReference': _ref.text.trim(),
        'contractDate': _date == null ? null : apiDay(_date!),
        'position': opt(_position),
        'notes': opt(_notes),
        'documentFileId': _file?.id ?? _existingDoc?['id'],
      });
      ref.read(dataRevisionProvider.notifier).bump();
      ref.invalidate(homeProvider);
      if (!mounted) return;
      _dirty = false;
      showToast(context, 'Contract saved');
      context.pop();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errors = e.fieldErrors;
      });
      if (e.fieldErrors.isEmpty) showToast(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(incomingProvider(widget.id)).value;
    if (s != null) _fill(s);
    final editing = s?['hiring']?['contract'] is Map;
    return FormPage(
      title: editing ? 'Edit Contract' : 'Employment Contract',
      subtitle: s?['candidate']?['fullName'] as String?,
      dirty: _dirty,
      saving: _saving,
      submitLabel: 'Save Contract',
      submitIcon: AppIcons.tickCircle,
      note: 'Step 2 of 2 before confirming hiring',
      noteIcon: AppIcons.task,
      onSubmit: s == null ? null : _submit,
      children: [
        AppTextField(
          label: 'Contract reference',
          required: true,
          icon: AppIcons.hashtag,
          controller: _ref,
          error: _errors['contractReference'],
          maxLength: 100,
          onChanged: (_) => _edited('contractReference'),
        ),
        const SizedBox(height: 14),
        DateField(
          label: 'Contract date',
          value: _date,
          first: DateTime.now().subtract(const Duration(days: 365)),
          last: DateTime.now().add(const Duration(days: 365)),
          error: _errors['contractDate'],
          onChanged: (v) => setState(() {
            _date = v;
            _dirty = true;
          }),
        ),
        const SizedBox(height: 14),
        AppTextField(label: 'Position', icon: AppIcons.briefcase, controller: _position, error: _errors['position'], maxLength: 190, onChanged: (_) => _edited('position')),
        const SizedBox(height: 14),
        UploadField(
          label: 'Signed contract',
          helper: 'The supply agency can view it',
          value: _file,
          existingName: _existingDoc?['originalName'] as String?,
          onOpenExisting: _existingDoc == null
              ? null
              : () => context.push(
                  '/file',
                  extra: FileRef(path: '/incoming/${widget.id}/contract/file', name: 'Contract', mimeType: '${_existingDoc!['mimeType'] ?? ''}'),
                ),
          error: _errors['documentFileId'],
          onChanged: (f) => setState(() {
            _file = f;
            _dirty = true;
            _errors.remove('documentFileId');
          }),
        ),
        const SizedBox(height: 14),
        AppTextField(label: 'Notes', hint: 'Optional', controller: _notes, maxLines: 4, maxLength: 2000, error: _errors['notes'], onChanged: (_) => _edited('notes')),
      ],
    );
  }
}

// ───────────────────────────── Timeline ─────────────────────────────

/// D-INC-3: the receiving agency's nine recruitment steps and the activity log.
class IncomingTimelineScreen extends ConsumerWidget {
  const IncomingTimelineScreen({super.key, required this.id});
  final int id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sub = ref.watch(incomingProvider(id));
    final activity = ref.watch(incomingActivityProvider(id));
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
                  child: ErrorState(error: e, onRetry: () => ref.invalidate(incomingProvider(id))),
                ),
                data: (s) => RecruitmentTimeline(
                  stages: recruitmentStages(s, supplySide: false),
                  supplySide: false,
                  activity: activity,
                  closedNote: closedStatuses.contains(s['status']) ? incomingMeaning('${s['status']}') : null,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
