// `deriveAvatarState` — the app-land presentation selector (data-model §6;
// contracts/session-core.md § deriveAvatarState).
//
// A PURE function of the normalized view-state: authority → one of the six
// avatar presentation states. The renderer sees no kernel state, owns no clock,
// and cannot affect authority; presentation is DERIVED (gate vi).
//
// NORMATIVE invariants (settled law; normative until the upstream derivation
// table P1 lands — data-model §6/§7):
//   * `control_lost` / `control_degraded` ⇒ `blocked` — NEVER `speaking`;
//   * unknown control axis / a fail-closed safe view-state ⇒ the fail-closed
//     safe avatar state (`blocked`);
//   * `handoff` ⇒ `handoff`.
//
// M0 subset (US1): the seeds exercise only `listening` / `blocked` (+ the cheap
// `handoff` invariant). The full six-state derivation (`thinking`, `speaking`,
// `interrupted`) is US4 (T071), wired to the neutral table once P1 lands.
// `speaking` is NEVER derived across the control axis (the safety property).
//
// Purity: pure Dart — no clock, no entropy, no network. A pure selector over an
// already-computed view-state.
library;

import 'session_state.dart';

/// The six avatar presentation states (data-model §6; avatar-view.md). Exactly
/// these are presentable behind the `AvatarView` seam.
enum AvatarPresentationState {
  listening,
  thinking,
  speaking,
  interrupted,
  blocked,
  handoff,
}

/// Derive the avatar presentation state from the normalized view-state [v].
/// Faithful to the normative §6 invariants: a fail-closed or non-healthy-control
/// view-state derives the safe `blocked` state (never `speaking`); a handoff
/// derives `handoff`; otherwise the M0 baseline is `listening`, with `speaking`
/// reached only under healthy control when the media state observes speech.
AvatarPresentationState deriveAvatarState(NormalizedViewState v) {
  // Fail-closed safe view-state ⇒ the safe avatar state.
  if (v.failClosed) {
    return AvatarPresentationState.blocked;
  }

  // Control axis: lost / degraded / unknown ⇒ blocked (never speaking). Checked
  // BEFORE any media hint so a stale/hostile media signal can never enable
  // speech under compromised control.
  switch (v.controlState) {
    case ControlState.lost:
    case ControlState.degraded:
    case ControlState.unknown:
      return AvatarPresentationState.blocked;
    case ControlState.healthy:
      break;
  }

  // Handoff ⇒ handoff (normative invariant).
  if (v.handoff) {
    return AvatarPresentationState.handoff;
  }

  // Healthy control: the observed media state resolves speaking vs the listening
  // baseline. The M0 seed stops at `capture_authorized` (no speaking event), so
  // its baseline is `listening`.
  if (v.mediaState == 'speaking') {
    return AvatarPresentationState.speaking;
  }
  return AvatarPresentationState.listening;
}
