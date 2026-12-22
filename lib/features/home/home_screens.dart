import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/format.dart';
import '../../core/session.dart';
import '../../ui/icons.dart';
import '../../ui/widgets.dart';

// ───────────────────────────── Data ─────────────────────────────

final homeProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) => ref.read(apiProvider).get<Map<String, dynamic>>('/home'));
final supplySubmissionSummaryProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) => ref.read(apiProvider).get<Map<String, dynamic>>('/submissions/summary'));
final recentIncomingProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) => ref.read(apiProvider).get<Map<String, dynamic>>('/incoming', query: {'pageSize': 3}));

int _n(dynamic v) => (v as num?)?.toInt() ?? 0;

// ───────────────────────────── Shared pieces ─────────────────────────────

/// Avatar, greeting, name, then search and notifications.
class HomeHeader extends ConsumerWidget {
  const HomeHeader({super.key, required this.unread, required this.onSearch});
  final int unread;
  final VoidCallback onSearch;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider).user;
    if (user == null) return const SizedBox.shrink();
    return Row(
      children: [
        InitialsAvatar(user.fullName, size: 48),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${greeting()} 👋', style: AppText.body.copyWith(color: AppColors.textSecondary)),
              Text(user.fullName, style: AppText.h3, maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
        SquareIconButton(icon: AppIcons.search, tooltip: 'Search', onTap: onSearch),
        const SizedBox(width: 10),
        SquareIconButton(icon: AppIcons.bell, tooltip: unread > 0 ? 'Notifications, $unread unread' : 'Notifications', dot: unread > 0, onTap: () => context.push('/notifications')),
      ],
    );
  }
}

/// Rebuilds every 30 seconds so reservation countdowns stay current without a refresh.
class Ticker extends StatefulWidget {
  const Ticker({super.key, required this.builder});
  final WidgetBuilder builder;
  @override
  State<Ticker> createState() => _TickerState();
}

class _TickerState extends State<Ticker> {
  late final Timer _t = Timer.periodic(const Duration(seconds: 30), (_) => setState(() {}));
  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}

class CountdownChip extends StatelessWidget {
  const CountdownChip({super.key, required this.until});
  final dynamic until;
  @override
  Widget build(BuildContext context) => Ticker(
    builder: (_) {
      final left = parseDate(until)?.difference(DateTime.now());
      final urgent = left != null && left.inHours < 12;
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(AppIcons.timer, size: 16, color: urgent ? AppColors.warningFg : AppColors.primaryDark),
          const SizedBox(width: 4),
          Text(timeLeft(until), style: AppText.label.copyWith(color: urgent ? AppColors.warningFg : AppColors.primaryDark)),
        ],
      );
    },
  );
}

/// A reserved CV: who, which profession, with whom, and how long is left.
class ReservationTile extends StatelessWidget {
  const ReservationTile({super.key, required this.r, required this.otherAgency, this.onTap});
  final Map<String, dynamic> r;
  final String otherAgency;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final c = Map<String, dynamic>.from(r['submission']['candidate'] as Map);
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          InitialsAvatar('${c['fullName']}', size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${c['fullName']}', style: AppText.labelLarge, maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(
                  '${c['professionTitle'] ?? ''} · $otherAgency',
                  style: AppText.bodySmall.copyWith(color: AppColors.textSecondary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          CountdownChip(until: r['expiresAt']),
        ],
      ),
    );
  }
}

class ActivityList extends StatelessWidget {
  const ActivityList({super.key, required this.items, this.showAgency = true});
  final List items;
  final bool showAgency;
  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return AppCard(
        child: Text('Nothing has happened yet. New activity shows up here.', style: AppText.body.copyWith(color: AppColors.textSecondary)),
      );
    }
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[if (i > 0) const Divider(), ActivityRow(e: Map<String, dynamic>.from(items[i] as Map), showAgency: showAgency)],
        ],
      ),
    );
  }
}

