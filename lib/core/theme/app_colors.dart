import 'package:flutter/material.dart';

/// Paleta base de **Pivote v5.0** — ÚNICA fuente de verdad cromática.
///
/// Evolución v5.0:
///  1. **Neutros** (Obsidiana pura en Oscuro / Porcelana limpia en Claro):
///     negro profundo `#000000`, superficies `#0D0D12` / `#13131A` / `#1B1B24`
///     y bordes translúcidos de alta precisión.
///  2. **Acento de marca** (Violeta Eléctrico `#A855F7` / `#9333EA` en Oscuro,
///     `#7E22CE` en Claro): atmósfera superior, indicadores activos, selecciones
///     y focos interactivos.
///  3. **Señal / En vivo / Semánticos** (Carmesí `#FF4D5E` para EN VIVO y alertas,
///     Esmeralda `#34D399` para validaciones exitosas).
class AppColors {
  AppColors._();

  // ── 1. Neutros — Modo Oscuro (Obsidiana pura v5.0) ─────────────────────────
  static const Color darkBg = Color(0xFF000000); // Lienzo negro puro v5.0
  static const Color darkBg1 = Color(0xFF0D0D12); // Superficie nivel 1 (cards)
  static const Color darkBg2 = Color(0xFF13131A); // Superficie nivel 2 (inputs/pills)
  static const Color darkBg3 = Color(0xFF1B1B24); // Superficie nivel 3 (hover/elevado)
  static const Color darkBg4 = Color(0xFF262633); // Tracks / controles inactivos
  static const Color darkBorder = Color(0x16FFFFFF); // Hairline 1px sutil (~8.5%)
  static const Color darkBorder2 = Color(0x24FFFFFF); // Borde enfatizado (~14%)
  static const Color darkText = Color(0xFFFFFFFF); // Texto principal blanco puro
  static const Color darkText2 = Color(0xFFB8B8C4); // Texto secundario
  static const Color darkText3 = Color(0xFF8A8A98); // Texto terciario / silenciado

  // ── 1. Neutros — Modo Claro (Porcelana de estudio) ─────────────────────────
  static const Color lightBg = Color(0xFFF5F5F8);
  static const Color lightBg1 = Color(0xFFFFFFFF);
  static const Color lightBg2 = Color(0xFFEEEEF4);
  static const Color lightBg3 = Color(0xFFE4E4EE);
  static const Color lightBg4 = Color(0xFFD4D4E2);
  static const Color lightBorder = Color(0xFFE2E2EC);
  static const Color lightBorder2 = Color(0xFFCBCBD9);
  static const Color lightText = Color(0xFF09090D);
  static const Color lightText2 = Color(0xFF4A4A5A);
  static const Color lightText3 = Color(0xFF7C7C8E);

  // ── 2. Acento de marca v5.0 (Violeta Eléctrico / Amatista) ─────────────────
  static const Color darkAccent = Color(0xFFA855F7);
  static const Color lightAccent = Color(0xFF7E22CE);
  static const Color onDarkAccent = Color(0xFFFFFFFF);
  static const Color onLightAccent = Color(0xFFFFFFFF);

  /// Variantes tonales del acento violeta v5.0.
  static const Color accent = darkAccent;
  static const Color accentStrong = Color(0xFF9333EA);
  static const Color accentTint = Color(0xFFD8B4FE);
  static const Color lightAccentTint = Color(0xFF9333EA);
  static const Color accentBg = Color(0x24A855F7);

  /// Alias semánticos alineados a v5.0.
  static const Color violet = Color(0xFFA855F7);
  static const Color secondary = Color(0xFFC084FC);

  // ── 3. Señal / En vivo / Semánticos ────────────────────────────────────────
  static const Color darkDanger = Color(0xFFFF4D5E);
  static const Color lightDanger = Color(0xFFE11D48);

  static const Color darkSuccess = Color(0xFF34D399);
  static const Color lightSuccess = Color(0xFF059669);
  static const Color darkInfo = Color(0xFFC084FC);
  static const Color lightInfo = Color(0xFF7E22CE);
  static const Color darkWarning = Color(0xFFFBBF24);
  static const Color lightWarning = Color(0xFFB45309);

  // ── Superficies Glassmorphic / Difuminadas ─────────────────────────────────
  static const Color glass = Color(0x0DFFFFFF);
  static const Color glass2 = Color(0x17FFFFFF);
  static const Color glassBorder = Color(0x1CFFFFFF);
  static const Color glassBorderSubtle = Color(0x12FFFFFF);
  static const Color glassPanel = Color(0xE00C0C12);
  static const Color lightGlassPanel = Color(0xEBFFFFFF);

  // ── Constantes agnósticas (compatibilidad con MatchesHero & reproductores) ─
  static const Color live = Color(0xFFFF4D5E);
  static const Color liveTint = Color(0xFFFF8591);
  static const Color danger = live;
  static const Color error = live;

  static const Color positive = darkSuccess;
  static const Color success = darkSuccess;

  static const Color warning = darkWarning;
  static const Color gold = Color(0xFFFBBF24);

  static const Color info = darkInfo;

  static const Color lightSurface2 = lightBg2;
  static const Color darkText1 = darkText;

  static const Color slate = Color(0xFF8A8A98);
  static const Color slate400 = Color(0xFFB8B8C4);
  static const Color slate200 = Color(0xFFF4F4F8);
  static const Color slate50 = Color(0xFFFAFAFC);

  static const Color ink0 = Color(0xFF050508);
  static const Color ink1 = Color(0xFF0D0D12);
  static const Color ink2 = Color(0xFF13131A);
  static const Color ink3 = Color(0xFF1B1B24);
}
