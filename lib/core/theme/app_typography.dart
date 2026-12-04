import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Identidad tipográfica ÚNICA de **Pivote v5.0**.
///
/// Familia principal: **Inter** — tipografía moderna de interfaz con máxima
/// legibilidad, pesos precisos y tracking refinado en todas las pantallas.
///
/// Excepciones especializadas:
/// - [AppFont.score] (**Big Shoulders Display**) reservada exclusivamente para
///   los dígitos del marcador deportivo en `MatchesHero`.
/// - [AppFont.mono] (**JetBrains Mono**) para códigos, horarios, badges y métricas.
class AppFont {
  AppFont._();

  static final Map<FontWeight, TextStyle> _interCache = {};
  static final Map<FontWeight, TextStyle> _scoreCache = {};
  static final Map<FontWeight, TextStyle> _monoCache = {};

  static TextStyle _baseInter(FontWeight weight) =>
      _interCache.putIfAbsent(weight, () => GoogleFonts.inter(fontWeight: weight));

  static TextStyle _baseScore(FontWeight weight) => _scoreCache.putIfAbsent(
        weight,
        () => GoogleFonts.bigShouldersDisplay(fontWeight: weight),
      );

  static TextStyle _baseMono(FontWeight weight) => _monoCache.putIfAbsent(
        weight,
        () => GoogleFonts.jetBrainsMono(
          fontWeight: weight,
          fontFeatures: const [ui.FontFeature.tabularFigures()],
        ),
      );

  /// Estilo tipográfico principal unificado (`Inter`) para toda la aplicación.
  static TextStyle primary({
    TextStyle? textStyle,
    Color? color,
    Color? backgroundColor,
    double? fontSize,
    FontWeight? fontWeight,
    FontStyle? fontStyle,
    double? letterSpacing,
    double? wordSpacing,
    TextBaseline? textBaseline,
    double? height,
    Locale? locale,
    Paint? foreground,
    Paint? background,
    List<Shadow>? shadows,
    List<ui.FontFeature>? fontFeatures,
    TextDecoration? decoration,
    Color? decorationColor,
    TextDecorationStyle? decorationStyle,
    double? decorationThickness,
  }) {
    if (textStyle != null) {
      return GoogleFonts.inter(
        textStyle: textStyle,
        color: color,
        backgroundColor: backgroundColor,
        fontSize: fontSize,
        fontWeight: fontWeight,
        fontStyle: fontStyle,
        letterSpacing: letterSpacing,
        wordSpacing: wordSpacing,
        textBaseline: textBaseline,
        height: height,
        locale: locale,
        foreground: foreground,
        background: background,
        shadows: shadows,
        fontFeatures: fontFeatures,
        decoration: decoration,
        decorationColor: decorationColor,
        decorationStyle: decorationStyle,
        decorationThickness: decorationThickness,
      );
    }
    return _baseInter(fontWeight ?? FontWeight.w400).copyWith(
      color: color,
      backgroundColor: backgroundColor,
      fontSize: fontSize,
      fontStyle: fontStyle,
      letterSpacing: letterSpacing,
      wordSpacing: wordSpacing,
      textBaseline: textBaseline,
      height: height,
      locale: locale,
      foreground: foreground,
      background: background,
      shadows: shadows,
      fontFeatures: fontFeatures,
      decoration: decoration,
      decorationColor: decorationColor,
      decorationStyle: decorationStyle,
      decorationThickness: decorationThickness,
    );
  }

