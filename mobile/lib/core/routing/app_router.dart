import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../config/admin_access.dart';
import '../errors/failures.dart';
import '../../services/repository_providers.dart';
import '../../features/auth/screens/splash_lottie_screen.dart';
import '../../features/auth/screens/login_screen.dart';
import '../../features/auth/screens/register_screen.dart';
import '../../features/auth/screens/verify_email_screen.dart';
import '../../features/auth/screens/forgot_password_screen.dart';
import '../../features/admin/screens/admin_activity_logs_screen.dart';
import '../../features/admin/screens/admin_audit_logs_screen.dart';
import '../../features/admin/screens/admin_broadcast_screen.dart';
import '../../features/admin/widgets/admin_gate.dart';
import '../../features/admin/screens/admin_alerts_screen.dart';
import '../../features/admin/screens/admin_analytics_screen.dart';
import '../../features/admin/screens/admin_dashboard_screen.dart';
import '../../features/admin/screens/admin_exchanges_screen.dart';
import '../../features/admin/screens/admin_feedback_screen.dart';
import '../../features/admin/screens/admin_reports_screen.dart';
import '../../features/admin/screens/admin_sessions_screen.dart';
import '../../features/admin/screens/admin_settings_screen.dart';
import '../../features/admin/screens/admin_skills_screen.dart';
import '../../features/admin/screens/admin_users_screen.dart';
import '../../features/auth/screens/welcome_screen.dart';
import '../../features/home/screens/home_shell.dart';
import '../../features/home/screens/home_screen.dart';
import '../../features/discovery/screens/explore_screen.dart';
import '../../features/requests/screens/requests_screen.dart';
import '../../features/chat/screens/inbox_screen.dart';
import '../../features/profile/screens/profile_screen.dart';
import '../../features/profile/screens/edit_profile_screen.dart';
import '../../features/profile/screens/skills_manager_screen.dart';
import '../../features/matching/screens/matches_screen.dart';
import '../../features/matching/screens/leaderboard_screen.dart';
import '../../features/chat/screens/chat_thread_screen.dart';
import '../../features/notifications/screens/notifications_screen.dart';
import '../../features/reviews/screens/rate_screen.dart';
import '../../features/settings/screens/settings_screen.dart';
import '../../features/assistant/screens/assistant_screen.dart';
import '../../features/requests/screens/request_detail_screen.dart';
import '../../features/sessions/screens/session_entry_screen.dart';


