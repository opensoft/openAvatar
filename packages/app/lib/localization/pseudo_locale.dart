// Pseudo-locale + zoom-reflow localization path (T085 — US5 / F4; FR-030;
// contracts/ci-gates.md gate v `pseudo_locale_coverage`).
//
// Proves the localization/reflow path WITHOUT real i18n. [pseudoLocalize]
// transforms every user-facing string per FR-030's pseudo-locale transformation:
//   1. ACCENT — ASCII letters map to diacritic homoglyphs (a → á, e → é, …);
//   2. EXPAND — the string grows by ~40% in length (localization headroom);
//   3. BRACKET — the whole string is wrapped in `[` … `]`.
// e.g. `Save` → `[Šåávéé——]`. Bracketing alone is NOT the marker (the shell's
// active-mode chip is `[conversation]`, bracketed but ASCII) — the ACCENT (a rune
// > U+007F) is what distinguishes a pseudo-localized string, so the gating test's
// detector requires both a bracket and a non-ASCII rune (FR-030).
//
// This is a display-time transform (no i18n catalog, no ARB, no `intl`): the
// production shell routes its user-facing strings through [pseudoLocalize] when the
// pseudo-locale is active. The active flag is ONE source: the production a11y
// toggle (`a11y_toggle:pseudo_locale`) sets the shell's local flag, and the
// developer harness drives the SAME path by wrapping the surface in a
// [PseudoLocaleScope] (FR-032 — the harness toggle is a convenience that sets the
// one flag, never an independent second source). The shell ORs the two.
//
// Reflow (FR-030): pseudo-localized (longer) strings must still reflow with no
// truncation/clipping/overlap at 400% zoom and every region reachable — the shell
// keeps its single vertical reflow, so an expanded string wraps rather than
// clipping. This module owns only the string transform + the scope flag; the shell
// owns the reflow layout.
//
// Purity: pure Dart string transform + a lightweight InheritedWidget — no clock,
// no entropy, no network.
library;

import 'package:flutter/widgets.dart';

/// The ASCII → diacritic-homoglyph map (FR-030 "accented"). Covers the ASCII
/// letters; every other code unit passes through unchanged. Each mapped rune is
/// > U+007F, so any letter-bearing string becomes detectably non-ASCII.
const Map<String, String> _accentMap = <String, String>{
  'a': 'á', 'b': 'ḃ', 'c': 'ç', 'd': 'ḋ', 'e': 'é', 'f': 'ḟ', 'g': 'ĝ',
  'h': 'ĥ', 'i': 'í', 'j': 'ĵ', 'k': 'ķ', 'l': 'ĺ', 'm': 'ḿ', 'n': 'ñ',
  'o': 'ó', 'p': 'ṗ', 'q': 'q̌', 'r': 'ŕ', 's': 'š', 't': 'ţ', 'u': 'ú',
  'v': 'ṽ', 'w': 'ŵ', 'x': 'ẋ', 'y': 'ý', 'z': 'ž',
  'A': 'Á', 'B': 'Ḃ', 'C': 'Ç', 'D': 'Ḋ', 'E': 'É', 'F': 'Ḟ', 'G': 'Ĝ',
  'H': 'Ĥ', 'I': 'Í', 'J': 'Ĵ', 'K': 'Ķ', 'L': 'Ĺ', 'M': 'Ḿ', 'N': 'Ñ',
  'O': 'Ó', 'P': 'Ṗ', 'Q': 'Q̌', 'R': 'Ŕ', 'S': 'Š', 'T': 'Ţ', 'U': 'Ú',
  'V': 'Ṽ', 'W': 'Ŵ', 'X': 'Ẋ', 'Y': 'Ý', 'Z': 'Ž',
};

/// The expansion pad character — a non-ASCII em dash (U+2014). Padding both
/// expands the string ~40% (localization headroom) and guarantees a non-ASCII
/// rune even for a digits/punctuation-only string.
const String _padChar = '—';

/// Pseudo-localize [input]: accent its letters, expand it ~40%, and bracket it
/// (FR-030). Empty input is returned unchanged (nothing user-facing to localize).
/// Pure + deterministic — the same input always yields the same output.
String pseudoLocalize(String input) {
  if (input.isEmpty) {
    return input;
  }
  final StringBuffer buf = StringBuffer('[');
  for (final int rune in input.runes) {
    final String ch = String.fromCharCode(rune);
    buf.write(_accentMap[ch] ?? ch);
  }
  // Expand by ~40% (at least one pad char so a short string still reflows longer).
  final int pad = (input.length * 0.4).ceil().clamp(1, 1 << 20);
  for (int i = 0; i < pad; i++) {
    buf.write(_padChar);
  }
  buf.write(']');
  return buf.toString();
}

/// An inherited flag that turns the pseudo-locale on for a subtree — the seam the
/// developer harness (T086) uses to drive the SAME production pseudo-locale path
/// the `a11y_toggle:pseudo_locale` toggle drives (FR-032, one source). Production
/// code reads [enabledOf]; the shell ORs it with its local toggle.
class PseudoLocaleScope extends InheritedWidget {
  const PseudoLocaleScope({
    super.key,
    required this.enabled,
    required super.child,
  });

  /// Whether the pseudo-locale is active for the subtree.
  final bool enabled;

  /// The nearest scope's [enabled] flag, or `false` when none is present.
  static bool enabledOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<PseudoLocaleScope>()
          ?.enabled ??
      false;

  @override
  bool updateShouldNotify(PseudoLocaleScope oldWidget) =>
      oldWidget.enabled != enabled;
}
