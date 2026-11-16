import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Material 3 theme for SkillSwap — a modern violet/magenta system built on
/// three ideas:
///
///  * **Bold type, tight tracking.** Plus Jakarta Sans with negative letter
///    spacing on large sizes, so headings read as designed rather than as
///    default Material.
///  * **Calm surfaces.** White cards on a very soft lavender canvas, hairline
///    borders instead of heavy shadows, generous corner radii (14–20).
///  * **One accent.** The brand gradient is reserved for primary actions and
///    hero moments; everything else stays neutral so the accent keeps its
///    impact.
class AppTheme {
  AppTheme._();

  /// Brand typeface — every ThemeData below sets it; widgets that build
  /// bare TextStyles outside the theme should reference this too.
  static const fontFamily = 'PlusJakartaSans';

  // Brand palette — deep violet primary with an electric purple accent on a
  // lavender canvas.
  static const primaryColor = Color(0xFF7515D5); // deep violet
  static const secondaryColor = Color(0xFFA020F0); // electric purple
  static const backgroundColor = Color(0xFFF8F6FC); // very light lavender
  static const textColor = Color(0xFF211A2E); // deep charcoal
  static const mutedColor = Color(0xFF898397); // secondary text
  static const accentLavender = Color(0xFFDCC3FF); // soft lavender accent

  static const seedColor = primaryColor;

  // Semantic accents (status chips, stats, badges).
  static const successColor = Color(0xFF32C985); // fresh green
  static const warningColor = Color(0xFFFFB547); // warm amber
  static const dangerColor = Color(0xFFE4572E);
  static const infoColor = Color(0xFF2E86AB);

  // Lightened accents for content sitting on the brand gradient (the home
  // hero), where full-saturation semantic colors lose contrast.
  static const onBrandSuccess = Color(0xFF9BF5D2);
  static const onBrandWarning = Color(0xFFFFDCA8);
  static const onBrandStar = Color(0xFFFFD54F);

  // Dark palette — deep purple-black surfaces with violet highlights.
  static const darkBackground = Color(0xFF120D1B);
  static const darkSurface = Color(0xFF1B1428);
  static const darkMenu = Color(0xFF261C38);
  static const darkText = Color(0xFFEDE7F6);
  static const darkAccent = Color(0xFFC9A0F5);

  /// Shared corner language: fields 14, cards 20, sheets 24, pills 999.
  static const _radiusField = BorderRadius.all(Radius.circular(14));

