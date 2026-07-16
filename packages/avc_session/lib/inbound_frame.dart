// The ordered reducer input — `InboundFrame` (data-model §3).
//
// The union of what is folded through the pure reducer over a SINGLE ordered
// event log, keyed by monotonic sequence:
//   * `AVC-04 event`    — an authoritative/observation event on the log;
//   * `AVC-12 snapshot`  — the recovery / barrier frame (fencing + recovery
//                          cursors);
//   * `command result`   — a command sink disposition resolved by `command_id`.
//
// BUILT ON the avc_contracts sealed AVC envelopes (T018): the two variants that
// have a wire envelope carry a `.fromEnvelope` adapter — [Avc04EventFrame.fromEnvelope]
// (from a `SessionEvent`) and [Avc12SnapshotFrame.fromEnvelope] (from a
// `StateSnapshot`). This is the seam a LIVE `SessionTransport` uses to feed the
// same reducer with zero reducer/UI change (SC-011): the live transport decodes
// envelopes, then adapts them to frames here. The flat const constructors remain
// the fixture-replay / test path (the loader/adapter builds frames directly from
// already-normalized fields — data-model §2, locked decision 6).
//
// US1 (T034–T036) wires the invariants (monotonic sequence, revision/epoch
// fencing, command_id idempotency, snapshot barrier, producer-authority) inside
// the reducer; this file is the shared frame type both sides depend on.
//
// Purity: pure Dart. The only import is the pure `avc_contracts` envelopes
// (value types — no wall-clock, no entropy, no network). Immutable value types
// over already-parsed fields — safe in the pure package.
library;

import 'package:avc_contracts/envelopes/envelopes.dart';

/// One ordered frame folded through the reducer. Sealed so a `switch` over the
/// three variants is exhaustive.
sealed class InboundFrame {
  const InboundFrame();
}

/// An AVC-04 authoritative/observation event from the ordered event log. Keyed
/// by monotonic [sequence]; an authoritative transition is producer-authority
/// guarded in the reducer (US1).
final class Avc04EventFrame extends InboundFrame {
  const Avc04EventFrame({
    required this.sequence,
    required this.eventType,
    this.eventClass,
    this.producer,
    this.payload,
    this.commandId,
    this.commandSlot,
    this.commandValue,
    this.reason,
    this.sessionOutcomeSignal,
    this.confirmation,
  });

  /// Adapt a decoded AVC-04 [SessionEvent] envelope (T018) into a frame — the
  /// live-transport seam. The closed enums are lowered to their wire strings so
  /// the reducer interprets a single, uniform flat shape.
  factory Avc04EventFrame.fromEnvelope(SessionEvent event) => Avc04EventFrame(
    sequence: event.sequence,
    eventType: event.eventType.wire,
    eventClass: event.eventClass.wire,
    producer: event.producer,
    payload: event.payload,
  );

  /// Monotonic event sequence (the ordering key).
  final int sequence;

  /// The event type (e.g. `session_started`, `media_authorized`).
  final String eventType;

  /// `authoritative` | `observation` (an observation never drives an
  /// authoritative transition).
  final String? eventClass;

  /// The declared producer (authority guarded in the reducer).
  final String? producer;

  /// The event payload (structurally credential/SDP-free; enforced upstream).
  final Map<String, Object?>? payload;

  /// The `command_id` of the `canonical.commands` entry CORRELATED (by order)
  /// to this command-result event (intake replay; task 3.4). Keys the intake
  /// `command_results` no-double-apply ledger. Null when the correlated command
  /// declares none (or this is not a command-result event).
  final String? commandId;

  /// The correlated command's `slot` (intake replay) — folded into `filled_slots`
  /// on the once-applied resolution. Null when the command declares none.
  final String? commandSlot;

  /// The correlated command's `value` (intake replay). Carried verbatim; null
  /// when the command declares none.
  final Object? commandValue;

  /// The event's top-level `reason` (e.g. `command_rejected.reason:
  /// idempotency_conflict`) — projected into the intake `command_results` ledger.
  final String? reason;

  /// A `lifecycle_transition`'s top-level `session_outcome` signal (e.g. the
  /// decline terminal's `abandoned`), carried onto the terminal frame (task 3.4).
  final String? sessionOutcomeSignal;

  /// The `canonical.confirmation` block carried onto this seed's TERMINAL frame
  /// (`workflow_result` / `lifecycle_transition`) for the intake seeds (task 3.4):
  /// the CONFIRMED flat shape (`scope.action`, `decision: confirmed`), the
  /// DECLINED flat shape, or the supersede `{proposed, superseded_by}` shape. The
  /// reducer sources the intake outcome slot / pending confirmation from it. Null
  /// for every seed that carries no `canonical.confirmation` — so an unbound
  /// `workflow_result` (e.g. a handoff escalation) stays fail-closed.
  final Map<String, Object?>? confirmation;

  @override
  bool operator ==(Object other) =>
      other is Avc04EventFrame &&
      other.sequence == sequence &&
      other.eventType == eventType &&
      other.eventClass == eventClass &&
      other.producer == producer &&
      other.commandId == commandId &&
      other.commandSlot == commandSlot &&
      _deepEquals(other.commandValue, commandValue) &&
      other.reason == reason &&
      other.sessionOutcomeSignal == sessionOutcomeSignal &&
      _deepEquals(other.confirmation, confirmation) &&
      _deepEquals(other.payload, payload);

