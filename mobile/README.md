# SkillSwap Mobile (Flutter + Firebase + Cloudinary)

The mobile client for SkillSwap — a peer-to-peer skill-exchange platform
("teach what you know, learn what you need"). Flutter, Material 3, Riverpod,
GoRouter, FlutterFire (Auth + Firestore) and Cloudinary for image uploads.

**No Firebase Storage and no paid services are required.** Firebase handles
authentication and data; Cloudinary (free tier) handles profile pictures and
chat attachments.

---

## Feature checklist (implementation status)

### Smart features (AI, via Groq — key in the git-ignored config file)

- **AI learning plan** — on any accepted exchange, one tap generates a
  structured 4-week curriculum (weekly focus, goals, session ideas,
  resources) saved onto the exchange document and viewable/regenerable by
  both partners.
- **"Why we matched you"** — tap the match % on any match card for a plain-
  language breakdown of the engine's level-compatibility points.
- **Smart replies** — three AI-suggested short replies above the chat
  composer when it's your turn to speak.
- **Review tone screen** — harsh feedback drafts get a constructive rewording
  nudge before submission; reviews posted anyway carry an admin-visible flag.
- **New-match alerts** — when someone adds a skill you listed as wanted,
  you get a notification ("A new Python teacher just joined").

### Exchange depth

- **Shared learning log** — per-exchange notes tab both partners write
  (what was covered, homework, links) — a portfolio of the exchange.
- **Exchange again** — one tap on a completed exchange to re-request the
  same person with the same skill pair (direction-aware).

### Matching & discovery

- **Saved people** — bookmark profiles and revisit them from your profile.
- **Skill demand radar** — the most-wanted skills platform-wide, on Explore,
  so users know what's worth teaching.
- **Streaks & weekly goal** — exchange streak + weekly goal pill on Home.

### Sessions (one per exchange)

- Exactly one session per exchange: when the swap completes (or the exchange
  is terminated) the Jitsi meeting link is **deactivated** — the room fields
  are cleared, the session screen shows "Session ended", and a system chat
  message tells both partners the link is closed.

### Push notifications (app closed)

- The services proxy (`tools/email-service/server.py`) now also dispatches
  FCM pushes: the app relays every in-app notification through
  `POST /api/push/send` with the shared key; the server looks up the
  recipient's `fcmToken` and delivers via Firebase Cloud Messaging. Admins
  can broadcast to every device from Admin → Platform settings. Setup: drop
  a service-account JSON next to the server (`FIREBASE_SERVICE_ACCOUNT`
  env or `service-account.json`) — the `firebase-admin` dependency is
  already in `requirements.txt`. Without it, in-app notifications work
  exactly as before.

### Trust & safety

- **Skill endorsements** — partners of a completed exchange can vouch for
  each other's offered skills (one per skill per person, enforced by the
  deterministic document id and verified against the completed exchange in
  the security rules). Endorsements render on profiles with the endorsers'
  names.
- **Availability preferences** — pick preferred days and times in Edit
  profile; when proposing a session outside them the scheduler shows a soft
  "outside their usual availability" hint (never a block).



- **First-launch guided tour** — five-step walkthrough of the tabs, shown once.
- **Launcher shortcuts** — long-press the app icon for Matches / Messages /
  Explore.
- **Lifecycle emails** — optional welcome / account-deleted emails through
  the tiny email proxy in `tools/email-service/` (see below).



| Feature | Status | Tested |
|---|---|---|
| Register / login (email **or** username) / logout | ✅ | ✅ unit + widget |
| **Continue with Google** (first sign-in auto-creates profile + username) | ✅ | ✅ widget |
| Email verification gate (Firebase email flow) | ✅ | ✅ unit (controller) |
| Password reset email | ✅ | ✅ unit |
| Account deletion with password + cascade | ✅ | ✅ unit (fake) |
| Profile view/edit: bio, location, availability, email visibility | ✅ | ✅ |
| **Profile picture upload (Cloudinary, jpg/png ≤2 MB)** | ✅ | ✅ unit (client) |
| Skills: offered/wanted, levels, 10-per-list cap, blocked-skill guard | ✅ | ✅ unit |
| Catalog browse + prefix search (**name + username** people search) | ✅ | needs Firebase |
| Matching engine (reciprocal, level points, filters, sorts) | ✅ | ✅ 10 unit tests |
| Exchange requests: full lifecycle incl. counter-offers | ✅ | ✅ 20+ unit tests |
| Completion handshake, sessions, scheduling, auto-expire | ✅ | ✅ unit |
| **Jitsi meetings: real launch + copy/share link + presence heartbeat** | ✅ | needs device |
| Chat: conversations, messages, **attachments (Cloudinary, tap to open)**, read receipts | ✅ | ✅ widget |
| Home dashboard: weekly stats, 7-day trend, recent feedback & activity | ✅ | needs Firebase |
| Notifications, reviews, **reports with proof attachments**, blocking | ✅ | ✅ unit |
| Trust badges: Trusted User, Top Exchanger, Active User, Top Rated | ✅ | ✅ unit (metrics) |
| Admin: dashboard, reports (+attachments), users (filters/insights/promote), skills, **session monitor (join/copy/history)**, settings (**data export CSV/JSON**) | ✅ | needs Firebase |
| **Admin analytics (KPIs + 4 charts), activity logs, alerts, feedback moderation, exchanges monitor** | ✅ | needs Firebase |
| AI assistant (Flask `/api/chat` proxy — key stays server-side) | ✅ | ✅ validation unit |
| Firestore security rules + composite indexes | ✅ | runtime check needs emulators |
| FCM push notifications | ⚠️ token plumbing only — dispatch needs Cloud Functions (Blaze) |

