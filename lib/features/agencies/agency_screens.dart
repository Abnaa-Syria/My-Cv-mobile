import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/revision.dart';
import '../../core/session.dart';
import '../../ui/icons.dart';
import '../../ui/kit.dart';
import '../../ui/widgets.dart';
import '../notifications/notification_screens.dart';
import '../profile/profile_screens.dart';
import '../submissions/submission_common.dart';

final agencyCountriesProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final r = await ref.read(apiProvider).get<Map<String, dynamic>>('/agencies/countries');
  return [for (final e in r['data'] as List) Map<String, dynamic>.from(e as Map)];
});

final agencyProvider = FutureProvider.autoDispose.family<Map<String, dynamic>, int>((ref, id) {
  ref.watch(dataRevisionProvider);
  return ref.read(apiProvider).get<Map<String, dynamic>>('/agencies/$id');
});

String agencyLocation(Map a) => [a['country']?['nameEn'], a['city']].where((s) => s != null && '$s'.isNotEmpty).join(' · ');

/// Square initials tile used for agencies.
class AgencyMark extends StatelessWidget {
  const AgencyMark(this.name, {super.key, this.size = 52, this.solid = false});
  final String name;
  final double size;
  final bool solid;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      gradient: solid ? const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF7385F5), AppColors.primary]) : null,
      color: solid ? null : Colors.white,
      borderRadius: BorderRadius.circular(size * 0.28),
      border: solid ? null : Border.all(color: AppColors.border),
    ),
    child: Text(
      _initials(name),
      style: AppText.labelLarge.copyWith(color: solid ? Colors.white : AppColors.primaryDark, fontSize: size * 0.32),
    ),
  );
  static String _initials(String n) {
    final p = n.trim().split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
    if (p.isEmpty) return '?';
    return (p.length == 1 ? p.first.substring(0, p.first.length.clamp(1, 2)) : p[0][0] + p[1][0]).toUpperCase();
  }
}

class AgencyCard extends StatelessWidget {
  const AgencyCard({super.key, required this.a, this.onTap, this.selected});
  final Map<String, dynamic> a;
  final VoidCallback? onTap;
  final bool? selected;
  @override
  Widget build(BuildContext context) {
    final on = selected == true;
    return Semantics(
      selected: selected,
      child: AppCard(
        onTap: onTap,
        color: on ? AppColors.brandSofter : null,
        borderColor: on ? AppColors.primary : null,
        child: Row(
          children: [
            AgencyMark('${a['name']}'),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${a['name']}', style: AppText.h4, maxLines: 2, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 2),
                  MetaItem(AppIcons.location, agencyLocation(a)),
                  const SizedBox(height: 6),
                  const StatusChip('Receiving agency', tone: Tone.neutral),
                ],
              ),
            ),
            if (selected != null)
              Icon(on ? AppIconsBold.tickCircle : AppIcons.emptyCircle, color: on ? AppColors.primary : AppColors.textTertiary, size: 26)
            else if (onTap != null)
              const Icon(AppIcons.chevronRight, size: 18, color: AppColors.textTertiary),
          ],
        ),
      ),
    );
  }
}

/// Searchable, country-filtered list of eligible receiving agencies. Used by the Agencies tab
/// and by the "choose agency" step of submitting.
class AgencyPicker extends ConsumerStatefulWidget {
  const AgencyPicker({super.key, required this.onTap, this.selectedId, this.bottomPadding = 110});
  final ValueChanged<Map<String, dynamic>> onTap;
  final int? selectedId;
  final double bottomPadding;
  @override
  ConsumerState<AgencyPicker> createState() => _AgencyPickerState();
}

class _AgencyPickerState extends ConsumerState<AgencyPicker> {
  int? _country;
  String _search = '';
  int? _total;

  @override
  Widget build(BuildContext context) {
    final countries = ref.watch(agencyCountriesProvider).value ?? const [];
    final api = ref.read(apiProvider);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: SearchBox(hint: 'Search agencies…', onChanged: (v) => setState(() => _search = v)),
        ),
        const SizedBox(height: 12),
        if (countries.length > 1) ...[
          ChipFilterRow<int?>(value: _country, onChanged: (v) => setState(() => _country = v), options: [(null, 'All'), for (final c in countries) ((c['id'] as num).toInt(), '${c['nameEn']}')]),
          const SizedBox(height: 6),
        ],
        Expanded(
          child: PagedList(
            query: (_country, _search),
            padding: EdgeInsets.fromLTRB(20, 4, 20, widget.bottomPadding),
            skeletonHeight: 96,
            onTotal: (t) => setState(() => _total = t),
            fetch: (page) async => PageResult.fromJson(await api.get<Map<String, dynamic>>('/agencies', query: {'page': page, 'pageSize': 20, 'countryId': _country, 'search': _search})),
            header: Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 10),
              child: Text(_total == null ? ' ' : '$_total eligible ${_total == 1 ? 'agency' : 'agencies'}', style: AppText.label.copyWith(color: AppColors.textSecondary)),
            ),
            itemBuilder: (_, a) => AgencyCard(a: a, selected: widget.selectedId == null ? null : (a['id'] as num).toInt() == widget.selectedId, onTap: () => widget.onTap(a)),
            empty: EmptyState(
              icon: AppIcons.agencies,
              title: _search.isEmpty ? 'No receiving agencies yet' : 'No agencies match',
              message: _search.isEmpty ? 'Agencies appear here once MyCV approves them to receive CVs.' : 'Try another name or country.',
            ),
          ),
        ),
      ],
    );
  }
}

