import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/session.dart';
import '../../ui/icons.dart';
import '../../ui/widgets.dart';
import '../notifications/notification_screens.dart' show unreadCountProvider;

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    final ok = await confirmDialog(context, title: 'Log out?', message: 'You’ll need your email or username and password to log in again.', confirmLabel: 'Log Out', danger: true);
    if (ok) await ref.read(sessionProvider.notifier).logout();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider).user;
    if (user == null) return const SizedBox.shrink();
    final unread = ref.watch(unreadCountProvider).value ?? 0;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () => ref.read(sessionProvider.notifier).reloadUser(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('My Profile', style: AppText.h2),
                        Text('Your account and agency', style: AppText.body.copyWith(color: AppColors.textSecondary)),
                      ],
                    ),
                  ),
                  SquareIconButton(icon: AppIcons.bell, tooltip: 'Notifications', dot: unread > 0, onTap: () => context.push('/notifications')),
                ],
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadius.xl),
                  border: Border.all(color: AppColors.brandBorder),
                  gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFE9ECFE), Color(0xFFF6F7FF)]),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        InitialsAvatar(user.fullName, size: 64),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(user.fullName, style: AppText.h3),
                              const SizedBox(height: 6),
                              const StatusChip('Agency Employee', tone: Tone.brand),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Divider(color: AppColors.brandBorder),
                    ),
                    _InfoLine(icon: AppIcons.mail, text: user.email),
                    const SizedBox(height: 8),
                    _InfoLine(icon: AppIcons.building, text: user.agency.name),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              const SectionHeader('Your agency'),
              AppCard(
                onTap: () => context.push('/profile/agency'),
                child: Row(
                  children: [
                    InitialsAvatar(user.agency.name, size: 52, square: true),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(user.agency.name, style: AppText.h4),
                          const SizedBox(height: 4),
                          StatusChip(user.agency.typeLabel, tone: Tone.neutral),
                          if (user.agency.location.isNotEmpty) ...[const SizedBox(height: 4), _InfoLine(icon: AppIcons.location, text: user.agency.location, small: true)],
                        ],
                      ),
                    ),
                    const Icon(AppIcons.chevronRight, size: 18, color: AppColors.textTertiary),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              const SectionHeader('Account'),
              AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Column(
                  children: [
                    _MenuRow(icon: AppIcons.profile, label: 'Personal Information', onTap: () => context.push('/profile/personal')),
                    const Divider(),
                    _MenuRow(icon: AppIcons.building, label: 'Agency Information', onTap: () => context.push('/profile/agency')),
                    const Divider(),
                    _MenuRow(icon: AppIcons.bell, label: 'Notification Settings', onTap: () => context.push('/notifications/preferences')),
                    const Divider(),
                    _MenuRow(icon: AppIcons.lock, label: 'Change Password', onTap: () => context.push('/profile/password')),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: _MenuRow(icon: AppIcons.logout, label: 'Log Out', danger: true, onTap: () => _logout(context, ref)),
              ),
              const SizedBox(height: 20),
              Center(
                child: Text('MyCV · Version 1.0.0', style: AppText.caption.copyWith(color: AppColors.textTertiary)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.icon, required this.text, this.small = false});
  final IconData icon;
  final String text;
  final bool small;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: small ? 15 : 18, color: AppColors.textSecondary),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          text,
          style: (small ? AppText.bodySmall : AppText.body).copyWith(color: AppColors.textSecondary),
          overflow: TextOverflow.ellipsis,
        ),
      ),
    ],
  );
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.icon, required this.label, required this.onTap, this.danger = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(AppRadius.md),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
      child: Row(
        children: [
          IconBadge(icon, tone: danger ? Tone.error : Tone.brand, size: 38),
          const SizedBox(width: 14),
          Expanded(
            child: Text(label, style: AppText.labelLarge.copyWith(color: danger ? AppColors.errorFg : AppColors.ink)),
          ),
          if (!danger) const Icon(AppIcons.chevronRight, size: 18, color: AppColors.textTertiary),
        ],
      ),
    ),
  );
}

/// Label/value rows inside a card (read-only details).
class DetailCard extends StatelessWidget {
  const DetailCard({super.key, required this.rows, this.title});
  final String? title;
  final List<(String, String?)> rows;
  @override
  Widget build(BuildContext context) => AppCard(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 4),
            child: Text(title!, style: AppText.h4),
          ),
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const Divider(),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 130,
                  child: Text(rows[i].$1, style: AppText.body.copyWith(color: AppColors.textSecondary)),
                ),
                Expanded(
                  child: Text((rows[i].$2 ?? '').isEmpty ? '—' : rows[i].$2!, style: AppText.labelLarge, textAlign: TextAlign.end),
                ),
              ],
            ),
          ),
        ],
      ],
    ),
  );
}

class PersonalInfoScreen extends ConsumerWidget {
  const PersonalInfoScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final u = ref.watch(sessionProvider).user;
    if (u == null) return const SizedBox.shrink();
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const PageTopBar(title: 'Personal Information'),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                children: [
                  Center(child: InitialsAvatar(u.fullName, size: 84)),
                  const SizedBox(height: 20),
                  DetailCard(rows: [('Full name', u.fullName), ('Email', u.email), ('Username', u.username), ('Phone', u.phone), ('Role', 'Agency employee')]),
                  const SizedBox(height: 16),
                  _Note('Your details are managed by your agency. To change your name, phone or username, ask your agency administrator. The email can’t be changed.'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AgencyInfoScreen extends ConsumerWidget {
  const AgencyInfoScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(sessionProvider).user?.agency;
    if (a == null) return const SizedBox.shrink();
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const PageTopBar(title: 'Agency Information'),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                children: [
                  Center(child: InitialsAvatar(a.name, size: 84, square: true)),
                  const SizedBox(height: 12),
                  Center(
                    child: Text(a.name, style: AppText.h3, textAlign: TextAlign.center),
                  ),
                  const SizedBox(height: 6),
                  Center(child: StatusChip(a.typeLabel, tone: a.type == AgencyType.supply ? Tone.brand : Tone.info)),
                  const SizedBox(height: 20),
                  DetailCard(rows: [('Reference', a.reference), ('Type', a.typeLabel), ('Country', a.country), ('City', a.city)]),
                  const SizedBox(height: 16),
                  _Note('Agency details are kept up to date by the MyCV team. Contact them if anything here is wrong.'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: AppColors.infoBg, borderRadius: BorderRadius.circular(AppRadius.md)),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(AppIcons.info, size: 18, color: AppColors.infoFg),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text, style: AppText.bodySmall.copyWith(color: AppColors.infoFg)),
        ),
      ],
    ),
  );
}