(IconData, Tone) eventVisual(String type) => switch (type) {
  'CV_SUBMITTED' => (AppIcons.send, Tone.brand),
  'RESERVATION_STARTED' => (AppIcons.timer, Tone.warning),
  'RESERVATION_EXPIRED' || 'RESERVATION_RELEASED' => (AppIcons.clock, Tone.neutral),
  'CANDIDATE_SELECTED' || 'HIRING_CONFIRMED' || 'ARRIVAL_CONFIRMED' || 'GUARANTEE_COMPLETED' => (AppIcons.tickCircle, Tone.success),
  'CANDIDATE_REJECTED' || 'GUARANTEE_RETURNED' || 'ARRIVAL_NOT_ARRIVED' => (AppIcons.closeCircle, Tone.error),
  'SPONSOR_RECORDED' || 'SPONSOR_UPDATED' || 'CONTRACT_RECORDED' || 'CONTRACT_UPDATED' => (AppIcons.note, Tone.info),
  'CANDIDATE_CREATED' => (AppIcons.addUser, Tone.brand),
  'CANDIDATE_ARCHIVED' || 'CANDIDATE_RESTORED' => (AppIcons.archive, Tone.neutral),
  _ => (AppIcons.document, Tone.neutral),
};

class ActivityRow extends StatelessWidget {
  const ActivityRow({super.key, required this.e, this.showAgency = true});
  final Map<String, dynamic> e;
  final bool showAgency;
  @override
  Widget build(BuildContext context) {
    final type = '${e['eventType']}';
    final (icon, tone) = eventVisual(type);
    final candidate = e['candidate'] is Map ? '${e['candidate']['fullName']}' : null;
    final who = [if (e['actor'] is Map) '${e['actor']['fullName']}', if (showAgency && e['agency'] is Map) '${e['agency']['name']}', timeAgo(e['createdAt'])].join(' · ');
    final reason = e['payload'] is Map ? (e['payload'] as Map)['reason'] : null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconBadge(icon, tone: tone, size: 36),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: eventLabel(type), style: AppText.label),
                      if (candidate != null)
                        TextSpan(
                          text: ' · $candidate',
                          style: AppText.label.copyWith(color: AppColors.primaryDark),
                        ),
                    ],
                  ),
                ),
                if (reason != null) Text('$reason', style: AppText.bodySmall.copyWith(color: AppColors.ink)),
                const SizedBox(height: 2),
                Text(who, style: AppText.bodySmall.copyWith(color: AppColors.textSecondary)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({required this.icon, required this.label, required this.tone, required this.onTap});
  final IconData icon;
  final String label;
  final Tone tone;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Expanded(
    child: AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
      child: Column(
        children: [
          IconBadge(icon, tone: tone, size: 40),
          const SizedBox(height: 8),
          Text(label, style: AppText.labelSmall, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ),
    ),
  );
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.icon, required this.tone, required this.value, required this.label, this.trend, this.onTap});
  final IconData icon;
  final Tone tone;
  final int value;
  final String label;
  final String? trend;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Expanded(
    child: AppCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconBadge(icon, tone: tone, size: 36, solid: true),
              const SizedBox(width: 8),
              if (trend != null)
                Expanded(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(AppIcons.trendUp, size: 14, color: AppColors.success),
                      const SizedBox(width: 3),
                      Flexible(
                        child: Text(
                          trend!,
                          style: AppText.labelSmall.copyWith(color: AppColors.successFg),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Text(fmtNumber(value), style: AppText.numLarge),
          Text(label, style: AppText.bodySmall.copyWith(color: AppColors.textSecondary)),
        ],
      ),
    ),
  );
}

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.value, {this.dot});
  final String label;
  final int value;
  final Color? dot;
  @override
  Widget build(BuildContext context) => Expanded(
    child: Semantics(
      container: true,
      label: '$label: $value',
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
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text('$value', style: AppText.h3),
        ],
      ),
    ),
  );
}

Widget _metricDivider({double gap = 12}) => Container(
  width: 1,
  height: 34,
  margin: EdgeInsets.symmetric(horizontal: gap),
  color: AppColors.brandBorder,
);