/// Standard page transition: quick fade + subtle rise. Applied to every
/// top-level route (tabs, auth screens) for a consistent, animated feel.
CustomTransitionPage<T> _fadePage<T>(Widget child) {
  return CustomTransitionPage<T>(
    child: child,
    transitionDuration: const Duration(milliseconds: 260),
    transitionsBuilder: (context, animation, _, child) {
      final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.015), end: Offset.zero)
              .animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Detail-page transition: slide in from the right with a soft fade, so
/// drill-downs (chat thread, request detail, profiles…) read as a forward
/// push rather than a content swap.
CustomTransitionPage<T> _pushPage<T>(Widget child) {
  return CustomTransitionPage<T>(
    child: child,
    transitionDuration: const Duration(milliseconds: 300),
    reverseTransitionDuration: const Duration(milliseconds: 240),
    transitionsBuilder: (context, animation, _, child) {
      final curved = CurvedAnimation(
          parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
      return SlideTransition(
        position: Tween(begin: const Offset(0.08, 0), end: Offset.zero)
            .animate(curved),
        child: FadeTransition(
          opacity: Tween(begin: 0.4, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Nudges GoRouter to re-evaluate its redirect when auth/role state changes,
/// without rebuilding the router itself — a new GoRouter resets the whole
/// navigation stack, and userChanges() also emits on routine token refreshes.
class _RouterRefresh extends ChangeNotifier {
  void nudge() => notifyListeners();
}

/// First route after the launch gate hands over.
///
/// The animated launch screen is owned by `LaunchGate`, so the router must not
/// mount `/splash` again (that played the reveal twice). Firebase Auth already
/// knows its cached user synchronously at this point, so we can start directly
/// on the right branch and avoid a flash of the welcome screen for signed-in
/// users. The redirect below still has the final say (unverified → /verify-email,
/// admin → /admin).
String _startLocation(Ref ref) {
  final user = ref.read(authStateProvider).value;
  return user != null ? '/home' : '/welcome';
}

/// App routes. Auth state drives the redirect: signed-out → welcome/login;
/// signed-in but unverified → verify-email; admins → the admin area only
/// (web parity: admins are blocked from user pages); otherwise the shell.
final appRouterProvider = Provider<GoRouter>((ref) {
  final refresh = _RouterRefresh();
  ref.onDispose(refresh.dispose);
  // meProvider carries the role; authStateProvider carries sign-in state.
  ref.listen(authStateProvider, (_, __) => refresh.nudge());
  ref.listen(meProvider, (_, __) => refresh.nudge());

  return GoRouter(
    initialLocation: _startLocation(ref),
    refreshListenable: refresh,
    // A bad/expired deep link must land on a readable screen, not the default
    // red "no route for location" error page.
    errorBuilder: (context, state) => _RouteNotFoundScreen(
      location: state.uri.toString(),
    ),
    redirect: (context, state) async {
      final authState = ref.read(authStateProvider);
      final myRole = ref.read(myRoleProvider);
      // The Firestore `role` is the authorization source of truth. The
      // configured email is a routing hint only: on the first frame after
      // sign-in the profile stream may not have emitted a role yet, and the
      // designated admin must still go straight to /admin (never /home).
      final isDesignatedAdmin =
          AdminAccess.isDesignatedAdmin(authState.value?.email);
      final isAdmin = myRole == 'admin' ||
          myRole == 'super_admin' ||
          isDesignatedAdmin;
      final loggedIn = authState.value != null;
      final verified = authState.value?.emailVerified ?? false;
      final loc = state.matchedLocation;
      final loggingIn = loc == '/splash' ||
          loc == '/welcome' ||
          loc == '/login' ||
          loc == '/register' ||
          loc == '/forgot-password';

      // Very first frame: Firebase Auth has not emitted its cached user yet.
      // Redirecting on that guess sent signed-in users to /welcome and then
      // straight back to /home — a visible flash of the login screen on every
      // cold start. Wait for the first real value instead.
      if (authState.isLoading && !authState.hasValue) return null;

      if (!loggedIn) {
        if (loc == '/onboarding') return '/welcome';
        if (!loggingIn) return '/welcome';
        return null;
      }
      if (loc == '/onboarding') return '/welcome';
      if (!verified) {
        return loc == '/verify-email' ? null : '/verify-email';
      }
      if (loggingIn || loc == '/verify-email') {
        return isAdmin ? '/admin' : '/home';
      }
      // Admins live exclusively in the admin area; regular users cannot
      // open admin screens.
      if (isAdmin && !loc.startsWith('/admin')) {
        return '/admin';
      }
      if (!isAdmin && loc.startsWith('/admin')) {
        return '/home';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        // No fade transition — the Lottie handoff from the native splash
        // must be instant so the violet never dips.
        builder: (context, state) => const SplashLottieScreen(),
      ),
      GoRoute(
        path: '/onboarding',
        redirect: (_, __) => '/welcome',
      ),
      GoRoute(
        path: '/welcome',
        pageBuilder: (context, state) => _fadePage(const WelcomeScreen()),
      ),
      GoRoute(
        path: '/login',
        pageBuilder: (context, state) => _fadePage(const LoginScreen()),
      ),
      GoRoute(
        path: '/register',
        pageBuilder: (context, state) => _fadePage(const RegisterScreen()),
      ),
      GoRoute(
        path: '/forgot-password',
        pageBuilder: (context, state) => _fadePage(const ForgotPasswordScreen()),
      ),
      GoRoute(
        path: '/verify-email',
        pageBuilder: (context, state) => _fadePage(const VerifyEmailScreen()),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            HomeShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/home',
              pageBuilder: (context, state) => _fadePage(const HomeScreen()),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/explore',
              pageBuilder: (context, state) {
                final tabParam = state.uri.queryParameters['tab'];
                final initialTab = tabParam == 'matches'
                    ? 0
                    : tabParam == 'skills'
                        ? 1
                        : tabParam == 'community'
                            ? 2
                            : int.tryParse(tabParam ?? '');
                final categoryParam = state.uri.queryParameters['category'];
                return _fadePage(ExploreScreen(
                  initialTab: initialTab,
                  initialCategory: categoryParam,
                ));
              },
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/requests',
              pageBuilder: (context, state) {
                final tab = int.tryParse(state.uri.queryParameters['tab'] ?? '') ?? 0;
                return _fadePage(RequestsScreen(initialTabIndex: tab));
              },
              routes: [
                GoRoute(
                  path: ':requestId',
                  pageBuilder: (context, state) => _pushPage(RequestDetailScreen(
                    requestId: state.pathParameters['requestId']!,
                  )),
                ),
              ],
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/messages',
              pageBuilder: (context, state) => _fadePage(const InboxScreen()),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/profile',
              pageBuilder: (context, state) => _fadePage(const ProfileScreen()),
            ),
          ]),
        ],
      ),
      GoRoute(
        path: '/matches',
        pageBuilder: (context, state) => _pushPage(const MatchesScreen()),
      ),
      GoRoute(
        path: '/leaderboard',
        pageBuilder: (context, state) => _pushPage(const LeaderboardScreen()),
      ),
      GoRoute(
        path: '/chat/:otherUid',
        pageBuilder: (context, state) => _pushPage(ChatThreadScreen(
          otherUid: state.pathParameters['otherUid']!,
        )),
      ),
      GoRoute(
        path: '/notifications',
        pageBuilder: (context, state) => _pushPage(const NotificationsScreen()),
      ),
      GoRoute(
        path: '/requests/:requestId/rate',
        pageBuilder: (context, state) => _pushPage(RateScreen(
          requestId: state.pathParameters['requestId']!,
        )),
      ),
      GoRoute(
        path: '/sessions/:requestId/enter',
        pageBuilder: (context, state) => _pushPage(SessionEntryScreen(
          requestId: state.pathParameters['requestId']!,
        )),
      ),
      GoRoute(
        path: '/settings',
        pageBuilder: (context, state) => _pushPage(const SettingsScreen()),
      ),
      GoRoute(
        path: '/assistant',
        pageBuilder: (context, state) => _pushPage(const AssistantScreen()),
      ),
      GoRoute(
        path: '/profile/edit',
        pageBuilder: (context, state) => _pushPage(const EditProfileScreen()),
      ),
      GoRoute(
        path: '/profile/skills',
        pageBuilder: (context, state) {
          final tab = state.uri.queryParameters['tab'];
          final initialIndex = (tab == 'wanted' || tab == '1') ? 1 : 0;
          return _pushPage(SkillsManagerScreen(initialIndex: initialIndex));
        },
      ),
      // The whole admin subtree sits behind AdminGate: moderation tools only
      // open after a fresh password re-authentication (30-minute session), so
      // an unlocked-but-unattended phone cannot block accounts or broadcast.
      ShellRoute(
        builder: (context, state, child) => AdminGate(child: child),
        routes: [
          GoRoute(
            path: '/admin',
            pageBuilder: (context, state) =>
                _fadePage(const AdminDashboardScreen()),
            routes: [
              GoRoute(
                path: 'users',
                pageBuilder: (context, state) =>
                    _fadePage(const AdminUsersScreen()),
              ),
              GoRoute(
                path: 'reports',
                pageBuilder: (context, state) =>
                    _fadePage(const AdminReportsScreen()),
              ),
              GoRoute(
                path: 'skills',
                pageBuilder: (context, state) =>
                    _fadePage(const AdminSkillsScreen()),
              ),
              GoRoute(
                path: 'sessions',
                pageBuilder: (context, state) =>
                    _fadePage(const AdminSessionsScreen()),
              ),
              GoRoute(
                path: 'analytics',
                pageBuilder: (context, state) =>
                    _fadePage(const AdminAnalyticsScreen()),
              ),
              GoRoute(
                path: 'activity-logs',
                pageBuilder: (context, state) =>
                    _fadePage(const AdminActivityLogsScreen()),
              ),
              GoRoute(
                path: 'audit',
                pageBuilder: (context, state) =>
                    _fadePage(const AdminAuditLogsScreen()),
              ),
              GoRoute(
                path: 'alerts',
                pageBuilder: (context, state) =>
                    _fadePage(const AdminAlertsScreen()),
              ),
              GoRoute(
                path: 'feedback',
                pageBuilder: (context, state) =>
                    _fadePage(const AdminFeedbackScreen()),
              ),
              GoRoute(
                path: 'exchanges',
                pageBuilder: (context, state) =>
                    _fadePage(const AdminExchangesScreen()),
              ),
              GoRoute(
                path: 'settings',
                pageBuilder: (context, state) =>
                    _fadePage(const AdminSettingsScreen()),
              ),
              GoRoute(
                path: 'announcements',
                pageBuilder: (context, state) =>
                    _fadePage(const AdminBroadcastScreen()),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/users/:uid',
        pageBuilder: (context, state) =>
            _pushPage(ProfileScreen(userId: state.pathParameters['uid'])),
      ),
      // Deep-link alias for custom-scheme invites: skillswap:///user/<uid>.
      GoRoute(
        path: '/user/:uid',
        pageBuilder: (context, state) =>
            _pushPage(ProfileScreen(userId: state.pathParameters['uid'])),
      ),
      // Chat/inbox profile taps push /profile/<uid> — keep that URL valid
      // instead of dropping the user on the "page not available" screen.
      GoRoute(
        path: '/profile/:uid',
        pageBuilder: (context, state) =>
            _pushPage(ProfileScreen(userId: state.pathParameters['uid'])),
      ),
    ],
  );
});

/// Snack-bar helper with failure-to-message mapping. Typed [Failure]s carry
/// human-readable text; platform exceptions (Firebase, network) are mapped
/// to friendly equivalents so raw codes never reach the user.
void showAppError(BuildContext context, Object error) {
  final message = switch (error) {
    Failure f => f.message,
    String s => s,
    Exception() => _friendlyMessage(error.toString()),
    _ => error.toString().isNotEmpty ? error.toString() : 'Something went wrong.',
  };
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

String _friendlyMessage(String raw) {
  if (raw.startsWith('Exception: ')) {
    raw = raw.substring('Exception: '.length);
  }
  // FirebaseException.toString() is "[code] message: ...". The messages are
  // usually technical (they name security rules, SDK internals); swap the
  // common ones for user-facing wording and fall back to the raw text.
  if (raw.contains('permission-denied')) {
    return 'You do not have permission to do that. Try signing in again.';
  }
  if (raw.contains('unavailable') || raw.contains('network-request-failed')) {
    return 'Network problem — check your internet connection and try again.';
  }
  if (raw.contains('failed-precondition')) {
    return 'The app needs a moment to finish setting up. Try again shortly.';
  }
  if (raw.contains('deadline-exceeded') || raw.contains('timeout')) {
    return 'That took too long. Please try again.';
  }
  return raw;
}

void showAppMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Shown for unknown routes (broken invite links, stale notifications).
class _RouteNotFoundScreen extends StatelessWidget {
  const _RouteNotFoundScreen({required this.location});

  final String location;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.explore_off_outlined,
                    size: 56, color: Theme.of(context).colorScheme.primary),
                const SizedBox(height: 16),
                Text('This page is not available',
                    style: Theme.of(context).textTheme.titleLarge,
                    textAlign: TextAlign.center),
                const SizedBox(height: 8),
                const Text(
                  'The link may be outdated. Let\'s get you back to SkillSwap.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  location,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: () => context.go('/home'),
                  child: const Text('Go to home'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
