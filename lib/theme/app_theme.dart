import 'package:flutter/material.dart';

/// Calm ledger palette: off-white paper, near-black ink and one accent, warm
/// yellow, used on ink (nav pill, primary buttons, selected states).
abstract final class AppColors {
  static const paper = Color(0xFFF6F3EC);
  static const surface = Color(0xFFFFFFFF);
  static const ink = Color(0xFF1C1B19);
  static const inkSoft = Color(0xFF6B675F);
  static const inkFaint = Color(0xFFA9A49A);
  static const line = Color(0xFFE7E2D7);

  /// The single accent. Sits on [ink]; on paper it is only a quiet tint.
  static const accent = Color(0xFFFFC928);
  static const accentTint = Color(0xFFFFF1C4);

  /// Meaning colours, used for amounts and limits only.
  static const income = Color(0xFF2F7A4E);
  static const warning = Color(0xFFC77D0A);
  static const danger = Color(0xFFC8402F);
}

abstract final class AppFonts {
  /// Falls back to the system font until the font files are bundled.
  static const body = 'Manrope';
}

abstract final class AppRadius {
  static const card = BorderRadius.all(Radius.circular(16));
  static const field = BorderRadius.all(Radius.circular(12));
  static const pill = BorderRadius.all(Radius.circular(999));
}

const List<FontFeature> kTabularFigures = [FontFeature.tabularFigures()];

ThemeData buildAppTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: AppColors.accent).copyWith(
    primary: AppColors.ink,
    onPrimary: Colors.white,
    secondary: AppColors.ink,
    onSecondary: Colors.white,
    surface: AppColors.surface,
    onSurface: AppColors.ink,
    onSurfaceVariant: AppColors.inkSoft,
    outline: AppColors.line,
    outlineVariant: AppColors.line,
    surfaceTint: Colors.transparent,
  );

  return ThemeData(
    colorScheme: scheme,
    fontFamily: AppFonts.body,
    scaffoldBackgroundColor: AppColors.paper,
    canvasColor: AppColors.paper,
    dividerTheme: const DividerThemeData(color: AppColors.line, space: 1),
    progressIndicatorTheme:
        const ProgressIndicatorThemeData(color: AppColors.ink),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: AppColors.ink,
      selectionHandleColor: AppColors.ink,
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.ink,
        textStyle: const TextStyle(
          fontFamily: AppFonts.body,
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.paper,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: AppColors.line,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: AppColors.ink,
      contentTextStyle: TextStyle(color: Colors.white),
      behavior: SnackBarBehavior.floating,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      // Keeps typed date text in the range picker's input mode readable.
      prefixStyle: TextStyle(color: AppColors.ink),
      suffixStyle: TextStyle(color: AppColors.ink),
    ),
    datePickerTheme: _datePickerTheme,
  );
}

/// Range picker in the ledger palette: ink endpoints, a pale yellow band
/// between them, no Material tint.
final _datePickerTheme = DatePickerThemeData(
  backgroundColor: AppColors.surface,
  surfaceTintColor: Colors.transparent,
  headerBackgroundColor: AppColors.surface,
  headerForegroundColor: AppColors.ink,
  rangePickerBackgroundColor: AppColors.surface,
  rangePickerSurfaceTintColor: Colors.transparent,
  rangePickerHeaderBackgroundColor: AppColors.surface,
  rangePickerHeaderForegroundColor: AppColors.ink,
  rangePickerElevation: 0,
  rangeSelectionBackgroundColor: AppColors.accentTint,
  dividerColor: AppColors.line,
  todayBorder: const BorderSide(color: AppColors.ink, width: 1.2),
  dayForegroundColor: WidgetStateProperty.resolveWith((states) {
    if (states.contains(WidgetState.disabled)) {
      return AppColors.ink.withValues(alpha: 0.3);
    }
    if (states.contains(WidgetState.selected)) return AppColors.accent;
    return AppColors.ink;
  }),
  dayBackgroundColor: WidgetStateProperty.resolveWith(
    (states) => states.contains(WidgetState.selected) ? AppColors.ink : null,
  ),
  todayForegroundColor: WidgetStateProperty.resolveWith((states) {
    if (states.contains(WidgetState.selected)) return AppColors.accent;
    return AppColors.ink;
  }),
  todayBackgroundColor: WidgetStateProperty.resolveWith(
    (states) => states.contains(WidgetState.selected) ? AppColors.ink : null,
  ),
  confirmButtonStyle: TextButton.styleFrom(foregroundColor: AppColors.ink),
  cancelButtonStyle: TextButton.styleFrom(foregroundColor: AppColors.inkSoft),
);
