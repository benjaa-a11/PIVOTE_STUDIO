import 'package:flutter/material.dart';

/// Radios permitidos por el sistema visual.
class AppRadius {
  AppRadius._();

  static const double xxs = 6;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  // Existing channel cards and the pre-existing Material card theme retain
  // their established 18px shape as an explicit legacy product exception.
  static const double card = 18;
  static const double lg = 24;
  static const double hero = 24;
  static const double sheet = 24;
  static const double xl = 24;
  static const double xxl = 24;
  static const double pill = 999;

  static BorderRadius get xsAll => BorderRadius.circular(xs);
  static BorderRadius get sAll => BorderRadius.circular(sm);
  static BorderRadius get mAll => BorderRadius.circular(md);
  static BorderRadius get cardAll => BorderRadius.circular(card);
  static BorderRadius get lAll => BorderRadius.circular(lg);
  static BorderRadius get heroAll => BorderRadius.circular(hero);
  static BorderRadius get sheetAll =>
      const BorderRadius.vertical(top: Radius.circular(sheet));
  static BorderRadius get xlAll => BorderRadius.circular(xl);
  static BorderRadius get pillAll => BorderRadius.circular(pill);

  static const BorderRadius topXl = BorderRadius.vertical(
    top: Radius.circular(xl),
  );
  static const BorderRadius bottomXxl = BorderRadius.vertical(
    bottom: Radius.circular(xxl),
  );
}
