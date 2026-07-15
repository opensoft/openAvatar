// The accessibility primitives (T083 — US5 / F4; FR-027/FR-028/FR-029;
// contracts/ci-gates.md gate v).
//
// The reusable a11y building blocks the production shell composes to satisfy the
// eleven `accessibility_baseline` gating capabilities:
//   * `a11y_theme.dart`         — high-contrast (>= 7:1) + reduced-motion theme
//                                 values;
//   * `live_region_announcer.dart` — the always-on `live_region` announcer node
//                                 (`screen_reader_announcements`);
//   * `a11y_toggle.dart`        — the keyboard-operable `a11y_toggle:<flag>`
//                                 toggles (`keyboard_operation`/`stable_focus`/
//                                 `visible_focus`);
//   * `captions_surface.dart`   — the labeled `captions_surface` spoken-transcript
//                                 surface (`captions`).
//
// The per-state NON-COLOR cues (`non_color_cues`) live at their state sources —
// `avatarNonColorCue` (avatar_view, the six avatar states) and
// `controlHealthCue`/`mediaStateCue` (the authoritative status strip, the axis
// states) — and are surfaced as text by those widgets; this module composes them,
// it does not redefine them. The text-only PEER renderer (`text_only_mode`) is the
// avatar_view `TextOnlyAvatar`, and the pseudo-locale path
// (`pseudo_locale_coverage`) is the app's `pseudo_locale.dart` — both peers of
// these primitives, wired by the shell.
library;

export 'a11y_theme.dart';
export 'a11y_toggle.dart';
export 'captions_surface.dart';
export 'live_region_announcer.dart';
