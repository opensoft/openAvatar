// The PURE, SYNCHRONOUS session-core reducer (T036 — US1 / M0;
// contracts/session-core.md).
//
//   (SessionState, List<Effect>) reduce(SessionState state, InboundFrame frame);
//
// Pure and synchronous — NO `dart:async`, NO wall-clock read, NO entropy, NO
// socket (the forbidden-API determinism gate scans this package). Effects are
// DESCRIPTORS returned to the caller, NEVER executed inside `reduce`. Folds a
// SINGLE ordered event log.
//
// Enforced invariants (a mirror of the reference runtime — session-core.md):
//   * monotonic `sequence`; the `last_event_sequence` recovery cursor never
//     regresses (a stale/replayed lower sequence is dropped);
//   * `state_revision` / `session_epoch` fencing — two DISTINCT identifiers; a
//     stale epoch is fenced even under a higher revision, and a stale revision
//     never regresses;
//   * `command_id` idempotency — a repeated command_id is resolved once, never
//     double-applied;
//   * media-authorized-observed-once — the barrier that unlocks speak/capture
//     opens once, under healthy control only;
//   * producer-authority guard — an authoritative transition requires an
//     approved producer; an unauthorized-producer event fails closed and never
//     reaches an authoritative transition (a weakened media gate never enables
//     speech);
//   * revocation bound — a consent-withdrawal emits a `TerminateMediaLeg` effect
//     within a fixed inbound-frame-sequence delta (delta 0, on the withdrawal
//     frame) to a credential-free terminal (mediaAuthorized cleared);
//   * snapshot barrier — fix, buffer, drain once, overflow → restart (buffered
//     events beyond capacity force a restart via `RequestSnapshotRecovery`,
//     never a silent drop).
//
// Fail-closed rule — an unknown authoritative enum, an unknown/unauthorized
// producer, or a forbidden payload key transitions to a SAFE view-state (the
// input is never accepted); control/policy-channel loss pauses governed actions
// immediately and never assumes authority.
library;

import 'inbound_frame.dart';
import 'session_state.dart';

/// The snapshot-barrier buffer capacity. Buffering out-of-order events beyond
/// this many forces a restart (overflow → `RequestSnapshotRecovery`), never a
/// silent drop.
const int reduceSnapshotBufferCapacity = 32;

/// The authoritative event vocabulary this reducer INTERPRETS. An authoritative
/// event whose type is not in this set is an unknown enum → fail-closed. This is
/// the reducer's own interpretation vocabulary (semantic seed names), decoupled
/// from the AVC-04 wire `EventType` registry (schema conformance is gate i's
/// job, not the reducer's).
const Set<String> _recognizedAuthoritativeEvents = <String>{
  'session_started',
  'session_ended',
  'media_authorized',
  'media_revoked',
  'consent_withdrawn',
  // A consent-withdrawal spelled `revocation` (the P6 seed's authored terminal) —
  // handled identically to `media_revoked`/`consent_withdrawn`.
  'revocation',
  // A user command accepted for processing (the `thinking` leg of the six-state
  // arc, P3). Authoritative but non-transitional to authority: it only advances
  // the presentation projection under an already-open media gate.
  'command_accepted',
  'handoff_initiated',
  'lifecycle_transition',
};