class _HomeBody extends StatelessWidget {
  const _HomeBody({required this.onRefresh, required this.children});
  final Future<void> Function() onRefresh;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 32), children: children),
    ),
  );
}

class _HomeLoading extends StatelessWidget {
  const _HomeLoading();
  @override
  Widget build(BuildContext context) => const Column(
    children: [
      SkeletonCard(height: 210),
      SizedBox(height: 16),
      Row(
        children: [
          Expanded(child: SkeletonCard(height: 130)),
          SizedBox(width: 12),
          Expanded(child: SkeletonCard(height: 130)),
        ],
      ),
      SizedBox(height: 16),
      SkeletonCard(height: 90),
    ],
  );
}

// ───────────────────────────── Supply agency home ─────────────────────────────

class SupplyHomeScreen extends ConsumerWidget {
  const SupplyHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final home = ref.watch(homeProvider);
    final summary = ref.watch(supplySubmissionSummaryProvider);
    Future<void> refresh() async {
      ref.invalidate(homeProvider);
      ref.invalidate(supplySubmissionSummaryProvider);
      await ref.read(homeProvider.future);
    }

    final h = home.value;
    final s = summary.value;
    return Scaffold(
      body: _HomeBody(
        onRefresh: refresh,
        children: [
          HomeHeader(unread: _n(h?['unreadNotifications']), onSearch: () => context.go('/supply/candidates?focus=search')),
          const SizedBox(height: 20),
          if (home.hasError && h == null)
            ErrorState(error: home.error!, onRetry: refresh)
          else if (h == null || s == null)
            const _HomeLoading()
          else ...[
            _SupplyHero(summary: s),
            const SizedBox(height: 16),
            Row(
              children: [
                _StatCard(
                  icon: AppIcons.candidates,
                  tone: Tone.brand,
                  value: _n(h['stats']['availableCandidates']),
                  label: 'Available CVs',
                  trend: _n(h['stats']['availableAddedThisWeek']) > 0 ? '+${h['stats']['availableAddedThisWeek']} new' : null,
                  onTap: () => context.go('/supply/candidates?status=AVAILABLE'),
                ),
                const SizedBox(width: 12),
                _StatCard(icon: AppIcons.agencies, tone: Tone.warning, value: _n(h['stats']['partnerAgencies']), label: 'Receiving agencies', onTap: () => context.go('/supply/agencies')),
              ],
            ),
            const SizedBox(height: 24),
            const SectionHeader('Quick actions'),
            Row(
              children: [
                _QuickAction(icon: AppIcons.addUser, label: 'Add CV', tone: Tone.brand, onTap: () => context.push('/supply/candidates/new')),
                const SizedBox(width: 10),
                _QuickAction(icon: AppIcons.send, label: 'Submit CV', tone: Tone.success, onTap: () => context.push('/supply/submit')),
                const SizedBox(width: 10),
                _QuickAction(icon: AppIcons.agencies, label: 'Agencies', tone: Tone.warning, onTap: () => context.go('/supply/agencies')),
                const SizedBox(width: 10),
                _QuickAction(icon: AppIcons.submissions, label: 'Tracking', tone: Tone.info, onTap: () => context.go('/supply/submissions')),
              ],
            ),
            const SizedBox(height: 12),
            AppCard(
              onTap: () => context.push('/supply/employments'),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  const IconBadge(AppIcons.userTick, tone: Tone.success, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Hired employees', style: AppText.labelLarge),
                        Text('Post-hiring procedures and arrival', style: AppText.bodySmall.copyWith(color: AppColors.textSecondary), maxLines: 1, overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                  const Icon(AppIcons.chevronRight, size: 18, color: AppColors.textTertiary),
                ],
              ),
            ),
            const SizedBox(height: 24),
            SectionHeader('Exclusive reservations', action: (h['reservations'] as List).isEmpty ? null : 'See all', onAction: () => context.go('/supply/submissions?status=RESERVED')),
            if ((h['reservations'] as List).isEmpty)
              AppCard(
                child: Row(
                  children: [
                    const IconBadge(AppIcons.timer, tone: Tone.neutral, size: 36),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'No CVs are reserved right now. When a receiving agency reserves one, the 72-hour countdown shows here.',
                        style: AppText.bodySmall.copyWith(color: AppColors.textSecondary),
                      ),
                    ),
                  ],
                ),
              )
            else
              for (final r in h['reservations'] as List) ...[
                ReservationTile(
                  r: Map<String, dynamic>.from(r as Map),
                  otherAgency: '${r['submission']['demandAgency']['name']}',
                  onTap: () => context.push('/supply/submissions/${r['submission']['id']}'),
                ),
                const SizedBox(height: 10),
              ],
            const SizedBox(height: 14),
            const SectionHeader('Latest updates'),
            ActivityList(items: h['latestUpdates'] as List),
          ],
        ],
      ),
    );
  }
}

