// Accessibility theme values — high-contrast + reduced-motion (T083 — US5 / F4;
// FR-027; contracts/ci-gates.md gate v `high_contrast` / `reduced_motion`).
//
// The high-contrast palette meets a text contrast ratio of at least 7:1 on the
// qualified desktop platform (FR-027) — a documented desktop threshold, NOT a web
// AA claim (FR-041). Pure-black on pure-white is 21:1, comfortably above 7:1, and
// deterministic (fixed ARGB, no theme dependence) so the gate (iv) golden that
// locks the high-contrast theme is frame-exact.
//
// Reduced motion is NOT a colour concern — it is signalled by
// `MediaQuery.disableAnimations` (the SAME flag the harness reduced-motion toggle
// drives, FR-032) and consumed by the avatar renderer as a single static rest
// frame (FR-021). This module carries only the [reducedMotionForcesStaticFrame]
// documentation constant so the two a11y theme concerns live together.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// A background/foreground colour pair. The pair's WCAG relative-luminance
/// contrast ratio is the [contrastRatio] — the high-contrast pair is >= 7:1.
@immutable
class A11yPalette {
  const A11yPalette({required this.background, required this.foreground});

  /// The standard (non-high-contrast) shell palette.
  static const A11yPalette standard = A11yPalette(
    background: Color(0xFF10131A),
    foreground: Color(0xFFE6ECF6),
  );

  /// The high-contrast shell palette — pure black on pure white (21:1, >= 7:1).
  static const A11yPalette highContrast = A11yPalette(
    background: Color(0xFF000000),
    foreground: Color(0xFFFFFFFF),
  );

  /// The shell background colour (the root surface).
  final Color background;

  /// The default text/ink colour rendered on [background].
  final Color foreground;

  /// Select the palette for the active high-contrast flag.
  static A11yPalette forContrast({required bool highContrast}) =>
      highContrast ? A11yPalette.highContrast : A11yPalette.standard;

  /// The WCAG relative-luminance contrast ratio of [foreground] on [background]
  /// (pure, offline) — the same computation the gate (v) test asserts is >= 7:1
  /// for the high-contrast pair.
  double get contrastRatio {
    final double lf = _luminance(foreground);
    final double lb = _luminance(background);
    final double hi = math.max(lf, lb);
    final double lo = math.min(lf, lb);
    return (hi + 0.05) / (lo + 0.05);
  }

  static double _channel(double c) =>
      c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

  static double _luminance(Color c) =>
      0.2126 * _channel(c.r) + 0.7152 * _channel(c.g) + 0.0722 * _channel(c.b);
}

/// Documentation constant: reduced motion (via `MediaQuery.disableAnimations`)
/// forces the avatar's single static rest frame (FR-021). Kept here so the two
/// a11y-theme concerns (high contrast + reduced motion) are colocated.
const bool reducedMotionForcesStaticFrame = true;