/// Whether an authoritative event [f] is SYNTACTICALLY recognized (and so NOT
/// fail-closed) — a decision on STATIC FRAME DATA ONLY, evaluated BEFORE the
/// ordering / buffering path so an out-of-order-but-recognizable event buffers
/// behind its sequence gap instead of fail-closing. Beyond the static
/// [_recognizedAuthoritativeEvents] vocabulary, two intake terminals are
/// recognized ONLY when the frame carries the bound authority to project safely —
/// otherwise they stay fail-closed:
///   * `workflow_result` is recognized only when BOUND to a CONFIRMED effect (a
///     confirmed `canonical.confirmation` on the frame); an unbound
///     `workflow_result` (e.g. a handoff escalation with no confirmation) has no
///     safe completed effect to project and fails closed (unchanged behaviour);
///   * `command_rejected` is recognized only WITHIN an intake command/confirmation
///     flow, evidenced ON THE FRAME — a correlated `command_id` (the idempotency
///     ledger) OR an attached `confirmation` block (the supersede flow's terminal
///     marker). The STATE-dependent pending-confirmation check is enforced LATER,
///     when the event is APPLIED in order (see `_applyEventEffects`), so a rejection
///     that arrives AHEAD of the transition that sets the pending confirmation
///     buffers instead of fail-closing before it. An out-of-flow rejection (e.g. an
///     epoch-fence denial carrying neither marker) fails closed (unchanged).
/// This keeps the released non-intake seeds that use these event names
/// (`avatar-handoff-escalation`, `lease-epoch-takeover`) byte-identical.
bool _isRecognizedAuthoritative(Avc04EventFrame f) {
  if (_recognizedAuthoritativeEvents.contains(f.eventType)) {
    return true;
  }
  switch (f.eventType) {
    case 'workflow_result':
      final Map<String, Object?>? c = f.confirmation;
      return c != null && c['decision'] == 'confirmed';
    case 'command_rejected':
      return f.commandId != null || f.confirmation != null;
    default:
      return false;
  }
}

/// The approved authoritative producers (AVC-04: only broker / control_api /
/// authority_stub / human may emit authoritative results). A null producer is
/// the trusted fixture convention (producer omitted ⇒ trusted).
const Set<String> _approvedAuthoritativeProducers = <String>{
  'broker',
  'control_api',
  'authority_stub',
  'human',
};

/// Structurally-forbidden payload keys (a credential / SDP a canonical record is
/// incapable of carrying — AVC-02). Any of these on an event payload fails
/// closed.
const Set<String> _forbiddenPayloadKeys = <String>{
  'access_token',
  'refresh_token',
  'bearer_token',
  'authorization',
  'control_credential',
  'credential',
  'password',
  'private_key',
  'sdp',
  'ice_candidate',
  'ice_candidates',
};

/// Fold one ordered [frame] into [state], returning the next immutable state and
/// the emitted effect DESCRIPTORS (never executed here). Pure + synchronous.
(SessionState, List<Effect>) reduce(SessionState state, InboundFrame frame) {
  switch (frame) {
    case final Avc04EventFrame f:
      return _reduceEvent(state, f);
    case final Avc12SnapshotFrame f:
      return _reduceSnapshot(state, f);
    case final CommandResultFrame f:
      return _reduceCommandResult(state, f);
  }
}

// ---------------------------------------------------------------------------
// AVC-04 event.
// ---------------------------------------------------------------------------

(SessionState, List<Effect>) _reduceEvent(SessionState s, Avc04EventFrame f) {
  final bool authoritative = f.eventClass == 'authoritative';

  // The session is already awaiting a restart — hold every further event and
  // re-request recovery (never silently apply past an overflow).
  if (s.restartRequired) {
    return (
      s,
      <Effect>[
        RequestSnapshotRecovery(
          reason: 'awaiting_restart',
          fromSequence: s.lastEventSequence + 1,
        ),
      ],
    );
  }

  // Fail-closed content checks (independent of sequence). An observation-class
  // event carries no authority, so the enum/producer guards apply only to
  // authoritative events; a forbidden payload key fails closed on any event.
  if (authoritative && !_isRecognizedAuthoritative(f)) {
    return (_failClosed(s), const <Effect>[]); // unknown enum / unbound terminal
  }
  if (authoritative &&
      f.producer != null &&
      !_approvedAuthoritativeProducers.contains(f.producer)) {
    return (_failClosed(s), const <Effect>[]); // unknown / unauthorized producer
  }
  if (_hasForbiddenKey(f.payload)) {
    return (_failClosed(s), const <Effect>[]); // forbidden key
  }

  final int cursor = s.lastEventSequence;

  // Monotonic: a stale (<= cursor) sequence is fenced — the cursor never
  // regresses (a replayed lower sequence is dropped, not applied).
  if (f.sequence <= cursor) {
    return (s, const <Effect>[]);
  }

  // In order (== cursor + 1): apply, then drain any contiguous buffered events.
  if (f.sequence == cursor + 1) {
    return _applyThenDrain(s, f);
  }

  // Ahead of the expected next sequence: buffer behind the gap.
  return _buffer(s, f);
}