class _SupplyHero extends StatelessWidget {
  const _SupplyHero({required this.summary});
  final Map<String, dynamic> summary;

  @override
  Widget build(BuildContext context) {
    final by = Map<String, dynamic>.from(summary['byStatus'] as Map);
    final reserved = _n(by['RESERVED']);
    final selected = _n(by['SELECTED']);
    final hired = _n(by['HIRED']);
    final active = _n(by['AVAILABLE']) + reserved + selected + hired;
    final progress = active == 0 ? 0.0 : (selected + hired) / active;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: AppColors.brandBorder),
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFE9ECFE), Color(0xFFF6F7FF)]),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: AppColors.brandBorder),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(color: reserved > 0 ? AppColors.success : AppColors.textTertiary, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 6),
                      Text(reserved > 0 ? '$reserved RESERVATION${reserved == 1 ? '' : 'S'} LIVE' : 'NO LIVE RESERVATIONS', style: AppText.overline.copyWith(color: AppColors.ink, letterSpacing: 0.6)),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Text('ACTIVE CV SUBMISSIONS', style: AppText.overline.copyWith(color: AppColors.textSecondary)),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Text(fmtNumber(active), style: AppText.numXL.copyWith(fontSize: 36)),
                    const Spacer(),
                    AppButton(label: 'Submit CV', icon: AppIcons.send, kind: ButtonKind.secondary, small: true, expand: false, onPressed: () => context.push('/supply/submit')),
                  ],
                ),
                const SizedBox(height: 12),
                Semantics(
                  label: '${selected + hired} of $active selected or hired',
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(value: progress, minHeight: 6, backgroundColor: Colors.white, color: AppColors.primary),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text('${selected + hired} of $active selected or hired', style: AppText.bodySmall.copyWith(color: AppColors.textSecondary)),
                    const Spacer(),
                    Text('$reserved reserved', style: AppText.bodySmall.copyWith(color: AppColors.textSecondary)),
                  ],
                ),
              ],
            ),
          ),
          Container(height: 1, color: AppColors.brandBorder),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            child: Row(children: [_Metric('RESERVED', reserved), _metricDivider(), _Metric('SELECTED', selected), _metricDivider(), _Metric('HIRED', hired)]),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────────── Receiving agency home ─────────────────────────────

