import 'package:flutter/services.dart';

/// Subtle haptic feedback for key moments. Centralized so strength stays
/// consistent app-wide.
class Haptics {
  Haptics._();

  /// Light tick — button presses, sending a message, toggles.
  static void light() => HapticFeedback.lightImpact();

  /// Success — request accepted, exchange completed, saved.
  static void success() => HapticFeedback.mediumImpact();

  /// Warning/heavy — errors, destructive confirmations.
  static void heavy() => HapticFeedback.heavyImpact();

  /// Selection tick — chips, tabs, star ratings.
  static void selection() => HapticFeedback.selectionClick();
}