---

## Project layout

```
mobile/
  lib/
    core/         config, constants, errors, routing, theme, shared widgets
    domain/       pure-Dart models + business logic (no Firebase imports)
    services/
      cloudinary/   unsigned upload client (avatars + attachments)
      firebase/     bootstrap (emulator support), providers
      repositories/ auth, user, skills, matching, requests, chat, admin, …
    features/     auth, home, discovery, matching, requests, sessions,
                  chat, notifications, reviews, settings, assistant, admin
  test/           unit + widget tests (all passing — run `flutter test`)
  integration_test/ emulator-driven end-to-end flow
  firestore.rules / firestore.indexes.json / firebase.json
```

---

# Setup guide (beginner-friendly, free services only)

## Step 1 — Create the Firebase project

1. Go to <https://console.firebase.google.com> → **Add project**.
2. Name it (e.g. `skillswap-app`) → Continue → Analytics optional → Create.
3. Stay on the free **Spark** plan. Never click "Upgrade".

## Step 2 — Enable Email/Password Authentication

1. Left menu → **Build → Authentication → Get started**.
2. Tab **Sign-in method** → **Email/Password** → toggle **Enable** → Save.

## Step 3 — Create Firestore + deploy rules and indexes

1. **Build → Firestore Database → Create database** → *Production mode* →
   pick a region → Enable. (Ignore any "Storage" prompts — you do NOT need
   Firebase Storage.)
2. Install the Firebase CLI once and deploy this project's security rules
   and indexes (they are files in `mobile/`):

   ```bash
   npm install -g firebase-tools
   firebase login
   cd mobile
   firebase deploy --only firestore:rules,firestore:indexes --project skillswap-app-afb86
   ```

## Step 4 — Register the Android app

**Build → Project settings → Your apps → Android icon**:

- Package name: **`com.skillswap.skillswap_mobile`** (this matches the
  `applicationId` in `mobile/android/app/build.gradle.kts`).
- App nickname: anything (e.g. SkillSwap). Debug SHA-1: leave empty.
- Click **Register app**.

## Step 5 — Install google-services.json

1. On the registration page (or Project settings → Your app), download
   **`google-services.json`**.
2. Place it at **`mobile/android/app/google-services.json`**.
   (The app currently initializes Firebase through `--dart-define` values —
   Step 7 — so the file is a safe, conventional addition; some Firebase
   services and future tooling expect it there.)

## Step 6 — Create the Cloudinary account and upload preset

