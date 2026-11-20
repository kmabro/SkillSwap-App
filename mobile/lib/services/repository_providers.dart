import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/config/admin_access.dart';
import '../core/config/app_config_values.dart';
import '../../domain/logic/matching_engine.dart';
import '../../domain/models/admin_audit_log.dart';
import '../../domain/models/app_notification.dart';
import '../../domain/models/chat_message.dart';
import '../../domain/models/exchange_request.dart';
import '../../domain/models/report.dart';
import '../../domain/models/skill.dart';
import '../../domain/models/user_profile.dart';
import 'cloudinary/cloudinary_client.dart';
import 'firebase/firebase_providers.dart';
import 'repositories/assistant_repository.dart';
import 'repositories/admin_repository.dart';
import 'repositories/endorsements_repository.dart';
import 'repositories/auth_repository.dart';
import 'repositories/chat_repository.dart';
import 'repositories/matching_repository.dart';
import 'repositories/notifications_repository.dart';
import 'repositories/reports_repository.dart';
import 'repositories/requests_repository.dart';
import 'repositories/reviews_repository.dart';
import 'repositories/settings_repository.dart';
import 'repositories/skills_repository.dart';
import 'repositories/user_repository.dart';
import 'notifications/notification_prefs.dart';

// -------------------------------------------------------------- cloudinary

/// Cloudinary image uploads (avatars + chat attachments). Configured via
/// --dart-define CLOUDINARY_CLOUD_NAME / CLOUDINARY_UPLOAD_PRESET.
final cloudinaryClientProvider = Provider<CloudinaryClient>((ref) {
  return CloudinaryClient(CloudinaryConfig.fromEnvironment());
});

// ------------------------------------------------------------ repositories

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return FirebaseAuthRepository(ref.watch(firebaseBootstrapProvider));
});

final userRepositoryProvider = Provider<UserRepository>((ref) {
  return FirebaseUserRepository(
    ref.watch(firebaseBootstrapProvider),
    ref.watch(cloudinaryClientProvider),
  );
});

final skillsRepositoryProvider = Provider<SkillsRepository>((ref) {
  return FirebaseSkillsRepository(ref.watch(firebaseBootstrapProvider));
});

final matchingRepositoryProvider = Provider<MatchingRepository>((ref) {
  return FirebaseMatchingRepository(ref.watch(firebaseBootstrapProvider));
});

final requestsRepositoryProvider = Provider<RequestsRepository>((ref) {
  return FirebaseRequestsRepository(ref.watch(firebaseBootstrapProvider));
});

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  return FirebaseChatRepository(
    ref.watch(firebaseBootstrapProvider),
    ref.watch(cloudinaryClientProvider),
  );
});

final notificationsRepositoryProvider =
    Provider<NotificationsRepository>((ref) {
  return FirebaseNotificationsRepository(
      ref.watch(firebaseBootstrapProvider));
});

final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  return FirebaseSettingsRepository(
      ref.watch(firebaseBootstrapProvider).firestore);
});

final reviewsRepositoryProvider = Provider<ReviewsRepository>((ref) {
  return FirebaseReviewsRepository(
    ref.watch(firebaseBootstrapProvider),
    ref.watch(settingsRepositoryProvider),
  );
});

final reportsRepositoryProvider = Provider<ReportsRepository>((ref) {
  return FirebaseReportsRepository(
    ref.watch(firebaseBootstrapProvider),
    ref.watch(settingsRepositoryProvider),
  );
});

final assistantRepositoryProvider = Provider<AssistantRepository>((ref) {
  // Direct-to-Groq chatbot: the key comes from the git-ignored config file
  // (or a --dart-define=GROQ_API_KEY override for CI). It is a real secret —
  // keep it out of source control; for public distribution route chat
  // through the proxy backend instead (see mobile/README.md).
  final config = ref.watch(firebaseBootstrapProvider).config;
  final groqKey = const String.fromEnvironment('GROQ_API_KEY').trim().isNotEmpty
      ? const String.fromEnvironment('GROQ_API_KEY')
      : AppConfigValues.groqApiKey;
  if (groqKey.trim().isNotEmpty) {
    return GroqAssistantRepository(
      apiKey: groqKey,
      primaryModel: AppConfigValues.groqModelPrimary,
      fallbackModels: AppConfigValues.groqModelFallbacks.split(','),
    );
  }
  return HttpAssistantRepository(baseUrl: config.assistantApiBaseUrl);
});

// ------------------------------------------------------------------ admin

final endorsementsRepositoryProvider = Provider<EndorsementsRepository>((ref) {
  return FirebaseEndorsementsRepository(ref.watch(firebaseBootstrapProvider));
});

final adminRepositoryProvider = Provider<AdminRepository>((ref) {
  return FirebaseAdminRepository(ref.watch(firebaseBootstrapProvider));
});

final adminStatsProvider = FutureProvider.autoDispose<AdminStats>((ref) {
  return ref.watch(adminRepositoryProvider).stats();
});