/// Apply [first] (an in-order event) then drain the buffer of any contiguous
/// events that now follow, EXACTLY once, in order.
(SessionState, List<Effect>) _applyThenDrain(
  SessionState s0,
  Avc04EventFrame first,
) {
  final List<Avc04EventFrame> buffer = List<Avc04EventFrame>.of(s0.pendingEvents);
  final List<Effect> effects = <Effect>[];

  var (SessionState cur, List<Effect> e0) = _applyEventEffects(s0, first);
  effects.addAll(e0);

  while (true) {
    final int want = cur.lastEventSequence + 1;
    final int idx = buffer.indexWhere((Avc04EventFrame x) => x.sequence == want);
    if (idx < 0) break;
    final Avc04EventFrame buffered = buffer.removeAt(idx);
    final (SessionState next, List<Effect> e) =
        _applyEventEffects(cur, buffered);
    cur = next;
    effects.addAll(e);
  }

  return (cur.copyWith(pendingEvents: buffer), effects);
}

/// Buffer an out-of-order event behind the sequence gap. Overflow beyond
/// [reduceSnapshotBufferCapacity] forces a restart (never a silent drop).
(SessionState, List<Effect>) _buffer(SessionState s, Avc04EventFrame f) {
  // Idempotent buffering — an already-buffered sequence is not re-added.
  if (s.pendingEvents.any((Avc04EventFrame e) => e.sequence == f.sequence)) {
    return (s, const <Effect>[]);
  }

  final List<Avc04EventFrame> buffer = List<Avc04EventFrame>.of(s.pendingEvents)
    ..add(f);

  if (buffer.length > reduceSnapshotBufferCapacity) {
    return (
      s.copyWith(pendingEvents: buffer, restartRequired: true),
      <Effect>[
        RequestSnapshotRecovery(
          reason: 'buffer_overflow',
          fromSequence: s.lastEventSequence + 1,
        ),
      ],
    );
  }

  return (s.copyWith(pendingEvents: buffer), const <Effect>[]);
}

