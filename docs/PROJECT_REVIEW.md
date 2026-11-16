# SkillSwap — code review, fixes & roadmap

Review of the Flutter/Firebase mobile client (`mobile/`) plus the small services  
proxy (`tools/email-service/`). Everything listed under **Fixed** is already  
changed in the working tree and passes `flutter analyze` with **0 issues**.

Date: 2026-10-29 · Scope: 108 Dart files / ~22.5k lines + Firestore rules + proxy.

---

## 1. The launch-screen hang (root cause)

**Symptom:** the app sits on the violet launch screen and never reaches the app.

**Root cause:** `main()` awaited `Firebase.initializeApp()` *before* `runApp()`:

```dart
final bootstrap = await FirebaseBootstrap.initialize(...);  // up to 12 s
runApp(...);
```

`runApp` is what paints the first Flutter frame, and `flutter_native_splash`  
only lets go of the OS launch screen once that frame exists. So the native  
splash stayed up for the entire initialization — 12 s on a bad network, and  
*indefinitely* if the native Firebase plugin never called back (a wedged  
Play-Services update, an OEM ROM without GMS, a mismatched  
`google-services.json`). There was a second, subtler trap: calling  
`Firebase.initializeApp(options: …)` while `android/app/google-services.json`  
has already created the `[DEFAULT]` app throws `core/duplicate-app` when the  
two disagree — the failure landed on `ConfigRequiredScreen`, which is also a  
static violet-ish screen and looks exactly like "stuck on launch".

**Fixed**

| File                                                  | Change                                                                                                                                                                                                                                                                  |
| ----------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `lib/main.dart`                                       | No async work before `runApp`. Installs `FlutterError.onError` + `PlatformDispatcher.onError` so an uncaught exception can never leave a frozen frame.                                                                                                                  |
| `lib/core/widgets/launch_gate.dart` *(new)*           | Paints the Lottie reveal immediately, initializes Firebase **in parallel**, mounts the router only when ready. 20 s hard budget, then an actionable screen with **Try again**. Single owner of `FlutterNativeSplash.remove()`.                                          |
| `lib/services/firebase/firebase_bootstrap.dart`       | Reuses the natively created `[DEFAULT]` app (falls back to explicit options); adds `FirebaseBootstrap.failed(...)` so failures are first-class.                                                                                                                         |
| `lib/core/widgets/config_required_screen.dart`        | Real error screen + retry + guidance, instead of a dead end.                                                                                                                                                                                                            |
| `lib/features/auth/screens/splash_lottie_screen.dart` | Works as a launch gate (`onFinished`) or a route; no longer removes the native splash twice; falls back to the static logo if the Lottie fails; no idle ticker when nothing is waiting.                                                                                 |
| `lib/core/routing/app_router.dart`                    | Starts on `/welcome` or `/home` (from the cached auth user) instead of replaying `/splash`; no redirect while auth state is still loading (this was flashing the login screen on every cold start); unknown routes get a friendly screen instead of the red error page. |

Net effect: the first Flutter frame appears in well under a second, the app is  
never blocked on the network, and every failure mode is visible and retryable.

---

## 2. Bugs that broke core features

### 2.1 Security rules rejected the app's own writes (highest impact)

The client and `firestore.rules` had drifted apart, so several **entire  
transactions** were denied with `permission-denied`:

| Flow                    | Why it failed                                                                                      |
| ----------------------- | -------------------------------------------------------------------------------------------------- |
| Send request            | Incremented `users/{receiver}.receivedRequestCount`, which only the owner may write.               |
| Accept request          | Incremented `acceptedRequestCount` — same problem.                                                 |
| Open / complete session | Wrote a `messageType: 'system'` chat message; the rule required `'user'`.                          |
| Auto-expire sweep       | Same system-message rejection (batch failed as a whole).                                           |
| Block a user            | Force-rejected active exchanges with `accepted → rejected`, which the state machine did not allow. |

Fixed in `firestore.rules`:

- messages: either participant may post, `messageType in ['user','system']`,  
  user messages must be self-authored, system messages must match  
  `^\[SYSTEM\].*`.
- users: three narrow clauses allowing exactly one trust counter to move by  
  exactly +1 (`receivedRequestCount`, `acceptedRequestCount`,  
  `completedExchanges`), nothing else touched.
- exchangeRequests: `accepted`/`awaiting_confirmation → rejected` added for the  
  block flow.
- skills: `allow update: if isAdmin()` — previously **any** signed-in user could  
  rename or recategorise a catalog entry for the whole platform as long as  
  `status` was unchanged.
