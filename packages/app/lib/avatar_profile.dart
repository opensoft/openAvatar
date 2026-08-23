// THE domain-profile consumption seams (T014/T019 — US1; data-model §5;
// spec FR-002/FR-003/FR-006/FR-007/FR-012; clarify R1/R4).
//
// This module is the app layer's SINGLE meeting point between the loaded
// profile configuration (pure avc_contracts value objects produced by
// `loadProfileBundle`) and the Flutter-side client surfaces. It exposes:
//
//   * [avatarProfileProvider] — the boot-time configuration seam. Its DEFAULT
//     body returns null ("naked mode", FR-002): the neutral client ships no
//     bundle directory, so an override-free launch renders exactly today's
//     neutral chrome. Production `main.dart` overrides it via
//     `.overrideWithValue(config)` after the pre-run asset probe; tests
//     override it the same way. Provider overrides ARE the seam (locked
//     decision 2).
//
//   * [presentationModeOf] — the DOCUMENTED 1:1 mapping from
//     avc_contracts' [ProfilePresentationMode] (the pure-package vocabulary)
//     onto avc_session's `PresentationMode` (the view-state enum the reducer
//     and shell own). Both enums carry IDENTICAL members in identical order
//     (`conversation, work, review`); avc_contracts deliberately cannot import
//     avc_session (pure → Flutter dependency direction, data-model §1), so the
//     APP owns the rename. Any future vocabulary drift fails LOUDLY here
//     (exhaustive switch) instead of silently coupling the packages.
//
//   * [a11yToggleSeedsOf] — the accessibility-baseline → EXISTING-toggle
//     seed derivation (T019, research R6: seeds flow through the shell's
//     existing `a11y_toggle:*` state as STARTING values — never a parallel
//     channel; user sovereignty FR-012 preserved because they are starting
//     values only).
//
//   * [ProfileBootErrorScreen] — the fail-closed boot surface (clarify R1 /
//     FR-003): rendered INSTEAD of the router when the probe produced a
//     [ProfileLoadError]. One single static view — plain-language headline on
//     top, the FULL typed technical detail visible beneath without any
//     interaction, NO retry affordance (deterministic loading makes a retry a
//     deterministic reproduction of the same failure), wording framed as a
//     PACKAGING error and never as an online-channel or permission problem.
//
// NOTE on the persona conversion: avc_contracts' `ResolvedPersona` mirrors the
// app-layer `SessionPersona` field-for-field (data-model §1); the app layer
// converts at its consumption site (`main.dart`) because `SessionPersona`
// itself is defined BY the shell module — keeping this module free of an
// import cycle with it.
library;

import 'package:flutter/widgets.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:avc_contracts/avc_contracts.dart'
    show
        AccessibilityFlag,
        AvatarProfileConfig,
        ProfileLoadError,
        ProfilePresentationMode;
import 'package:avc_session/avc_session.dart' show PresentationMode;

/// The stable key of the fail-closed boot-error screen (testability: a
/// decidable assertion target for boot-surface conformance suites).
const Key kProfileBootErrorKey = ValueKey<String>('profile_boot_error');

/// The stable key of the boot screen's plain-language headline text.
const Key kProfileBootErrorHeadlineKey =
    ValueKey<String>('profile_boot_error_headline');

/// The stable key of the boot screen's full typed technical detail text.
const Key kProfileBootErrorDetailKey =
    ValueKey<String>('profile_boot_error_detail');

/// THE profile seam (data-model §5): the loaded domain-profile configuration,
/// or null for NAKED MODE (FR-002 — an absent bundle is a VALID choice of the
/// neutral defaults, never an error).
///
/// The default body is null: an override-free launch renders exactly today's
/// neutral chrome. Production `main.dart` probes `assets/profile/profile.yaml`
/// BEFORE mounting and overrides this provider with the parsed config; a
/// PRESENT-but-invalid bundle never reaches here (main renders the
/// [ProfileBootErrorScreen] instead — fail closed, FR-003).
final Provider<AvatarProfileConfig?> avatarProfileProvider =
    Provider<AvatarProfileConfig?>((Ref ref) => null);

/// Map a loaded [ProfilePresentationMode] onto the avc_session
/// [PresentationMode] the reducer/shell own — the documented 1:1 rename.
///
/// Both enums carry identical members in identical declaration order
/// (`conversation, work, review`; data-model §1). The exhaustive switch makes
/// any future member drift a COMPILE-TIME failure at this seam instead of a
/// silent mis-mapping.
PresentationMode presentationModeOf(ProfilePresentationMode mode) {
  switch (mode) {
    case ProfilePresentationMode.conversation:
      return PresentationMode.conversation;
    case ProfilePresentationMode.work:
      return PresentationMode.work;
    case ProfilePresentationMode.review:
      return PresentationMode.review;
  }
}

