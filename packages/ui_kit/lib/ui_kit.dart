/// ui_kit — FLUTTER widget package.
///
/// Public surface (US3 / F2):
///   * `governed_action_card.dart` — the governed-action card rendering
///     canonical intent/approval/outcome ONLY (T059);
///   * `outcome_view.dart` — denial/failure/cancellation + handoff-scope-no-token
///     rendering via the outcome/fallback slots (T060);
///   * `effect_bound_confirmation.dart` — the effect-bound confirmation modal
///     (structured value bound to the exact effect; F2 modal a11y) (T061);
///   * `sanitizer.dart` — the untrusted-content sanitizer + `SafeText` (T062).
///   * `a11y/a11y.dart` — the accessibility primitives (live-region announcer,
///     a11y toggles, captions surface, high-contrast/reduced-motion theme) (T083).
///
/// This package declares only `flutter` (no `avc_contracts`/`avc_session`/`yaml`)
/// — every widget is self-contained; the app maps its reducer view-state onto
/// these plain models at the call site.
library;

export 'a11y/a11y.dart';
export 'effect_bound_confirmation.dart';
export 'governed_action_card.dart';
export 'outcome_view.dart';
export 'sanitizer.dart';
