import 'package:flutter/material.dart';

/// Brand colours drawn from Nepal's national palette: crimson and navy.
const brandCrimson = Color(0xffc8102e);
const brandNavy = Color(0xff1d3a8a);

/// Semantic colours for bill statuses that adapt to light and dark themes.
@immutable
class StatusColors extends ThemeExtension<StatusColors> {
  const StatusColors({
    required this.success,
    required this.onSuccessContainer,
    required this.successContainer,
    required this.warning,
    required this.warningContainer,
    required this.neutral,
    required this.gold,
    required this.goldContainer,
  });

  final Color success;
  final Color successContainer;
  final Color onSuccessContainer;
  final Color warning;
  final Color warningContainer;
  final Color neutral;
  final Color gold;
  final Color goldContainer;

  static const light = StatusColors(
    success: Color(0xff0f7a4f),
    successContainer: Color(0xffd5f2e3),
    onSuccessContainer: Color(0xff053d27),
    warning: Color(0xffb25e00),
    warningContainer: Color(0xffffe6c7),
    neutral: Color(0xff5f6472),
    gold: Color(0xffa86b00),
    goldContainer: Color(0xfffff0c9),
  );

  static const dark = StatusColors(
    success: Color(0xff6fdba6),
    successContainer: Color(0xff0e3b29),
    onSuccessContainer: Color(0xffc4f5db),
    warning: Color(0xffffb866),
    warningContainer: Color(0xff4a2c00),
    neutral: Color(0xffa5aab8),
    gold: Color(0xffffcf5c),
    goldContainer: Color(0xff3f2e00),
  );

  static StatusColors of(BuildContext context) =>
      Theme.of(context).extension<StatusColors>() ??
      (Theme.of(context).brightness == Brightness.dark ? dark : light);

  @override
  StatusColors copyWith({
    Color? success,
    Color? successContainer,
    Color? onSuccessContainer,
    Color? warning,
    Color? warningContainer,
    Color? neutral,
    Color? gold,
    Color? goldContainer,
  }) =>
      StatusColors(
        success: success ?? this.success,
        successContainer: successContainer ?? this.successContainer,
        onSuccessContainer: onSuccessContainer ?? this.onSuccessContainer,
        warning: warning ?? this.warning,
        warningContainer: warningContainer ?? this.warningContainer,
        neutral: neutral ?? this.neutral,
        gold: gold ?? this.gold,
        goldContainer: goldContainer ?? this.goldContainer,
      );

  @override
  StatusColors lerp(StatusColors? other, double t) {
    if (other == null) return this;
    return StatusColors(
      success: Color.lerp(success, other.success, t)!,
      successContainer:
          Color.lerp(successContainer, other.successContainer, t)!,
      onSuccessContainer:
          Color.lerp(onSuccessContainer, other.onSuccessContainer, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      warningContainer:
          Color.lerp(warningContainer, other.warningContainer, t)!,
      neutral: Color.lerp(neutral, other.neutral, t)!,
      gold: Color.lerp(gold, other.gold, t)!,
      goldContainer: Color.lerp(goldContainer, other.goldContainer, t)!,
    );
  }
}

ThemeData buildAppTheme(Brightness brightness,
    {List<String>? fontFamilyFallback}) {
  final dark = brightness == Brightness.dark;
  var scheme = ColorScheme.fromSeed(
    seedColor: brandCrimson,
    brightness: brightness,
    dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
  );
  scheme = dark
      ? scheme.copyWith(
          surface: const Color(0xff131316),
          surfaceContainerLowest: const Color(0xff0e0e11),
          surfaceContainerLow: const Color(0xff1a1a1e),
          surfaceContainer: const Color(0xff1f1f23),
          surfaceContainerHigh: const Color(0xff28282d),
          surfaceContainerHighest: const Color(0xff333338),
          secondary: const Color(0xffb4c5ff),
          onSecondary: const Color(0xff0b2a6f),
          secondaryContainer: const Color(0xff243f86),
          onSecondaryContainer: const Color(0xffdbe1ff),
          outlineVariant: const Color(0xff3a3a40),
          primary: const Color(0xffffb3b5),
          onPrimary: const Color(0xff680016),
          primaryContainer: const Color(0xff5c1120),
          onPrimaryContainer: const Color(0xffffdad9),
          onSurface: const Color(0xffeceaee),
          onSurfaceVariant: const Color(0xffc2bfc7),
        )
      : scheme.copyWith(
          primary: const Color(0xffb3132b),
          primaryContainer: const Color(0xffffdad9),
          onPrimaryContainer: const Color(0xff40000a),
          onSurface: const Color(0xff1c1b1f),
          onSurfaceVariant: const Color(0xff595458),
          surface: const Color(0xfffcfaf9),
          surfaceContainerLowest: Colors.white,
          surfaceContainerLow: const Color(0xfff7f3f2),
          surfaceContainer: const Color(0xfff2edec),
          surfaceContainerHigh: const Color(0xffece6e5),
          surfaceContainerHighest: const Color(0xffe5dfde),
          secondary: brandNavy,
          onSecondary: Colors.white,
          secondaryContainer: const Color(0xffdde3ff),
          onSecondaryContainer: const Color(0xff0b1f5c),
          outlineVariant: const Color(0xffe3dcdb),
        );

  final base = ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    brightness: brightness,
    scaffoldBackgroundColor: scheme.surface,
  );
  var textTheme = base.textTheme.copyWith(
    headlineMedium: base.textTheme.headlineMedium
        ?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.5),
    headlineSmall: base.textTheme.headlineSmall
        ?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.3),
    titleLarge:
        base.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
    titleMedium:
        base.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
    labelLarge:
        base.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
  );
  if (fontFamilyFallback != null) {
    textTheme = textTheme.apply(fontFamilyFallback: fontFamilyFallback);
  }

  final rounded =
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(20));
  return base.copyWith(
    textTheme: textTheme,
    extensions: [dark ? StatusColors.dark : StatusColors.light],
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: textTheme.titleLarge
          ?.copyWith(color: scheme.onSurface, fontWeight: FontWeight.w800),
    ),
    cardTheme: CardThemeData(
      margin: const EdgeInsets.symmetric(vertical: 6),
      elevation: 0,
      color: dark ? scheme.surfaceContainerLow : scheme.surfaceContainerLowest,
      surfaceTintColor: Colors.transparent,
      shape: rounded.copyWith(side: BorderSide(color: scheme.outlineVariant)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor:
          dark ? scheme.surfaceContainerLow : scheme.surfaceContainerLowest,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: scheme.primary, width: 2),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: textTheme.labelLarge?.copyWith(fontSize: 16),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: dark ? scheme.surfaceContainerLow : scheme.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: scheme.primaryContainer,
      elevation: 0,
      iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? scheme.onPrimaryContainer
              : scheme.onSurfaceVariant)),
      labelTextStyle: WidgetStateProperty.resolveWith((states) =>
          textTheme.labelMedium?.copyWith(
              fontWeight: states.contains(WidgetState.selected)
                  ? FontWeight.w800
                  : FontWeight.w500)),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 1),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24))),
  );
}
