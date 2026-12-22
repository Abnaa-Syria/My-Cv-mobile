import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/format.dart';
import '../../core/lookups.dart';
import '../../core/revision.dart';
import '../../core/session.dart';
import '../../ui/icons.dart';
import '../../ui/kit.dart';
import '../../ui/widgets.dart';
import '../notifications/notification_screens.dart';
import 'candidate_common.dart';

final candidateSummaryProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) {
  ref.watch(dataRevisionProvider);
  return ref.read(apiProvider).get<Map<String, dynamic>>('/candidates/summary');
});

enum CandidateSort { newest, oldest, name }

const _sortLabels = {CandidateSort.newest: 'Latest added', CandidateSort.oldest: 'Oldest first', CandidateSort.name: 'Name A–Z'};

/// S-CAN-1: the agency's candidate database with status tabs, search, filters and sort.
class CandidatesScreen extends ConsumerStatefulWidget {
  const CandidatesScreen({super.key, this.initialStatus, this.focusSearch = false});
  final String? initialStatus;
  final bool focusSearch;
  @override
  ConsumerState<CandidatesScreen> createState() => _CandidatesScreenState();
}

class _CandidatesScreenState extends ConsumerState<CandidatesScreen> {
  late String _status = _validStatus(widget.initialStatus);
  String _search = '';
  CandidateSort _sort = CandidateSort.newest;
  int? _professionId;
  int? _nationalityId;
  int? _total;

  static String _validStatus(String? s) => candidateStatuses.contains(s) ? s! : 'ALL';

  @override
  void didUpdateWidget(CandidatesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Opened again from Home with another status (e.g. "Available CVs").
    if (widget.initialStatus != oldWidget.initialStatus && widget.initialStatus != null) {
      setState(() => _status = _validStatus(widget.initialStatus));
    }
  }

  int get _activeFilters => (_professionId != null ? 1 : 0) + (_nationalityId != null ? 1 : 0);

  Future<void> _openFilters() async {
    final lookups = await ref.read(lookupsProvider.future).catchError((_) => Lookups(countries: [], professions: [], rejectionReasons: [], returnReasons: []));
    if (!mounted) return;
    final result = await showModalBottomSheet<(int?, int?, CandidateSort)>(
      useRootNavigator: true,
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (_) => _FilterSheet(lookups: lookups, professionId: _professionId, nationalityId: _nationalityId, sort: _sort),
    );
    if (result != null) {
      setState(() {
        _professionId = result.$1;
        _nationalityId = result.$2;
        _sort = result.$3;
      });
    }
  }

  Future<void> _pickSort() async {
    final s = await showModalBottomSheet<CandidateSort>(
      useRootNavigator: true,
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('Sort by', style: AppText.h3),
              ),
            ),
            for (final v in CandidateSort.values)
              ListTile(
                title: Text(_sortLabels[v]!, style: AppText.bodyLarge),
                trailing: v == _sort ? const Icon(AppIcons.tickCircle, color: AppColors.primary) : null,
                onTap: () => Navigator.pop(c, v),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (s != null) setState(() => _sort = s);
  }

