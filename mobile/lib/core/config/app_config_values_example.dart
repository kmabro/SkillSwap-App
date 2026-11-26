/// TEMPLATE — copy this file to `app_config_values.dart` (same folder),
/// fill in your values there, and never commit the real one (it is
/// git-ignored, just like .env in the old web app).
///
///   cd mobile/lib/core/config
///   cp app_config_values_example.dart app_config_values.dart
///
/// After filling it once: plain `flutter run` (or Android Studio's ▶
/// button) just works — no terminal flags, ever. The values are compiled
/// into the APK that users install; end users never see any of this.
///
/// Are these secrets? NO — they are public client identifiers (the same
/// values inside google-services.json). Real security is enforced by the
/// Firestore security rules you deploy. Keeping them out of git is hygiene,
/// not secrecy.
class AppConfigValues {
  const AppConfigValues._();

  // ---- Designated administrator -------------------------------------------
  // Routing hint only; authorization is the role field on users/{uid}.
  // The matching firestore.rules clause lets this VERIFIED email claim admin.
  static const adminEmail = ''; // e.g. 'owner@gmail.com'

  // ---- Firebase (required) ------------------------------------------------
  static const firebaseApiKey = ''; // e.g. 'AIzaSy...'
  static const firebaseProjectId = ''; // e.g. 'skillswap-app-afb86'
  static const firebaseAppId = ''; // e.g. '1:1234567890:android:abcdef...'
  static const firebaseMessagingSenderId = ''; // e.g. '1234567890'

  // ---- Firebase Web app (for the hosted website build only) ---------------
  // Register a Web app in Firebase Console → Project settings → Your apps
  // and paste its appId here ('1:1234567890:web:...'). Leave empty to fall
  // back to the Android appId (fine for auth/firestore, not for push).
  static const firebaseWebAppId = '';

  // ---- Cloudinary (optional — uploads disabled until filled) -------------
  static const cloudinaryCloudName = '';
  static const cloudinaryUploadPreset = '';

  // ---- Google Sign-In (optional — button hidden until filled) ------------
  // Web client ID from google-services.json → oauth_client → the entry with
  // "client_type": 3 (...apps.googleusercontent.com). Also add your debug
  // SHA-1 in Firebase Console → Project settings → Your apps.
  static const googleServerClientId = '';

  // ---- AI assistant (Groq) ------------------------------------------------
  // The API key is a real secret: it lives only in this git-ignored file.
  // Keep the spend cap enabled at console.groq.com; for public distribution
  // proxy chat through a backend instead (see mobile/README.md).
  static const groqApiKey = ''; // e.g. 'gsk_...'
  // Updated Oct 2026: Groq retired the llama-3.x models (404 model_not_found)
  // — these are the current live models.
  static const groqModelPrimary = 'openai/gpt-oss-120b';
  static const groqModelFallbacks = 'openai/gpt-oss-20b,qwen/qwen3.8-27b';

  // ---- Lifecycle emails (optional) -----------------------------------------
  // Base URL + shared key of the SkillSwap email proxy (tools/email-service).
  // Leave empty to skip welcome/goodbye emails; Firebase auth emails are
  // independent of this.
  static String get emailApiBaseUrl => '';
  static const emailApiKey = '';

  // Legacy option: proxy the assistant through the Flask backend instead of
  // Groq direct.
  static const assistantApiBaseUrl = ''; // e.g. 'https://your-flask-host'
}