class DemandHomeScreen extends ConsumerWidget {
  const DemandHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider).user;
    if (user == null) return const SizedBox.shrink();
    final home = ref.watch(homeProvider);
    final recent = ref.watch(recentIncomingProvider);
    Future<void> refresh() async {
      ref.invalidate(homeProvider);
      ref.invalidate(recentIncomingProvider);
      await ref.read(homeProvider.future);
    }

    final h = home.value;
    return Scaffold(
      body: _HomeBody(
        onRefresh: refresh,
        children: [
          HomeHeader(unread: _n(h?['unreadNotifications']), onSearch: () => context.go('/demand/incoming?focus=search')),
          const SizedBox(height: 20),
          AppCard(
            child: Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF7385F6), AppColors.primary]),
                  ),
                  child: Text(initials(user.agency.name), style: AppText.h4.copyWith(color: Colors.white)),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(user.agency.name, style: AppText.h4, overflow: TextOverflow.ellipsis),
                          ),
                          const SizedBox(width: 6),
                          const Icon(AppIcons.verify, size: 18, color: AppColors.primary, semanticLabel: 'Verified agency'),
                        ],
                      ),
                      Text([user.agency.typeLabel, if (user.agency.location.isNotEmpty) user.agency.location].join(' · '), style: AppText.bodySmall.copyWith(color: AppColors.textSecondary)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (home.hasError && h == null)
            ErrorState(error: home.error!, onRetry: refresh)
          else if (h == null)
            const _HomeLoading()
          else ...[
            _DemandHero(stats: Map<String, dynamic>.from(h['stats'] as Map)),
            const SizedBox(height: 24),
            const SectionHeader('Quick access'),
            Row(
              children: [
                _QuickAction(icon: AppIcons.incoming, label: 'Incoming', tone: Tone.brand, onTap: () => context.go('/demand/incoming?status=AVAILABLE')),
                const SizedBox(width: 10),
                _QuickAction(icon: AppIcons.timer, label: 'Reserved', tone: Tone.warning, onTap: () => context.go('/demand/incoming?status=RESERVED')),
                const SizedBox(width: 10),
                _QuickAction(icon: AppIcons.tickCircle, label: 'Selected', tone: Tone.success, onTap: () => context.go('/demand/hiring?status=SELECTED')),
                const SizedBox(width: 10),
                _QuickAction(icon: AppIcons.userTick, label: 'Hired', tone: Tone.info, onTap: () => context.go('/demand/hiring?status=HIRED')),
              ],
            ),
            const SizedBox(height: 24),
            SectionHeader('My reservations', action: (h['myReservations'] as List).isEmpty ? null : 'See all', onAction: () => context.go('/demand/incoming?status=RESERVED')),
            if ((h['myReservations'] as List).isEmpty)
              AppCard(
                child: Row(
                  children: [
                    const IconBadge(AppIcons.timer, tone: Tone.neutral, size: 36),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text('You have no CVs reserved. Reserve a CV to market it to your clients for 72 hours.', style: AppText.bodySmall.copyWith(color: AppColors.textSecondary)),
                    ),
                  ],
                ),
              )
            else
              for (final r in h['myReservations'] as List) ...[
                ReservationTile(
                  r: Map<String, dynamic>.from(r as Map),
                  otherAgency: '${r['submission']['supplyAgency']['name']}',
                  onTap: () => context.push('/demand/incoming/${r['submission']['id']}'),
                ),
                const SizedBox(height: 10),
              ],
            const SizedBox(height: 14),
            const SectionHeader('After hiring'),
            Row(
              children: [
                _StatCard(icon: AppIcons.airplane, tone: Tone.info, value: _n(h['stats']['awaitingArrival']), label: 'Awaiting arrival', onTap: () => context.go('/demand/hiring?arrival=AWAITING')),
                const SizedBox(width: 12),
                _StatCard(
                  icon: AppIcons.shield,
                  tone: Tone.success,
                  value: _n(h['stats']['activeGuarantees']),
                  label: 'In 90-day guarantee',
                  onTap: () => context.go('/demand/hiring?guarantee=ACTIVE'),
                ),
              ],
            ),
            const SizedBox(height: 24),
            SectionHeader('Recent submissions', action: 'See all', onAction: () => context.go('/demand/incoming')),
            recent.when(
              loading: () => const SkeletonCard(height: 120),
              error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(recentIncomingProvider)),
              data: (d) {
                final rows = d['data'] as List;
                if (rows.isEmpty) {
                  return AppCard(
                    child: Text('No CVs have been sent to your agency yet.', style: AppText.body.copyWith(color: AppColors.textSecondary)),
                  );
                }
                return AppCard(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Column(
                    children: [
                      for (var i = 0; i < rows.length; i++) ...[if (i > 0) const Divider(), _IncomingRow(s: Map<String, dynamic>.from(rows[i] as Map))],
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 24),
            const SectionHeader('Latest updates'),
            ActivityList(items: h['latestUpdates'] as List, showAgency: false),
          ],
        ],
      ),
    );
  }
}