  /// Alias semántico de [primary] para migración limpia en toda la app.
  static TextStyle text({
    TextStyle? textStyle,
    Color? color,
    Color? backgroundColor,
    double? fontSize,
    FontWeight? fontWeight,
    FontStyle? fontStyle,
    double? letterSpacing,
    double? wordSpacing,
    TextBaseline? textBaseline,
    double? height,
    Locale? locale,
    Paint? foreground,
    Paint? background,
    List<Shadow>? shadows,
    List<ui.FontFeature>? fontFeatures,
    TextDecoration? decoration,
    Color? decorationColor,
    TextDecorationStyle? decorationStyle,
    double? decorationThickness,
  }) =>
      primary(
        textStyle: textStyle,
        color: color,
        backgroundColor: backgroundColor,
        fontSize: fontSize,
        fontWeight: fontWeight,
        fontStyle: fontStyle,
        letterSpacing: letterSpacing,
        wordSpacing: wordSpacing,
        textBaseline: textBaseline,
        height: height,
        locale: locale,
        foreground: foreground,
        background: background,
        shadows: shadows,
        fontFeatures: fontFeatures,
        decoration: decoration,
        decorationColor: decorationColor,
        decorationStyle: decorationStyle,
        decorationThickness: decorationThickness,
      );

  /// Marcadores numéricos del Matches Hero y agenda deportiva.
  static TextStyle score({
    TextStyle? textStyle,
    Color? color,
    Color? backgroundColor,
    double? fontSize,
    FontWeight? fontWeight,
    FontStyle? fontStyle,
    double? letterSpacing,
    double? wordSpacing,
    TextBaseline? textBaseline,
    double? height,
    Locale? locale,
    Paint? foreground,
    Paint? background,
    List<Shadow>? shadows,
    List<ui.FontFeature>? fontFeatures,
    TextDecoration? decoration,
    Color? decorationColor,
    TextDecorationStyle? decorationStyle,
    double? decorationThickness,
  }) {
    if (textStyle != null) {
      return GoogleFonts.bigShouldersDisplay(
        textStyle: textStyle,
        color: color,
        backgroundColor: backgroundColor,
        fontSize: fontSize,
        fontWeight: fontWeight,
        fontStyle: fontStyle,
        letterSpacing: letterSpacing,
        wordSpacing: wordSpacing,
        textBaseline: textBaseline,
        height: height,
        locale: locale,
        foreground: foreground,
        background: background,
        shadows: shadows,
        fontFeatures: fontFeatures,
        decoration: decoration,
        decorationColor: decorationColor,
        decorationStyle: decorationStyle,
        decorationThickness: decorationThickness,
      );
    }
    return _baseScore(fontWeight ?? FontWeight.w700).copyWith(
      color: color,
      backgroundColor: backgroundColor,
      fontSize: fontSize,
      fontStyle: fontStyle,
      letterSpacing: letterSpacing,
      wordSpacing: wordSpacing,
      textBaseline: textBaseline,
      height: height,
      locale: locale,
      foreground: foreground,
      background: background,
      shadows: shadows,
      fontFeatures: fontFeatures,
      decoration: decoration,
      decorationColor: decorationColor,
      decorationStyle: decorationStyle,
      decorationThickness: decorationThickness,
    );
  }

  /// Tipografía monoespaciada (`JetBrains Mono`) para marcadores tabulares,
  /// minutos en vivo, badges y métricas técnicas.
  static TextStyle mono({
    TextStyle? textStyle,
    Color? color,
    Color? backgroundColor,
    double? fontSize,
    FontWeight? fontWeight,
    FontStyle? fontStyle,
    double? letterSpacing,
    double? wordSpacing,
    TextBaseline? textBaseline,
    double? height,
    Locale? locale,
    Paint? foreground,
    Paint? background,
    List<Shadow>? shadows,
    List<ui.FontFeature>? fontFeatures,
    TextDecoration? decoration,
    Color? decorationColor,
    TextDecorationStyle? decorationStyle,
    double? decorationThickness,
  }) {
    if (textStyle != null) {
      return GoogleFonts.jetBrainsMono(
        textStyle: textStyle,
        color: color,
        backgroundColor: backgroundColor,
        fontSize: fontSize,
        fontWeight: fontWeight,
        fontStyle: fontStyle,
        letterSpacing: letterSpacing,
        wordSpacing: wordSpacing,
        textBaseline: textBaseline,
        height: height,
        locale: locale,
        foreground: foreground,
        background: background,
        shadows: shadows,
        fontFeatures: fontFeatures ?? const [ui.FontFeature.tabularFigures()],
        decoration: decoration,
        decorationColor: decorationColor,
        decorationStyle: decorationStyle,
        decorationThickness: decorationThickness,
      );
    }
    return _baseMono(fontWeight ?? FontWeight.w500).copyWith(
      color: color,
      backgroundColor: backgroundColor,
      fontSize: fontSize,
      fontStyle: fontStyle,
      letterSpacing: letterSpacing,
      wordSpacing: wordSpacing,
      textBaseline: textBaseline,
      height: height,
      locale: locale,
      foreground: foreground,
      background: background,
      shadows: shadows,
      fontFeatures: fontFeatures ?? const [ui.FontFeature.tabularFigures()],
      decoration: decoration,
      decorationColor: decorationColor,
      decorationStyle: decorationStyle,
      decorationThickness: decorationThickness,
    );
  }
}