final adminUsersProvider = StreamProvider.autoDispose<List<UserProfile>>((ref) {
  return ref.watch(adminRepositoryProvider).watchUsers();
});

/// Append-only moderation trail (who blocked/promoted/deleted what, and when).
final adminAuditLogsProvider =
    StreamProvider.autoDispose<List<AdminAuditLog>>((ref) {
  return ref.watch(adminRepositoryProvider).watchAuditLogs();
});

final adminReportsProvider =
    StreamProvider.autoDispose<List<UserReport>>((ref) {
  return ref.watch(adminRepositoryProvider).watchReports();
});

final adminSkillsProvider = StreamProvider.autoDispose<List<Skill>>((ref) {
  return ref.watch(adminRepositoryProvider).watchSkills();
});

final adminAnnouncementsProvider =
    StreamProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
  return ref.watch(adminRepositoryProvider).watchBroadcastAnnouncements();
});

final adminSessionsProvider =
    StreamProvider.autoDispose<List<ExchangeRequest>>((ref) {
  return ref.watch(adminRepositoryProvider).watchActiveSessions();
});

/// Analytics for the selected range (7 / 14 / 30 / 90 days).
final adminAnalyticsProvider =
    FutureProvider.autoDispose.family<AdminAnalytics, int>((ref, rangeDays) {
  return ref.watch(adminRepositoryProvider).analyticsFor(rangeDays);
});

/// Every exchange request, newest-updated first (exchanges monitor).
final adminAllRequestsProvider =
    StreamProvider.autoDispose<List<ExchangeRequest>>((ref) {
  return ref.watch(adminRepositoryProvider).watchAllRequests();
});

/// Merged activity feed; filtering + pagination happen client-side in the UI.
final adminActivityFeedProvider =
    FutureProvider.autoDispose<AdminActivityFeed>((ref) {
  return ref.watch(adminRepositoryProvider).activityFeed();
});

/// Snapshot driving the alerts screen.
final adminAlertsProvider = FutureProvider.autoDispose<AdminAlertsSnapshot>(
    (ref) {
  return ref.watch(adminRepositoryProvider).alertsSnapshot();
});

/// Every review, newest first (feedback management).
final adminReviewsProvider = StreamProvider.autoDispose<List<Review>>((ref) {
  return ref.watch(adminRepositoryProvider).watchAllReviews();
});

/// One-off profile lookup for username resolution (cached per uid).
final adminUserByIdProvider =
    FutureProvider.autoDispose.family<UserProfile?, String>((ref, uid) async {
  final users = await ref.watch(adminRepositoryProvider).getUsersByIds({uid});
  return users[uid];
});

/// One-time post-sign-in bootstrap. When the configured administrator is
/// signed in, email-verified, and still has the plain `user` role, claim the
/// admin role through the narrowly-scoped Firestore rule. No-op for everyone
/// else and after the first successful claim. Watched from the app root so
/// the admin panel works without a manual Firebase Console edit.
final adminRoleBootstrapProvider = FutureProvider<void>((ref) async {
  final auth = ref.watch(authStateProvider).value;
  final me = ref.watch(meProvider).value;
  if (auth == null || me == null) return;
  if (!AdminAccess.isDesignatedAdmin(auth.email)) return;
  final role = me.role;
  if (role == 'admin' || role == 'super_admin') return;
  await ref.read(adminRepositoryProvider).claimDesignatedAdminRole();
});

// ------------------------------------------------------------------- auth

/// Driven by userChanges() rather than authStateChanges(): reloads after
/// email verification must flip emailVerified in the router's redirect,
/// and authStateChanges does not emit for those in-place user updates.
final authStateProvider = StreamProvider<AppAuthUser?>((ref) {
  return ref.watch(authRepositoryProvider).userChanges();
});

final currentUidProvider = Provider<String?>((ref) {
  return ref.watch(authStateProvider).value?.uid;
});

/// My role ('user' | 'admin' | 'super_admin'), null while loading. Derived
/// so it only re-notifies when the role string actually changes — not on
/// every profile write such as the presence heartbeat.
final myRoleProvider = Provider<String?>((ref) {
  return ref.watch(meProvider).value?.role;
});

/// My profile document (live).
final meProvider = StreamProvider<UserProfile?>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(null);
  return ref.watch(userRepositoryProvider).watchUser(uid);
});

// --------------------------------------------------------------- settings

final settingsProvider = StreamProvider<PlatformSettings>((ref) {
  return ref.watch(settingsRepositoryProvider).watch();
});

// ------------------------------------------------------------------- chat

final conversationsProvider = StreamProvider<List<Conversation>>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null || uid.isEmpty) return Stream.value(const []);
  return ref.watch(chatRepositoryProvider).watchConversations(uid);
});

final unreadMessagesCountProvider = Provider<int>((ref) {
  final uid = ref.watch(currentUidProvider) ?? '';
  var total = 0;
  for (final c in ref.watch(conversationsProvider).value ?? const <Conversation>[]) {
    final count = c.unreadFor(uid);
    if (count > 0) {
      total += count;
    } else if (c.isMarkedUnreadFor(uid)) {
      total += 1;
    }
  }
  return total;
});

