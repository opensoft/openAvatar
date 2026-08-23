// SessionState, the normalized view-state, and Effect (T034 — US1 / M0;
// data-model §4–5).
//
// `SessionState` is the IMMUTABLE output of the pure, synchronous reducer
// (reduce.dart, T036). Its load-bearing projection is the NORMALIZED VIEW-STATE
// (`NormalizedViewState`) — the surface that the determinism gate (iii) and the
// goldens (gate iv) compare, and which MUST be byte-identical across repeated
// replay. That byte-identity is realized here by [NormalizedViewState.toCanonical]:
// a canonical, stable serialization with DETERMINISTIC map/list ordering (every
// map key is recursively sorted before encoding), so two folds of the same
// fixture serialize to the same bytes. Value equality (`==`) is defined over that
// same canonical projection.
//
// `Effect` is a side-effect DESCRIPTOR the reducer RETURNS in its `List<Effect>`;
// it is NEVER executed inside `reduce` (execution happens outside the pure path,
// via the injected ports). The descriptors here are the M0 set the reducer emits
// or references (data-model §5): [EmitCommand], [RequestSnapshotRecovery],
// [TerminateMediaLeg], [AnnounceLiveRegion].
//
// Purity: pure Dart. The only import is `dart:convert` (canonical JSON encoding —
// no wall clock, no entropy, no network) plus the sibling `inbound_frame.dart`
// (the buffered-event type). Nothing here reads a clock, draws entropy, or opens
// a socket — safe in the pure package (the forbidden-API determinism gate scans
// it).
library;

import 'dart:convert';

import 'inbound_frame.dart';

// ===========================================================================
// View-state enums (app-land presentation projection — data-model §4).
// Deliberately LOCAL to avc_session: `ControlState` adds the fail-closed
// `unknown` member the kernel `control_health` enum does not carry, and the
// view-state is an app-land projection, not a wire envelope. Kept distinct from
// the avc_contracts wire enums by design.
// ===========================================================================

/// `control_state` — the control-lease health axis as projected into the
/// view-state, from AVC-12 `control_health` ({healthy, degraded, lost}) plus the
/// fail-closed `unknown` (an unrecognized control value never assumes authority).
enum ControlState { healthy, degraded, lost, unknown }

/// `presentation_mode` — the client-local presentation emphasis (NOT an
/// authority axis; seeded from `profile.surface_default`). Changes emphasis over
/// the same regions only (US2), never authority.
enum PresentationMode { conversation, work, review }

// ===========================================================================
// NormalizedViewState — the reducer's compared projection (data-model §4).
// ===========================================================================

/// The normalized view-state — the projection determinism (gate iii) and goldens
/// (gate iv) compare. It MUST be byte-identical across repeated replay; that
/// property is realized by [toCanonical] (canonical, stable serialization with
/// deterministic ordering). The client renders only canonical intent/approval
/// state; it never executes a model function call, grants authority, emits an
/// authoritative event, or treats a caption as the record.
final class NormalizedViewState {
  const NormalizedViewState({
    this.presentationMode = PresentationMode.conversation,
    this.mediaState = 'idle',
    this.controlState = ControlState.healthy,
    this.sessionLifecycle,
    this.workflowProjection,
    this.sessionOutcome,
    this.records = const <Object?>[],
    this.pendingConfirmation,
    this.outcomeSlot,
    this.askedSlots = const <Object?>[],
    this.filledSlots = const <Object?>[],
    this.commandResults = const <Object?>[],
    this.stateRevision = 0,
    this.lastEventSequence = 0,
    this.failClosed = false,
    this.governedActionsPaused = false,
    this.handoff = false,
  });

  /// Client-local presentation emphasis (seeded from `profile.surface_default`).
  final PresentationMode presentationMode;

  /// The observed presentation media state (a superset of the ten closed kernel
  /// `media.states` — the landed seeds also emit `idle`/`blocked`/`revoked`).
  /// This is the app-land presentation projection, NOT the conformance
  /// denominator (that is the kernel `media.state`, data-model §4).
  final String mediaState;

