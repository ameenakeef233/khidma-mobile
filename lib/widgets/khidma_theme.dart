import 'package:flutter/material.dart';

import 'khidma_design.dart';

import 'package:flutter/cupertino.dart';

abstract final class KhidmaTheme {
  static ThemeData light() {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: KhidmaColors.primary,
          brightness: Brightness.light,
        ).copyWith(
          primary: KhidmaColors.primary,
          onPrimary: Colors.white,
          secondaryContainer: KhidmaColors.softGreen,
          onSecondaryContainer: KhidmaColors.primary,
          surface: Colors.white,
        );

    const controlRadius = KhidmaLayout.smallRadius;

    return ThemeData(
      useMaterial3: true,
      extensions: const [KhidmaPalette()],
      colorScheme: scheme,
      scaffoldBackgroundColor: KhidmaColors.background,
      visualDensity: VisualDensity.standard,
      textTheme: Typography.material2021().black.apply(
        bodyColor: KhidmaColors.ink,
        displayColor: KhidmaColors.ink,
      ),
      // Tiada fontFamily: di iPhone, Flutter guna font sistem iOS (SF Pro)
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
        },
      ),
      appBarTheme: const AppBarTheme(
        actionsPadding: KhidmaLayout.toolbarActionsPadding,
        centerTitle: true,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: KhidmaColors.background,
        foregroundColor: KhidmaColors.ink,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: KhidmaColors.ink,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: KhidmaColors.primary,
          foregroundColor: Colors.white,
          minimumSize: const Size(48, 48),
          shape: const RoundedRectangleBorder(borderRadius: controlRadius),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: KhidmaColors.primary,
          minimumSize: const Size(48, 48),
          side: const BorderSide(color: Color(0xFFE6DCE2)),
          shape: const RoundedRectangleBorder(borderRadius: controlRadius),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: KhidmaColors.primary,
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: KhidmaColors.primary,
          foregroundColor: Colors.white,
          minimumSize: const Size(48, 48),
          shape: const RoundedRectangleBorder(borderRadius: controlRadius),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        floatingLabelStyle: const TextStyle(color: KhidmaColors.primary),
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: controlRadius,
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: controlRadius,
          borderSide: const BorderSide(color: Color(0xFFE9E1E6)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: controlRadius,
          borderSide: const BorderSide(color: KhidmaColors.primary, width: 1.5),
        ),
      ),
      cardTheme: const CardThemeData(
        color: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: KhidmaLayout.cardRadius),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        titleTextStyle: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: KhidmaColors.ink,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: KhidmaColors.ink,
        contentTextStyle: const TextStyle(color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        indicatorColor: KhidmaColors.softGreen,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => TextStyle(
            fontSize: 11.5,
            fontWeight: s.contains(WidgetState.selected)
                ? FontWeight.w800
                : FontWeight.w600,
            color: s.contains(WidgetState.selected)
                ? KhidmaColors.primary
                : KhidmaColors.mutedInk,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(
            color: s.contains(WidgetState.selected)
                ? KhidmaColors.primary
                : KhidmaColors.mutedInk,
          ),
        ),
      ),
      tabBarTheme: const TabBarThemeData(
        labelColor: KhidmaColors.primary,
        unselectedLabelColor: KhidmaColors.mutedInk,
        indicatorColor: KhidmaColors.primary,
        dividerColor: Color(0xFFEFE8EC),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          selectedBackgroundColor: KhidmaColors.softGreen,
          selectedForegroundColor: KhidmaColors.primary,
        ),
      ),
      switchTheme: SwitchThemeData(
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? KhidmaColors.primary
              : const Color(0xFFE0D8DD),
        ),
        thumbColor: const WidgetStatePropertyAll(Colors.white),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: KhidmaColors.primary,
      ),
      dividerTheme: const DividerThemeData(color: Color(0xFFEFE8EC), space: 1),
    );
  }

  static ThemeData dark() {
    const palette = KhidmaPalette(dark: true);
    final scheme =
        ColorScheme.fromSeed(
          seedColor: const Color(0xFFE9C6AD),
          brightness: Brightness.dark,
        ).copyWith(
          primary: palette.primary,
          onPrimary: palette.background,
          surface: palette.card,
          onSurface: palette.ink,
          secondaryContainer: palette.softGreen,
          onSecondaryContainer: palette.ink,
        );
    final base = ThemeData(useMaterial3: true, colorScheme: scheme);
    return base.copyWith(
      extensions: const [palette],
      scaffoldBackgroundColor: palette.background,
      textTheme: base.textTheme.apply(
        bodyColor: palette.ink,
        displayColor: palette.ink,
      ),
      pageTransitionsTheme: light().pageTransitionsTheme,
      appBarTheme: AppBarTheme(
        actionsPadding: KhidmaLayout.toolbarActionsPadding,
        centerTitle: true,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: palette.background,
        foregroundColor: palette.ink,
      ),
      cardTheme: CardThemeData(
        color: palette.card,
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: KhidmaLayout.cardRadius,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.card,
        border: const OutlineInputBorder(
          borderRadius: KhidmaLayout.smallRadius,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: palette.card,
        indicatorColor: palette.softGreen,
      ),
      dialogTheme: DialogThemeData(backgroundColor: palette.card),
      bottomSheetTheme: BottomSheetThemeData(backgroundColor: palette.card),
      dividerTheme: const DividerThemeData(color: Color(0xFF51443A)),
    );
  }
}