  static ThemeData get light {
    final scheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      primary: primaryColor,
      onPrimary: Colors.white,
      secondary: secondaryColor,
      onSecondary: Colors.white,
      surface: Colors.white,
      onSurface: textColor,
      surfaceContainerHighest: const Color(0xFFF4EEFC),
      outlineVariant: const Color(0x14211530),
      error: dangerColor,
    );
    return ThemeData(
      useMaterial3: true,
      fontFamily: fontFamily,
      colorScheme: scheme,
      scaffoldBackgroundColor: backgroundColor,
      textTheme: _textTheme(textColor),
      // Sparkle ripple on modern Android (falls back to the standard ink
      // ripple elsewhere) — a subtle "premium" touch on every tap target.
      splashFactory: InkSparkle.splashFactory,
      visualDensity: VisualDensity.standard,
      pageTransitionsTheme: _transitions,
      inputDecorationTheme: _inputTheme(
        fill: Colors.white,
        border: const Color(0x1A1E1430),
        focused: primaryColor,
        error: dangerColor,
        hint: const Color(0x991E1430),
      ),
      filledButtonTheme: _filledButtonTheme,
      outlinedButtonTheme: _outlinedButtonTheme(primaryColor),
      textButtonTheme: _textButtonTheme(primaryColor),
      cardTheme: _cardTheme(Colors.white, const Color(0x0F1E1430)),
      listTileTheme: _listTileTheme(primaryColor, textColor),
      dividerTheme: const DividerThemeData(
        color: Color(0x0F1E1430),
        thickness: 1,
        space: 1,
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        elevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      chipTheme: _chipTheme(
        label: textColor,
        background: const Color(0xFFF4EEFC),
        border: const Color(0x141E1430),
        selected: const Color(0xFFE9C6FF),
      ),
      appBarTheme: _appBarTheme(primaryColor),
      tabBarTheme: const TabBarThemeData(
        labelColor: Colors.white,
        unselectedLabelColor: Colors.white70,
        indicatorColor: Colors.white,
        indicatorSize: TabBarIndicatorSize.tab,
        dividerColor: Colors.transparent,
        labelStyle: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
        unselectedLabelStyle:
            TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
      ),
      // Menus, dialogs and dropdowns: white surfaces with plum text so
      // option text is always readable (never white-on-white).
      popupMenuTheme: PopupMenuThemeData(
        color: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(
            color: textColor, fontSize: 14, fontWeight: FontWeight.w600),
      ),
      dropdownMenuTheme: const DropdownMenuThemeData(
        textStyle: TextStyle(color: textColor),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 12,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        titleTextStyle: const TextStyle(
            color: textColor, fontSize: 19, fontWeight: FontWeight.w800),
        contentTextStyle:
            TextStyle(color: textColor.withValues(alpha: 0.75), fontSize: 14.5),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: Color(0x331E1430),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: textColor,
        elevation: 6,
        contentTextStyle: const TextStyle(
            color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: primaryColor,
        linearTrackColor: Color(0x1A7B16D1),
        circularTrackColor: Color(0x1A7B16D1),
        linearMinHeight: 6,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: scheme.secondaryContainer,
        elevation: 3,
        labelTextStyle: const WidgetStatePropertyAll(
          TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ),
      segmentedButtonTheme: _segmentedTheme(
        primaryColor,
        const Color(0xFFF4EEFC),
        const Color(0x141E1430),
      ),
      badgeTheme: const BadgeThemeData(
        backgroundColor: primaryColor,
        textColor: Colors.white,
      ),
      sliderTheme: const SliderThemeData(
        activeTrackColor: primaryColor,
        inactiveTrackColor: Color(0x1A7B16D1),
        thumbColor: Colors.white,
        overlayColor: Color(0x147B16D1),
        valueIndicatorColor: textColor,
        trackHeight: 5,
        thumbShape: RoundSliderThumbShape(elevation: 3, enabledThumbRadius: 8),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: const WidgetStatePropertyAll(Colors.white),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return primaryColor;
          return const Color(0x2E1E1430);
        }),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
        overlayColor: const WidgetStatePropertyAll(Color(0x0F7B16D1)),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return primaryColor;
          return Colors.transparent;
        }),
        checkColor: const WidgetStatePropertyAll(Colors.white),
        side: const BorderSide(color: Color(0x591E1430), width: 1.6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: primaryColor,
        headerForegroundColor: Colors.white,
        headerHeadlineStyle: const TextStyle(
            fontWeight: FontWeight.w800, fontSize: 17, letterSpacing: -0.2),
        weekdayStyle: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 12,
            color: Color(0x991E1430)),
        dayStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        todayBackgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return primaryColor;
          return const Color(0x147B16D1);
        }),
        todayForegroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.white;
          return primaryColor;
        }),
        dayBackgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return primaryColor;
          return null;
        }),
        dayForegroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.white;
          return null;
        }),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: Colors.white,
        elevation: 12,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        hourMinuteTextColor: textColor,
        hourMinuteColor: WidgetStateColor.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return primaryColor;
          return const Color(0xFFF4EEFC);
        }),
        dialBackgroundColor: const Color(0xFFF4EEFC),
        dialHandColor: primaryColor,
        dialTextColor: textColor,
        dayPeriodColor: const Color(0xFFE9C6FF),
        dayPeriodTextColor: textColor,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: const Color(0xF01E1430),
          borderRadius: BorderRadius.circular(8),
        ),
        textStyle: const TextStyle(
            color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        margin: const EdgeInsets.symmetric(horizontal: 24),
        preferBelow: true,
      ),
      scrollbarTheme: const ScrollbarThemeData(
        thickness: WidgetStatePropertyAll(5),
        radius: Radius.circular(10),
        thumbColor: WidgetStatePropertyAll(Color(0x2E1E1430)),
        crossAxisMargin: 4,
        mainAxisMargin: 4,
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: const WidgetStatePropertyAll(Colors.white),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          elevation: const WidgetStatePropertyAll(8),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
          padding: const WidgetStatePropertyAll(
              EdgeInsets.symmetric(vertical: 6)),
        ),
      ),
      expansionTileTheme: const ExpansionTileThemeData(
        backgroundColor: Colors.transparent,
        collapsedBackgroundColor: Colors.transparent,
        iconColor: primaryColor,
        textColor: textColor,
        shape: Border(),
        collapsedShape: Border(),
      ),
    );
  }

  static ThemeData get dark {
    final scheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: Brightness.dark,
      primary: darkAccent,
      onPrimary: const Color(0xFF21102F),
      secondary: const Color(0xFFE879F9),
      onSecondary: const Color(0xFF21102F),
      surface: darkSurface,
      onSurface: darkText,
      surfaceContainerHighest: const Color(0xFF2A2136),
      outlineVariant: const Color(0x1AFFFFFF),
      error: const Color(0xFFFF8A80),
    );
    return ThemeData(
      useMaterial3: true,
      fontFamily: fontFamily,
      colorScheme: scheme,
      scaffoldBackgroundColor: darkBackground,
      textTheme: _textTheme(darkText),
      splashFactory: InkSparkle.splashFactory,
      visualDensity: VisualDensity.standard,
      pageTransitionsTheme: _transitions,
      inputDecorationTheme: _inputTheme(
        fill: const Color(0x0DFFFFFF),
        border: const Color(0x2EFFFFFF),
        focused: darkAccent,
        error: const Color(0xFFFF8A80),
        hint: const Color(0x99EDE7F6),
      ),
      filledButtonTheme: _filledButtonTheme,
      outlinedButtonTheme: _outlinedButtonTheme(darkAccent),
      textButtonTheme: _textButtonTheme(darkAccent),
      cardTheme: _cardTheme(darkSurface, const Color(0x1A000000)),
      listTileTheme: _listTileTheme(darkAccent, darkText),
      dividerTheme: const DividerThemeData(
        color: Color(0x14FFFFFF),
        thickness: 1,
        space: 1,
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        elevation: 4,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(18))),
      ),
      chipTheme: _chipTheme(
        label: const Color(0xFFEFE7F8),
        background: const Color(0xFF2A2136),
        border: const Color(0x1FFFFFFF),
        selected: const Color(0xFF9A5CE8),
      ),
      appBarTheme: _appBarTheme(primaryColor),
      tabBarTheme: const TabBarThemeData(
        labelColor: Colors.white,
        unselectedLabelColor: Colors.white70,
        indicatorColor: Colors.white,
        indicatorSize: TabBarIndicatorSize.tab,
        dividerColor: Colors.transparent,
        labelStyle: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
        unselectedLabelStyle:
            TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: darkMenu,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(
            color: darkText, fontSize: 14, fontWeight: FontWeight.w600),
      ),
      dropdownMenuTheme: const DropdownMenuThemeData(
        textStyle: TextStyle(color: darkText),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: darkMenu,
        surfaceTintColor: Colors.transparent,
        elevation: 12,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        titleTextStyle: const TextStyle(
            color: darkText, fontSize: 19, fontWeight: FontWeight.w800),
        contentTextStyle:
            TextStyle(color: darkText.withValues(alpha: 0.78), fontSize: 14.5),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: darkMenu,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: Color(0x4DFFFFFF),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: darkText,
        elevation: 6,
        contentTextStyle: const TextStyle(
            color: Color(0xFF21152E),
            fontWeight: FontWeight.w600,
            fontSize: 13.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: darkAccent,
        linearTrackColor: Color(0x24C89BF0),
        circularTrackColor: Color(0x24C89BF0),
        linearMinHeight: 6,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: darkSurface,
        indicatorColor: scheme.secondaryContainer,
        elevation: 3,
        labelTextStyle: const WidgetStatePropertyAll(
          TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ),
      segmentedButtonTheme: _segmentedTheme(
        darkAccent,
        const Color(0xFF2A2136),
        const Color(0x1FFFFFFF),
      ),
      badgeTheme: const BadgeThemeData(
        backgroundColor: Color(0xFFE879F9),
        textColor: Color(0xFF21102F),
      ),
      sliderTheme: const SliderThemeData(
        activeTrackColor: darkAccent,
        inactiveTrackColor: Color(0x24C89BF0),
        thumbColor: Color(0xFF21102F),
        overlayColor: Color(0x24C89BF0),
        valueIndicatorColor: darkText,
        trackHeight: 5,
        thumbShape: RoundSliderThumbShape(elevation: 3, enabledThumbRadius: 8),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const Color(0xFF21102F);
          }
          return const Color(0xFFB7AEC7);
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return darkAccent;
          return const Color(0x2EFFFFFF);
        }),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
        overlayColor: const WidgetStatePropertyAll(Color(0x1AC89BF0)),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return darkAccent;
          return Colors.transparent;
        }),
        checkColor: const WidgetStatePropertyAll(Color(0xFF21102F)),
        side: const BorderSide(color: Color(0x59FFFFFF), width: 1.6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: darkMenu,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: primaryColor,
        headerForegroundColor: Colors.white,
        headerHeadlineStyle: const TextStyle(
            fontWeight: FontWeight.w800, fontSize: 17, letterSpacing: -0.2),
        weekdayStyle: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 12,
            color: Color(0x99EDE7F6)),
        dayStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        todayBackgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return darkAccent;
          return const Color(0x24C89BF0);
        }),
        todayForegroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const Color(0xFF21102F);
          }
          return darkAccent;
        }),
        dayBackgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return darkAccent;
          return null;
        }),
        dayForegroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const Color(0xFF21102F);
          }
          return null;
        }),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: darkMenu,
        elevation: 12,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        hourMinuteTextColor: darkText,
        hourMinuteColor: WidgetStateColor.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return darkAccent;
          return const Color(0xFF332945);
        }),
        dialBackgroundColor: const Color(0xFF332945),
        dialHandColor: darkAccent,
        dialTextColor: darkText,
        dayPeriodColor: const Color(0xFF9A5CE8),
        dayPeriodTextColor: darkText,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: const Color(0xF0EDE7F6),
          borderRadius: BorderRadius.circular(8),
        ),
        textStyle: const TextStyle(
            color: Color(0xFF21152E),
            fontWeight: FontWeight.w600,
            fontSize: 12),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        margin: const EdgeInsets.symmetric(horizontal: 24),
        preferBelow: true,
      ),
      scrollbarTheme: const ScrollbarThemeData(
        thickness: WidgetStatePropertyAll(5),
        radius: Radius.circular(10),
        thumbColor: WidgetStatePropertyAll(Color(0x40FFFFFF)),
        crossAxisMargin: 4,
        mainAxisMargin: 4,
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: const WidgetStatePropertyAll(darkMenu),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          elevation: const WidgetStatePropertyAll(8),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
          padding: const WidgetStatePropertyAll(
              EdgeInsets.symmetric(vertical: 6)),
        ),
      ),
      expansionTileTheme: const ExpansionTileThemeData(
        backgroundColor: Colors.transparent,
        collapsedBackgroundColor: Colors.transparent,
        iconColor: darkAccent,
        textColor: darkText,
        shape: Border(),
        collapsedShape: Border(),
      ),
    );
  }

  // ------------------------------------------------------------ fragments

  /// Modern M3 "fade forwards" on Android (content slides a few pixels and
  /// fades, no full-screen zoom); native slide on iOS.
  static const _transitions = PageTransitionsTheme(builders: {
    TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
    TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
  });

  /// Type scale: bold, tightly tracked headings and airy body copy. Sizes run a
  /// touch larger than stock M3 — this app is read on phones in one hand.
  static TextTheme _textTheme(Color color) {
    final muted = color.withValues(alpha: 0.68);
    return TextTheme(
      displayLarge: TextStyle(
          fontSize: 34,
          fontWeight: FontWeight.w800,
          letterSpacing: -1.0,
          height: 1.12,
          color: color),
      displayMedium: TextStyle(
          fontSize: 30,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.8,
          height: 1.14,
          color: color),
      displaySmall: TextStyle(
          fontSize: 27,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.6,
          height: 1.16,
          color: color),
      headlineLarge: TextStyle(
          fontSize: 25,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
          height: 1.18,
          color: color),
      headlineMedium: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.4,
          height: 1.2,
          color: color),
      headlineSmall: TextStyle(
          fontSize: 19.5,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
          height: 1.24,
          color: color),
      titleLarge: TextStyle(
          fontSize: 17.5,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.2,
          color: color),
      titleMedium: TextStyle(
          fontSize: 15.5,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.1,
          color: color),
      titleSmall:
          TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: color),
      bodyLarge: TextStyle(
          fontSize: 15, fontWeight: FontWeight.w500, height: 1.5, color: color),
      bodyMedium: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          height: 1.45,
          color: color),
      bodySmall: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
          height: 1.4,
          color: muted),
      labelLarge: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.1,
          color: color),
      labelMedium: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.2,
          color: color),
      labelSmall: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.4,
          color: muted),
    );
  }

  static InputDecorationTheme _inputTheme({
    required Color fill,
    required Color border,
    required Color focused,
    required Color error,
    required Color hint,
  }) {
    OutlineInputBorder outline(Color color, double width) => OutlineInputBorder(
          borderRadius: _radiusField,
          borderSide: BorderSide(color: color, width: width),
        );
    return InputDecorationTheme(
      border: outline(border, 1),
      enabledBorder: outline(border, 1),
      focusedBorder: outline(focused, 1.8),
      errorBorder: outline(error, 1.4),
      focusedErrorBorder: outline(error, 1.8),
      disabledBorder: outline(border.withValues(alpha: 0.5), 1),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      filled: true,
      fillColor: fill,
      hintStyle:
          TextStyle(color: hint, fontWeight: FontWeight.w500, fontSize: 14.5),
      labelStyle:
          TextStyle(color: hint, fontWeight: FontWeight.w600, fontSize: 14.5),
      floatingLabelStyle:
          TextStyle(color: focused, fontWeight: FontWeight.w700),
      prefixIconColor: hint,
      suffixIconColor: hint,
    );
  }

  static final _filledButtonTheme = FilledButtonThemeData(
    style: FilledButton.styleFrom(
      backgroundColor: primaryColor,
      foregroundColor: Colors.white,
      disabledBackgroundColor: const Color(0x337B16D1),
      disabledForegroundColor: Colors.white70,
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 17),
      textStyle: const TextStyle(
          fontWeight: FontWeight.w800, fontSize: 14.5, letterSpacing: 0.1),
      shape: const RoundedRectangleBorder(borderRadius: _radiusField),
      elevation: 0,
    ),
  );

  static OutlinedButtonThemeData _outlinedButtonTheme(Color accent) {
    return OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: accent,
        side: BorderSide(color: accent.withValues(alpha: 0.35), width: 1.2),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
        textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
        shape: const RoundedRectangleBorder(borderRadius: _radiusField),
      ),
    );
  }

  static TextButtonThemeData _textButtonTheme(Color accent) {
    return TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: accent,
        textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  static CardThemeData _cardTheme(Color surface, Color hairline) {
    return CardThemeData(
      elevation: 0,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      color: surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.card),
        side: BorderSide(color: hairline),
      ),
    );
  }

  static ListTileThemeData _listTileTheme(Color icon, Color text) {
    return ListTileThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      iconColor: icon,
      titleTextStyle:
          TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: text),
      subtitleTextStyle: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
          color: text.withValues(alpha: 0.62)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      minVerticalPadding: 10,
    );
  }

  static ChipThemeData _chipTheme({
    required Color label,
    required Color background,
    required Color border,
    required Color selected,
  }) {
    return ChipThemeData(
      shape: const StadiumBorder(),
      side: BorderSide(color: border),
      backgroundColor: background,
      selectedColor: selected,
      showCheckmark: false,
      labelStyle:
          TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: label),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    );
  }

  static AppBarTheme _appBarTheme(Color background) {
    return AppBarTheme(
      centerTitle: true,
      backgroundColor: background,
      foregroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 2,
      shadowColor: Colors.black26,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: const TextStyle(
        fontFamily: fontFamily,
        fontSize: 17.5,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.2,
        color: Colors.white,
      ),
      iconTheme: const IconThemeData(color: Colors.white, size: 22),
      actionsIconTheme: const IconThemeData(color: Colors.white, size: 22),
      systemOverlayStyle: SystemUiOverlayStyle.light,
    );
  }

  static SegmentedButtonThemeData _segmentedTheme(
    Color accent,
    Color background,
    Color border,
  ) {
    return SegmentedButtonThemeData(
      style: ButtonStyle(
        textStyle: const WidgetStatePropertyAll(
            TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
        side: WidgetStatePropertyAll(BorderSide(color: border)),
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return accent.withValues(alpha: 0.14);
          }
          return background;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return accent;
          return null;
        }),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }
}