/// S-AGN-1: the Agencies tab.
class AgenciesScreen extends ConsumerWidget {
  const AgenciesScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadCountProvider).value ?? 0;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            TabHeader(
              title: 'Agencies',
              subtitle: 'Receiving agencies registered on MyCV',
              trailing: SquareIconButton(icon: AppIcons.bell, tooltip: 'Notifications', dot: unread > 0, onTap: () => context.push('/notifications')),
            ),
            Expanded(child: AgencyPicker(onTap: (a) => context.push('/supply/agencies/${a['id']}'))),
          ],
        ),
      ),
    );
  }
}

/// S-AGN-2: an agency, what you've sent them, and the way to send more.
class AgencyDetailScreen extends ConsumerWidget {
  const AgencyDetailScreen({super.key, required this.id});
  final int id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(agencyProvider(id));
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const PageTopBar(title: 'Agency Details'),
            Expanded(
              child: async.when(
                skipLoadingOnRefresh: true,
                loading: () => ListView(
                  padding: const EdgeInsets.all(20),
                  children: const [SkeletonCard(height: 130), SizedBox(height: 16), SkeletonCard(height: 110), SizedBox(height: 16), SkeletonCard(height: 200)],
                ),
                error: (e, _) => Center(
                  child: ErrorState(error: e, onRetry: () => ref.invalidate(agencyProvider(id))),
                ),
                data: (a) {
                  final s = a['stats'] as Map? ?? const {};
                  return RefreshIndicator(
                    onRefresh: () async {
                      ref.invalidate(agencyProvider(id));
                      await ref.read(agencyProvider(id).future);
                    },
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                      children: [
                        HeroCard(
                          child: Row(
                            children: [
                              AgencyMark('${a['name']}', size: 60, solid: true),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(child: Text('${a['name']}', style: AppText.h3)),
                                        const SizedBox(width: 6),
                                        const Icon(AppIcons.verify, size: 18, color: AppColors.primary, semanticLabel: 'Verified by MyCV'),
                                      ],
                                    ),
                                    Text('Receiving agency · ${agencyLocation(a)}', style: AppText.bodySmall.copyWith(color: AppColors.textSecondary)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 22),
                        const SectionHeader('Your submissions to this agency'),
                        Row(
                          children: [
                            _Stat('Submitted', s['submitted'], Tone.brand, AppIcons.send),
                            const SizedBox(width: 10),
                            _Stat('Reserved', s['activeReservations'], Tone.warning, AppIcons.timer),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(children: [_Stat('Selected', s['selected'], Tone.success, AppIcons.tickCircle), const SizedBox(width: 10), _Stat('Hired', s['hired'], Tone.info, AppIcons.userTick)]),
                        const SizedBox(height: 22),
                        const SectionHeader('Agency information'),
                        DetailCard(
                          rows: [
                            ('Reference', a['reference'] as String?),
                            ('Country', a['country']?['nameEn'] as String?),
                            ('City', a['city'] as String?),
                            ('Email', a['businessEmail'] as String?),
                            ('Phone', a['businessPhone'] as String?),
                          ],
                        ),
                        const SizedBox(height: 22),
                        SectionHeader(
                          'Recent submissions',
                          action: (s['submitted'] ?? 0) == 0 ? null : 'See all',
                          onAction: () => context.push('/supply/agencies/$id/submissions?name=${Uri.encodeComponent('${a['name']}')}'),
                        ),
                        RecentSubmissions(demandAgencyId: id),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: async.value == null
          ? null
          : BottomActionBar(
              note: 'Each CV can be reserved for 72 hours by one agency at a time',
              noteIcon: AppIcons.timer,
              child: AppButton(label: 'Submit CVs to this agency', icon: AppIcons.send, onPressed: () => context.push('/supply/submit?agencyId=$id')),
            ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, this.tone, this.icon);
  final String label;
  final dynamic value;
  final Tone tone;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Expanded(
    child: AppCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          IconBadge(icon, tone: tone, size: 38),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${value ?? 0}', style: AppText.h3),
                Text(
                  label,
                  style: AppText.bodySmall.copyWith(color: AppColors.textSecondary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