- blocks: read requires sign-in (the block graph was world-readable).
- Notification bodies are clamped to 255 chars client-side  
  (`requests_repository.dart`) — a long display name + two 80-char skill names  
  produced a 300+ char message, which the rule rejected, taking the whole  
  transaction down with it.

### 2.2 Firestore `Timestamp` never parsed → dates silently `null`

`JsonParser.dateOrNull` accepted `DateTime`, `num` and `String` but **not**  
Firestore's `Timestamp` — which is what `FieldValue.serverTimestamp()` writes  
for `createdAt`, `updatedAt`, `lastActivityAt`, `readAt`, `deletedAt`, … So  
every server-managed date read back as `null`:

- `ExchangeRequest.toFirestore()` then rewrote `createdAt` as `null`, which  
  removes the document from every `orderBy('createdAt')` query → **accepted  
  requests disappeared from the Requests tab**.
- `effectiveLastActivity` was always `null` → the 30-day auto-expire sweep  
  never fired.
- Chat bubbles, inbox ordering and notification times lost their timestamps.

Fixed: `dateOrNull` now handles `Timestamp` duck-typed via `toDate()` (the  
domain layer stays plugin-free), the epoch sentinel still maps to `null`, and  
`ExchangeRequest.toFirestore()` no longer emits `createdAt` / `updatedAt` /  
`lastActivityAt` at all — those are server-owned. Verified with a standalone  
script: `Timestamp → date`, ISO → date, millis → date, epoch → null, garbage →  
null.

### 2.3 Smaller fixes

| File                                                                | Bug                                                                                                                                                                                                                              |
| ------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `features/home/screens/home_shell.dart`                             | Blocked-account handler ran on **every** rebuild → repeated logout + snackbar + navigation. Now fires once.                                                                                                                      |
| `services/repositories/reports_repository.dart`                     | Dead `data.removeWhere((k, v) => false)`; query inside a transaction replaced with a pre-flight check + `add()`.                                                                                                                 |
| `services/push/push_relay.dart`                                     | JSON built by string interpolation — a newline in a message preview produced invalid JSON and a silent 400. Now `jsonEncode`.                                                                                                    |
| `services/repositories/requests_repository.dart`                    | `watchActive` merged stream never closed; `lastActivityAt` not bumped on schedule/open/complete.                                                                                                                                 |
| `services/repositories/settings_repository.dart`                    | A settings doc missing `enabled` was read as "disabled", silently switching the feature off. Now only an explicit `false` disables.                                                                                              |
| `android/app/src/debug/res/xml/network_security_config.xml` *(new)* | Release builds are HTTPS-only (correct), but that also blocked the plain-HTTP LAN dev proxy, so lifecycle emails and push dispatch silently never worked in development. Debug builds now allow cleartext to the dev proxy only. |
| `core/config/app_config_values.dart`                                | `emailApiBaseUrl` is now a getter: `--dart-define=EMAIL_API_BASE_URL=…` wins, release builds resolve to `''` (no dead LAN IP baked into a shipped APK).                                                                          |

---

## 3. Security

### Fixed

| Issue                                                                                                                                       | Severity | Fix                                                                                                                                                                 |
| ------------------------------------------------------------------------------------------------------------------------------------------- | -------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `/api/push/broadcast` was gated only by the shared API key **compiled into the APK** → any user could push to every device on the platform. | **High** | Server now requires a Firebase ID token and verifies `users/{uid}.role in (admin, super_admin)` via firebase-admin; client sends `Authorization: Bearer <idToken>`. |
| `generic` email template = open relay for phishing from `skillswap.support0@gmail.com` (again, key ships in the APK).                       | **High** | Disabled by default (`ALLOW_GENERIC_EMAIL=0`).                                                                                                                      |
| Email HTML interpolated `name` / body unescaped → HTML injection into mail sent from your own address.                                      | Medium   | `html.escape()` on every interpolation.                                                                                                                             |
| API-key comparison used `!=` (timing leak).                                                                                                 | Low      | `hmac.compare_digest` over SHA-256 digests.                                                                                                                         |
| Unbounded per-IP rate-limit table (memory growth).                                                                                          | Low      | Capped at 2048 entries; `MAX_CONTENT_LENGTH` 64 KB.                                                                                                                 |
| Any signed-in user could rewrite the shared skill catalog.                                                                                  | **High** | Admin-only update (see 2.1).                                                                                                                                        |
| Block graph readable without authentication.                                                                                                | Low      | Requires sign-in.                                                                                                                                                   |

### Still open — needs your decision

