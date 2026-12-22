import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/session.dart';
import '../features/agencies/agency_screens.dart';
import '../features/auth/auth_screens.dart';
import '../features/candidates/candidate_detail.dart';
import '../features/candidates/candidate_form.dart';
import '../features/candidates/candidates_screen.dart';
import '../features/employments/employment_screens.dart';
import '../features/files/file_viewer.dart';
import '../features/hiring/hiring_screens.dart';
import '../features/home/home_screens.dart';
import '../features/incoming/incoming_screens.dart';
import '../features/notifications/notification_screens.dart';
import '../features/profile/profile_screens.dart';
import '../features/submissions/submission_screens.dart';
import '../features/submissions/submit_flow.dart';
import 'shell.dart';

const _authPaths = ['/login', '/forgot-password', '/verify-code', '/reset-password', '/password-updated'];

final routerProvider = Provider<GoRouter>((ref) {
  // GoRouter re-runs redirect whenever the session changes.
  final refresh = ValueNotifier<int>(0);
  ref.listen(sessionProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: refresh,
    redirect: (context, state) {
      final s = ref.read(sessionProvider);
      final path = state.matchedLocation;
      switch (s.status) {
        case SessionStatus.restoring:
          return path == '/splash' ? null : '/splash';
        case SessionStatus.signedOut:
          return _authPaths.contains(path) ? null : '/login';
        case SessionStatus.mustChangePassword:
          return path == '/set-password' ? null : '/set-password';
        case SessionStatus.signedIn:
          final side = s.user!.isSupply ? '/supply' : '/demand';
          final wrongSide = path.startsWith(s.user!.isSupply ? '/demand' : '/supply');
          if (path == '/splash' || path == '/set-password' || _authPaths.contains(path) || wrongSide || path == '/') return '$side/home';
          return null;
      }
    },
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/forgot-password', builder: (_, _) => const ForgotPasswordScreen()),
      GoRoute(
        path: '/verify-code',
        builder: (_, st) {
          final extra = (st.extra as Map?) ?? const {};
          return VerifyCodeScreen(email: '${extra['email'] ?? ''}', resendAfter: (extra['resendAfter'] as num?)?.toInt() ?? 60);
        },
      ),
      GoRoute(
        path: '/reset-password',
        builder: (_, st) => NewPasswordScreen(mode: PasswordMode.reset, resetToken: st.extra as String?),
      ),
      GoRoute(path: '/password-updated', builder: (_, _) => const PasswordUpdatedScreen()),
      GoRoute(
        path: '/set-password',
        builder: (_, _) => const NewPasswordScreen(mode: PasswordMode.firstLogin),
      ),

      // Supply agency: Home · Candidates · Agencies · Submissions · Profile
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => AppShell(shell: shell, tabs: supplyTabs),
        branches: [
          _branch('/supply/home', (_) => const SupplyHomeScreen()),
          _branch('/supply/candidates', (st) => CandidatesScreen(initialStatus: st.uri.queryParameters['status'], focusSearch: st.uri.queryParameters['focus'] == 'search')),
          _branch('/supply/agencies', (_) => const AgenciesScreen()),
          _branch('/supply/submissions', (st) => SubmissionsScreen(initialStatus: st.uri.queryParameters['status'])),
          _branch('/supply/profile', (_) => const ProfileScreen()),
        ],
      ),
      // Receiving agency: Home · Incoming · Hiring · Profile
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => AppShell(shell: shell, tabs: demandTabs),
        branches: [
          _branch('/demand/home', (_) => const DemandHomeScreen()),
          _branch('/demand/incoming', (st) => IncomingScreen(initialStatus: st.uri.queryParameters['status'], focusSearch: st.uri.queryParameters['focus'] == 'search')),
          _branch('/demand/hiring', (st) {
            final q = st.uri.queryParameters;
            final filter = q['arrival'] ?? q['guarantee'];
            final employees = q['status'] == 'HIRED' || filter != null;
            return HiringScreen(view: q.isEmpty ? null : (employees ? HiringView.employees : HiringView.selected), filter: filter);
          }),
          _branch('/demand/profile', (_) => const ProfileScreen()),
        ],
      ),

      // Detail screens open above the tabs.
      GoRoute(path: '/supply/candidates/new', builder: (_, _) => const CandidateFormScreen()),
      GoRoute(
        path: '/supply/candidates/:id',
        builder: (_, st) => CandidateDetailScreen(id: _id(st)),
      ),
      GoRoute(
        path: '/supply/candidates/:id/edit',
        builder: (_, st) => CandidateFormScreen(id: _id(st)),
      ),
      GoRoute(
        path: '/supply/agencies/:id',
        builder: (_, st) => AgencyDetailScreen(id: _id(st)),
      ),
      GoRoute(
        path: '/supply/agencies/:id/submissions',
        builder: (_, st) => AgencySubmissionsScreen(agencyId: _id(st), name: st.uri.queryParameters['name']),
      ),
      GoRoute(
        path: '/supply/submit',
        builder: (_, st) => SubmitFlowScreen(agencyId: int.tryParse(st.uri.queryParameters['agencyId'] ?? ''), candidateId: int.tryParse(st.uri.queryParameters['candidateId'] ?? '')),
      ),
      GoRoute(
        path: '/supply/submissions/:id',
        builder: (_, st) => SubmissionDetailScreen(id: _id(st)),
      ),
      GoRoute(
        path: '/supply/submissions/:id/timeline',
        builder: (_, st) => SubmissionTimelineScreen(id: _id(st)),
      ),
      GoRoute(
        path: '/file',
        builder: (_, st) => FileViewerScreen(file: st.extra as FileRef),
      ),
      // Receiving agency: one CV, its decision and hiring records.
      GoRoute(
        path: '/demand/incoming/:id',
        builder: (_, st) => IncomingDetailScreen(id: _id(st)),
      ),
      GoRoute(
        path: '/demand/incoming/:id/timeline',
        builder: (_, st) => IncomingTimelineScreen(id: _id(st)),
      ),
      GoRoute(
        path: '/demand/incoming/:id/decision',
        builder: (_, st) => DecisionScreen(id: _id(st), select: st.uri.queryParameters['type'] != 'reject'),
      ),
      GoRoute(
        path: '/demand/incoming/:id/release',
        builder: (_, st) => ReleaseScreen(id: _id(st)),
      ),
      GoRoute(
        path: '/demand/incoming/:id/sponsor',
        builder: (_, st) => SponsorFormScreen(id: _id(st)),
      ),
      GoRoute(
        path: '/demand/incoming/:id/contract',
        builder: (_, st) => ContractFormScreen(id: _id(st)),
      ),
      // Employee file (both sides).
      GoRoute(
        path: '/supply/employments',
        builder: (_, st) => EmploymentsScreen(filter: st.uri.queryParameters['filter']),
      ),
      for (final side in const ['supply', 'demand']) ...[
        GoRoute(
          path: '/$side/employments/:id',
          builder: (_, st) => EmploymentScreen(id: _id(st)),
        ),
        GoRoute(
          path: '/$side/employments/:id/timeline',
          builder: (_, st) => EmploymentTimelineScreen(id: _id(st)),
        ),
        GoRoute(
          path: '/$side/employments/:id/procedures/:type',
          builder: (_, st) => ProcedureScreen(id: _id(st), type: (st.pathParameters['type'] ?? '').toUpperCase()),
        ),
      ],
      GoRoute(
        path: '/demand/employments/:id/arrival',
        builder: (_, st) => ArrivalScreen(id: _id(st)),
      ),
      GoRoute(
        path: '/demand/employments/:id/follow-up',
        builder: (_, st) => FollowUpScreen(id: _id(st)),
      ),
      GoRoute(
        path: '/demand/employments/:id/return',
        builder: (_, st) => ReturnScreen(id: _id(st)),
      ),
      GoRoute(path: '/notifications', builder: (_, _) => const NotificationsScreen()),
      GoRoute(path: '/notifications/preferences', builder: (_, _) => const NotificationPreferencesScreen()),
      GoRoute(path: '/profile/personal', builder: (_, _) => const PersonalInfoScreen()),
      GoRoute(path: '/profile/agency', builder: (_, _) => const AgencyInfoScreen()),
      GoRoute(
        path: '/profile/password',
        builder: (_, _) => const NewPasswordScreen(mode: PasswordMode.change),
      ),
    ],
  );
});

StatefulShellBranch _branch(String path, Widget Function(GoRouterState) screen) => StatefulShellBranch(
  routes: [GoRoute(path: path, builder: (_, st) => screen(st))],
);

int _id(GoRouterState st) => int.tryParse(st.pathParameters['id'] ?? '') ?? 0;