/// Apply a single event's authoritative transition (if any) and advance the
/// recovery cursor to the event's sequence. Does NOT touch the pending buffer.
(SessionState, List<Effect>) _applyEventEffects(
  SessionState s,
  Avc04EventFrame f,
) {
  final bool authoritative = f.eventClass == 'authoritative';
  SessionState ns = s;
  final List<Effect> effects = <Effect>[];

  if (authoritative) {
    switch (f.eventType) {
      case 'media_authorized':
        // The barrier unlocks ONCE, under HEALTHY control only — authority is
        // never assumed under lost/degraded control, and a second
        // media_authorized is idempotent.
        if (ns.viewState.controlState == ControlState.healthy &&
            !ns.mediaAuthorized) {
          ns = ns.copyWith(
            mediaAuthorized: true,
            viewState: ns.viewState.copyWith(mediaState: 'capture_authorized'),
          );
        }
      case 'command_accepted':
        // The user's text is accepted for processing → the avatar is `thinking`.
        // Only reflected under an OPEN media gate + HEALTHY control (this event
        // asserts no authority itself; a weakened gate never advances the arc).
        if (ns.mediaAuthorized &&
            ns.viewState.controlState == ControlState.healthy) {
          ns = ns.copyWith(
            viewState: ns.viewState.copyWith(mediaState: 'processing'),
          );
        }
        // Intake no-double-apply ledger: fold a correlated command into
        // `command_results` (+ `filled_slots` on the once-applied resolution).
        // No-op unless the event carries a correlated `command_id` (task 3.2).
        ns = _foldIntakeCommand(ns, f, rejected: false);
      case 'workflow_result':
        // A COMPLETED governed action bound to a CONFIRMED effect → the intake
        // completion outcome slot (NEVER a session-level `session_outcome`),
        // sourced from the confirmed `canonical.confirmation` on the frame; the
        // avatar returns to its resting authorized baseline. Recognition already
        // guaranteed a confirmed confirmation (see `_isRecognizedAuthoritative`).
        final Map<String, Object?>? cw = f.confirmation;
        if (cw != null && cw['decision'] == 'confirmed') {
          final Object? scope = cw['scope'];
          final Object? action = scope is Map ? scope['action'] : null;
          ns = ns.copyWith(
            viewState: ns.viewState.copyWith(
              outcomeSlot: <String, Object?>{
                if (action != null) 'effect_ref': action,
                'safe_message_key': 'msg.action_completed',
              },
              mediaState: _restingMediaState(ns),
            ),
          );
        }
      case 'command_rejected':
        // STATE-dependent recognition, enforced only now that the event is APPLIED
        // IN ORDER (syntactic recognition already let a recognizable frame buffer):
        // an intake rejection is bound to an in-flight command/confirmation flow —
        // a correlated `command_id` OR an ACTIVE pending confirmation. Applied out
        // of that flow (neither) it is an out-of-flow rejection → fail closed (the
        // recovery cursor is NOT advanced), exactly as before this check moved out
        // of the pre-buffer gate. In an out-of-order replay the transition that
        // sets the pending confirmation has, by construction, been drained first,
        // so this check sees the same state the in-order fold does.
        if (f.commandId == null && ns.viewState.pendingConfirmation == null) {
          return (_failClosed(s), const <Effect>[]);
        }
        // An intake rejection is an authored fence, NOT a control failure — it
        // folds into the ledger (idempotency) and returns to the resting
        // baseline (never `blocked`).
        ns = _foldIntakeCommand(ns, f, rejected: true);
        ns = ns.copyWith(
          viewState: ns.viewState.copyWith(mediaState: _restingMediaState(ns)),
        );
      case 'lifecycle_transition':
        // Intake terminals sourced from the `canonical.confirmation` on the
        // frame: an AVC-06 SUPERSEDE (`superseded_by` present) voids the pending
        // v1 (a `cancelled` outcome) and surfaces the corrected v2 as the pending
        // confirmation; a DECLINE (`decision: declined`) renders a `withdrawn`
        // outcome. A non-intake `lifecycle_transition` (a denial / control-state
        // transition) carries no confirmation → cursor-advance only (unchanged).
        ns = _applyLifecycleTransition(ns, f);
      case 'media_revoked':
      case 'consent_withdrawn':
      case 'revocation':
        // Revocation bound: terminate the media leg on the withdrawal frame
        // (sequence delta 0 ≤ the fixed bound) to a credential-free terminal.
        // A healthy-control authored revocation is a CLEAN terminal, not a
        // control failure — `control_state` is untouched (stays healthy), the
        // media leg goes to the `revoked` presentation terminal, capture stops
        // (the barrier clears), and media-gated governed commands disable. The
        // avatar leaves `speaking` to the `listening` baseline, NOT `blocked`
        // (P6 nuance — data-model §6 / spec Edge Cases; Clarifications Q3).
        ns = ns.copyWith(
          mediaAuthorized: false,
          viewState: ns.viewState.copyWith(
            mediaState: 'revoked',
            governedActionsPaused: true,
          ),
        );
        effects.add(TerminateMediaLeg(atSequence: f.sequence));
      case 'session_started':
        ns = ns.copyWith(
          viewState: ns.viewState.copyWith(sessionLifecycle: 'session_started'),
        );
      case 'session_ended':
        ns = ns.copyWith(
          viewState: ns.viewState.copyWith(sessionLifecycle: 'session_ended'),
        );
      case 'handoff_initiated':
        ns = ns.copyWith(viewState: ns.viewState.copyWith(handoff: true));
      default:
        // Recognized but not specifically interpreted → cursor-advance only.
        break;
    }
  } else {
    // Observation-class events carry NO authority — they never drive an
    // authoritative transition (producer-authority guard). They MAY advance the
    // presentation projection under an already-open media gate.
    switch (f.eventType) {
      case 'transcript_segment':
        // A streamed response segment = the agent `speaking`. Only reflected
        // under an OPEN media gate + HEALTHY control (a weakened media gate never
        // enables speech — session-core.md); otherwise ignored (cursor-advance).
        if (ns.mediaAuthorized &&
            ns.viewState.controlState == ControlState.healthy) {
          ns = ns.copyWith(
            viewState: ns.viewState.copyWith(mediaState: 'speaking'),
          );
        }
      default:
        break;
    }
  }

  // Advance the recovery cursor (SessionState + the mirrored view-state cursor).
  return (
    ns.copyWith(
      lastEventSequence: f.sequence,
      viewState: ns.viewState.copyWith(lastEventSequence: f.sequence),
    ),
    effects,
  );
}

