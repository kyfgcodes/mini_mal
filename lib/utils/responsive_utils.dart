import 'package:flutter/material.dart';

/// Helper functions for responsive / constraint-aware sizing
class Responsive {
  /// Percentage of current screen width
  static double wp(BuildContext context, double percent) {
    return MediaQuery.sizeOf(context).width * (percent / 100);
  }

  /// Percentage of current screen height
  static double hp(BuildContext context, double percent) {
    return MediaQuery.sizeOf(context).height * (percent / 100);
  }

  /// Responsive padding — scales with screen width (good default)
  static double padding(BuildContext context, [double basePercent = 4]) {
    return wp(context, basePercent).clamp(8.0, 24.0); // min 8px, max ~24px
  }

  /// Responsive font size — scales gently with screen width
  static double fontSize(BuildContext context, double baseSize) {
    return (baseSize * (MediaQuery.sizeOf(context).width / 375)).clamp(
      14.0,
      26.0,
    );
    // 375 ≈ iPhone SE / small phone reference width
  }

  /// Responsive icon / loader size
  static double iconSize(BuildContext context, [double scale = 1.0]) {
    return wp(context, 8) * scale; // ~8% of width, usually 28–48 px
  }
}
