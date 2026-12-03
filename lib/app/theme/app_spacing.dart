import 'package:flutter/widgets.dart';

/// Consistent 4/8-point spacing, corner radius, and layout width tokens.
class AppSpacing {
  const AppSpacing._();

  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;

  static const double radiusSm = 8;
  static const double radiusMd = 12;
  static const double radiusLg = 14;

  static const double maxContentWidth = 920;
  static const double maxSendWidth = 1040;
  static const double desktopBreakpoint = 760;

  static EdgeInsets pagePadding(double availableWidth) {
    if (availableWidth < 400) {
      return const EdgeInsets.symmetric(horizontal: sm, vertical: sm);
    }
    if (availableWidth >= desktopBreakpoint) {
      return const EdgeInsets.symmetric(horizontal: xl, vertical: md);
    }
    return const EdgeInsets.symmetric(horizontal: md, vertical: md);
  }
}