/// The resting authorized baseline media state — `capture_authorized` under an
/// open media gate + healthy control (an intake terminal returns the avatar to
/// rest, NEVER `speaking`, NEVER `blocked`); otherwise the current media state.
String _restingMediaState(SessionState ns) =>
    ns.mediaAuthorized && ns.viewState.controlState == ControlState.healthy
        ? 'capture_authorized'
        : ns.viewState.mediaState;

/// Fold a correlated intake command event into the `command_results`
/// no-double-apply ledger (and, on the once-applied resolution, `filled_slots`).
///
/// Keyed on the `command_id` correlated onto the frame from `canonical.commands`
/// (task 3.4). A no-op unless the event carries one — so happy-path / decline /
/// ask-only-the-gap `command_accepted` events (no correlated id) never grow the
/// ledger. Classification (design D2 item 5): the FIRST resolution of a
/// `command_id` is `applied: true`; a repeat `command_accepted` under the same id
/// is `applied: false, idempotent: true`; a `command_rejected` is `applied:
/// false` with its `reason`. Deliberately does NOT touch `appliedCommandIds` /
/// the `CommandResultFrame` path (the M0 replay never emits one).
SessionState _foldIntakeCommand(
  SessionState ns,
  Avc04EventFrame f, {
  required bool rejected,
}) {
  final String? id = f.commandId;
  if (id == null) {
    return ns;
  }
  final List<Object?> ledger = List<Object?>.of(ns.viewState.commandResults);
  final bool alreadyResolved = ledger.any(
    (Object? e) => e is Map && e['command_id'] == id,
  );
  List<Object?> filled = ns.viewState.filledSlots;

  final Map<String, Object?> entry;
  if (rejected) {
    entry = <String, Object?>{
      'command_id': id,
      'result': 'rejected',
      if (f.reason != null) 'reason': f.reason,
      'applied': false,
    };
  } else if (!alreadyResolved) {
    // First resolution — applied exactly once; fold its slot into filled_slots.
    entry = <String, Object?>{
      'command_id': id,
      'result': 'accepted',
      'applied': true,
    };
    if (f.commandSlot != null && !filled.contains(f.commandSlot)) {
      filled = <Object?>[...filled, f.commandSlot];
    }
  } else {
    // A repeat under the same id — idempotent, NOT re-applied.
    entry = <String, Object?>{
      'command_id': id,
      'result': 'accepted',
      'applied': false,
      'idempotent': true,
    };
  }
  ledger.add(entry);
  return ns.copyWith(
    viewState: ns.viewState.copyWith(
      commandResults: ledger,
      filledSlots: filled,
    ),
  );
}