1. **`users/{uid}` is readable by anyone, including `email`.**  
   `allow get: if true` exists so login-by-username can resolve an email before  
   sign-in. Combined with the public `usernames/{name} → {uid}` claim, that is  
   an unauthenticated **email-enumeration** path. Proper fix: move `email` to a  
   private subcollection (`users/{uid}/private/contact`) or resolve it in a  
   Cloud Function / custom token. Cheap mitigation now: sign in with email only  
   (drop username login).
2. **Rating aggregates can be inflated.** The `ratingSum`/`ratingCount` rule  
   lets any signed-in user bump any profile by one rating; rules cannot verify  
   that a matching `reviews/{requestId}_{uid}` document exists. Move the  
   aggregate to an `onCreate` Cloud Function on `reviews`.
3. **Trust counters are replayable.** The three counter clauses in 2.1 are  
   bounded to +1 but cannot prove the exchange happened. Same fix (Cloud  
   Function) if these ever gate anything.
4. **The Groq API key is compiled into the APK** (`app_config_values.dart`).  
   Anyone who unpacks a release can spend your quota. Set a hard spend cap  
   today; proxy chat through the existing backend (`ASSISTANT_API_BASE_URL`) for  
   any public distribution.
5. **Secrets on disk in the repo working tree** (all git-ignored, so *not* in  
   history — verified with `git ls-files`): `.env` (MySQL password, Flask  
   `SECRET_KEY`, Gmail app password, reCAPTCHA secret, Groq key),  
   `tools/email-service/service-account.json` (live service-account key) and  
   the shared relay key `ss-relay-7Kq29mXd`. Rotate them if this folder was ever  
   shared, zipped or pushed with `--force`.
6. **Deep link** `skillswap://` has no host restriction in `AndroidManifest.xml`  
   and GoRouter does not parse platform links, so it is currently inert — but  
   keep it narrow (`skillswap://user/<uid>`) if you ever handle it.
7. **FCM token storage is inconsistent**: `setFcmToken` writes  
   `fcmTokens.<token>` while `PushService` writes a single `fcmToken` field, and  
   the relay reads `fcmToken`. Multi-device users only ever get one device.


## 5. How to verify

```bash
cd mobile
flutter analyze                  # 0 issues
flutter test                     # see note below
flutter run                      # launch should reach the app in <1 s

# rules changed → redeploy
firebase deploy --only firestore:rules --project skillswap-app-afb86
```

> **Note on `flutter test`:** the suite could not run in this environment —  
> `flutter_tester` failed to open its local WebSocket  
> (`Invalid WebSocket upgrade request`), which is a sandbox restriction, not a  
> test failure. Run it locally; the domain logic touched here  
> (`JsonParser`, lifecycle, models) is covered by `test/domain/*` and was  
> additionally checked with a standalone script.

Rules must be redeployed before the fixed flows work on a device — the client  
changes alone will not unblock them.

---

## 6. Files touched

```
mobile/lib/main.dart
mobile/lib/core/widgets/launch_gate.dart                    (new)
mobile/lib/core/widgets/config_required_screen.dart
mobile/lib/core/routing/app_router.dart
mobile/lib/features/auth/screens/splash_lottie_screen.dart
mobile/lib/features/home/screens/home_shell.dart
mobile/lib/domain/json_parser.dart
mobile/lib/domain/models/exchange_request.dart
mobile/lib/core/config/app_config_values.dart
mobile/lib/services/firebase/firebase_bootstrap.dart
mobile/lib/services/repositories/requests_repository.dart
mobile/lib/services/repositories/reports_repository.dart
mobile/lib/services/repositories/settings_repository.dart
mobile/lib/services/push/push_relay.dart
mobile/lib/services/email/email_service.dart
mobile/firestore.rules
mobile/android/app/src/debug/res/xml/network_security_config.xml   (new)
tools/email-service/server.py
```

---

# Part 2 — Features implemented (2026-10-29, second pass)

All seven roadmap items below are implemented, wired end-to-end and pass
`flutter analyze` with **0 issues**.

## 1. Match suggestions on the home dashboard

- `homeSuggestionsProvider` (`repository_providers.dart`) runs the existing
  `MatchingEngine` pipeline and takes the top 3 candidates, excluding people
  whose open report I filed and matches without a viable skill pair.
- `HomeMatchSuggestions` (`features/home/widgets/home_suggestions.dart`): a
  horizontal rail of cards — avatar, name, `+N vouched`, "You learn / You
  teach" rows, a gradient `% match` pill and a **Send** button that posts the
  best pair via the existing `sendExchangeRequest` (so all lifecycle guards
  still apply). The card flips to a green "Sent" chip and the button shows an
  inline spinner while the request is in flight.