Cloudinary stores profile pictures and chat attachments (Firebase Storage
would require a billing upgrade; Cloudinary's free tier does not).

1. Sign up at <https://cloudinary.com> (free plan — no credit card).
2. From the dashboard note your **Cloud name** (Account Details, top-right).
3. Go to **Settings → Upload → Upload presets → Add upload preset**:
   - **Preset name**: e.g. `skillswap_uploads` (copy it exactly).
   - **Signing mode**: **Unsigned** ← important; no API secret ever ships
     inside the app.
   - **Folder** (optional): `skillswap` — the app also sends its own folder
     per upload (`skillswap/avatars/<uid>`, `skillswap/attachments/<uid>`).
   - Restrictions (recommended): **Allowed formats** =
     `jpg,jpeg,png,gif,webp,pdf,doc,docx,txt,mp3,wav,mp4,zip,rar`;
     **Max file size** ≈ `10 MB`. The app enforces the same limits
     client-side before uploading.
4. Save the preset.

### The exact Cloudinary values you need

| Value | Where to find it | Used in |
|---|---|---|
| `CLOUDINARY_CLOUD_NAME` | Dashboard → Account Details → *Cloud name* | `--dart-define` |
| `CLOUDINARY_UPLOAD_PRESET` | Settings → Upload → your preset's name | `--dart-define` |

**Security model:** unsigned uploads use only these two public identifiers;
the API **secret** never enters the app. Anyone holding the preset name can
upload within its format/size restrictions — the accepted trade-off for a
free student project. Locked-down uploads (signed requests, deleting
replaced avatars) would require a small backend holding the API secret
(a Cloud Function on the Blaze plan, or the project's old Flask app) — add
that only if the app goes public.

## Step 7 — Configure Firebase + Cloudinary values (fill ONE file, once)

Open **`mobile/lib/core/config/app_config_values.dart`** and paste your
values into the empty strings. After saving, plain `flutter run` (or the
Android Studio ▶ button) works forever — nothing else to type.

Get the Firebase values from **Project settings → Your apps → the Android
app → `google-services.json`** (open it with any text editor):

| `--dart-define` key | Where in google-services.json |
|---|---|
| `FIREBASE_API_KEY` | `client[0].api_key.current_key` |
| `FIREBASE_PROJECT_ID` | `project_info.project_id` (e.g. `skillswap-app-afb86`) |
| `FIREBASE_APP_ID` | `client[0].mobilesdk_app_id` (starts with `1:`) |
| `FIREBASE_MESSAGING_SENDER_ID` | `project_info.project_number` |

> `FIREBASE_STORAGE_BUCKET` is **no longer needed** — the app does not use
> Firebase Storage (Cloudinary handles uploads), and Firebase's Android
> options work fine without a storage bucket. It was removed from the run
> command and from the initialization code.

## Step 8 — Run the app on your physical Android phone

1. Open the **`mobile/`** folder in Android Studio (Flutter plugin
   required).
2. On the phone: Settings → About → tap **Build number** 7× → Developer
   options → enable **USB debugging** → connect → accept the popup.
3. Select the phone in Android Studio's device dropdown.
4. From the terminal (Android Studio's Terminal tab is fine):

   ```bash
   flutter run
   ```

   That's the whole command — the values from Step 7 ship inside the app.
   (Power users can still override any value per-run with
   `--dart-define=...` flags, e.g. `--dart-define=CLOUDINARY_CLOUD_NAME=x`.)

5. Register → verify your email from the inbox → tap **"I've verified"** →
   you're on the home screen.

### Optional extras

- **Google Sign-In**: in Firebase Console → Authentication → Sign-in method,
  enable **Google**. Then Project settings → Your apps → *Add fingerprint* →
  paste your debug SHA-1 (get it with
  `keytool -list -v -keystore %USERPROFILE%\.android\debug.keystore -alias androiddebugkey -storepass android`).
  Finally set `googleServerClientId` in `app_config_values.dart` — it is the
  `oauth_client` entry with `"client_type": 3` inside google-services.json.
  The "Continue with Google" button then appears on Login/Register.
- **Make yourself admin**: Firestore → `users` → your document → set
  `role` = `admin` (or `super_admin` to allow promote/demote). The admin
  area then appears behind the shield icon on your Profile.
- **AI assistant (direct Groq, development only)**: pass the key at build
  time — `flutter run --dart-define=GROQ_API_KEY=gsk_...`. The key is a real
  secret: never commit it and never ship it inside a release APK (anyone can
  extract it from an APK and run up your Groq bill).
- **AI assistant (proxy backend, production)**: route chat through a small
  server that holds the key — fill `assistantApiBaseUrl` in
  `app_config_values.dart` (e.g. `https://your-flask-host`) or point the
  build at it with `--dart-define=ASSISTANT_API_BASE_URL=...`. The client
  calls `POST {base}/api/chat`; without either setting the assistant screen
  shows a configured-off notice.
- **100% local development** (no Firebase project at all): install Java 11+,
  run `firebase emulators:start --only auth,firestore` from `mobile/`, then
  `flutter run --dart-define=USE_FIREBASE_EMULATOR=true` (an Android
  *emulator* reaches the host automatically; a physical phone needs
  `--dart-define=EMULATOR_HOST=<your-PC-LAN-IP>`).

## Verify the code

```bash
cd mobile
flutter analyze   # 0 errors expected
flutter test      # all tests passing
```

## Troubleshooting

| Symptom | Fix |
|---|---|
| "SkillSwap needs configuration" screen | Firebase dart-defines missing (Step 7) |
| `permission-denied` on Firestore | Deploy the rules (Step 3); check you're signed in |
| `failed-precondition` on a query | Deploy `firestore.indexes.json` (Step 3) |
| "Cloudinary is not configured" when uploading | Add the two CLOUDINARY defines (Step 7) |
| Cloudinary "File format not allowed" | Your preset's allowed-formats is stricter than the app's — align it with Step 6 |
| Assistant says not configured | Add `ASSISTANT_API_BASE_URL` (proxy) or `--dart-define=GROQ_API_KEY=...` (direct, dev only) |
| Web: uniform gray slab instead of the app (worst under DevTools device emulation) | Chromium/Flutter-web presentation failure (GPU context loss or stalled compositor) — **not an app bug**. The bootstrap watchdog (`web/index.html`) auto-reloads up to twice per session. Manual: F5 / Ctrl+Shift+R. Prevent: reload the page *after* enabling device emulation; prefer real window resizing for responsive testing; build with `flutter build web --release --pwa-strategy=none` (no service worker — a stale cached bundle causes the same gray slab) and serve with `python serve_nocache.py` from the repo root |

## Free-tier notes (verified Oct 2026)

- Firebase Auth (email/password) + Cloud Firestore: free **Spark** plan
  (Firestore ≈ 50K reads / 20K writes per day) — far beyond a student
  project's needs. **No Firebase Storage is used.**
- Cloudinary free plan: 25 credits/month (~25 GB storage or bandwidth) —
  plenty for avatars and chat attachments.
- Cloud Functions (push-notification dispatch, signed Cloudinary uploads)
  would require the Blaze plan — deliberately not used; Blaze keeps the
  same free quotas if you ever upgrade.

## Lifecycle emails (welcome, account deleted, …)

**Already automatic (no setup):** Firebase Auth sends the email-verification
link and password-reset emails from your project's default sender. You can
restyle the wording in Firebase Console → Authentication → Templates.

**Optional lifecycle emails** (welcome on sign-up, "account deleted"
confirmation) go through a tiny email proxy so the Gmail credentials never
enter the APK:

1. Set up a Gmail App Password: Google Account → Security → 2-Step
   Verification → App passwords (use `skillswap.support0@gmail.com`).
2. Run or host `tools/email-service/server.py` (instructions in its header
   comment; Render's free tier works). It exposes one authenticated endpoint,
   `POST /api/email/send`, with your Gmail app password in *its* environment.
3. Point the app at it in `app_config_values.dart`:
   `emailApiBaseUrl = 'https://your-host'` and `emailApiKey = <same key>`.

Unset (the default) → lifecycle emails are skipped silently and everything
else works exactly the same.

**Why not send directly from the app?** Embedding the Gmail app password in
the APK would hand the whole inbox to anyone who decompiles it. The proxy
keeps the credential server-side; the shared API key only allows sending
through the proxy's fixed templates and rate limits.

## Production release checklist

Everything below is wired up in the repo — follow it when cutting a release:

1. **Firestore security rules + indexes are deployed** (`firebase deploy
   --only firestore:rules,firestore:indexes`). The rules are the app's real
   authorization layer — never ship against default-open rules.
2. **Release signing**: create an upload keystore
   (`keytool -genkey -v -keystore android/key/skillswap-upload.jks -keyalg RSA
   -keysize 2048 -validity 10000 -alias skillswap`), then put its values in
   `android/key.properties`:

   ```properties
   storeFile=key/skillswap-upload.jks
   storePassword=...
   keyAlias=skillswap
   keyPassword=...
   ```

   Both files are git-ignored. With `key.properties` present, release builds
   are signed with the upload key; without it they fall back to the debug key
   (fine for local `flutter run --release`, never for the Play Store).
3. **R8 shrinking is on** for release builds (`minifyEnabled` +
   `shrinkResources` in `android/app/build.gradle.kts`, rules in
   `android/app/proguard-rules.pro`). After adding a plugin that uses
   reflection, test a release build end-to-end before publishing.
4. **Secrets**: the Groq API key must not be inside the app (use the proxy
   backend above). Firebase/Cloudinary client identifiers are public by
   design. If a secret ever lands in git history, rotate it — deletion is
   not enough.
5. **Build**: `flutter build appbundle --release` (Play Store) or
   `flutter build apk --release --split-per-abi` (sideload).
6. **Smoke-test the release build** (minified, signed) on a real device:
   register → verify email → add skills → match → request → accept → chat →
   complete → rate.

## Security notes

- **Firestore rules** are the authorization source of truth: participants
  only for chats/requests/reviews, admin-only moderation writes, enum and
  size validation on user-supplied fields, deterministic review ids so
  duplicates are impossible at the database level.
- **Android hardening**: cleartext HTTP is blocked (`network_security_config`),
  cloud backup and device transfer are excluded (`allowBackup=false` +
  data-extraction rules), and the release manifest declares the INTERNET
  permission (release APKs otherwise ship without network access — a classic
  silent failure).
- **Assistant key handling**: direct-to-Groq is a development convenience.
  For distribution, proxy through a server; the client repository already
  speaks the `POST /api/chat` contract.