/// Derive the STARTING values of the shell's EXISTING a11y toggles from a
/// loaded profile's accessibility baseline (T019 — US1; research R6; FR-012).
///
/// ONE-SOURCE LAW: the returned map is keyed by the shell's OWN toggle-flag
/// names (the `a11y_toggle:*` vocabulary, `kA11yToggleFlags`) so seeds enter
/// BEHIND the same flags users drive — never through a parallel channel. The
/// shell consumes them as initial toggle state only; the user may freely
/// change every flag afterwards, including below the seeded baseline (seeds
/// strengthen the start, they never clamp — clarify R4).
///
/// Only flags the client OWNS a user-facing toggle for today are mapped:
/// `text_only_mode`, `reduced_motion`, `high_contrast`,
/// `pseudo_locale_coverage`. The remaining closed-vocabulary flags
/// (`keyboard_operation`, `stable_focus`, …) describe always-on structural
/// capabilities with no user toggle to seed; declaring them is additive and
/// inert here by construction (nothing else is invented for them).
Map<String, bool> a11yToggleSeedsOf(AvatarProfileConfig? config) {
  final Map<AccessibilityFlag, bool>? baseline = config?.accessibilityBaseline?.flags;
  if (baseline == null) {
    return const <String, bool>{};
  }
  return <String, bool>{
    if (baseline.containsKey(AccessibilityFlag.textOnlyMode))
      'text_only': baseline[AccessibilityFlag.textOnlyMode]!,
    if (baseline.containsKey(AccessibilityFlag.reducedMotion))
      'reduced_motion': baseline[AccessibilityFlag.reducedMotion]!,
    if (baseline.containsKey(AccessibilityFlag.highContrast))
      'high_contrast': baseline[AccessibilityFlag.highContrast]!,
    if (baseline.containsKey(AccessibilityFlag.pseudoLocaleCoverage))
      'pseudo_locale': baseline[AccessibilityFlag.pseudoLocaleCoverage]!,
  };
}

/// The fail-closed boot surface (clarify R1; FR-003): one single STATIC view —
/// a plain-language headline on top, the FULL typed technical detail
/// ([ProfileLoadError.message] names defect class + locator) visible beneath
/// WITHOUT any interaction, and NO retry affordance (loading is a pure
/// function of bundle bytes, so retrying reproduces the identical failure).
///
/// The wording frames the defect as a PACKAGING error of the shipped bundle —
/// never a safety/permission denial and never an online-channel problem.
/// Keyed ([kProfileBootErrorKey], plus stable headline/detail keys) so
/// conformance suites assert against it without string-matching layout.
class ProfileBootErrorScreen extends StatelessWidget {
  const ProfileBootErrorScreen({
    super.key = kProfileBootErrorKey,
    required this.error,
  });

  /// The typed load failure the probe produced. NOTHING from the invalid
  /// bundle is applied anywhere else (fail closed) — this screen is the only
  /// thing the launch mounts.
  final ProfileLoadError error;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF1B212D),
      child: DefaultTextStyle(
        style: const TextStyle(
          fontSize: 14,
          color: Color(0xFFE6ECF6),
          decoration: TextDecoration.none,
        ),
        child: Padding(
          padding: const EdgeInsets.all(24),
          // Scroll-safe single view: even a long typed detail stays fully
          // VISIBLE (reachable by scroll on a small screen) — collapsed or
          // truncated detail would defeat the photograph-the-screen recovery
          // path (clarify R1 rationale).
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  'This app cannot start: its profile bundle '
                  'was packaged incorrectly.',
                  key: kProfileBootErrorHeadlineKey,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFFE6ECF6),
                    decoration: TextDecoration.none,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'No settings were applied. Whoever packaged this application '
                  'needs to fix the bundled profile; restarting cannot change '
                  'this result.',
                  style: TextStyle(
                    fontSize: 14,
                    color: Color(0xFFB9C4D6),
                    decoration: TextDecoration.none,
                  ),
                ),
                const SizedBox(height: 16),
                // The FULL typed technical detail — defect class and locator
                // information — visible without any interaction.
                Text(
                  '${error.runtimeType}: ${error.message}',
                  key: kProfileBootErrorDetailKey,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF9FB0CC),
                    decoration: TextDecoration.none,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