- Only rendered when the user has at least one skill (a new account still gets
  the "Add your first skills" banner instead).

## 2. Session scheduling that sticks

- `nextSessionProvider` picks the soonest upcoming session across all active
  exchanges (confirmed time preferred).
- `NextSessionCard`: brand-gradient hero with a **live countdown** (`in 2h 14m`,
  isolated in its own 1-second ticker so only that Text repaints), the exact
  date, the partner, the skill direction and a one-tap **Join** that opens
  `SessionEntryScreen` (presence + heartbeat + meeting link).
- Renders nothing when nothing is scheduled, so it never pushes the dashboard
  down for people who have not planned a session.

## 3. Endorsement ("vouched") badges everywhere

- `vouchCountsProvider` batches counts into one `whereIn(toUid)` query per 30
  uids — **one query per screen**, not one listener per card — keyed by a
  sorted uid list (`vouchKey`) so the Riverpod family does not thrash.
- `VouchBadge` shows `+N vouched` on: match cards, Explore people results, the
  "people offering this skill" sheet and the home "Top exchangers" list.

## 4. Report rate-limiting + auto-hide of reported profiles

- `reports_repository.submitReport` now enforces **3 reports / 24 h** and a
  **5-minute gap**, persisted per account in SharedPreferences, with friendly
  copy instead of a silent failure.
- `reportedTargetsProvider` streams the uids I reported whose case is still
  open; they are filtered out of Explore search, the people sheet, the top
  exchangers list and home suggestions until moderation resolves the report.

## 5. Admin step-up authentication

- `AdminGate` wraps the **entire `/admin` subtree** via a `ShellRoute`, so
  every admin screen (not just the dashboard) is protected.
- Requires a fresh **password re-authentication** before moderation tools open,
  30-minute session, re-locks automatically (30 s timer) and via a lock button
  in the dashboard app bar. The session is in-memory only: a cold start always
  re-prompts.
- Shows the account's **MFA status** (`multiFactor.getEnrolledFactors()`), so an
  admin can see at a glance whether a second factor is enrolled. True SMS/TOTP
  enrolment needs Identity Platform on a paid plan — the gate is the part that
  works on Spark and actually blocks the "unlocked phone on a desk" attack.

## 6. Audit trail for every admin action

- New append-only collection `adminActivityLogs` + `AdminAuditLog` model.
- `FirebaseAdminRepository._audit(...)` is called by **every** mutating admin
  method: `user.block/unblock`, `user.promote/demote`, `report.*`,
  `skill.block/unblock/delete`, `exchange.force_end`, `setting.change`,
  `review.delete`. Audit failures never roll back the moderation action.
- New **Admin → Audit trail** screen (`/admin/audit`) renders a timeline with
  the action code, the summary, the admin and the timestamp.
- Rules make the collection **append-only**: admins may read and append their
  own entries; `update`/`delete` are denied for everyone, including super
  admins.

## 7. Offline queue

- Firestore queues plain writes itself, but **transactions fail outright while
  offline** — and both "send request" and "send message" are transactions.
- `OfflineQueue` (`services/offline/offline_queue.dart`) persists failed writes
  in SharedPreferences with kind + payload + attempts, exposed as a
  `ValueNotifier` so the offline bar can show "N actions queued".
- `OfflineSyncHost` (mounted in the signed-in shell) replays the queue on
  reconnect, on app resume and at startup, in order. Network failures retry
  (max 3 attempts), business rejections (blocked, duplicate, validation) are
  dropped immediately, and actions queued by a different account are discarded
  for privacy.
- Wired into `sendExchangeRequest` and the chat composer; the composer clears
  the field and confirms "queued" so nothing typed is lost.
- New unit tests: `test/services/offline_queue_test.dart`.

## Files added in part 2

```
mobile/lib/features/home/widgets/home_suggestions.dart
mobile/lib/features/discovery/widgets/vouch_badge.dart
mobile/lib/features/admin/widgets/admin_gate.dart
mobile/lib/features/admin/screens/admin_audit_logs_screen.dart
mobile/lib/domain/models/admin_audit_log.dart
mobile/lib/services/offline/offline_queue.dart
mobile/lib/services/offline/offline_sync_host.dart
mobile/test/services/offline_queue_test.dart
```

Modified: `repository_providers.dart`, `home_screen.dart`, `home_shell.dart`,
`matches_screen.dart`, `matches_controller.dart`, `explore_screen.dart`,
`skill_people_sheet.dart`, `chat_thread_screen.dart`, `overlay_banners.dart`,
`reports_repository.dart`, `admin_repository.dart`,
`admin_dashboard_screen.dart`, `app_router.dart`, `firestore.rules`.

