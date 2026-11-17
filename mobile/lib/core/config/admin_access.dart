import 'app_config_values.dart';

/// Pure helpers for the designated administrator account.
///
/// IMPORTANT: this is a **routing / UX hint only**. It decides where the app
/// navigates after sign-in. Real authorization is always the `role` field on
/// `users/{uid}`, enforced by `firestore.rules` — never by an email string in
/// client code. The rules enforce the same designation with a verified email
/// claim so an account holder can claim the role once (see firestore.rules).
class AdminAccess {
  const AdminAccess._();

  static String normalize(String? value) =>
      (value ?? '').trim().toLowerCase();

  /// Whether [email] is the configured administrator account.
  static bool matches(String? email, String configuredEmail) {
    final expected = normalize(configuredEmail);
    return expected.isNotEmpty && normalize(email) == expected;
  }

  /// Uses the (git-ignored) local config value.
  static bool isDesignatedAdmin(String? email) =>
      matches(email, AppConfigValues.adminEmail);
}