/// Project an intake `lifecycle_transition` terminal from the frame's carried
/// `canonical.confirmation` (task 3.2). A non-intake transition (no confirmation)
/// is a cursor-advance only — leaving every released seed byte-identical.
SessionState _applyLifecycleTransition(SessionState ns, Avc04EventFrame f) {
  final Map<String, Object?>? c = f.confirmation;
  if (c == null) {
    return ns;
  }
  final Object? supersededBy = c['superseded_by'];
  if (supersededBy is Map) {
    // AVC-06 supersede: void the pending v1 (a `cancelled` outcome) and surface
    // the corrected v2 as the pending effect-bound confirmation.
    final Object? proposed = c['proposed'];
    final Map<Object?, Object?> v1 =
        proposed is Map ? proposed : const <Object?, Object?>{};
    return ns.copyWith(
      viewState: ns.viewState.copyWith(
        outcomeSlot: <String, Object?>{
          'outcome_label': 'cancelled',
          'cancellation_signal': 'avc06_supersede',
          if (v1['confirmation_id'] != null)
            'superseded_confirmation_id': v1['confirmation_id'],
          if (v1['confirmation_version'] != null)
            'superseded_confirmation_version': v1['confirmation_version'],
          'safe_message_key': 'msg.action_superseded',
        },
        pendingConfirmation: <String, Object?>{
          if (supersededBy['confirmation_id'] != null)
            'confirmation_id': supersededBy['confirmation_id'],
          if (supersededBy['confirmation_version'] != null)
            'confirmation_version': supersededBy['confirmation_version'],
          if (supersededBy['effect_summary'] != null)
            'effect_summary': supersededBy['effect_summary'],
          if (supersededBy['risk_class'] != null)
            'risk_class': supersededBy['risk_class'],
        },
        mediaState: _restingMediaState(ns),
      ),
    );
  }
  if (c['decision'] == 'declined') {
    // Decline / withdraw terminal — the attempt is abandoned; render withdrawn.
    return ns.copyWith(
      viewState: ns.viewState.copyWith(
        outcomeSlot: <String, Object?>{
          'outcome_label': 'withdrawn',
          'reason': 'attempt_abandoned',
          'safe_message_key': 'msg.action_declined',
        },
        mediaState: _restingMediaState(ns),
      ),
    );
  }
  return ns;
}

// ---------------------------------------------------------------------------
// AVC-12 snapshot.
// ---------------------------------------------------------------------------

