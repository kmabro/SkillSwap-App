# SkillSwap — Mobile App (Flutter + Firebase + Cloudinary)

SkillSwap is a peer-to-peer skill-exchange platform: teach what you know,
learn what you need — no money involved.

This repository contains the **mobile app** (`mobile/`). The original
Flask/MySQL web app was removed from the working tree; it remains fully
recoverable from git history:

```bash
git checkout HEAD -- app.py templates static schema.sql requirements.txt
```

**Stack:** Firebase Auth + Firestore (free Spark plan) • Cloudinary for
profile pictures and chat attachments (free tier) • **no Firebase Storage,
no paid services**.

## Quick start (Android Studio + your phone)

Full beginner guide with screenshots-level detail: **[mobile/README.md](mobile/README.md)**
(Firebase project → Email/Password auth → Firestore + rules → Android app
registration → google-services.json → Cloudinary preset → run).

1. **Open** Android Studio → *Open* → select the `mobile/` folder
   (Flutter plugin required).
2. **Connect your phone**: Settings → About phone → tap *Build number*
   7× → Developer options → enable **USB debugging** → plug in → accept
   the popup. The phone appears in the device dropdown.
3. **Backend setup (one-time, free)**: create the Firebase project
   (e.g. `skillswap-app-afb86`), enable Email/Password auth, create
   Firestore, register the Android app with package
   `com.skillswap.skillswap_mobile`, and create a **Cloudinary unsigned
   upload preset** — exact clicks in [mobile/README.md](mobile/README.md)
   Steps 1–6.
4. **Deploy Firestore security rules + indexes** (one-time):

   ```bash
   npm install -g firebase-tools && firebase login
   cd mobile && firebase deploy --only firestore:rules,firestore:indexes --project skillswap-app-afb86
   ```

5. **Fill your config once**: open
   `mobile/lib/core/config/app_config_values.dart` and paste your values
   (Firebase: from `google-services.json` • Cloudinary: cloud name +
   unsigned preset — where to find each is documented inside that file).
   One-time, then forget it.

6. **Run** — from the Terminal tab in Android Studio:

   ```bash
   flutter run
   ```

   Or just press ▶. The config ships inside the app — and later inside the
   release APK that users install. End users never configure anything.

7. **Make yourself admin (optional)**: Firebase Console → Firestore →
   `users` → your user → set `role` to `admin`. The admin area then appears
   behind the shield icon on your Profile (dashboard, reports, users,
   skills, live sessions, platform settings).

8. **Google Sign-In (optional)**: enable Google in Authentication →
   Sign-in method; add your debug SHA-1 under Project settings → Your apps
   → *Add fingerprint*
   (`keytool -list -v -keystore %USERPROFILE%\.android\debug.keystore -alias androiddebugkey -storepass android`);
   set `googleServerClientId` in the config file (the `oauth_client` entry
   with `"client_type": 3` in google-services.json). Details in
   [mobile/README.md](mobile/README.md).

## Verify the code

```bash
cd mobile
flutter analyze   # 0 errors
flutter test      # all tests passing
```

## Docs

- **Full setup guide (Firebase, Cloudinary, emulators, assistant, APK):**
  [mobile/README.md](mobile/README.md)
- **Migration audit & architecture:** [docs/FLUTTER_FIREBASE_MIGRATION.md](docs/FLUTTER_FIREBASE_MIGRATION.md)

## Building the APK (do this after on-device testing)

```bash
cd mobile && flutter build apk --release
# → mobile/build/app/outputs/flutter-apk/app-release.apk
```

Release builds are R8-minified and signed with your upload keystore once
`android/key.properties` exists (debug-key fallback otherwise — never
publish that). The full **production release checklist and security notes**
live at the end of [mobile/README.md](mobile/README.md).