  /// The control-lease health axis (from AVC-12 `control_health`; `unknown`
  /// fails closed).
  final ControlState controlState;

  /// Broker-owned session lifecycle (e.g. `session_started` / `active`).
  final String? sessionLifecycle;

  /// Hermes / workflow-authority-owned projection — derived, read-only. Held as
  /// an opaque node (a scalar tag or a structured projection map).
  final Object? workflowProjection;

  /// Kernel session outcome (registry-governed wire value), when present —
  /// `granted` / `denied` / `completed` / `abandoned` / `expired` / `revoked` /
  /// `session_limit_reached` (`shared-definitions.schema.yaml`).
  final String? sessionOutcome;

  /// The rendered records for the surface (ordered; preserved verbatim).
  final List<Object?> records;

  /// The effect-bound confirmation, when a consequential value is caption-only.
  final Map<String, Object?>? pendingConfirmation;

  /// The intake TERMINAL outcome slot (additive intake axis), when a governed
  /// action has resolved: the COMPLETED shape (`effect_ref` + `safe_message_key`,
  /// sourced from the confirmed `canonical.confirmation` at a `workflow_result`
  /// terminal) or the WITHDRAWN / CANCELLED shape (`outcome_label` + a non-color
  /// cancellation cue, from a `lifecycle_transition` / AVC-06 supersede terminal).
  /// Null (closed default) for every non-terminal / non-intake seed, so a
  /// released seed's canonical serialization is unchanged (it does not appear).
  final Map<String, Object?>? outcomeSlot;

  /// The intake workflow slots the client ASKED this turn (additive intake axis;
  /// the `gap_slots` of an AVC-12 `snapshot.workflow`). Empty closed default.
  final List<Object?> askedSlots;

  /// The intake workflow slots now FILLED (additive intake axis; the snapshot's
  /// `filled_slots` plus a once-applied command's `slot`). Empty closed default.
  final List<Object?> filledSlots;

  /// The no-double-apply command-results ledger (additive intake axis) —
  /// one `{command_id, result, applied, idempotent?, reason?}` entry per folded
  /// authoritative `command_accepted` / `command_rejected` event. Empty closed
  /// default (`const []`) so a released non-intake seed's bytes are unchanged.
  final List<Object?> commandResults;

  /// The fencing cursor (mirrors `SessionState.stateRevision`).
  final int stateRevision;

  /// The recovery cursor (mirrors `SessionState.lastEventSequence`).
  final int lastEventSequence;

  /// True when the reducer fail-closed this input to a SAFE view-state (unknown
  /// enum / unknown producer / forbidden key). A fail-closed view-state derives
  /// the safe avatar state, never `speaking`.
  final bool failClosed;

  /// True when governed actions are paused (control/policy-channel loss, a
  /// revocation, or a fail-closed state) — authority is never assumed.
  final bool governedActionsPaused;

  /// True when the session is in a handoff (derives the `handoff` avatar state).
  final bool handoff;

  NormalizedViewState copyWith({
    PresentationMode? presentationMode,
    String? mediaState,
    ControlState? controlState,
    String? sessionLifecycle,
    Object? workflowProjection,
    String? sessionOutcome,
    List<Object?>? records,
    Map<String, Object?>? pendingConfirmation,
    Map<String, Object?>? outcomeSlot,
    List<Object?>? askedSlots,
    List<Object?>? filledSlots,
    List<Object?>? commandResults,
    int? stateRevision,
    int? lastEventSequence,
    bool? failClosed,
    bool? governedActionsPaused,
    bool? handoff,
  }) => NormalizedViewState(
    presentationMode: presentationMode ?? this.presentationMode,
    mediaState: mediaState ?? this.mediaState,
    controlState: controlState ?? this.controlState,
    sessionLifecycle: sessionLifecycle ?? this.sessionLifecycle,
    workflowProjection: workflowProjection ?? this.workflowProjection,
    sessionOutcome: sessionOutcome ?? this.sessionOutcome,
    records: records ?? this.records,
    pendingConfirmation: pendingConfirmation ?? this.pendingConfirmation,
    outcomeSlot: outcomeSlot ?? this.outcomeSlot,
    askedSlots: askedSlots ?? this.askedSlots,
    filledSlots: filledSlots ?? this.filledSlots,
    commandResults: commandResults ?? this.commandResults,
    stateRevision: stateRevision ?? this.stateRevision,
    lastEventSequence: lastEventSequence ?? this.lastEventSequence,
    failClosed: failClosed ?? this.failClosed,
    governedActionsPaused: governedActionsPaused ?? this.governedActionsPaused,
    handoff: handoff ?? this.handoff,
  );

