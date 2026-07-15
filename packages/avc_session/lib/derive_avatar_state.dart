// `deriveAvatarState` — the app-land presentation selector (data-model §6;
// contracts/session-core.md § deriveAvatarState).
//
// A PURE function of the normalized view-state: authority → one of the six
// avatar presentation states. The renderer sees no kernel state, owns no clock,
// and cannot affect authority; presentation is DERIVED (gate vi). The client
// emits no authoritative event and executes no tool call: the selector's return
// type is an enum — it structurally cannot author an authority axis.
//
// NORMATIVE INTERIM INVARIANTS (settled law; normative until the upstream
// derivation table P1 lands — data-model §6/§7). These are enforced FIRST and
// are NOT the P1 table; they are the safety floor P1 must remain consistent with:
//   * `control_lost` / `control_degraded` ⇒ `blocked` — NEVER `speaking`;
//   * unknown control axis / a fail-closed safe view-state ⇒ the fail-closed
//     safe avatar state (`blocked`);
//   * `handoff` ⇒ `handoff`.
//
// BLOCKED-on-P1 (recorded, not silently claimed): the AUTHORITATIVE four-axis
// derivation table (the ten closed `media.states` + AVC-12
// `control_health`/`session_outcome` → the six states) is an upstream
// openxFactory prerequisite (P1) with no owning task yet (an escalation —
// data-model §7 / plan.md). Until it lands, the "healthy control" leg below is
// the INTERIM presentation-media projection, clearly seamed at [_deriveHealthy]
// so the neutral table drops in there verbatim when P1 lands (change task 9.3
// re-sync). The P6 revocation nuance is honoured: a healthy-control authored
// revocation (`media_state: revoked`) is NOT `blocked` — `blocked` derives ONLY
// from `control_lost`/`control_degraded`/fail-closed — so the avatar leaves
// `speaking` to a non-speaking, non-`blocked` state (Clarifications Q3).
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
///
/// The NORMATIVE INTERIM INVARIANTS are enforced first (fail-closed / compromised
/// control ⇒ `blocked`, never `speaking`; `handoff` ⇒ `handoff`); the remaining
/// three "healthy control" states resolve through the interim projection in
/// [_deriveHealthy] (the marked P1 seam).
AvatarPresentationState deriveAvatarState(NormalizedViewState v) {
  // --- Normative interim invariants (safety floor; enforced BEFORE any media
  // hint so a stale/hostile media signal can never enable speech). ---

  // A fail-closed safe view-state ⇒ the safe avatar state.
  if (v.failClosed) {
    return AvatarPresentationState.blocked;
  }

  // Control axis: lost / degraded / unknown ⇒ blocked (NEVER speaking).
  switch (v.controlState) {
    case ControlState.lost:
    case ControlState.degraded:
    case ControlState.unknown:
      return AvatarPresentationState.blocked;
    case ControlState.healthy:
      break;
  }

  // Handoff ⇒ handoff (normative invariant), only under healthy, non-fail-closed
  // control (a handoff during compromised control already returned `blocked`).
  if (v.handoff) {
    return AvatarPresentationState.handoff;
  }

  // --- Healthy control: the interim P1 seam. ---
  return _deriveHealthy(v);
}

/// The healthy-control derivation — resolves `listening` / `thinking` /
/// `speaking` / `interrupted` from the presentation projection.
///
/// SEAM (BLOCKED-on-P1): this interim body is REPLACED VERBATIM by the neutral
/// four-axis derivation table (the ten closed `media.states` + AVC-12
/// `control_health`/`session_outcome`) when P1 lands — the invariants in
/// [deriveAvatarState] above remain the enforced safety floor either way. Until
/// then the interim projection reads the app-land presentation `media_state`
/// (a superset — data-model §4), which the reducer advances from the
/// authoritative/observation event log:
///   * `speaking`   — a streamed response segment observed under an open media
///                    gate (the peak of the six-state arc);
///   * `processing` — a command accepted for processing ⇒ `thinking`;
///   * `interrupted`— an authored interruption of a stream (P11 — not yet
///                    reachable by a landed fixture; mapped for gate (vi));
///   * everything else (`idle`, `capture_authorized`, `revoked`, …) ⇒ the
///     `listening` baseline. A healthy-control authored revocation (`revoked`)
///     therefore leaves `speaking` to `listening`, NOT `blocked` (P6 nuance).
AvatarPresentationState _deriveHealthy(NormalizedViewState v) {
  switch (v.mediaState) {
    case 'speaking':
      return AvatarPresentationState.speaking;
    case 'processing':
      return AvatarPresentationState.thinking;
    case 'interrupted':
      return AvatarPresentationState.interrupted;
    default:
      return AvatarPresentationState.listening;
  }
}
