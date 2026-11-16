import '../../core/constants/app_constants.dart';

/// Input validation rules ported from the web app (normalize_username,
/// validate_skill_name, profile edit, messaging, reports, ratings).
class Validators {
  const Validators._();

  static final RegExp _usernameRegExp = RegExp(r'^[a-z0-9_.]{3,30}$');
  static final RegExp _emailRegExp =
      RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
  static final RegExp _skillNameRegExp = RegExp(r'^[A-Z0-9+#.\-&/() ]+$');

  /// Trim → lowercase; must match ^[a-z0-9_.]{3,30}$ (no spaces).
  static String? username(String? input) {
    final normalized = normalizeUsername(input);
    if (!_usernameRegExp.hasMatch(normalized)) {
      return 'Username must be 3–30 characters: lowercase letters, digits, '
          'dots or underscores.';
    }
    return null;
  }

  static String normalizeUsername(String? input) =>
      (input ?? '').trim().toLowerCase();

  static String? email(String? input) {
    final value = (input ?? '').trim().toLowerCase();
    if (value.isEmpty || !_emailRegExp.hasMatch(value)) {
      return 'Enter a valid email address.';
    }
    return null;
  }

  static String? password(String? input) {
    if ((input ?? '').length < AppConstants.passwordMinLength) {
      return 'Password must be at least ${AppConstants.passwordMinLength} characters.';
    }
    return null;
  }

  static String? name(String? input) {
    final value = (input ?? '').trim();
    if (value.isEmpty) return 'Enter your name.';
    if (value.length > AppConstants.nameMaxLength) {
      return 'Name is too long.';
    }
    return null;
  }

  static String? bio(String? input) {
    if ((input ?? '').length > AppConstants.bioMaxLength) {
      return 'Bio must be at most ${AppConstants.bioMaxLength} characters.';
    }
    return null;
  }

  static String? location(String? input) {
    if ((input ?? '').length > AppConstants.locationMaxLength) {
      return 'Location must be at most ${AppConstants.locationMaxLength} characters.';
    }
    return null;
  }

  /// Skill name: collapse whitespace → uppercase; 2–80 chars; restricted
  /// charset (web validate_skill_name).
  static String? skillName(String? input) {
    final normalized = normalizeSkillName(input);
    if (normalized.length < AppConstants.skillNameMinLength ||
        normalized.length > AppConstants.skillNameMaxLength) {
      return 'Skill name must be ${AppConstants.skillNameMinLength}–'
          '${AppConstants.skillNameMaxLength} characters.';
    }
    if (!_skillNameRegExp.hasMatch(normalized)) {
      return 'Skill name contains invalid characters.';
    }
    return null;
  }

  static String normalizeSkillName(String? input) =>
      (input ?? '').trim().toUpperCase().replaceAll(RegExp(r'\s+'), ' ');

  static String? message(String? input, {bool attachmentProvided = false}) {
    final value = (input ?? '').trim();
    if (value.isEmpty && !attachmentProvided) {
      return 'Type a message or attach a file.';
    }
    if (value.length > AppConstants.messageMaxLength) {
      return 'Messages are limited to ${AppConstants.messageMaxLength} characters.';
    }
    return null;
  }

  static String? chatMessage(String? input) {
    final value = (input ?? '').trim();
    if (value.isEmpty) return 'Please enter a message.';
    if (value.length > AppConstants.chatMessageMaxLength) {
      return 'Please keep your message under '
          '${AppConstants.chatMessageMaxLength} characters.';
    }
    return null;
  }

  static String? reportDescription(String? input) {
    final value = (input ?? '').trim();
    if (value.length > AppConstants.reportDescriptionMaxLength) {
      return 'Description must be at most '
          '${AppConstants.reportDescriptionMaxLength} characters.';
    }
    return null;
  }

  static String? feedback(String? input, {required bool required}) {
    final value = (input ?? '').trim();
    if (required && value.isEmpty) {
      return 'Please describe your experience.';
    }
    return null;
  }

  /// Integer 1..5 (web rating CheckConstraint).
  static int? rating(int? value) {
    if (value == null || value < 1 || value > 5) return null;
    return value;
  }
}