  /// The canonical projection as an ordered field map (enums lowered to their
  /// stable `.name`). The keys are snake_case view-state field names; nested
  /// maps/lists are lowered verbatim and canonically re-ordered by [toCanonical].
  Map<String, Object?> toCanonicalMap() {
    final Map<String, Object?> map = <String, Object?>{
      'control_state': controlState.name,
      'fail_closed': failClosed,
      'governed_actions_paused': governedActionsPaused,
      'handoff': handoff,
      'last_event_sequence': lastEventSequence,
      'media_state': mediaState,
      'pending_confirmation': pendingConfirmation,
      'presentation_mode': presentationMode.name,
      'records': records,
      'session_lifecycle': sessionLifecycle,
      'session_outcome': sessionOutcome,
      'state_revision': stateRevision,
      'workflow_projection': workflowProjection,
    };
    // Additive intake axes are emitted ONLY when non-default (closed/empty), so a
    // released non-intake seed — which never sets them — serializes to the SAME
    // bytes as before this change (gate iii byte-identity preserved).
    if (outcomeSlot != null) {
      map['outcome_slot'] = outcomeSlot;
    }
    if (askedSlots.isNotEmpty) {
      map['asked_slots'] = askedSlots;
    }
    if (filledSlots.isNotEmpty) {
      map['filled_slots'] = filledSlots;
    }
    if (commandResults.isNotEmpty) {
      map['command_results'] = commandResults;
    }
    return map;
  }

  /// A canonical, STABLE serialization — the byte-identity surface (gate iii /
  /// SC-001). Every map key (top-level AND nested) is sorted before encoding, so
  /// two folds of the same fixture yield the same bytes regardless of any
  /// incidental map insertion order.
  String toCanonical() => jsonEncode(_canonicalize(toCanonicalMap()));

  @override
  bool operator ==(Object other) =>
      other is NormalizedViewState && other.toCanonical() == toCanonical();

  @override
  int get hashCode => toCanonical().hashCode;

  @override
  String toString() => 'NormalizedViewState(${toCanonical()})';
}

/// Recursively lower a value into a canonical form: maps are re-created with
/// their keys sorted lexicographically (deterministic ordering), lists preserve
/// their meaningful element order (each element canonicalized), scalars pass
/// through. The result is a pure JSON-encodable structure.
Object? _canonicalize(Object? value) {
  if (value is Map) {
    final List<String> keys =
        value.keys.map((Object? k) => k.toString()).toList()..sort();
    return <String, Object?>{
      for (final String k in keys) k: _canonicalize(value[k]),
    };
  }
  if (value is List) {
    return <Object?>[for (final Object? e in value) _canonicalize(e)];
  }
  return value;
}

// ===========================================================================
// SessionState — the immutable reducer output (data-model §4).
// ===========================================================================

/// The immutable reducer output. Carries the compared [viewState] plus the
/// reducer's fencing/recovery bookkeeping: the monotonic recovery cursor
/// [lastEventSequence], the two DISTINCT fencing identifiers [stateRevision] and
/// [sessionEpoch], the media-authorized barrier [mediaAuthorized], the
/// `command_id` idempotency ledger [appliedCommandIds], the snapshot-barrier
/// overflow flag [restartRequired], and the out-of-order [pendingEvents] buffer.
final class SessionState {
  const SessionState({
    required this.viewState,
    required this.lastEventSequence,
    required this.stateRevision,
    required this.sessionEpoch,
    required this.mediaAuthorized,
    required this.appliedCommandIds,
    required this.restartRequired,
    required this.pendingEvents,
  });

