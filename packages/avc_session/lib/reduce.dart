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
  if (authoritative &&
      !_recognizedAuthoritativeEvents.contains(f.eventType)) {
    return (_failClosed(s), const <Effect>[]); // unknown enum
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

  final NormalizedViewState vs = s.viewState.copyWith(
    controlState: control,
    failClosed: failClosed,
    governedActionsPaused: paused,
    mediaState: mediaState,
    presentationMode: mode,
    sessionOutcome: f.sessionOutcome,
    stateRevision: f.stateRevision,
    lastEventSequence: f.lastEventSequence,
  );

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
