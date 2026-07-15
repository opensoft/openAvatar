// Fixture command sink (T027 — Phase 2 Foundational; FR-014, contracts/ports.md).
//
// FixtureCommandSink binds CommandSink to a deterministic script: each
// `command_id` resolves to a scripted disposition (accepted | rejected |
// conflict), falling back to a default when unscripted. `command_id` is resolved
// IDEMPOTENTLY — the FIRST submission fixes the result and a repeat returns that
// same result WITHOUT re-applying it (never double-applied), closing the command
// loop deterministically the way a live command sink must.
//
// Purity: pure Dart. `Future` (dart:async) is the sink's async surface — the
// forbidden construct is dart:async in the REDUCE path, not here. No wall-clock,
// no entropy, no network — safe in the pure package.
library;

import 'package:avc_session/avc_session.dart';

/// A deterministic [CommandSink] that scripts dispositions by `command_id` and
/// resolves repeats idempotently.
final class FixtureCommandSink implements CommandSink {
  FixtureCommandSink({
    Map<String, CommandDisposition>? script,
    this.defaultDisposition = CommandDisposition.accepted,
  }) : _script = Map<String, CommandDisposition>.unmodifiable(
          script ?? const <String, CommandDisposition>{},
        );

  /// The scripted disposition per `command_id`.
  final Map<String, CommandDisposition> _script;

  /// The disposition for a `command_id` not named in the script.
  final CommandDisposition defaultDisposition;

  /// The idempotency cache: `command_id` → the result fixed at first submission.
  final Map<String, CommandResult> _applied = <String, CommandResult>{};

  /// `command_id`s in first-application order (each appears exactly once).
  final List<String> _appliedOrder = <String>[];

  @override
  Future<CommandResult> submit(Command command) async {
    final CommandResult? existing = _applied[command.commandId];
    if (existing != null) {
      // Idempotent replay — return the fixed result without re-applying.
      return existing;
    }
    final CommandResult result = CommandResult(
      commandId: command.commandId,
      disposition: _script[command.commandId] ?? defaultDisposition,
    );
    _applied[command.commandId] = result;
    _appliedOrder.add(command.commandId);
    return result;
  }

  /// The `command_id`s applied so far, in order — each exactly once. Lets a test
  /// prove a repeated `command_id` was not double-applied.
  List<String> get appliedCommandIds => List<String>.unmodifiable(_appliedOrder);
}
