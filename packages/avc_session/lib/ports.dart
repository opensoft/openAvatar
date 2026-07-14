// The five ports (injected seams) — `avc_session` (T025; contracts/ports.md).
//
// The ports are the ONLY seams through which the pure core touches the outside
// world. v1 binds FIXTURE adapters (avc_adapters_fixture); the live adapters are
// INTERFACES ONLY in this change. Signatures are indicative; the authority is
// the invariants, not the exact syntax (contracts/ports.md).
//
//   Clock            — virtual clock advanced only by the fixture adapter;
//                      NEVER an ambient wall-clock read (forbidden-API gate).
//   IdSource         — deterministic id sequence; NEVER ambient randomness.
//   SessionTransport — ordered InboundFrame stream (fixture replay in v1; a
//                      live WSS control transport later, ZERO reducer/UI change).
//   CommandSink      — submit a Command → accepted | rejected | conflict;
//                      command_id idempotency resolved deterministically.
//   MediaTransport   — INTERFACE ONLY in v1 (fail-closed preflight to text /
//                      handoff; the live WebRTC media plane is deferred).
//
// Injection is via the Riverpod `Notifier` override mechanism (the
// fixture-replay / injected-clock+id seam) in the app layer.
//
// Purity: pure Dart. `Stream`/`Future` (dart:async) are the transport's async
// surface — the FORBIDDEN construct is `dart:async` in the REDUCE path, not the
// transport. No wall-clock, no entropy, no network here — safe in the pure
// package.
library;

import 'inbound_frame.dart';

/// A monotonic clock seam. v1: a virtual clock advanced only by the fixture
/// adapter — **never** an ambient wall-clock read (the forbidden-API
/// determinism gate fails on an ambient clock read in a pure package).
abstract interface class Clock {
  /// The current (virtual, in v1) time.
  DateTime now();
}

/// A deterministic identifier seam. v1: a fixed sequence — **never** ambient
/// randomness / an entropy source.
abstract interface class IdSource {
  /// The next identifier in the deterministic sequence.
  String next();
}

/// The ordered event/snapshot stream into the reducer. v1 binding:
/// `FixtureScenarioTransport` replays an ordered scenario stream on the virtual
/// clock. Later: a live WSS control transport swapped in behind this exact port
/// with **zero** reducer/UI change (SC-011).
abstract interface class SessionTransport {
  /// The ordered stream of inbound frames (events / snapshots / command
  /// results) folded through the reducer.
  Stream<InboundFrame> frames();
}

/// A command submitted through the [CommandSink] — the client's request to the
/// authoritative plane (the client itself grants no authority and executes no
/// tool call). Idempotency-keyed by [commandId].
final class Command {
  const Command({
    required this.commandId,
    required this.commandType,
    this.payload,
  });

  /// The idempotency key — a repeat submission resolves to the same result.
  final String commandId;

  /// The command vocabulary entry (e.g. `submit_confirmation_decision`).
  final String commandType;

  /// The command payload, when present.
  final Map<String, Object?>? payload;
}

/// The resolved disposition of a submitted [Command] — accepted | rejected |
/// conflict (a repeated `commandId` is resolved idempotently, never
/// double-applied).
final class CommandResult {
  const CommandResult({
    required this.commandId,
    required this.disposition,
  });

  /// The idempotency key this result resolves.
  final String commandId;

  /// The resolved disposition.
  final CommandDisposition disposition;
}

/// The command loop seam. v1 binding: `FixtureCommandSink` scripts
/// accepted/rejected/conflict responses; `command_id` idempotency is resolved
/// deterministically (never double-applied).
abstract interface class CommandSink {
  /// Submit [command] and resolve its disposition. A repeat of the same
  /// `command_id` resolves to the same [CommandResult] (idempotent).
  Future<CommandResult> submit(Command command);
}

/// The media-plane seam — **interface only in v1**. There is no live
/// implementation: a request to use voice / microphone / push-to-talk / brokered
/// SDP / a live media plane MUST fail preflight to a text or handoff path
/// (fail-closed-seam gate viii; the preflight lands in T094). The live WebRTC
/// media plane is deferred behind this exact port.
abstract interface class MediaTransport {}