  /// The M0 initial state — a listening baseline: healthy control, media gate
  /// closed, no fenced cursors advanced, no commands applied, no buffered events.
  ///
  /// [seedMode] optionally seeds the client-local presentation emphasis from a
  /// loaded domain profile (`profile.surface_default`). Like the emphasis
  /// itself, it is NEVER an authority axis — it changes emphasis over the same
  /// regions only, never authority; validation happens upstream at profile
  /// load, so this parameter simply seeds. Null (the default) preserves the
  /// byte-exact `conversation` baseline.
  factory SessionState.initial({PresentationMode? seedMode}) => SessionState(
    viewState: NormalizedViewState(
      presentationMode: seedMode ?? PresentationMode.conversation,
    ),
    lastEventSequence: 0,
    stateRevision: 0,
    sessionEpoch: 0,
    mediaAuthorized: false,
    appliedCommandIds: <String>[],
    restartRequired: false,
    pendingEvents: <Avc04EventFrame>[],
  );

  /// The compared normalized view-state projection.
  final NormalizedViewState viewState;

  /// The recovery cursor — the last APPLIED authoritative/ordered sequence.
  final int lastEventSequence;

  /// The state-revision fencing cursor (a stale/lower revision is fenced).
  final int stateRevision;

  /// The session-epoch fencing identifier — DISTINCT from [stateRevision]
  /// (a stale epoch is fenced even under a higher revision).
  final int sessionEpoch;

  /// The media-authorized barrier (observed ONCE) that unlocks speak/capture.
  final bool mediaAuthorized;

  /// The `command_id` idempotency ledger — each resolved command_id recorded
  /// exactly once, in first-seen order (never double-applied).
  final List<String> appliedCommandIds;

  /// Set when the snapshot barrier overflowed (buffered events beyond capacity
  /// force a restart, never a silent drop).
  final bool restartRequired;

  /// The out-of-order event buffer held behind a sequence gap (drains once, in
  /// contiguous order, when the gap fills). Internal reducer bookkeeping — NOT
  /// part of the compared view-state.
  final List<Avc04EventFrame> pendingEvents;

  SessionState copyWith({
    NormalizedViewState? viewState,
    int? lastEventSequence,
    int? stateRevision,
    int? sessionEpoch,
    bool? mediaAuthorized,
    List<String>? appliedCommandIds,
    bool? restartRequired,
    List<Avc04EventFrame>? pendingEvents,
  }) => SessionState(
    viewState: viewState ?? this.viewState,
    lastEventSequence: lastEventSequence ?? this.lastEventSequence,
    stateRevision: stateRevision ?? this.stateRevision,
    sessionEpoch: sessionEpoch ?? this.sessionEpoch,
    mediaAuthorized: mediaAuthorized ?? this.mediaAuthorized,
    appliedCommandIds: appliedCommandIds ?? this.appliedCommandIds,
    restartRequired: restartRequired ?? this.restartRequired,
    pendingEvents: pendingEvents ?? this.pendingEvents,
  );

  @override
  bool operator ==(Object other) =>
      other is SessionState &&
      other.viewState == viewState &&
      other.lastEventSequence == lastEventSequence &&
      other.stateRevision == stateRevision &&
      other.sessionEpoch == sessionEpoch &&
      other.mediaAuthorized == mediaAuthorized &&
      _listEquals(other.appliedCommandIds, appliedCommandIds) &&
      other.restartRequired == restartRequired &&
      _listEquals(other.pendingEvents, pendingEvents);

  @override
  int get hashCode => Object.hash(
    viewState,
    lastEventSequence,
    stateRevision,
    sessionEpoch,
    mediaAuthorized,
    Object.hashAll(appliedCommandIds),
    restartRequired,
    Object.hashAll(pendingEvents),
  );

