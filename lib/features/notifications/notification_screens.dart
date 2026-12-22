import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/session.dart';
import '../../ui/icons.dart';
import '../../ui/widgets.dart';
import '../home/home_screens.dart' show homeProvider;

enum NotifFilter { all, unread, read }

final unreadCountProvider = FutureProvider.autoDispose<int>((ref) async {
  final r = await ref.read(apiProvider).get<Map<String, dynamic>>('/notifications/unread-count');
  return (r['count'] as num).toInt();
});

(IconData, Tone) notificationVisual(String type) => switch (type) {
  'RESERVATION_EXPIRING' || 'CANDIDATE_RESERVED' || 'RESERVATION_STARTED' => (AppIcons.timer, Tone.warning),
  'RESERVATION_EXPIRED' || 'RESERVATION_RELEASED' => (AppIcons.clock, Tone.neutral),
  'CANDIDATE_SELECTED' || 'HIRING_CONFIRMED' || 'ARRIVAL_CONFIRMED' || 'GUARANTEE_COMPLETED' => (AppIcons.tickCircle, Tone.success),
  'CANDIDATE_REJECTED' || 'GUARANTEE_RETURNED' || 'ARRIVAL_NOT_ARRIVED' => (AppIcons.closeCircle, Tone.error),
  'NEW_CV_SUBMISSION' || 'CV_SUBMITTED' => (AppIcons.send, Tone.brand),
  'CANDIDATE_UPDATED' || 'CV_UPDATED' => (AppIcons.refresh, Tone.info),
  _ => (AppIcons.info, Tone.info),
};

