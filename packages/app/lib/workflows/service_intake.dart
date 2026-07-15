// Service-intake workflow (T063 — US3 / F2; FR-016/FR-017/FR-025;
// contracts/shell-and-ui.md § Service-intake workflow).
//
// The F2 governed-interaction workflow surface. The client executes NO tool call
// and emits NO authoritative event: this surface re-derives authority from the
// reducer's normalized view-state and NEVER decides it.
//
// PROVABLE PATHS (landed evidence — implemented here):
//   * CONTROL-LOSS PAUSE (T057, FR-016): on loss of the control/policy channel
//     the reducer fails closed (governed actions paused, media blocked); this
//     surface reflects that — a governed write requires POSITIVE authority and is
//     disallowed the instant the pause takes effect. Authority is NEVER assumed.
//     Driven by the landed P5 `control-lost-failure.yaml` seed.
//   * IDEMPOTENCY-KEYED CONFLICT: a governed intent is submitted through the
//     Foundational `CommandSink` (v1: `FixtureCommandSink`, T027), which resolves
//     `command_id` idempotently — a repeat returns the SAME fixed result and a
//     scripted conflict surfaces as `CommandDisposition.conflict`. The submission
//     only ever happens under positive authority (fail-closed otherwise).
//   * OFFLINE-DRAFT desktop / web-CLOSED-DEFAULT sub-path (the recorded US3→US6
//     forward edge — FR-025 ↔ FR-034): delegated to the closed-default policy
//     (T095). Desktop may opt in; web offline drafts stay a closed default
//     REGARDLESS.
//
// BLOCKED-on-P7 (recorded, never silently green, never self-served): the intake
// BREADTH the P2 acceptance map names beyond the landed seeds — the happy path,
// ask-only-the-gap, the AVC-06 supersede correction, and decline/withdraw — needs
// the P7 intake-set-remainder fixtures, which are DRAFTED for factory handoff in
// T065 and are NOT yet landed. Those paths are intentionally NOT implemented here
// (see the TODO(P7) marker below sanctioned by tasks.md T063/T065). This surface
// adds no new impl beyond the reducer's existing invariants (T036) + the closed-
// default policy (T095).
//
// Pure Dart projection over an already-computed view-state (no clock/entropy/
// network); the async `submitGovernedIntent` only awaits the injected sink.
library;

import 'package:avc_session/avc_session.dart'
    show Command, CommandResult, CommandSink, ControlState, NormalizedViewState;

import 'package:app/policy/closed_defaults.dart';

/// The F2 service-intake workflow surface — a re-derivation of governed-write
/// authority from the reducer's [NormalizedViewState]. It never decides
/// authority; it reflects it.
final class ServiceIntakeWorkflow {
  ServiceIntakeWorkflow(this.viewState, {ClosedDefaultPolicy? policy})
      : policy = policy ?? ClosedDefaultPolicy.unspecified();

  /// The reducer's normalized view-state this surface re-derives from.
  final NormalizedViewState viewState;

  /// The closed-default policy backing the offline-draft / reserved-mode
  /// sub-paths (US3→US6 forward edge; T095).
  final ClosedDefaultPolicy policy;

  /// True when governed actions are PAUSED (control/policy-channel loss, a
  /// revocation, or a fail-closed state). Mirrors the reducer's pause — authority
  /// is never assumed (FR-016).
  bool get governedActionsPaused => viewState.governedActionsPaused;

  /// Whether a governed WRITE is allowed right now. A governed write requires
  /// POSITIVE authority: healthy control, not paused, not fail-closed, not in a
  /// handoff. The instant control is lost the pause takes effect and this goes
  /// false — never re-assumed by a later non-authoritative signal (FR-016).
  bool get governedWriteAllowed =>
      !viewState.governedActionsPaused &&
      !viewState.failClosed &&
      !viewState.handoff &&
      viewState.controlState == ControlState.healthy;

  /// Whether an offline draft is allowed on this platform — the offline-draft
  /// desktop / web-closed-default sub-path (delegated to the closed-default
  /// policy, T095). Web offline drafts are a closed default regardless (FR-034).
  bool offlineDraftAllowed({required bool isWeb}) =>
      policy.offlineDraftAllowed(isWeb: isWeb);

  /// Submit a governed intent through the authoritative-plane [sink]
  /// (idempotency-keyed by `command_id`; the sink resolves accepted / rejected /
  /// conflict deterministically and returns the SAME result on a repeat). Returns
  /// `null` WITHOUT submitting when governed writes are paused — a local
  /// fail-closed refusal that never reaches the sink (the client grants no
  /// authority and never assumes it).
  Future<CommandResult?> submitGovernedIntent(
    CommandSink sink,
    Command command,
  ) async {
    if (!governedWriteAllowed) {
      return null; // fail-closed: no submission without positive authority.
    }
    return sink.submit(command);
  }

  // TODO(P7): the intake BREADTH beyond the landed seeds — happy path,
  // ask-only-the-gap, AVC-06 supersede correction, decline/withdraw — is BLOCKED
  // on the P7 intake-set-remainder fixtures (drafted for factory handoff in T065;
  // never self-served). Sanctioned by tasks.md T063/T065; implement when P7 lands
  // upstream and the pin is re-synced (change task 9.3).
}