/// 4-pt spacing scale. Use these instead of magic numbers so vertical rhythm
/// stays consistent across screens.
class AppSpacing {
  AppSpacing._();
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 20.0;
  static const xxl = 24.0;
  static const section = 28.0;

  /// Standard horizontal page inset.
  static const EdgeInsets page = EdgeInsets.symmetric(horizontal: 20);
}

/// Corner radii used across the app.
class AppRadii {
  AppRadii._();
  static const field = 14.0;
  static const card = 20.0;
  static const sheet = 24.0;
  static const hero = 26.0;

  static BorderRadius get fieldR => BorderRadius.circular(field);
  static BorderRadius get cardR => BorderRadius.circular(card);
  static BorderRadius get heroR => BorderRadius.circular(hero);
}

/// Soft, low-contrast elevation.
class AppShadows {
  AppShadows._();

  static List<BoxShadow> get card => [
        BoxShadow(
          color: const Color(0xFF211A2E).withValues(alpha: 0.05),
          blurRadius: 18,
          offset: const Offset(0, 6),
        ),
      ];

  static List<BoxShadow> get lifted => [
        BoxShadow(
          color: const Color(0xFF211A2E).withValues(alpha: 0.08),
          blurRadius: 26,
          offset: const Offset(0, 12),
        ),
      ];