/// Where a notification leads, from the ids it carries.
String? notificationTarget(Map data, AppUser user) {
  final emp = data['employmentId'];
  final sub = data['submissionId'];
  final cand = data['candidateId'];
  final side = user.isSupply ? 'supply' : 'demand';
  if (emp != null) return '/$side/employments/$emp';
  if (sub != null) return user.isSupply ? '/supply/submissions/$sub' : '/demand/incoming/$sub';
  if (cand != null && user.isSupply) return '/supply/candidates/$cand';
  return null;
}

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});
  @override
  ConsumerState<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  NotifFilter _filter = NotifFilter.all;
  final List<Map<String, dynamic>> _items = [];
  int _page = 0;
  int _totalPages = 1;
  bool _loading = false;
  Object? _error;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _load(reset: true);
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 300) _load();
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool reset = false}) async {
    if (_loading || (!reset && _page >= _totalPages)) return;
    setState(() {
      _loading = true;
      _error = null;
      if (reset) {
        _items.clear();
        _page = 0;
        _totalPages = 1;
      }
    });
    try {
      final r = await ref
          .read(apiProvider)
          .get<Map<String, dynamic>>(
            '/notifications',
            query: {'page': _page + 1, 'pageSize': 20, if (_filter == NotifFilter.unread) 'unread': 'true', if (_filter == NotifFilter.read) 'read': 'true'},
          );
      setState(() {
        _items.addAll((r['data'] as List).map((e) => Map<String, dynamic>.from(e as Map)));
        _page = (r['meta']['page'] as num).toInt();
        _totalPages = (r['meta']['totalPages'] as num).toInt();
      });
    } catch (e) {
      setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _markAll() async {
    try {
      await ref.read(apiProvider).post('/notifications/read-all');
      ref.invalidate(unreadCountProvider);
      ref.invalidate(homeProvider);
      await _load(reset: true);
      if (mounted) showToast(context, 'All notifications marked as read');
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message, error: true);
    }
  }

  Future<void> _open(Map<String, dynamic> n) async {
    if (n['readAt'] == null) {
      setState(() => n['readAt'] = DateTime.now().toIso8601String());
      ref
          .read(apiProvider)
          .post('/notifications/${n['id']}/read')
          .then((_) {
            ref.invalidate(unreadCountProvider);
            ref.invalidate(homeProvider);
          })
          .catchError((_) {});
    }
    final user = ref.read(sessionProvider).user!;
    final target = notificationTarget(n['data'] is Map ? n['data'] as Map : const {}, user);
    if (target != null && mounted) context.push(target);
  }

  @override
  Widget build(BuildContext context) {
    final unread = ref.watch(unreadCountProvider).value ?? 0;
    final groups = <String, List<Map<String, dynamic>>>{};
    for (final n in _items) {
      groups.putIfAbsent(dayBucket(n['createdAt']), () => []).add(n);
    }
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            PageTopBar(
              title: 'Notifications',
              subtitle: 'Stay updated on recruitment activity',
              trailing: SquareIconButton(icon: AppIcons.filter, tooltip: 'Notification settings', onTap: () => context.push('/notifications/preferences')),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Column(
                children: [
                  Row(
                    children: [
                      StatusChip(unread == 0 ? 'All caught up' : '$unread unread', tone: unread == 0 ? Tone.success : Tone.brand),
                      const Spacer(),
                      if (unread > 0) TextLink('Mark all as read', icon: AppIcons.tickCircle, onTap: _markAll),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _Segmented(
                    value: _filter,
                    onChanged: (f) {
                      setState(() => _filter = f);
                      _load(reset: true);
                    },
                  ),
                ],
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () async {
                  ref.invalidate(unreadCountProvider);
                  await _load(reset: true);
                },
                child: _buildList(groups),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildList(Map<String, List<Map<String, dynamic>>> groups) {
    if (_error != null && _items.isEmpty) {
      return ListView(
        children: [ErrorState(error: _error!, onRetry: () => _load(reset: true))],
      );
    }
    if (_items.isEmpty && _loading) {
      return ListView(padding: const EdgeInsets.symmetric(horizontal: 20), children: const [SkeletonCard(), SizedBox(height: 10), SkeletonCard(), SizedBox(height: 10), SkeletonCard()]);
    }
    if (_items.isEmpty) {
      return ListView(
        children: [
          EmptyState(
            icon: AppIcons.bell,
            title: switch (_filter) {
              NotifFilter.unread => 'No unread notifications',
              NotifFilter.read => 'Nothing read yet',
              _ => 'No notifications yet',
            },
            message: 'Updates about CVs, reservations, hiring and procedures show up here.',
          ),
        ],
      );
    }
    return ListView(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
      children: [
        for (final bucket in const ['Today', 'Yesterday', 'Earlier'])
          if (groups[bucket] != null) ...[
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 10),
              child: Text(bucket.toUpperCase(), style: AppText.overline.copyWith(color: AppColors.textSecondary)),
            ),
            for (final n in groups[bucket]!) ...[_NotificationCard(n: n, onTap: () => _open(n)), const SizedBox(height: 10)],
          ],
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          ),
      ],
    );
  }
}

class _Segmented extends StatelessWidget {
  const _Segmented({required this.value, required this.onChanged});
  final NotifFilter value;
  final ValueChanged<NotifFilter> onChanged;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(color: AppColors.muted, borderRadius: BorderRadius.circular(AppRadius.md)),
    child: Row(
      children: [
        for (final f in NotifFilter.values)
          Expanded(
            child: Semantics(
              selected: f == value,
              button: true,
              child: GestureDetector(
                onTap: () => onChanged(f),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(color: f == value ? Colors.white : Colors.transparent, borderRadius: BorderRadius.circular(9), boxShadow: f == value ? AppShadows.xs : null),
                  alignment: Alignment.center,
                  child: Text(humanize(f.name), style: AppText.label.copyWith(color: f == value ? AppColors.ink : AppColors.textSecondary)),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({required this.n, required this.onTap});
  final Map<String, dynamic> n;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final unread = n['readAt'] == null;
    final (icon, tone) = notificationVisual('${n['type']}');
    return Semantics(
      label: '${unread ? 'Unread. ' : ''}${n['title']}. ${n['body'] ?? ''}',
      button: true,
      excludeSemantics: true,
      child: AppCard(
        onTap: onTap,
        color: unread ? const Color(0xFFF6F7FF) : Colors.white,
        borderColor: unread ? AppColors.brandBorder : AppColors.borderSubtle,
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: toneColors(tone).$2, shape: BoxShape.circle),
              child: Icon(icon, size: 20, color: toneColors(tone).$1),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: Text('${n['title']}', style: AppText.labelLarge.copyWith(fontSize: 15))),
                      const SizedBox(width: 8),
                      Text(
                        dayBucket(n['createdAt']) == 'Earlier' ? fmtDate(n['createdAt']) : fmtTime(n['createdAt']),
                        style: AppText.labelSmall.copyWith(color: unread ? AppColors.primaryDark : AppColors.textTertiary),
                      ),
                      if (unread) ...[
                        const SizedBox(width: 6),
                        Container(
                          margin: const EdgeInsets.only(top: 4),
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  if (n['body'] != null) Text('${n['body']}', style: AppText.body.copyWith(color: AppColors.textSecondary)),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(left: 6, top: 24),
              child: Icon(AppIcons.chevronRight, size: 16, color: AppColors.textTertiary),
            ),
          ],
        ),
      ),
    );
  }
}

// ───────────────────────────── Preferences ─────────────────────────────

const _categoryText = <String, (String, String)>{
  'NEW_CV_SUBMISSIONS': ('New CV submissions', 'When a supply agency sends CVs to your agency.'),
  'CANDIDATE_STATUS': ('Candidate status', 'Selected, rejected, or back with you after a reservation.'),
  'RESERVATION_ALERTS': ('Reservation alerts', 'When a CV is reserved and before the 72 hours end.'),
  'HIRING_CONTRACT': ('Hiring & contract', 'Sponsor, contract and hiring confirmation.'),
  'EMPLOYEE_PROCEDURE': ('Post-hiring procedures', 'Fingerprint, medical and other procedure updates.'),
  'VISA_DOCUMENT': ('Visa & documents', 'Visa, work permit and flight ticket updates.'),
  'ARRIVAL_GUARANTEE': ('Arrival & guarantee', 'Arrival confirmation and the 90-day guarantee.'),
};

/// Categories that never reach this agency type are hidden (a supply agency never receives CVs).
const _onlyFor = {'NEW_CV_SUBMISSIONS': AgencyType.demand};

final notificationPrefsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final type = ref.read(sessionProvider).user?.agency.type;
  final r = await ref.read(apiProvider).get<Map<String, dynamic>>('/notifications/preferences');
  return (r['data'] as List).map((e) => Map<String, dynamic>.from(e as Map)).where((p) => _onlyFor[p['category']] == null || _onlyFor[p['category']] == type).toList();
});

class NotificationPreferencesScreen extends ConsumerStatefulWidget {
  const NotificationPreferencesScreen({super.key});
  @override
  ConsumerState<NotificationPreferencesScreen> createState() => _NotificationPreferencesScreenState();
}

class _NotificationPreferencesScreenState extends ConsumerState<NotificationPreferencesScreen> {
  /// Optimistic: the switch moves at once and goes back if saving fails.
  Future<void> toggle(Map<String, dynamic> p, bool on) async {
    final old = p['enabled'];
    setState(() => p['enabled'] = on);
    try {
      await ref.read(apiProvider).put('/notifications/preferences', {
        'preferences': [
          {'category': p['category'], 'enabled': on},
        ],
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => p['enabled'] = old);
      showToast(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(notificationPrefsProvider);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const PageTopBar(title: 'Notification Settings'),
            Expanded(
              child: prefs.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(notificationPrefsProvider)),
                data: (list) => ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                  children: [
                    Text('Choose what you hear about. Status and reservation alerts are always on, because they need action in time.', style: AppText.body.copyWith(color: AppColors.textSecondary)),
                    const SizedBox(height: 16),
                    AppCard(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      child: Column(
                        children: [
                          for (var i = 0; i < list.length; i++) ...[if (i > 0) const Divider(), _PrefRow(p: list[i], onChanged: (on) => toggle(list[i], on))],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PrefRow extends StatelessWidget {
  const _PrefRow({required this.p, required this.onChanged});
  final Map<String, dynamic> p;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) {
    final (title, desc) = _categoryText['${p['category']}'] ?? (humanize('${p['category']}'), '');
    final locked = p['alwaysOn'] == true;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(child: Text(title, style: AppText.labelLarge)),
                    if (locked) ...[const SizedBox(width: 8), const StatusChip('Always on', tone: Tone.neutral, dot: false)],
                  ],
                ),
                const SizedBox(height: 2),
                Text(desc, style: AppText.bodySmall.copyWith(color: AppColors.textSecondary)),
              ],
            ),
          ),
          Switch.adaptive(value: p['enabled'] == true, onChanged: locked ? null : onChanged, activeTrackColor: AppColors.primary),
        ],
      ),
    );
  }
}