(SessionState, List<Effect>) _reduceSnapshot(
  SessionState s,
  Avc12SnapshotFrame f,
) {
  // Epoch fencing (DISTINCT from revision) — a stale epoch is fenced even under
  // a higher revision.
  final int? epoch = f.sessionEpoch;
  if (epoch != null && epoch < s.sessionEpoch) {
    return (s, const <Effect>[]);
  }

  // Revision fencing — a lower state_revision never regresses.
  if (f.stateRevision < s.stateRevision) {
    return (s, const <Effect>[]);
  }

  // Control-health projection (+ the governed-action pause). Loss of the
  // control channel pauses governed actions immediately; an unknown health
  // value fails closed. Authority is never assumed.
  ControlState control = s.viewState.controlState;
  bool failClosed = s.viewState.failClosed;
  bool paused = s.viewState.governedActionsPaused;
  String mediaState = s.viewState.mediaState;
  switch (f.controlHealth) {
    case null:
      break; // health axis unchanged by this snapshot
    case 'healthy':
      control = ControlState.healthy;
      paused = false;
      failClosed = false;
    case 'degraded':
      control = ControlState.degraded;
      paused = true;
      mediaState = 'blocked';
    case 'lost':
      control = ControlState.lost;
      paused = true;
      mediaState = 'blocked';
    default:
      control = ControlState.unknown;
      failClosed = true;
      paused = true;
      mediaState = 'blocked';
  }

  // Presentation mode is a client-local hint — an unknown value keeps the
  // current mode (a bad hint never fails closed; it is not an authority axis).
  PresentationMode mode = s.viewState.presentationMode;
  final PresentationMode? parsed = _tryPresentationMode(f.presentationMode);
  if (parsed != null) {
    mode = parsed;
  }

  NormalizedViewState vs = s.viewState.copyWith(
    controlState: control,
    failClosed: failClosed,
    governedActionsPaused: paused,
    mediaState: mediaState,
    presentationMode: mode,
    sessionOutcome: f.sessionOutcome,
    stateRevision: f.stateRevision,
    lastEventSequence: f.lastEventSequence,
  );

  // Intake workflow-slot projection (task 3.2): the AVC-12 snapshot carries the
  // partially-filled workflow — the client asked ONLY the gap and the gap value
  // is now accepted, so `asked_slots` is the gap and `filled_slots` is the prior
  // filled set plus the gap. The avatar returns to its resting authorized
  // baseline. Absent `workflow` slots (every non-intake seed) this is skipped, so
  // the released seeds' canonical bytes are unchanged.
  if (f.workflowGapSlots != null || f.workflowFilledSlots != null) {
    vs = vs.copyWith(
      askedSlots: <Object?>[...?f.workflowGapSlots],
      filledSlots: <Object?>[...?f.workflowFilledSlots, ...?f.workflowGapSlots],
      mediaState: s.mediaAuthorized && control == ControlState.healthy
          ? 'capture_authorized'
          : mediaState,
    );
  }

  // The snapshot FIXES the barrier: adopt its cursors, clear any buffered
  // events (a fresh barrier), and clear the restart flag (recovery accomplished).
  final SessionState ns = s.copyWith(
    viewState: vs,
    stateRevision: f.stateRevision,
    sessionEpoch: epoch ?? s.sessionEpoch,
    lastEventSequence: f.lastEventSequence,
    restartRequired: false,
    pendingEvents: const <Avc04EventFrame>[],
  );
  return (ns, const <Effect>[]);
}

// ---------------------------------------------------------------------------
// Command result.
// ---------------------------------------------------------------------------

(SessionState, List<Effect>) _reduceCommandResult(
  SessionState s,
  CommandResultFrame f,
) {
  // Idempotency: a repeated command_id is resolved once, never double-applied
  // (regardless of accepted / rejected / conflict — the command was resolved).
  if (s.appliedCommandIds.contains(f.commandId)) {
    return (s, const <Effect>[]);
  }
  final List<String> applied = List<String>.of(s.appliedCommandIds)
    ..add(f.commandId);
  return (s.copyWith(appliedCommandIds: applied), const <Effect>[]);
}

// ---------------------------------------------------------------------------
// Fail-closed helper + small predicates.
// ---------------------------------------------------------------------------

/// Transition to a SAFE view-state: never accept the refused input — the media
/// gate stays closed, governed actions pause, and the view-state is flagged
/// fail-closed (which derives the safe avatar state, never `speaking`). The
/// recovery cursor is NOT advanced (the input is not an accepted log entry).
SessionState _failClosed(SessionState s) => s.copyWith(
  mediaAuthorized: false,
  viewState: s.viewState.copyWith(
    failClosed: true,
    mediaState: 'blocked',
    governedActionsPaused: true,
  ),
);

bool _hasForbiddenKey(Map<String, Object?>? payload) {
  if (payload == null) return false;
  for (final String key in payload.keys) {
    if (_forbiddenPayloadKeys.contains(key)) return true;
  }
  return false;
}

PresentationMode? _tryPresentationMode(String? wire) {
  switch (wire) {
    case 'conversation':
      return PresentationMode.conversation;
    case 'work':
      return PresentationMode.work;
    case 'review':
      return PresentationMode.review;
    default:
      return null;
  }
}
