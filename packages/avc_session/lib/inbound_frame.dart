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

  @override
  bool operator ==(Object other) =>
      other is Avc04EventFrame &&
      other.sequence == sequence &&
      other.eventType == eventType &&
      other.eventClass == eventClass &&
      other.producer == producer &&
      _deepEquals(other.payload, payload);

  @override
  int get hashCode =>
      Object.hash(sequence, eventType, eventClass, producer, _deepHash(payload));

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

  @override
  bool operator ==(Object other) =>
      other is Avc12SnapshotFrame &&
      other.stateRevision == stateRevision &&
      other.lastEventSequence == lastEventSequence &&
      other.sessionEpoch == sessionEpoch &&
      other.controlHealth == controlHealth &&
      other.presentationMode == presentationMode &&
      other.sessionOutcome == sessionOutcome;

  @override
  int get hashCode => Object.hash(
    stateRevision,
    lastEventSequence,
    sessionEpoch,
    controlHealth,
    presentationMode,
    sessionOutcome,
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