/// Escala tipográfica centralizada del Design System.
///
/// Jerarquía definida:
/// - Display / Títulos principales: 28–32px, w800, tracking negativo
/// - Headlines / Encabezados de pantalla: 20–24px, w700–w800
/// - Titles / Encabezados de sección y tarjetas: 14–18px, w600–w700
/// - Body / Texto general y secundario: 12.5–16px, w400–w500
/// - Labels / Botones, badges, chips y textos pequeños: 10.5–14px, w600–w700
class AppTypography {
  AppTypography._();

  static TextTheme textTheme({
    required Color primary,
    required Color secondary,
    required Color tertiary,
  }) {
    TextStyle s(
      double size,
      FontWeight weight,
      Color color, {
      double? ls,
      double h = 1.3,
    }) =>
        AppFont.primary(
          fontSize: size,
          fontWeight: weight,
          color: color,
          letterSpacing: ls,
          height: h,
        );

    return TextTheme(
      // Títulos principales / Hero
      displayLarge: s(32, FontWeight.w800, primary, ls: -0.8, h: 1.12),
      displayMedium: s(28, FontWeight.w800, primary, ls: -0.6, h: 1.15),
      displaySmall: s(24, FontWeight.w700, primary, ls: -0.5, h: 1.18),

      // Encabezados de pantalla
      headlineLarge: s(24, FontWeight.w800, primary, ls: -0.5, h: 1.2),
      headlineMedium: s(21, FontWeight.w700, primary, ls: -0.4, h: 1.22),
      headlineSmall: s(18, FontWeight.w700, primary, ls: -0.3, h: 1.25),

      // Encabezados de sección y títulos de tarjeta
      titleLarge: s(17, FontWeight.w700, primary, ls: -0.25, h: 1.28),
      titleMedium: s(15, FontWeight.w700, primary, ls: -0.15, h: 1.32),
      titleSmall: s(13.5, FontWeight.w600, primary, ls: -0.1, h: 1.32),

      // Texto general y secundario
      bodyLarge: s(15.5, FontWeight.w400, secondary, h: 1.5),
      bodyMedium: s(13.5, FontWeight.w400, secondary, h: 1.48),
      bodySmall: s(12, FontWeight.w500, tertiary, h: 1.42),

      // Botones, etiquetas, badges y metadatos
      labelLarge: s(14, FontWeight.w700, primary, ls: -0.1, h: 1.2),
      labelMedium: s(12, FontWeight.w600, secondary, ls: 0.1, h: 1.2),
      labelSmall: s(10.5, FontWeight.w700, tertiary, ls: 0.4, h: 1.15),
    );
  }
}

/// Extensiones rápidas para acceder al sistema de diseño desde `BuildContext`.
extension AppThemeContextX on BuildContext {
  ThemeData get theme => Theme.of(this);
  TextTheme get text => Theme.of(this).textTheme;
  ColorScheme get colors => Theme.of(this).colorScheme;
  bool get isDarkMode => Theme.of(this).brightness == Brightness.dark;
}
