# SkillSwap — Flutter + Firebase Migration Plan

Status: **In progress** — this document records the verified audit of the existing web application and the phased plan for the new mobile client. It is updated as implementation proceeds.

---

## 1. Existing Architecture (verified by code inspection)

| Layer | Technology | Notes |
|---|---|---|
| Backend | Flask (Python), single `app.py` (~8,000 lines, ~100 routes) | Server-rendered Jinja2 templates; JSON only for chat, polling, search-ajax, admin data endpoints |
| ORM/DB | SQLAlchemy on MySQL (prod), SQLite fallback (dev) | 15 tables; startup migrations run on import |
| Auth | Cookie sessions + `UserSession` table; bcrypt; email OTP (6-char A–Z0–9, 10-min expiry) | Login by email **or** username; per-session failed-attempt lockout (5 tries / 5 min) |
| Realtime | HTTP polling (messages `/poll`, activity heartbeat every 10 s, session heartbeat every 30 s window) | No WebSockets |
| Files | Local `static/uploads/` (avatars: jpg/png ≤2 MB; attachments: extension allowlist ≤20 MB request cap) | |
| AI chatbot | Groq REST (`llama-3.1-8b-instant` + fallbacks), 500-char input cap, 12 req/60 s per user/IP, 20 s timeout, system prompt scoped to SkillSwap | |
| Admin | Server-rendered dashboard: users, skills, exchanges, sessions (live monitor, force-end), reports, feedback, activity log, settings, CSV/JSON/XLSX exports | |
| Sessions/meetings | Jitsi Meet links (`https://meet.jit.si/skillswap-exchange-{requestId}-{uuid8}`) | |

**Important security findings in the web app** (context for the mobile port — the web app is left untouched):
- No CSRF protection on any POST route; `flash()` is a no-op stub.
- Chat/report attachments validated by file extension only; message `attachment_url` accepted verbatim from the client.
- User emails match in public search (`ILIKE`); password-reset reveals whether an email exists (user enumeration).
- Login lockout and OTP pending state are per-cookie-session; chat rate limiting is per-process memory.
- Dev endpoint `/test-groq` is gated by `ENABLE_DEV_ENDPOINTS` (default on outside production).

None of these are carried into the mobile port; where the same feature exists, the Firebase implementation uses Firebase-native protections (Security Rules, App Check optional, Auth email flows).

## 2. Verified Feature Inventory

