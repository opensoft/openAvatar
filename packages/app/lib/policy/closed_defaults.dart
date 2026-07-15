// Closed-default policy (T095 — US6; FR-034; spec.md § User Story 6 acceptance 2;
// contracts/shell-and-ui.md § Service-intake workflow).
//
// Settled law (exact): each deferred capability keeps a FAIL-CLOSED default when
// UNSPECIFIED —
//   * offline drafts DISABLED (and web offline drafts a closed default REGARDLESS
//     of the desktop setting);
//   * attachments REFERENCE-ONLY;
//   * a SECOND concurrent instance DENIED (the first is admitted);
//   * any reserved mode / gate PREFLIGHT-FAILS to text-or-handoff (never enabled).
// Unspecified ⇒ closed: absent an explicit enablement, every deferred capability
// defaults to its closed posture.
//
// This policy also completes T063's offline-draft-desktop / web-closed-default
// sub-path — the recorded US3→US6 forward edge collapses here (the
// `ServiceIntakeWorkflow` consumes this policy for its draft decision).
//
// Pure policy — no clock, no entropy, no network.
library;

/// How attachments are handled. The closed default is [referenceOnly] — an
/// attachment is a reference, never inlined/uploaded content.
enum AttachmentMode { referenceOnly, inline }

/// The outcome of a preflight / admission decision.
///   * [enabled] — a known-safe capability proceeds;
///   * [denied] — refused outright (e.g. a second concurrent instance);
///   * [fallbackToText] — a reserved capability degrades to the text path;
///   * [handoff] — a reserved capability degrades to a human-handoff path.
enum PreflightOutcome { enabled, denied, fallbackToText, handoff }

/// The closed-default policy. Construct with [ClosedDefaultPolicy.unspecified]
/// for the fully-closed posture; explicit constructor args opt INTO a capability
/// (still subject to the per-capability closed rules — e.g. web offline drafts
/// stay disabled regardless).
final class ClosedDefaultPolicy {
  const ClosedDefaultPolicy({
    this.offlineDraftsEnabled = false,
    this.attachmentMode = AttachmentMode.referenceOnly,
  });

  /// The fully-closed posture — nothing is opted in.
  factory ClosedDefaultPolicy.unspecified() => const ClosedDefaultPolicy();

  /// Whether offline drafts are explicitly enabled (desktop). Unspecified ⇒
  /// false. Web offline drafts remain a closed default regardless (see
  /// [offlineDraftAllowed]).
  final bool offlineDraftsEnabled;

  /// The attachment mode. Unspecified ⇒ [AttachmentMode.referenceOnly].
  final AttachmentMode attachmentMode;

  /// The reserved modes/gates that MUST preflight-fail to text-or-handoff — never
  /// enabled (voice / microphone / push-to-talk / brokered SDP / a live media
  /// plane).
  static const Set<String> _reservedModes = <String>{
    'voice',
    'microphone',
    'push_to_talk',
    'brokered_sdp',
    'live_media_plane',
  };

  /// The known-safe modes that preflight [PreflightOutcome.enabled] (the policy
  /// is closed, not inert — a safe mode still resolves).
  static const Set<String> _safeModes = <String>{
    'conversation',
    'work',
    'review',
    'text',
  };

  /// Whether an offline draft is allowed on this platform. Web offline drafts are
  /// a CLOSED DEFAULT regardless of [offlineDraftsEnabled]; on desktop it follows
  /// the explicit enablement (unspecified ⇒ disabled).
  bool offlineDraftAllowed({required bool isWeb}) {
    if (isWeb) {
      return false; // web offline drafts are a closed default, always.
    }
    return offlineDraftsEnabled;
  }

  /// Admit a session instance. A SECOND concurrent instance ([alreadyActive] ⇒
  /// true) is DENIED by default; the first is admitted.
  PreflightOutcome admitInstance({required bool alreadyActive}) =>
      alreadyActive ? PreflightOutcome.denied : PreflightOutcome.enabled;

  /// Preflight a requested [mode]/gate. A reserved mode fails to text (never
  /// enabled); a known-safe mode is enabled; any UNKNOWN mode fails closed to a
  /// handoff (unspecified ⇒ closed).
  PreflightOutcome preflightMode(String mode) {
    if (_reservedModes.contains(mode)) {
      return PreflightOutcome.fallbackToText;
    }
    if (_safeModes.contains(mode)) {
      return PreflightOutcome.enabled;
    }
    // Unknown / unspecified ⇒ fail closed to a human-handoff path.
    return PreflightOutcome.handoff;
  }
}
