import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../ui/icons.dart';
import 'theme.dart';

class TabSpec {
  const TabSpec(this.label, this.icon, this.activeIcon);
  final String label;
  final IconData icon;
  final IconData activeIcon;
}

const supplyTabs = [
  TabSpec('Home', AppIcons.home, AppIconsBold.home),
  TabSpec('Candidates', AppIcons.candidates, AppIconsBold.candidates),
  TabSpec('Agencies', AppIcons.agencies, AppIconsBold.agencies),
  TabSpec('Submissions', AppIcons.submissions, AppIconsBold.submissions),
  TabSpec('Profile', AppIcons.profile, AppIconsBold.profile),
];

const demandTabs = [
  TabSpec('Home', AppIcons.home, AppIconsBold.home),
  TabSpec('Incoming', AppIcons.incoming, AppIconsBold.incoming),
  TabSpec('Hiring', AppIcons.hiring, AppIconsBold.hiring),
  TabSpec('Profile', AppIcons.profile, AppIconsBold.profile),
];

class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell, required this.tabs});
  final StatefulNavigationShell shell;
  final List<TabSpec> tabs;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: shell,
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xxxl)),
          boxShadow: AppShadows.nav,
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 10, 8, 6),
            child: Row(
              children: [
                for (var i = 0; i < tabs.length; i++)
                  Expanded(
                    child: _NavItem(
                      tab: tabs[i],
                      active: shell.currentIndex == i,
                      // Tapping the open tab again takes it back to its first screen.
                      onTap: () => shell.goBranch(i, initialLocation: i == shell.currentIndex),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({required this.tab, required this.active, required this.onTap});
  final TabSpec tab;
  final bool active;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final color = active ? AppColors.primary : AppColors.textSecondary;
    return Semantics(
      selected: active,
      button: true,
      label: tab.label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(active ? tab.activeIcon : tab.icon, color: color, size: 24),
              const SizedBox(height: 4),
              Text(
                tab.label,
                style: (active ? AppText.labelSmall : AppText.bodySmall).copyWith(color: color, fontSize: 11.5),
                maxLines: 1,
                overflow: TextOverflow.fade,
                softWrap: false,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