### Implemented in the web app (verified in code)
1. **Auth** — register (name, username, email, password ≥8), email OTP verification, login (email or username), resend OTP, password reset via OTP, logout, session table with hashed tokens, blocked-user force logout, super-admin bootstrap (`ADMIN_EMAIL` + `SUPER_ADMIN_PASSWORD`).
2. **Profile** — bio (≤300), location (≤120), availability status (`Available`/`Busy`/`Unavailable` — boolean derived as `status == "Available"`), avatar upload (jpg/jpeg/png, `image/*` mime, ≤2 MB, old file deleted), email visibility toggle, account deletion (password required; cascade removes skills/requests/ratings/messages/notifications/reports).
3. **Skills** — global skill catalog (name uppercased, 2–80 chars, regex `[A-Z0-9+#.\-&/() ]+`, unique case-insensitive), ~290 categories with 14 excluded "offline" ones, levels `Beginner/Intermediate/Expert` (weights 1/2/3), max **10 per list** (offered, wanted separately), blocked skills unusable, union table `user_skills`.
4. **Matching** — reciprocal-only ("Full Match"): candidate must offer ≥1 of my wanted **and** want ≥1 of my offered skills. Pair score = mean of level-compatibility points both directions; compatibility: provider ≥ desired+2 → 30, +1 → 25, equal → 20, below → 10. `strength = clamp(70 + pairPoints, 0..100)`. Filters: availability, skill substring, category, level. Sorts: best/latest/rating/availability. Excludes blocked pairs (both directions), blocked users, non-active skills. Chat enabled only when an `accepted` request exists.
5. **Exchange requests** — statuses `pending, countered, accepted, rejected, awaiting_confirmation, completed, terminated`. Receiver: accept / reject / counteroffer (`countered`, picks different skill from sender's offered list; final_requested stays the original ask). Sender: accept-change → `accepted`, reject-change → `rejected`. One **active** request per pair max (pending/countered/accepted/awaiting block new ones); exact-duplicate pending guard. Completion: either side marks complete → `awaiting_confirmation` → both confirm → `completed`; reject-completion returns to `accepted` with flags reset. Blocking auto-rejects active requests. Auto-terminate after 30 days of inactivity (`AUTO_EXPIRE_INACTIVE_SESSIONS`).
6. **Sessions** — Jitsi room + link generated on accept; `start_session` (from accepted/awaiting), live entry page with open/heartbeat (30 s window)/leave; complete-session requires `session_started_at` and sets `completed`; scheduling endpoints exist (`propose`/`extend`/`accept`, future datetime, sender proposes first) but **have no UI entry point in templates** (latent backend feature). Admin: live-state monitor, join, force-logout (web login session), force-end → `terminated`.
7. **Messaging** — text ≤2000 chars, optional attachment (upload endpoint returns URL; 13 extension types), `user`/`system` message types (`[SYSTEM]` prefix), read receipts, polling endpoint, unread counts, presence label from `last_seen_at` (active now < 90 s). No active-request requirement; block pairs forbidden both directions.
8. **Notifications** — types `request`, `completion_confirmation`, `rating`, `system`; type `message` reserved/filtered; list (latest 40), mark read (owner only), mark-all-read.
9. **Ratings** — 1–5 stars, optional feedback (required if `REQUIRE_FEEDBACK_SUBMISSION`), only for `completed` requests, one per (request, rater), flags `rated_by_sender/receiver`; average computed on the fly (not stored).
10. **Reports & blocking** — reasons `Spam/Abuse/Fake/Other`, description ≤1000, one active report per (reporter, target), attachments; admin state machine pending→reviewing→{warned|resolved|blocked}, blocked→unblock. Blocking: no self/admin blocks; auto-rejects active requests; excluded from search/matches/messaging/ratings/sessions.
11. **Admin** — dashboard metrics + trends, analytics (users, requests, skills supply/demand, weekday activity), synthesized activity logs (no log table), platform settings (6 runtime booleans), exports (CSV/JSON/XLSX), user management (block/delete/promote/demote), skill moderation (toggle status/delete-or-block), session monitor, report queue, feedback moderation.
12. **Chatbot** — `/api/chat` `{message}` → `{response, action}`; 500-char cap; 12 req/60 s; Groq model fallback chain; role-scoped runtime context and 24-item history; reset endpoint.

### Not implemented / latent (do not port as "features")
- Session scheduling UI (backend only — the mobile app implements scheduling **with** UI, as the schema/logic exists).
- `MAX_REPORTS_PER_USER_PER_DAY`, `ENABLE_SPAM_DETECTION`, `ALLOW_INSTANT_EXCHANGE_START`, `REQUIRE_MUTUAL_ACCEPTANCE` — defined, never enforced.
- `availability_score` / `level_similarity_score` — dead code, not part of matching.
- Email OTP resend/verify has no rate limiting (web); mobile port does **not** add a custom OTP system at all (uses Firebase Auth flows — see §5).

## 3. Data Model → Firestore Mapping

Design principles: document IDs enforce uniqueness constraints; composite IDs encode relationships; denormalize only what queries need; server timestamps via `FieldValue.serverTimestamp()`; pagination via `orderBy + startAfter + limit`.

| Firestore collection | Doc ID | Key fields | Replaces |
|---|---|---|---|
| `users/{uid}` | Firebase Auth UID (canonical identity — never trust client-provided IDs) | name, username (lowercase, unique), email, role (`user`\|`admin` — write-restricted), isBlocked, availability, availabilityStatus, bio, location, showEmailOnProfile, photoUrl, createdAt, lastSeenAt, ratingSum, ratingCount, completedExchanges, receivedRequestCount, acceptedRequestCount, fcmTokens map | `users` + on-the-fly aggregates |
| `usernames/{username}` | username string | `{ uid }` | unique username constraint |
| `skills/{skillId}` | auto | nameUpper (unique), nameDisplay, category, status (`active`\|`blocked`), createdAt | `skills` + `categories` (category as string field — the 290-row category table becomes a constant list in code) |
| `userSkills/{uid}_{skillId}_{kind}` | deterministic | uid, skillId, skillNameUpper, kind (`offered`\|`wanted`), level, category | `user_skills_offered/wanted` (+ union table unnecessary) |
| `exchangeRequests/{id}` | auto | senderUid, receiverUid, offeredSkill{Id,Name}, requestedSkill{Id,Name}, finalOfferedSkill{Id,Name}, finalRequestedSkill{Id,Name}, status, completion flags (isCompletedBySender/Receiver, senderConfirmed/receiverConfirmed, ratedBySender/Receiver), session fields (room, link, scheduledFor, proposedBy, confirmedAt, startedAt, completedAt, senderLastPingAt, receiverLastPingAt), createdAt, updatedAt, lastActivityAt | `requests` |
| `conversations/{uidA_uidB}` | sorted UIDs joined by `_` | participants[2], lastMessagePreview, lastMessageAt, lastMessageSenderUid, unreadA, unreadB, blockedAt | inbox query |
| `conversations/{id}/messages/{msgId}` | auto | senderUid, receiverUid, text (≤2000), type (`user`\|`system`), attachmentUrl, attachmentType, createdAt, readAt | `messages` |
| `reviews/{requestId}_{fromUid}` | deterministic → **prevents duplicate reviews at DB level** | exchangeRequestId, fromUid, toUid, rating (int 1–5), feedback, createdAt | `ratings` |
| `notifications/{id}` | auto | uid (recipient), message (≤255), type, route, isRead, createdAt | `notifications` |
| `reports/{id}` | auto | reporterUid, targetUid, reason, description (≤1000), attachments[], status, createdAt, updatedAt, reviewedAt | `user_reports` |
| `blocks/{blockerUid}_blockedUid` | deterministic | blockerUid, blockedUid, createdAt | `blocked_users` |
| `platformSettings/{key}` | key string | `{ enabled: bool }` — the 6 runtime flags | `platform_settings` |

Required composite indexes are declared in `firestore.indexes.json` (userSkills by kind+skillId, exchangeRequests by receiverUid+status+updatedAt, messages orderBy createdAt, etc.).

## 4. Business Rules Preserved (implemented as pure Dart, unit-tested)

The domain layer (`mobile/lib/domain/`) is **pure Dart with zero Firebase imports**, so every rule below is directly unit-testable and mirrors the web app exactly (with line references in code comments to `app.py`):

- `MatchingEngine` — reciprocal match requirement, level-compatibility points (30/25/20/10), pair score = rounded mean, strength = clamp(70+points, 0, 100), availability/block/active-status filters, sorts (best/latest/rating/availability), eligibility scoring for top-users.
- `RequestLifecycle` — the full status state machine: who may act, from which status, flag resets on each transition, awaiting-confirmation → completed when both confirmed, reject-completion → accepted with flags cleared, one-active-request-per-pair rule, duplicate-pending guard, auto-terminate after 30 days.
- `Validators` — username `^[a-z0-9_.]{3,30}$`, password ≥8, skill name (2–80, `[A-Z0-9+#.\-&/() ]+` after uppercase/whitespace-collapse), bio ≤300, location ≤120, message ≤2000, chatbot input ≤500, report description ≤1000, rating 1–5, availability enum.
- `TrustMetrics` — response rate, completion rate, badges (`Trusted User`, `Top Exchanger`) computed from received requests.
- `Presence.label` — Active now (<90 s), just now/minutes/hours, Last seen date-time.
- `ProfileCompletion` — image 25 + bio 25 + location 15 + offered 20 + wanted 15.

Deviations (documented, all additive):
- Matching executes **client-side** from two `userSkills` queries (my wanted ids → others' offered; my offered ids → others' wanted) — same output as the SQL intersection, no server code needed.
- Rating averages are **maintained incrementally** (ratingSum/ratingCount on `users`) instead of recomputed per page — transactional write on review submit.
- Session scheduling gets a UI in mobile (backend-verified logic: future datetime, sender proposes first, other accepts).

## 5. Firebase Architecture

**Services in use (all free-tier compatible):**
- **Authentication** (Email/Password): registration, login, logout, `sendEmailVerification` (replaces the custom numeric email OTP — Firebase's supported flow per migration requirements), `sendPasswordResetEmail`, auth-state stream drives navigation. Firebase UID is the canonical user id.
- **Cloud Firestore** (Spark): primary datastore per §3.
- **Firebase Storage** (Spark, 1 GB): avatars (`users/{uid}/avatar.jpg`, ≤2 MB, image/*) and chat/report attachments (13 allowed extensions, ≤10 MB enforced by rules).
- **Cloud Messaging**: client-side plumbing — token registration under `users/{uid}.fcmTokens`, foreground message display. **Push dispatch requires a server** (Cloud Functions on the Blaze plan); until enabled, notifications are in-app only (documented, not silently omitted).
- **App Check** (optional, off by default): scaffolded for SafetyNet/Play Integrity when the app is distributed.

**Requires billing (Blaze) — explicitly out of scope for v1, documented for later:** Cloud Functions (trusted-server fan-out for notifications, moderation automation, aggregate maintenance). On Spark, notification records are written client-side under strict rules (see §6) — the trade-off and the upgrade path are documented.

**Security model:** Firestore Rules + Storage Rules are the authorization source of truth (users cannot self-promote role, participants-only access to requests/messages/reviews, review eligibility checked against the request document via `get()`). Client-side guards mirror rules for UX, never as the only defense.

**Assistant (chatbot):** the Groq API key never ships in the app. `AssistantRepository` calls the existing Flask endpoint `POST /api/chat` when `ASSISTANT_API_BASE_URL` is provided at build time (`--dart-define`); without it the assistant screen shows a configured-off notice. The Flask app continues to own the key and its rate limiting.

**Web app:** untouched. The Flask/MySQL web application (including its admin dashboard) keeps running independently; the mobile app is a separate Firebase-backed client with its own user directory (documented consequence: web and mobile users live in separate data stores until a future consolidation — a deliberate constraint of this migration's "no MySQL server" requirement).

## 6. Phased Implementation Plan & Progress

| Phase | Scope | Status |
|---|---|---|
| 0 | Repo audit + this document | ✅ Done |
| 1 | Flutter project scaffold (`mobile/`), theme, routing, Riverpod, error/loading/empty states | ✅ Done |
| 2 | Domain layer (models, matching, lifecycle, validators, trust metrics) + unit tests | ✅ Done |
| 3 | Firebase init (emulator-first), repositories behind interfaces, fakes for tests | ✅ Done |
| 4 | Auth feature (welcome, register, login, email verification, password reset, logout, guards) + tests | ✅ Done |
| 5 | Profile + skills features + tests | ✅ Done |
| 6 | Discovery (search) + matching + tests | ✅ Done |
| 7 | Exchange requests (full lifecycle + counteroffers) + tests | ✅ Done |
| 8 | Sessions (scheduling, entry, heartbeat, complete) | ✅ Done |
| 9 | Chat (conversations, thread, attachments, read receipts) + notifications | ✅ Done |
| 10 | Ratings, reports, blocking | ✅ Done |
| 11 | AI assistant (Flask proxy) | ✅ Done |
| 12 | Security rules + Storage rules + indexes + emulator test harness | ✅ Done (rules unit-testable harness pending Java for emulator) |
| 13 | Widget tests for key screens | ✅ Done |
| 14 | Integration tests (`integration_test/`) | ⚠️ Written; execution requires a device/emulator or Firebase Emulator (Java) — see §8 |
| 15 | Docs: `mobile/README.md`, setup guide, checklist | ✅ Done |

## 7. Environment Verification (actual, this machine)

| Tool | Status |
|---|---|
| Flutter SDK | **3.47.8 stable installed during this session** at `~/flutter` (Dart 3.13.7) |
| Android SDK | Version 36.0.0 present; `cmdline-tools`/licenses unresolved (affects `flutter doctor` only — see §8) |
| Java | **Not installed** — Firebase Emulator Suite blocked; exact commands documented |
| Node.js | v24.19.0 — Firebase CLI installable (`npm i -g firebase-tools`) |
| Python | 3.14.7 (existing Flask app unaffected) |

## 8. Honest Test-Status Ledger

Categories: **Implemented** (code exists), **Tested** (test ran and passed in this environment), **Blocked** (cannot run here — missing tool, exact blocker documented).

**Actual commands run and results (this session):**

- `flutter pub get` — resolved all pinned versions cleanly (Riverpod 2.6.1, go_router 14.8.1, cloud_firestore 5.x family).
- `flutter analyze` — **0 errors, 0 warnings** (3 cosmetic `prefer_const` infos remain in test fixtures; the lint suggestion is not applicable there because the fixtures contain `DateTime`).
- `flutter test` — **134/134 passed** across 10 test files:
  - `test/domain/validators_test.dart` — every web validation rule (username regex, password ≥8, skill charset, message/chat/report limits, rating bounds, normalization).
  - `test/domain/matching_engine_test.dart` — level-compatibility tiers (30/25/20/10), reciprocal-match requirement, pair-score math, strength clamping, all filters (query/category/level/availability), all four sort orders, top-user eligibility thresholds.
  - `test/domain/request_lifecycle_test.dart` — creation guards (self/blocked/duplicate/active-pair), receiver-only accept/reject, counter-offer rules incl. same-skill refusal, sender-only counter responses, completion handshake (single/double/reject), non-participant lockout for every action, auto-terminate (stale/fresh/disabled/terminal), session scheduling guards, `completeSession` preconditions, block-forced rejection mapping.
  - `test/domain/models_json_test.dart` — Firestore round-trips for all 10 models, epoch-sentinel cleared dates, deterministic ids (review uniqueness, conversation, blocks), report admin state machine.
  - `test/domain/trust_metrics_test.dart` — badge thresholds, presence labels, profile completion weights.
  - `test/features/auth_controller_test.dart` — register/login/reset/delete flows incl. the closed-registration gate, blocked accounts, error mapping.
  - `test/widget/*` — login/register validation UX (real screens + fake auth repo), chat thread rendering (user + system bubbles, timestamps, read-marking, sending), requests list rendering, shared widgets.

**Blocked (with exact unblock commands):**

- Firebase Emulator Suite runtime testing (auth flows, Firestore rules, storage): needs Java — `winget install EclipseAdoptium.Temurin.17.JRE` then `firebase emulators:start`.
- `integration_test/app_flow_test.dart` (written; covers register→verification-gate and seeded login→home-shell): needs the emulators above plus any device target (`-d chrome` works with Flutter web enabled).
- Android APK build: `flutter build apk --debug` was attempted; outcome recorded in the final report (Gradle/SDK licensing is the open question).
- FCM push dispatch: requires Cloud Functions (Blaze plan) — intentionally deferred; client-side token plumbing is in place and in-app notifications work on Spark.

## 9. Setup Quick Reference (full guide in `mobile/README.md`)

1. `cd mobile && flutter pub get`
2. Create a Firebase project (console steps in README), register an Android app, drop `firebase_options.dart` via `flutterfire configure` (or use the provided emulator defaults for local dev without any Firebase project).
3. Emulator-only local run: `flutter run --dart-define=USE_FIREBASE_EMULATOR=true` with `firebase emulators:start` (needs Java).
4. Tests: `flutter test` (unit + widget), `flutter test integration_test` (needs emulator/device).
5. Assistant: `flutter run --dart-define=ASSISTANT_API_BASE_URL=https://your-flask-host`.