// --------------------------------------------------------- notifications

final notificationsProvider =
    StreamProvider<List<AppNotification>>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(const []);
  return ref
      .watch(notificationsRepositoryProvider)
      .watchNotifications(uid)
      .map((list) {
    final muted = ref.watch(notificationPrefsProvider);
    return [
      for (final n in list)
        if (!muted.contains(n.type)) n,
    ];
  });
});

final unreadNotificationsCountProvider = StreamProvider<int>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(0);
  final muted = ref.watch(notificationPrefsProvider);
  return ref
      .watch(notificationsRepositoryProvider)
      .watchNotifications(uid)
      .map((list) => list
          .where((n) => !n.isRead && !muted.contains(n.type))
          .length);
});

// ---------------------------------------------------------------- skills

final mySkillsProvider = StreamProvider<List<UserSkill>>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(const []);
  return ref.watch(skillsRepositoryProvider).watchUserSkills(uid);
});

/// Any user's skill list (profile views).
final userSkillsForProvider =
    StreamProvider.autoDispose.family<List<UserSkill>, String>((ref, uid) {
  return ref.watch(skillsRepositoryProvider).watchUserSkills(uid);
});

// -------------------------------------------------------------- requests

final incomingRequestsProvider = StreamProvider<List<ExchangeRequest>>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(const []);
  return ref.watch(requestsRepositoryProvider).watchIncoming(uid);
});

final outgoingRequestsProvider = StreamProvider<List<ExchangeRequest>>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(const []);
  return ref.watch(requestsRepositoryProvider).watchOutgoing(uid);
});

final activeRequestsProvider = StreamProvider<List<ExchangeRequest>>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(const []);
  return ref.watch(requestsRepositoryProvider).watchActive(uid);
});

final completedRequestsProvider = StreamProvider<List<ExchangeRequest>>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(const []);
  return ref.watch(requestsRepositoryProvider).watchCompleted(uid);
});

final userReviewsProvider =
    StreamProvider.family<List<Review>, String>((ref, uid) {
  if (uid.isEmpty) return Stream.value(const <Review>[]);
  return ref.watch(reviewsRepositoryProvider).watchReviewsForUser(uid);
});

/// Fires the auto-terminate sweep when the app resumes (web parity).
final autoTerminateSweepProvider = FutureProvider<void>((ref) async {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return;
  final settings = ref.watch(settingsProvider).value ?? PlatformSettings.defaults;
  await ref
      .watch(requestsRepositoryProvider)
      .autoTerminateStale(uid, enabled: settings.autoExpireInactiveSessions);
});

// ------------------------------------------------------------- top users

final topUsersProvider = FutureProvider<List<UserProfile>>((ref) {
  return ref.watch(userRepositoryProvider).topUsers();
});

// ---------------------------------------------------- discovery & safety

/// People I reported whose case is still open — hidden from Explore, the
/// people sheet and home suggestions until moderation resolves it.
final reportedTargetsProvider = StreamProvider<Set<String>>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(const <String>{});
  return ref.watch(reportsRepositoryProvider).watchActiveReportTargets(uid);
});

/// Top 3 reciprocal matches for the home dashboard. autoDispose so the matching
/// pipeline only runs while the card is on screen; invalidated after a request
/// is sent and on pull-to-refresh.
final homeSuggestionsProvider =
    FutureProvider.autoDispose<List<MatchResult>>((ref) async {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return const [];
  final hidden = ref.watch(reportedTargetsProvider).value ?? const <String>{};
  final matches = await ref
      .watch(matchingRepositoryProvider)
      .computeMatches(myUid: uid, filters: const MatchFilters());
  return matches
      .where((m) =>
          !hidden.contains(m.candidate.profile.uid) && m.pairs.isNotEmpty)
      .take(3)
      .toList();
});

/// The soonest upcoming session across all my active exchanges (confirmed
/// time preferred over a proposal). Null when nothing is scheduled.
final nextSessionProvider = Provider<ExchangeRequest?>((ref) {
  final active = ref.watch(activeRequestsProvider).value ?? const [];
  final now = DateTime.now();
  ExchangeRequest? best;
  DateTime? bestAt;
  for (final request in active) {
    final at = request.sessionScheduledFor;
    if (at == null || !at.isAfter(now)) continue;
    if (!request.status.isAcceptedLike) continue;
    if (bestAt == null || at.isBefore(bestAt)) {
      best = request;
      bestAt = at;
    }
  }
  return best;
});

// ------------------------------------------------------- google sign-in

/// Whether Google Sign-In is configured (the button stays hidden otherwise).
/// Tests override this to exercise the flow without real credentials.
final googleSignInEnabledProvider = Provider<bool>(
  (ref) => AppConfigValues.googleServerClientId.isNotEmpty,
);
