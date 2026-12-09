import 'package:flutter/material.dart';

/// Dark wallet palette: near-black background, dark navy surfaces, light
/// text, purple for selected states and buttons, Coinbase blue for glows
/// and links.
abstract final class AppColors {
  /// Screen background.
  static const paper = Color(0xFF07070C);

  /// Cards, sheets, the nav bar and fields.
  static const surface = Color(0xFF14141F);

  /// Text and marks on [paper] and [surface].
  static const ink = Color(0xFFEDEDF5);
  static const inkSoft = Color(0xFFA3A3B8);
  static const inkFaint = Color(0xFF80809A);
  static const line = Color(0xFF26263A);

  /// Selected nav pill, primary buttons, active chips. Text on it is [onFill].
  static const fill = Color(0xFF7C3AED);
  static const onFill = Color(0xFFFFFFFF);

  /// Purple for marks on the dark background: outlines, underlines, bars.
  static const accent = Color(0xFFA78BFA);
  static const accentTint = Color(0xFF231B3F);

  /// Coinbase blue. Glows and graphics only: as text it is under 4.5:1 on
  /// the dark background, so text uses [link].
  static const blue = Color(0xFF0052FF);

  /// Coinbase's dark-mode blue, for links and other blue text.
  static const link = Color(0xFF578BFA);

  /// Meaning colours, used for amounts and limits only. Light enough to
  /// read on the dark background.
  static const income = Color(0xFF34D399);
  static const warning = Color(0xFFFBBF24);
  static const danger = Color(0xFFF87171);
}

abstract final class AppFonts {
  /// Falls back to the system font until the font files are bundled.
  static const body = 'Manrope';
}

abstract final class AppRadius {
  static const card = BorderRadius.all(Radius.circular(24));
  static const field = BorderRadius.all(Radius.circular(12));
  static const pill = BorderRadius.all(Radius.circular(999));
}

const List<FontFeature> kTabularFigures = [FontFeature.tabularFigures()];

ThemeData buildAppTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.fill,
    brightness: Brightness.dark,
  ).copyWith(
    primary: AppColors.fill,
    onPrimary: AppColors.onFill,
    secondary: AppColors.link,
    onSecondary: AppColors.paper,
    surface: AppColors.surface,
    onSurface: AppColors.ink,
    onSurfaceVariant: AppColors.inkSoft,
    outline: AppColors.line,
    outlineVariant: AppColors.line,
    surfaceTint: Colors.transparent,
  );

  return ThemeData(
    brightness: Brightness.dark,
    colorScheme: scheme,
    fontFamily: AppFonts.body,
    scaffoldBackgroundColor: AppColors.paper,
    canvasColor: AppColors.paper,
    dividerTheme: const DividerThemeData(color: AppColors.line, space: 1),
    progressIndicatorTheme:
        const ProgressIndicatorThemeData(color: AppColors.accent),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: AppColors.ink,
      selectionHandleColor: AppColors.ink,
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.link,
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
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: AppColors.surface,
      contentTextStyle: TextStyle(color: AppColors.ink),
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

/// Range picker in the wallet palette: lavender endpoints, a dark purple band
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
  todayBorder: const BorderSide(color: AppColors.link, width: 1.2),
  dayForegroundColor: WidgetStateProperty.resolveWith((states) {
    if (states.contains(WidgetState.disabled)) {
      return AppColors.ink.withValues(alpha: 0.3);
    }
    if (states.contains(WidgetState.selected)) return AppColors.paper;
    return AppColors.ink;
  }),
  dayBackgroundColor: WidgetStateProperty.resolveWith(
    (states) => states.contains(WidgetState.selected) ? AppColors.accent : null,
  ),
  todayForegroundColor: WidgetStateProperty.resolveWith((states) {
    if (states.contains(WidgetState.selected)) return AppColors.paper;
    return AppColors.ink;
  }),
  todayBackgroundColor: WidgetStateProperty.resolveWith(
    (states) => states.contains(WidgetState.selected) ? AppColors.accent : null,
  ),
  confirmButtonStyle: TextButton.styleFrom(foregroundColor: AppColors.link),
  cancelButtonStyle: TextButton.styleFrom(foregroundColor: AppColors.inkSoft),
);