  /// Ambient shadow for floating glass surfaces (nav bar, glass cards).
  static List<BoxShadow> get glass => [
        BoxShadow(
          color: const Color(0xFF211A2E).withValues(alpha: 0.10),
          blurRadius: 24,
          offset: const Offset(0, 8),
        ),
      ];

  static List<BoxShadow> brand(Color color, {double alpha = 0.30}) => [
        BoxShadow(
          color: color.withValues(alpha: alpha),
          blurRadius: 22,
          offset: const Offset(0, 10),
        ),
      ];
}

/// Tasteful violet → electric purple brand gradients for hero surfaces.
class AppGradients {
  AppGradients._();

  /// Full-range brand gradient — hero headers, feature tiles.
  static const brand = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF7515D5), Color(0xFFA020F0)],
  );

  /// Deeper variant for large background washes.
  static const brandDeep = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF6510B8), Color(0xFF8A1BD9)],
  );

  /// Soft tint for section backgrounds and empty-state plates.
  static const brandSoft = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0x147515D5), Color(0x0AA020F0)],
  );

  /// Three-stop hero gradient for large covers — richer than [brand] so
  /// big surfaces (profile header) don't read as a flat two-tone wash.
  static const brandRich = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF6510B8), Color(0xFF8422DC), Color(0xFFA020F0)],
    stops: [0.0, 0.55, 1.0],
  );

  /// Sweep gradient for circular rings — avatar rings, score rings.
  static const ring = SweepGradient(
    colors: [Color(0xFF7515D5), Color(0xFFA020F0), Color(0xFF7515D5)],
  );
}

