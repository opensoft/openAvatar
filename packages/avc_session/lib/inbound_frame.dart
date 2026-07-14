// The ordered reducer input — `InboundFrame` (data-model §3).
//
// The union of what is folded through the pure reducer over a SINGLE ordered
// event log, keyed by monotonic sequence. Foundational scope (T025) defines the
// three-variant union + the closed command-disposition set so the ports
// (ports.dart) and the fixture adapters (avc_adapters_fixture, T027) compile and
// replay ordered frames. US1 (T034–T036) enriches the field set and wires the
// invariants (monotonic sequence, revision/epoch fencing, command_id
// idempotency, snapshot barrier, producer-authority) inside the reducer — this
// file is the shared frame type both sides depend on.
//
// Purity: pure Dart, no imports. Immutable value types over already-parsed
// fields; no wall-clock, no entropy, no network — safe in the pure package.
library;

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

  /// The fencing cursor (a stale revision is fenced in the reducer).
  final int stateRevision;

  /// The recovery cursor (last applied event sequence).
  final int lastEventSequence;

  /// The session epoch (epoch fencing for lease/takeover).
  final int? sessionEpoch;

  /// Kernel `control_health` ({healthy, degraded, lost}).
  final String? controlHealth;

  /// The seeded presentation mode (client-local; not an authority axis).
  final String? presentationMode;

  /// The kernel session outcome (registry-governed), when present.
  final String? sessionOutcome;
}

/// A command result folded back into the ordered log — the disposition of a
/// previously submitted command, resolved idempotently by [commandId].
final class CommandResultFrame extends InboundFrame {
  const CommandResultFrame({
    required this.commandId,
    required this.disposition,
  });

  /// The idempotency key of the command this result resolves.
  final String commandId;

  /// The resolved disposition (accepted | rejected | conflict).
  final CommandDisposition disposition;
}

/// The closed set of command dispositions a [CommandResultFrame] / command sink
/// can resolve to. `conflict` fences a stale/duplicate command deterministically.
enum CommandDisposition { accepted, rejected, conflict }