class _DemandHero extends StatelessWidget {
  const _DemandHero({required this.stats});
  final Map<String, dynamic> stats;
  @override
  Widget build(BuildContext context) {
    final available = _n(stats['newCvs']);
    final reserved = _n(stats['reserved']);
    final selected = _n(stats['selected']);
    final hired = _n(stats['hired']);
    final total = available + reserved + selected + hired;
    final decided = selected + hired;
    return Column(
      children: [
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.xl),
            gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF7487F6), Color(0xFF4A5EE8)]),
            boxShadow: AppShadows.primaryGlow,
          ),
          child: Stack(
            children: [
              Positioned(
                right: -40,
                top: -40,
                child: Container(
                  width: 150,
                  height: 150,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.08)),
                ),
              ),
              Positioned(
                right: -30,
                bottom: -50,
                child: Container(
                  width: 110,
                  height: 110,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.08)),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Active CVs', style: AppText.body.copyWith(color: Colors.white.withValues(alpha: 0.85))),
                    const SizedBox(height: 8),
                    Text(fmtNumber(total), style: AppText.numXL.copyWith(color: Colors.white, fontSize: 36)),
                    const SizedBox(height: 14),
                    Semantics(
                      label: '$decided of $total decided',
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(value: total == 0 ? 0 : decided / total, minHeight: 6, color: Colors.white, backgroundColor: Colors.white.withValues(alpha: 0.25)),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text('$available waiting · $reserved in marketing · $decided decided', style: AppText.bodySmall.copyWith(color: Colors.white.withValues(alpha: 0.9))),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              _Metric('Waiting', available, dot: AppColors.primary),
              _metricDivider(gap: 8),
              _Metric('Reserved', reserved, dot: AppColors.warning),
              _metricDivider(gap: 8),
              _Metric('Selected', selected, dot: AppColors.success),
              _metricDivider(gap: 8),
              _Metric('Hired', hired, dot: AppColors.info),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text('Reserved = in 72-hour marketing. CVs that went back to the supply agency aren’t counted.', style: AppText.bodySmall.copyWith(color: AppColors.textTertiary)),
      ],
    );
  }
}

Tone submissionTone(String s) => switch (s) {
  'AVAILABLE' => Tone.brand,
  'RESERVED' => Tone.warning,
  'SELECTED' => Tone.success,
  'HIRED' => Tone.info,
  'REJECTED' => Tone.error,
  _ => Tone.neutral,
};

String submissionLabel(String s) => switch (s) {
  'AVAILABLE' => 'Waiting',
  'RESERVED' => 'Reserved',
  'SELECTED' => 'Selected',
  'HIRED' => 'Hired',
  'REJECTED' => 'Rejected',
  'EXPIRED' => 'Expired',
  'RELEASED' => 'Released',
  _ => humanize(s),
};

class _IncomingRow extends StatelessWidget {
  const _IncomingRow({required this.s});
  final Map<String, dynamic> s;
  @override
  Widget build(BuildContext context) {
    final c = Map<String, dynamic>.from(s['candidate'] as Map);
    return InkWell(
      onTap: () => context.push('/demand/incoming/${s['id']}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            InitialsAvatar('${c['fullName']}', size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${c['fullName']}', style: AppText.labelLarge, overflow: TextOverflow.ellipsis),
                  Text(
                    '${c['professionTitle'] ?? ''} · ${s['supplyAgency']['name']}',
                    style: AppText.bodySmall.copyWith(color: AppColors.textSecondary),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            StatusChip(s['status'] == 'AVAILABLE' ? 'Available' : submissionLabel('${s['status']}'), tone: submissionTone('${s['status']}')),
          ],
        ),
      ),
    );
  }
}
