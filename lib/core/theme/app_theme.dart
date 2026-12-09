import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

/// Tema netral: putih, hitam pekat, satu aksen oranye. Sama dengan design/map-first.html.
/// Semua komponen Material (dialog, sheet, tombol, field) mengikuti token ini
/// supaya tidak ada lagi warna turunan seed (pink/peach) bawaan Material 3.
/// Transisi halaman: masuk geser halus dari kanan + pudar, halaman lama bergeser sedikit dan meredup.
/// Dialog layar penuh (Rombongan, dsb.) naik dari bawah.
class SmoothPageTransitionsBuilder extends PageTransitionsBuilder {
  const SmoothPageTransitionsBuilder();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 380);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 300);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final enter = CurvedAnimation(parent: animation, curve: Curves.easeOutQuart, reverseCurve: Curves.easeInCubic);
    final exit = CurvedAnimation(parent: secondaryAnimation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    final vertical = route.fullscreenDialog;
    return AnimatedBuilder(
      animation: Listenable.merge([enter, exit]),
      builder: (context, child) {
        final e = enter.value;
        final x = exit.value;
        final dx = vertical ? 0.0 : (1 - e) * 64 - x * 36;
        final dy = vertical ? (1 - e) * MediaQuery.sizeOf(context).height * 0.35 : 0.0;
        return Transform.translate(
          offset: Offset(dx, dy),
          child: Opacity(
            opacity: (e.clamp(0.0, 1.0) * (1 - x * 0.25)).clamp(0.0, 1.0),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

class AppTheme {
  static const seed = Color(0xFFFF6A13);
  static const ink = Color(0xFF111111);
  static const muted = Color(0xFF5C5C5C);
  static const line = Color(0xFFE6E6E3);
  static const soft = Color(0xFFF3F3F1);
  static const page = Color(0xFFF7F7F5);
  static const danger = Color(0xFFFF3B30);

  static ThemeData light() => _build();

  /// Mode gelap belum didesain; pakai tema terang agar tampilan konsisten.
  static ThemeData dark() => _build();

  /// Font variabel: sumbu `wght` harus diisi agar ketebalan benar-benar berubah.
  static TextStyle? _vary(TextStyle? s) {
    if (s == null) return null;
    final w = s.fontWeight ?? FontWeight.w400;
    return s.copyWith(fontFamily: 'Manrope', fontVariations: [FontVariation.weight(w.value.toDouble())]);
  }

  static TextStyle _t(double size, FontWeight w, {Color color = ink, double? height, double spacing = 0}) => TextStyle(
        fontFamily: 'Manrope',
        fontSize: size,
        fontWeight: w,
        fontVariations: [FontVariation.weight(w.value.toDouble())],
        color: color,
        height: height,
        letterSpacing: spacing,
      );

  static TextStyle display(double size, {FontWeight w = FontWeight.w600, Color color = ink}) => TextStyle(
        fontFamily: 'SpaceGrotesk',
        fontSize: size,
        fontWeight: w,
        fontVariations: [FontVariation.weight(w.value.toDouble())],
        letterSpacing: -size * 0.035,
        color: color,
        height: 1.1,
      );

  static ThemeData _build() {
    const scheme = ColorScheme(
      brightness: Brightness.light,
      primary: ink,
      onPrimary: Colors.white,
      primaryContainer: soft,
      onPrimaryContainer: ink,
      secondary: seed,
      onSecondary: Colors.white,
      secondaryContainer: Color(0xFFFFE8DA),
      onSecondaryContainer: Color(0xFF6B2A00),
      tertiary: seed,
      onTertiary: Colors.white,
      error: danger,
      onError: Colors.white,
      errorContainer: Color(0xFFFFE5E3),
      onErrorContainer: Color(0xFF8A1710),
      surface: Colors.white,
      onSurface: ink,
      onSurfaceVariant: muted,
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: page,
      surfaceContainer: soft,
      surfaceContainerHigh: soft,
      surfaceContainerHighest: Color(0xFFEDEDEA),
      outline: Color(0xFFCFCFCB),
      outlineVariant: line,
      inverseSurface: ink,
      onInverseSurface: Colors.white,
      inversePrimary: seed,
      shadow: Colors.black,
      scrim: Colors.black,
      surfaceTint: Colors.transparent,
    );

    final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: 'Manrope');
    final tt = base.textTheme;
    final text = TextTheme(
      displayLarge: _vary(tt.displayLarge),
      displayMedium: _vary(tt.displayMedium),
      displaySmall: _vary(tt.displaySmall),
      headlineLarge: display(32),
      headlineMedium: display(28),
      headlineSmall: display(24),
      titleLarge: _t(22, FontWeight.w800, spacing: -0.3),
      titleMedium: _t(17, FontWeight.w700),
      titleSmall: _t(15, FontWeight.w700),
      bodyLarge: _t(16, FontWeight.w500, height: 1.4),
      bodyMedium: _t(15, FontWeight.w500, height: 1.4),
      bodySmall: _t(13, FontWeight.w500, color: muted, height: 1.35),
      labelLarge: _t(15, FontWeight.w700),
      labelMedium: _t(13, FontWeight.w700),
      labelSmall: _t(12, FontWeight.w700, spacing: 0.3),
    );

    final pill = RoundedRectangleBorder(borderRadius: BorderRadius.circular(18));
    return base.copyWith(
      textTheme: text,
      scaffoldBackgroundColor: page,
      splashFactory: InkSparkle.splashFactory,
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: SmoothPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      }),
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: page,
        foregroundColor: ink,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: display(26, w: FontWeight.w600),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      listTileTheme: ListTileThemeData(
        titleTextStyle: _t(16, FontWeight.w700),
        subtitleTextStyle: _t(13, FontWeight.w500, color: muted),
        iconColor: ink,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: ink,
          foregroundColor: Colors.white,
          disabledBackgroundColor: soft,
          disabledForegroundColor: muted,
          minimumSize: const Size.fromHeight(56),
          shape: pill,
          textStyle: _t(16, FontWeight.w800),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: soft,
          foregroundColor: ink,
          minimumSize: const Size.fromHeight(56),
          shape: pill,
          textStyle: _t(16, FontWeight.w800),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ink,
          minimumSize: const Size.fromHeight(56),
          side: const BorderSide(color: line, width: 1.5),
          shape: pill,
          textStyle: _t(16, FontWeight.w700),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: ink, textStyle: _t(15, FontWeight.w800)),
      ),
      iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(foregroundColor: ink)),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: ink,
        foregroundColor: Colors.white,
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        extendedTextStyle: _t(16, FontWeight.w800),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: soft,
        labelStyle: _t(15, FontWeight.w600, color: muted),
        hintStyle: _t(15, FontWeight.w500, color: const Color(0xFF9A9A96)),
        floatingLabelStyle: _t(14, FontWeight.w700, color: ink),
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: ink, width: 1.5),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: soft,
        selectedColor: ink,
        side: BorderSide.none,
        shape: const StadiumBorder(),
        labelStyle: _t(14, FontWeight.w700),
        secondaryLabelStyle: _t(14, FontWeight.w700, color: Colors.white),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        showCheckmark: false,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(32)),
        titleTextStyle: display(26),
        contentTextStyle: _t(15, FontWeight.w500, color: muted, height: 1.45),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: Colors.white,
        dragHandleColor: Color(0xFFD5D5D1),
        dragHandleSize: Size(44, 5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
        showDragHandle: true,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: ink,
        contentTextStyle: _t(15, FontWeight.w600, color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          selectedBackgroundColor: ink,
          selectedForegroundColor: Colors.white,
          side: const BorderSide(color: line),
          textStyle: _t(14, FontWeight.w700),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : null),
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? ink : null),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: ink),
      dividerTheme: const DividerThemeData(color: line, space: 1),
      tabBarTheme: TabBarThemeData(
        labelColor: ink,
        unselectedLabelColor: muted,
        indicatorColor: ink,
        labelStyle: _t(15, FontWeight.w800),
      ),
    );
  }
}