## Deploy checklist

```bash
cd mobile
firebase deploy --only firestore:rules --project skillswap-app-afb86  # new rules + audit collection
flutter analyze && flutter test
flutter run
```

Admins will now be asked for their password the first time they open the shield
icon; after 30 minutes it locks again.

---

# Part 3 — UI/UX overhaul (2026-10-29, third pass)

`flutter analyze` → **0 issues**.

## Design system (`lib/core/theme/app_theme.dart`)

Rebuilt around three rules: bold type with tight tracking, calm surfaces, one
accent.

- **Full type scale** — every role (`displayLarge` … `labelSmall`) now has an
  explicit size, weight, line-height and letter-spacing. Headings use negative
  tracking (-0.2 to -1.0), body copy uses 1.45–1.5 line-height. This alone
  changes how *every* screen reads, because all text flows through the theme.
- **Tokens** — `AppSpacing` (4-pt scale), `AppRadii` (field 14 / card 20 /
  sheet 24 / hero 26), `AppShadows` (`card`, `lifted`, `brand`). No more magic
  numbers per screen.
- **Surfaces** — soft lavender canvas (`#FAF8FE`), white cards with a hairline
  border and 20 px radius, floating snackbars, 24 px dialogs and bottom sheets
  with drag handles.
- **Inputs** — white fill, 14 px radius, 1 px resting border that becomes a
  1.8 px brand border on focus; bolder labels.
- **Buttons** — 14 px radius, w800 labels, tighter horizontal padding.
- **Motion** — M3 `FadeForwardsPageTransitionsBuilder` on Android (content
  slides a few pixels and fades instead of the old full-screen zoom), native
  slide on iOS.
- **Semantic accents** — `successColor`, `warningColor`, `dangerColor`,
  `infoColor` so status colours stop being invented per widget.
- Dark theme mirrors all of it (dark surfaces skip shadows — they read as mud).

## New shared components

| Widget | Purpose |
| --- | --- |
| `AppCard` | The one surface card: 20 px radius, hairline, optional lift shadow / gradient / tap scale. |
| `SectionHeader` | Title + subtitle + trailing "See all" action, with an optional gradient icon chip. |
| `IconPlate` | Rounded icon plate in `soft` (12 % tint) or `gradient` tone. |
| `StatusPill` | Small semantic pill (`Available`, `Pending`, `+3 vouched`). |
| `AuthHeader` + `authAppBar` | Brand mark + headline + supporting line for auth screens; transparent bar over the aurora. |
| `InlineNotice` | Non-blocking inline error ("couldn't load suggestions · Retry"). |

## State screens (`states.dart`)

- **EmptyState** — gradient plate, headline, explanatory line, optional CTA,
  plus a `compact` variant for cards. Empty screens are a new user's first
  impression, so they now carry product voice instead of a grey icon.
- **ErrorView** — human headline ("Can't reach SkillSwap"), explanation, retry
  button, and the raw exception folded into a collapsible "Technical details"
  section instead of being the headline.
- **LoadingView** — uses the branded pulse loader everywhere.

## Screens redesigned

- **Home** — hero gained two radial light blooms for depth; stat cards moved to
  `IconPlate` + tighter numerals + soft shadow; "Top exchangers" and
  "Suggested for you" now use `SectionHeader`.
- **Explore** — category tiles rebuilt: gradient icon plate, count badge in the
  corner, bolder two-line labels, press-scale, brand-gradient tile for
  "All skills".
- **Welcome** — logo inside a soft radial halo, feature pills (Teach · Learn ·
  Swap), muted tagline, better vertical rhythm.
- **Login / Register** — dropped the purple app bar for a transparent one over
  the aurora, added a brand mark + headline, and moved the form into a floating
  `AppCard` so it reads as a sheet instead of a full-bleed form.
- **Bottom navigation** — selection haptic on tab change.

## What to do next on the UI (not done yet)

1. Apply `SectionHeader` to Requests / Inbox / Profile section titles (mechanical).
2. Profile header: cover gradient + overlapping avatar, stat strip.
3. Request cards: status-tinted left edge + avatars of both parties.
4. Skeleton layouts that mirror the real cards (currently a generic row).
5. Onboarding: 3-slide intro before the welcome screen for first installs.
6. Dynamic type + screen-reader pass: `Semantics` labels on icon-only buttons,
   and verify layouts at 200 % text scale.