  @override
  Widget build(BuildContext context) {
    final rev = ref.watch(dataRevisionProvider);
    final summary = ref.watch(candidateSummaryProvider).value;
    final unread = ref.watch(unreadCountProvider).value ?? 0;
    final api = ref.read(apiProvider);
    int n(String k) => (summary?[k] as num?)?.toInt() ?? 0;
    final totalActive = summary == null ? null : candidateStatuses.where((s) => s != 'ARCHIVED').fold<int>(0, (a, s) => a + n(s));

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab-candidates',
        onPressed: () => context.push('/supply/candidates/new'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 3,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
        icon: const Icon(AppIcons.add),
        label: Text('Add CV', style: AppText.button.copyWith(color: Colors.white)),
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            TabHeader(
              title: 'Candidates',
              subtitle: 'Manage your candidate database',
              trailing: SquareIconButton(icon: AppIcons.bell, tooltip: 'Notifications', dot: unread > 0, onTap: () => context.push('/notifications')),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    _Count('Total', totalActive, null),
                    _divider(),
                    _Count('Available', summary == null ? null : n('AVAILABLE'), AppColors.primary),
                    _divider(),
                    _Count('Reserved', summary == null ? null : n('RESERVED'), AppColors.warning),
                    _divider(),
                    _Count('Selected', summary == null ? null : n('SELECTED'), AppColors.success),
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
                  FilterButton(onTap: _openFilters, active: _activeFilters, solid: true),
                ],
              ),
            ),
            const SizedBox(height: 12),
            ChipFilterRow<String>(
              value: _status,
              onChanged: (v) => setState(() => _status = v),
              options: [('ALL', 'All'), for (final s in candidateStatuses) (s, summary == null ? candidateStatusLabel(s) : '${candidateStatusLabel(s)} ${n(s)}')],
            ),
            const SizedBox(height: 6),
            Expanded(
              child: PagedList(
                query: (_status, _search, _sort, _professionId, _nationalityId, rev),
                onTotal: (t) => setState(() => _total = t),
                fetch: (page) async => PageResult.fromJson(
                  await api.get<Map<String, dynamic>>(
                    '/candidates',
                    query: {
                      'page': page,
                      'pageSize': 20,
                      'sort': _sort.name,
                      if (_status != 'ALL') 'status': _status,
                      'search': _search,
                      'professionId': _professionId,
                      'nationalityId': _nationalityId,
                    },
                  ),
                ),
                header: Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _total == null
                              ? ' '
                              : (_status == 'ALL' && _search.isEmpty && _activeFilters == 0 && totalActive != null
                                    ? 'Showing $_total of $totalActive'
                                    : '$_total ${_total == 1 ? 'candidate' : 'candidates'}'),
                          style: AppText.label.copyWith(color: AppColors.textSecondary),
                        ),
                      ),
                      TextLink(_sortLabels[_sort]!, icon: AppIcons.sort, onTap: _pickSort),
                    ],
                  ),
                ),
                itemBuilder: (context, c) => CandidateCard(c: c, onTap: () => context.push('/supply/candidates/${c['id']}')),
                empty: _search.isNotEmpty || _activeFilters > 0
                    ? const EmptyState(icon: AppIcons.search, title: 'No candidates match', message: 'Try another name or clear the filters.')
                    : _status == 'ALL'
                    ? EmptyState(
                        icon: AppIcons.candidates,
                        title: 'No candidates yet',
                        message: 'Add your first candidate. MyCV builds the CV from their details.',
                        action: AppButton(label: 'Add candidate', icon: AppIcons.addUser, expand: false, onPressed: () => context.push('/supply/candidates/new')),
                      )
                    : EmptyState(icon: AppIcons.candidates, title: 'No ${candidateStatusLabel(_status).toLowerCase()} candidates', message: 'Candidates show here when their status changes.'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _divider() => Container(width: 1, height: 32, margin: const EdgeInsets.symmetric(horizontal: 8), color: AppColors.borderSubtle);
}

class _Count extends StatelessWidget {
  const _Count(this.label, this.value, this.dot);
  final String label;
  final int? value;
  final Color? dot;
  @override
  Widget build(BuildContext context) => Expanded(
    child: Semantics(
      label: '$label: ${value ?? 'loading'}',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (dot != null) ...[
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
                ),
                const SizedBox(width: 4),
              ],
              Flexible(
                child: Text(
                  label,
                  style: AppText.caption.copyWith(color: AppColors.textSecondary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          value == null ? const Skeleton(width: 28, height: 20) : Text(fmtNumber(value), style: AppText.h3),
        ],
      ),
    ),
  );
}

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.lookups, required this.professionId, required this.nationalityId, required this.sort});
  final Lookups lookups;
  final int? professionId;
  final int? nationalityId;
  final CandidateSort sort;
  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late int? _p = widget.professionId;
  late int? _n = widget.nationalityId;
  late CandidateSort _s = widget.sort;
  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Filter candidates', style: AppText.h3),
          const SizedBox(height: 16),
          SelectField(label: 'Profession', icon: AppIcons.briefcase, hint: 'Any profession', items: widget.lookups.professions, value: _p, allowClear: true, onChanged: (v) => setState(() => _p = v)),
          const SizedBox(height: 14),
          SelectField(label: 'Nationality', icon: AppIcons.globe, hint: 'Any nationality', items: widget.lookups.countries, value: _n, allowClear: true, onChanged: (v) => setState(() => _n = v)),
          const SizedBox(height: 14),
          Text('Sort by', style: AppText.label),
          const SizedBox(height: 8),
          SegmentedTabs<CandidateSort>(
            options: const [(CandidateSort.newest, 'Newest'), (CandidateSort.oldest, 'Oldest'), (CandidateSort.name, 'Name')],
            value: _s,
            onChanged: (v) => setState(() => _s = v),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: AppButton(label: 'Clear', kind: ButtonKind.secondary, onPressed: () => Navigator.pop(context, (null, null, CandidateSort.newest))),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppButton(label: 'Show results', onPressed: () => Navigator.pop(context, (_p, _n, _s))),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