/// A semantic tint: the pure accent color, a soft container wash for card
/// backgrounds, and a readable on-color for text/icons sitting on that wash.
/// Keeps status surfaces (chips, tinted cards, icon plates) consistent in
/// light and dark instead of ad-hoc `withValues(alpha:)` washes.
class AppTint {
  const AppTint({
    required this.color,
    required this.container,
    required this.onContainer,
  });

  final Color color;
  final Color container;
  final Color onContainer;
}

/// Semantic tints for status surfaces. Resolve with the current brightness,
/// e.g. `AppTints.success(Theme.of(context).brightness)`.
class AppTints {
  AppTints._();

  static const _brandL = AppTint(
      color: AppTheme.primaryColor,
      container: Color(0x0F7B16D1),
      onContainer: AppTheme.primaryColor);
  static const _brandD = AppTint(
      color: AppTheme.darkAccent,
      container: Color(0x24C89BF0),
      onContainer: AppTheme.darkAccent);

  static const _successL = AppTint(
      color: AppTheme.successColor,
      container: Color(0x1432C985),
      onContainer: Color(0xFF14996A));
  static const _successD = AppTint(
      color: Color(0xFF5BD48B),
      container: Color(0x245BD48B),
      onContainer: Color(0xFF9FE8BE));

  static const _warningL = AppTint(
      color: AppTheme.warningColor,
      container: Color(0x1AFFB547),
      onContainer: Color(0xFFA66A00));
  static const _warningD = AppTint(
      color: Color(0xFFFBBF24),
      container: Color(0x24FBBF24),
      onContainer: Color(0xFFFDE68A));

  static const _dangerL = AppTint(
      color: AppTheme.dangerColor,
      container: Color(0x14E4572E),
      onContainer: Color(0xFFB93E1C));
  static const _dangerD = AppTint(
      color: Color(0xFFFF8A70),
      container: Color(0x24FF8A70),
      onContainer: Color(0xFFFFC2B3));

  static const _infoL = AppTint(
      color: AppTheme.infoColor,
      container: Color(0x142E86AB),
      onContainer: Color(0xFF226B8A));
  static const _infoD = AppTint(
      color: Color(0xFF6BB8D8),
      container: Color(0x246BB8D8),
      onContainer: Color(0xFFA8D8EE));

  static AppTint brand(Brightness brightness) =>
      brightness == Brightness.light ? _brandL : _brandD;

  static AppTint success(Brightness brightness) =>
      brightness == Brightness.light ? _successL : _successD;

  static AppTint warning(Brightness brightness) =>
      brightness == Brightness.light ? _warningL : _warningD;

  static AppTint danger(Brightness brightness) =>
      brightness == Brightness.light ? _dangerL : _dangerD;

  static AppTint info(Brightness brightness) =>
      brightness == Brightness.light ? _infoL : _infoD;
}