  @override
  String toString() =>
      'SessionState(cursor: $lastEventSequence, revision: $stateRevision, '
      'epoch: $sessionEpoch, mediaAuthorized: $mediaAuthorized, '
      'commands: $appliedCommandIds, restartRequired: $restartRequired, '
      'buffered: ${pendingEvents.length}, view: ${viewState.toCanonical()})';
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (int i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

// ===========================================================================
// Effect — an emitted side-effect DESCRIPTOR, never executed in-reduce
// (data-model §5). Sealed so a `switch` over the descriptors is exhaustive.
// ===========================================================================

/// A side-effect DESCRIPTOR the reducer returns in its `List<Effect>`. It is
/// NEVER performed inside `reduce`; execution happens outside the pure path via
/// the injected ports.
sealed class Effect {
  const Effect();
}

/// Emit a command to the authoritative plane (via the `CommandSink` port).
/// Idempotency-keyed by [commandId]; the client itself grants no authority.
final class EmitCommand extends Effect {
  const EmitCommand({
    required this.commandId,
    required this.commandType,
    this.payload,
  });

  final String commandId;
  final String commandType;
  final Map<String, Object?>? payload;

  @override
  bool operator ==(Object other) =>
      other is EmitCommand &&
      other.commandId == commandId &&
      other.commandType == commandType &&
      _canonicalize(other.payload).toString() ==
          _canonicalize(payload).toString();

  @override
  int get hashCode => Object.hash(
    commandId,
    commandType,
    _canonicalize(payload).toString(),
  );

  @override
  String toString() => 'EmitCommand($commandType, id: $commandId)';
}

/// Request recovery via a fresh AVC-12 snapshot — emitted on a snapshot-barrier
/// overflow (buffered events beyond capacity force a restart, never a silent
/// drop) or when the session is otherwise awaiting a restart.
final class RequestSnapshotRecovery extends Effect {
  const RequestSnapshotRecovery({this.reason, this.fromSequence});

  final String? reason;
  final int? fromSequence;

  @override
  bool operator ==(Object other) =>
      other is RequestSnapshotRecovery &&
      other.reason == reason &&
      other.fromSequence == fromSequence;

  @override
  int get hashCode => Object.hash(reason, fromSequence);

  @override
  String toString() =>
      'RequestSnapshotRecovery(reason: $reason, fromSequence: $fromSequence)';
}

/// Terminate the media leg WITHIN the revocation bound — a fixed
/// inbound-frame-sequence delta of the consent-withdrawal frame, NEVER a
/// wall-clock deadline (FR-008). Followed by a credential-free terminal.
final class TerminateMediaLeg extends Effect {
  const TerminateMediaLeg({this.mediaLegId, this.atSequence});

  final String? mediaLegId;

  /// The inbound-frame sequence at which the withdrawal was observed (the
  /// termination MUST occur within a fixed sequence delta of it).
  final int? atSequence;

  @override
  bool operator ==(Object other) =>
      other is TerminateMediaLeg &&
      other.mediaLegId == mediaLegId &&
      other.atSequence == atSequence;

  @override
  int get hashCode => Object.hash(mediaLegId, atSequence);

  @override
  String toString() =>
      'TerminateMediaLeg(mediaLegId: $mediaLegId, atSequence: $atSequence)';
}

/// Announce a message to the accessibility live region (the announcer owns the
/// politeness; the reducer only names the message key).
final class AnnounceLiveRegion extends Effect {
  const AnnounceLiveRegion({required this.messageKey, this.assertive = false});

  final String messageKey;
  final bool assertive;

  @override
  bool operator ==(Object other) =>
      other is AnnounceLiveRegion &&
      other.messageKey == messageKey &&
      other.assertive == assertive;

  @override
  int get hashCode => Object.hash(messageKey, assertive);

  @override
  String toString() =>
      'AnnounceLiveRegion($messageKey, assertive: $assertive)';
}
