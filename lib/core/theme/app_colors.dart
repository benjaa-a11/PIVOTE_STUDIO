import 'package:flutter/material.dart';

/// Paleta editorial de Pivote. Los alias legacy se conservan para que las
/// pantallas aún no migradas mantengan compatibilidad durante la transición.
class AppColors {
  AppColors._();

  // Claro: crema, tinta y coral.
  static const Color lightBg = Color(0xFFFAF9F5);
  static const Color lightBg1 = Color(0xFFF0EEE6);
  static const Color lightBg2 = Color(0xFFF0EEE6);
  static const Color lightBg3 = Color(0xFFE8E6DC);
  static const Color lightBg4 = Color(0xFFE0DED4);
  static const Color lightBorder = Color(0xFFE8E6DC);
  static const Color lightBorder2 = Color(0xFFD8D5CA);
  static const Color lightText = Color(0xFF141413);
  static const Color lightText2 = Color(0xFF6B6962);
  static const Color lightText3 = Color(0xFF6B6962);

  static const Color lightAccent = Color(0xFFCC785C);
  static const Color lightAccentButton = Color(0xFFB5583C);
  static const Color lightAccentText = Color(0xFFA64F38);
  static const Color onLightAccent = Color(0xFF141413);

  // Oscuro: carbón cálido, nunca negro puro.
  static const Color darkBg = Color(0xFF1F1E1D);
  static const Color darkBg1 = Color(0xFF2B2A27);
  static const Color darkBg2 = Color(0xFF2B2A27);
  static const Color darkBg3 = Color(0xFF34322E);
  static const Color darkBg4 = Color(0xFF3A3935);
  static const Color darkBorder = Color(0xFF3A3935);
  static const Color darkBorder2 = Color(0xFF4A4842);
  static const Color darkText = Color(0xFFFAF9F5);
  static const Color darkText2 = Color(0xFFA8A59B);
  static const Color darkText3 = Color(0xFFA8A59B);

  static const Color darkAccent = Color(0xFFD4896E);
  static const Color darkAccentButton = Color(0xFFB5583C);
  static const Color onDarkAccent = Color(0xFF1F1E1D);

  // Nombres semánticos y aliases usados por componentes existentes.
  static const Color accent = darkAccent;
  static const Color accentStrong = Color(0xFFB5583C);
  static const Color accentTint = Color(0xFFE7B6A3);
  static const Color lightAccentTint = Color(0xFFB5583C);
  static const Color accentBg = Color(0x26D4896E);
  static const Color violet = darkAccent;
  static const Color secondary = darkAccent;

  static const Color darkDanger = Color(0xFFFF8A80);
  static const Color lightDanger = Color(0xFFB3261E);
  static const Color darkSuccess = Color(0xFF83B89A);
  static const Color lightSuccess = Color(0xFF356B4A);
  static const Color darkInfo = Color(0xFFA8B8C8);
  static const Color lightInfo = Color(0xFF4D6276);
  static const Color darkWarning = Color(0xFFE4B66A);
  static const Color lightWarning = Color(0xFF805B20);

  static const Color glass = Color(0x0DFFFFFF);
  static const Color glass2 = Color(0x17FFFFFF);
  static const Color glassBorder = Color(0x1CFFFFFF);
  static const Color glassBorderSubtle = Color(0x12FFFFFF);
  static const Color glassPanel = Color(0xE02B2A27);
  static const Color lightGlassPanel = Color(0xEBF0EEE6);

  static const Color live = Color(0xFFB3261E);
  static const Color liveTint = Color(0xFFFF8A80);
  static const Color danger = live;
  static const Color error = lightDanger;
  static const Color positive = darkSuccess;
  static const Color success = darkSuccess;
  static const Color warning = darkWarning;
  static const Color gold = Color(0xFFE4B66A);
  static const Color info = darkInfo;

  static const Color lightSurface2 = lightBg2;
  static const Color darkText1 = darkText;
  static const Color slate = darkText2;
  static const Color slate400 = darkText2;
  static const Color slate200 = lightBg3;
  static const Color slate50 = lightBg;
  static const Color ink0 = darkBg;
  static const Color ink1 = darkBg1;
  static const Color ink2 = darkBg2;
  static const Color ink3 = darkBg3;
}
