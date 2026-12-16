import 'package:flutter/material.dart';

/// Brand accent: buttons, the selected tab, the pickup dot. Used sparingly so
/// that it always marks the one thing to act on.
const brandGreen = Color(0xFF0F6B3E);

/// Text and prices. Prices stay ink so the accent keeps meaning "act here".
const ink = Color(0xFF121417);
const muted = Color(0xFF5D636E);

/// Screens are white; [softFill] separates groups and backs quiet notes.
const canvas = Color(0xFFFFFFFF);
const softFill = Color(0xFFF2F3F5);
const line = Color(0xFFE4E6EA);

/// Selected rows and unread items.
const brandTint = Color(0xFFE8F5EF);

const danger = Color(0xFFB42318);
const caution = Color(0xFF9A4A06);

/// Buttons and fields, blocks such as the route box, then sheets and dialogs.
const radiusControl = 10.0;
const radiusCard = 12.0;
const radiusSheet = 16.0;

/// Times, prices and distances line up when they change.
const _figures = [FontFeature.tabularFigures()];

const _font = 'BeVietnamPro';

ThemeData bragTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: brandGreen).copyWith(
    primary: brandGreen,
    onPrimary: Colors.white,
    surface: Colors.white,
    onSurface: ink,
    onSurfaceVariant: muted,
    surfaceContainerHighest: softFill,
    surfaceContainerLow: Colors.white,
    error: danger,
    outline: line,
    outlineVariant: line,
  );
  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(radiusControl),
        borderSide: BorderSide(color: color, width: width),
      );
  const buttonText = TextStyle(
    fontFamily: _font,
    fontSize: 16,
    fontWeight: FontWeight.w600,
  );
  final buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(radiusControl),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: _font,
    scaffoldBackgroundColor: canvas,
    splashFactory: InkSparkle.splashFactory,
    textTheme: const TextTheme(
      headlineMedium: TextStyle(
        fontSize: 26,
        height: 1.2,
        letterSpacing: -.6,
        fontWeight: FontWeight.w700,
        color: ink,
        fontFeatures: _figures,
      ),
      titleLarge: TextStyle(
        fontSize: 20,
        height: 1.3,
        letterSpacing: -.3,
        fontWeight: FontWeight.w700,
        color: ink,
        fontFeatures: _figures,
      ),
      titleMedium: TextStyle(
        fontSize: 17,
        height: 1.35,
        fontWeight: FontWeight.w600,
        color: ink,
        fontFeatures: _figures,
      ),
      titleSmall: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: ink,
        fontFeatures: _figures,
      ),
      bodyLarge: TextStyle(
        fontSize: 16,
        color: ink,
        height: 1.5,
        fontFeatures: _figures,
      ),
      bodyMedium: TextStyle(
        fontSize: 14,
        color: ink,
        height: 1.45,
        fontFeatures: _figures,
      ),
      bodySmall: TextStyle(
        fontSize: 13,
        color: muted,
        height: 1.4,
        fontFeatures: _figures,
      ),
      labelLarge: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        fontFeatures: _figures,
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleSpacing: 16,
      titleTextStyle: TextStyle(
        fontFamily: _font,
        fontSize: 17,
        fontWeight: FontWeight.w600,
        color: ink,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      labelStyle: const TextStyle(color: muted),
      floatingLabelStyle: WidgetStateTextStyle.resolveWith(
        (states) => TextStyle(
          color: states.contains(WidgetState.error)
              ? danger
              : states.contains(WidgetState.focused)
              ? brandGreen
              : muted,
        ),
      ),
      hintStyle: const TextStyle(color: muted),
      helperStyle: const TextStyle(color: muted, fontSize: 12),
      prefixIconColor: muted,
      suffixIconColor: muted,
      border: border(line),
      enabledBorder: border(line),
      disabledBorder: border(line),
      focusedBorder: border(brandGreen, 1.5),
      errorBorder: border(danger),
      focusedErrorBorder: border(danger, 1.5),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 52),
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        shape: buttonShape,
        textStyle: buttonText,
        disabledBackgroundColor: softFill,
        disabledForegroundColor: const Color(0xFF9A9FA8),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 52),
        foregroundColor: ink,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        side: const BorderSide(color: line),
        shape: buttonShape,
        textStyle: buttonText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: ink,
        minimumSize: const Size(48, 44),
        shape: buttonShape,
        textStyle: const TextStyle(
          fontFamily: _font,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        minimumSize: const Size(48, 48),
        foregroundColor: ink,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radiusCard),
        side: const BorderSide(color: line),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: const TextStyle(
        fontFamily: _font,
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: ink,
      ),
      contentTextStyle: const TextStyle(
        fontFamily: _font,
        fontSize: 14,
        height: 1.45,
        color: ink,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radiusSheet),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: line,
      dragHandleSize: Size(36, 4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(radiusSheet)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: ink,
      behavior: SnackBarBehavior.floating,
      contentTextStyle: const TextStyle(
        fontFamily: _font,
        fontSize: 14,
        color: Colors.white,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radiusControl),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Colors.white,
      selectedColor: brandTint,
      side: const BorderSide(color: line),
      labelStyle: const TextStyle(fontFamily: _font, fontSize: 13, color: ink),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radiusControl),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      indicatorColor: Colors.transparent,
      height: 64,
      labelTextStyle: WidgetStateTextStyle.resolveWith(
        (states) => TextStyle(
          fontFamily: _font,
          fontSize: 12,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w600
              : FontWeight.w500,
          color: states.contains(WidgetState.selected) ? brandGreen : muted,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 24,
          color: states.contains(WidgetState.selected) ? brandGreen : muted,
        ),
      ),
    ),
    navigationRailTheme: const NavigationRailThemeData(
      backgroundColor: Colors.white,
      indicatorColor: brandTint,
      selectedIconTheme: IconThemeData(color: brandGreen),
      unselectedIconTheme: IconThemeData(color: muted),
      selectedLabelTextStyle: TextStyle(
        fontFamily: _font,
        fontWeight: FontWeight.w600,
        color: brandGreen,
      ),
      unselectedLabelTextStyle: TextStyle(fontFamily: _font, color: muted),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) => Colors.white),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? brandGreen
            : const Color(0xFFCDD1D7),
      ),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: brandGreen,
      linearTrackColor: line,
    ),
    expansionTileTheme: const ExpansionTileThemeData(
      shape: Border(),
      collapsedShape: Border(),
      iconColor: muted,
      collapsedIconColor: muted,
    ),
    listTileTheme: const ListTileThemeData(
      iconColor: muted,
      titleTextStyle: TextStyle(
        fontFamily: _font,
        fontSize: 15,
        fontWeight: FontWeight.w500,
        color: ink,
      ),
      subtitleTextStyle: TextStyle(
        fontFamily: _font,
        fontSize: 13,
        color: muted,
      ),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: ink,
        borderRadius: BorderRadius.circular(6),
      ),
    ),
    dividerTheme: const DividerThemeData(color: line, thickness: 1, space: 1),
  );
}