  @override
  int get hashCode => Object.hash(
        sequence,
        eventType,
        eventClass,
        producer,
        commandId,
        commandSlot,
        _deepHash(commandValue),
        reason,
        sessionOutcomeSignal,
        _deepHash(confirmation),
        _deepHash(payload),
      );

  @override
  String toString() =>
      'Avc04EventFrame(seq: $sequence, type: $eventType, class: $eventClass, '
      'producer: $producer)';
}

/// An AVC-12 state snapshot — the recovery / barrier frame. Carries the fencing
/// + recovery cursors ([stateRevision], [sessionEpoch], [lastEventSequence]).
final class Avc12SnapshotFrame extends InboundFrame {
  const Avc12SnapshotFrame({
    required this.stateRevision,
    required this.lastEventSequence,
    this.sessionEpoch,
    this.controlHealth,
    this.presentationMode,
    this.sessionOutcome,
    this.workflowFilledSlots,
    this.workflowGapSlots,
  });

  /// Adapt a decoded AVC-12 [StateSnapshot] envelope (T018) into a frame — the
  /// live-transport seam. The `StateSnapshot` envelope carries no `session_epoch`
  /// (epoch fencing rides AVC-01 `resume` / AVC-04 events upstream), so
  /// [sessionEpoch] is left null here; the closed enums are lowered to their
  /// wire strings.
  factory Avc12SnapshotFrame.fromEnvelope(StateSnapshot snapshot) =>
      Avc12SnapshotFrame(
        stateRevision: snapshot.stateRevision,
        lastEventSequence: snapshot.lastEventSequence,
        controlHealth: snapshot.controlHealth?.wire,
        presentationMode: snapshot.presentationMode?.wire,
        sessionOutcome: snapshot.sessionOutcome?.wire,
      );

  /// The fencing cursor (a stale revision is fenced in the reducer).
  final int stateRevision;

  /// The recovery cursor (last applied event sequence).
  final int lastEventSequence;

  /// The session epoch (epoch fencing for lease/takeover). DISTINCT from
  /// [stateRevision] — a stale epoch is fenced even under a higher revision.
  final int? sessionEpoch;

  /// Kernel `control_health` ({healthy, degraded, lost}).
  final String? controlHealth;

  /// The seeded presentation mode (client-local; not an authority axis).
  final String? presentationMode;

  /// The kernel session outcome (registry-governed), when present.
  final String? sessionOutcome;

  /// The AVC-12 `snapshot.workflow.filled_slots` — the workflow slots the
  /// authority has already filled (intake replay; `intake-ask-only-the-gap`).
  /// Null when the snapshot carries no `workflow` projection.
  final List<Object?>? workflowFilledSlots;

  /// The AVC-12 `snapshot.workflow.gap_slots` — the single missing slot(s) the
  /// client asks this turn (intake replay). Null when absent.
  final List<Object?>? workflowGapSlots;

  @override
  bool operator ==(Object other) =>
      other is Avc12SnapshotFrame &&
      other.stateRevision == stateRevision &&
      other.lastEventSequence == lastEventSequence &&
      other.sessionEpoch == sessionEpoch &&
      other.controlHealth == controlHealth &&
      other.presentationMode == presentationMode &&
      other.sessionOutcome == sessionOutcome &&
      _deepEquals(other.workflowFilledSlots, workflowFilledSlots) &&
      _deepEquals(other.workflowGapSlots, workflowGapSlots);

  @override
  int get hashCode => Object.hash(
    stateRevision,
    lastEventSequence,
    sessionEpoch,
    controlHealth,
    presentationMode,
    sessionOutcome,
    _deepHash(workflowFilledSlots),
    _deepHash(workflowGapSlots),
  );

  @override
  String toString() =>
      'Avc12SnapshotFrame(revision: $stateRevision, cursor: $lastEventSequence, '
      'epoch: $sessionEpoch, control: $controlHealth)';
}

/// A command result folded back into the ordered log — the disposition of a
/// previously submitted command, resolved idempotently by [commandId]. Origin:
/// the fixture command sink (`CommandResult`, ports.dart) in v1.
final class CommandResultFrame extends InboundFrame {
  const CommandResultFrame({
    required this.commandId,
    required this.disposition,
  });

  /// The idempotency key of the command this result resolves.
  final String commandId;

  /// The resolved disposition (accepted | rejected | conflict).
  final CommandDisposition disposition;

  @override
  bool operator ==(Object other) =>
      other is CommandResultFrame &&
      other.commandId == commandId &&
      other.disposition == disposition;

  @override
  int get hashCode => Object.hash(commandId, disposition);

  @override
  String toString() =>
      'CommandResultFrame(id: $commandId, disposition: ${disposition.name})';
}

/// The closed set of command dispositions a [CommandResultFrame] / command sink
/// can resolve to. `conflict` fences a stale/duplicate command deterministically.
enum CommandDisposition { accepted, rejected, conflict }

// ---------------------------------------------------------------------------
// Structural (deep) value equality for the optional event `payload` map — a
// frame carrying an equal payload is equal. Private to this library.
// ---------------------------------------------------------------------------

bool _deepEquals(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final Object? key in a.keys) {
      if (!b.containsKey(key) || !_deepEquals(a[key], b[key])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (!_deepEquals(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}

int _deepHash(Object? v) {
  if (v is Map) {
    int h = 0;
    for (final MapEntry<Object?, Object?> e in v.entries) {
      h = h ^ Object.hash(_deepHash(e.key), _deepHash(e.value));
    }
    return h;
  }
  if (v is List) {
    return Object.hashAll(<int>[for (final Object? e in v) _deepHash(e)]);
  }
  return v.hashCode;
}
