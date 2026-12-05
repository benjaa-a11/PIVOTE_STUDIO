import 'package:flutter/material.dart';

/// Shared component dimensions. Heights are also the minimum interactive
/// targets used by the component library.
class AppMetrics {
  AppMetrics._();

  static const double buttonHeight = 48;
  static const double minimumTouchTarget = 44;
  static const double circularIconButtonSize = 48;
  static const double iconSize = 20;
  static const double smallIconSize = 16;
  static const double progressIndicatorSize = 16;
  static const double progressStrokeWidth = 2;
  static const double borderWidth = 1;
  static const double skeletonLineHeight = 16;
  static const double stateIconContainer = 64;
  static const double stateIconSize = 28;
  static const double dialogMaxWidth = 480;
  static const double sheetMaxWidth = 720;
  static const double stateContentMaxWidth = 420;
}

/// Spacing scale used throughout screens and shared components.
/// All spacing values are multiples of four.
class AppSpacing {
  AppSpacing._();

  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 48;
  static const double xxxl = 64;
  static const double section = 32;

  static const EdgeInsets screenH = EdgeInsets.symmetric(horizontal: md);
  static const EdgeInsets cardPadding = EdgeInsets.all(md);
}
