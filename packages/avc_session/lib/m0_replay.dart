// The M0 replay entrypoint (T038 — US1 / M0; gate iii / SC-001).
//
// Folds the vendored deterministic seed into a canonical `SessionState` through
// the SAME surfaces the app uses (locked decision 2: the fixture-replay /
// injected-clock seam), never ad-hoc YAML traversal:
//
//   * `m0FramesFromSeed(SeedPayload)` maps the NORMALIZED `canonical` block into
//     the ordered `InboundFrame` scenario (data-model §3): each
//     `canonical.events[i]` → an `Avc04EventFrame` with a monotonic 1-based
//     `sequence` and its `eventClass` taken from the seed's `authority` field;
//     `canonical.snapshot` → an `Avc12SnapshotFrame` carrying the fencing /
//     recovery cursors + the control-health / presentation-mode / session-outcome
//     projection. `canonical.commands` are the client's OUTBOUND intent (mirrored
//     by the authoritative `session_started` / `command_accepted` events) and are
//     NOT converted into a separate inbound frame. Per-command fields, however,
//     ARE now correlated (by order) onto their matching command-result event
//     frames — each `canonical.commands[*]`'s `command_id` / `slot` / `value`
//     rides onto its correlated `command_accepted` / `command_rejected` frame
//     (intake replay; task 3.4) — and the per-seed `canonical.confirmation` block
//     rides onto the terminal `workflow_result` / `lifecycle_transition` frame; a
//     `canonical.snapshot.workflow.{filled_slots,gap_slots}` rides onto the
//     snapshot frame. `canonical.commands` itself is still not its own frame.
//   * `foldTransport(SessionTransport)` folds the ordered frames the transport
//     replays (v1: `FixtureScenarioTransport` on a `VirtualClock`) through the
//     pure `reduce`, returning the final immutable `SessionState`. The Clock is
//     injected via the transport; the deterministic IdSource seam rides the same
//     adapter (unused by the read-only M0 fold — no command is emitted — but
//     wired for the later live-command path, SC-011).
//
// AUTHORITATIVE WORKFLOW PROJECTION (M0 interim seam). The normalized view-state
// carries `workflow_projection`, an authority-owned axis (data-model §4/§8:
// Hermes / workflow-authority-owned, projected from the AVC-12 snapshot). Every
// landed deterministic seed DECLARES `workflow_projection: intake` in its
// `expected` block, but none carries it as a `canonical.snapshot` INPUT the fold
// could project. The vendored assets are read-only here (only sync_contracts
// regenerates them), so the M0 replay supplies that authoritative projection as
// the replay's INITIAL CONTEXT ([m0InitialSessionState]) — the fixture-replay
// adapter standing in for the authoritative plane, never the production client
// authoring an authority axis. CLEAR SEAM: once a seed (or an upstream fix)
// carries `canonical.snapshot.workflow_projection`, route it through the AVC-12
// snapshot frame + `reduce`'s snapshot projection (data-model §8) and retire this
// initial-context default.
//
// Purity: pure Dart. Depends only on the pure `avc_contracts` fixture types
// (`SeedPayload`) and this package's own pure surfaces (ports / frames / reduce /
// state). No wall-clock read, no entropy source, no sockets — safe in the pure
// package (the determinism guard scans it).
library;

import 'package:avc_contracts/fixtures/fixtures.dart' show SeedPayload;

import 'inbound_frame.dart';
import 'ports.dart';
import 'reduce.dart';
import 'session_state.dart';

/// The M0 authoritative workflow projection — the intake workflow every landed
/// deterministic seed declares in its `expected` block. Supplied as the replay's
/// initial context (see the file header's "authoritative workflow projection"
/// seam). Not authored per-frame by the reducer.
const String m0DefaultWorkflowProjection = 'intake';

/// The M0 replay initial state: the listening-baseline [SessionState.initial]
/// with the authoritative [m0DefaultWorkflowProjection] seeded into the
/// view-state as the replay's initial (authority-owned) context. `reduce` never
/// overwrites `workflow_projection`, so it survives the fold verbatim.
SessionState m0InitialSessionState() {
  final SessionState base = SessionState.initial();
  return base.copyWith(
    viewState: base.viewState.copyWith(
      workflowProjection: m0DefaultWorkflowProjection,
    ),
  );
}

/// Map a deterministic [seed]'s normalized `canonical` block into the ordered
/// [InboundFrame] scenario the reducer folds (data-model §3).
///
/// Events map 1:1 (in declared order) to [Avc04EventFrame]s with a monotonic
/// 1-based `sequence`; the trailing `canonical.snapshot` maps to a single
/// [Avc12SnapshotFrame]. Neither on-disk field is rewritten (locked decision 6):
/// values are read verbatim, with only the well-known control-health flavouring
/// normalized to the reducer's kernel enum ([_normalizeControlHealth]).
List<InboundFrame> m0FramesFromSeed(SeedPayload seed) {
  final List<InboundFrame> frames = <InboundFrame>[];
  var sequence = 0;

  // The ordered `canonical.confirmation` block (a single per-seed block for the
  // intake seeds; null elsewhere) — carried onto this seed's TERMINAL frame
  // (`workflow_result` / `lifecycle_transition`) so the reducer can source the
  // intake outcome slot / pending confirmation from it (task 3.4). Absent for
  // every non-intake seed, so an unbound terminal stays fail-closed.
  final Map<String, Object?>? confirmation = _optMap(seed.canonical['confirmation']);

  // The ordered command-carrying commands (command_type != start_session) —
  // correlated BY ORDER onto the ordered command-result events
  // (`command_accepted` / `command_rejected`) so each carries its correlated
  // `command_id` / `slot` / `value` (task 3.4). `canonical.commands` itself is
  // NOT converted into a separate inbound frame (see the header note).
  final List<Map<String, Object?>> nonStartCommands = <Map<String, Object?>>[];
  final Object? commands = seed.canonical['commands'];
  if (commands is List) {
    for (final Object? command in commands) {
      if (command is! Map) {
        continue;
      }
      if (_optString(command['command_type']) == 'start_session') {
        continue;
      }
      nonStartCommands.add(_optMap(command) ?? const <String, Object?>{});
    }
  }
  var commandResultIndex = 0;

  final Object? events = seed.canonical['events'];
  if (events is List) {
    for (final Object? event in events) {
      if (event is! Map) {
        continue;
      }
      sequence += 1;
      final String eventType = _requireString(event['event_type'], 'event_type');

      // Correlate a command-result event to its ordered non-start command.
      String? commandId;
      String? commandSlot;
      Object? commandValue;
      if (eventType == 'command_accepted' || eventType == 'command_rejected') {
        if (commandResultIndex < nonStartCommands.length) {
          final Map<String, Object?> cmd = nonStartCommands[commandResultIndex];
          commandId = _optString(cmd['command_id']);
          commandSlot = _optString(cmd['slot']);
          commandValue = cmd['value'];
        }
        commandResultIndex += 1;
      }

      // The terminal frame carries the seed's `canonical.confirmation`. A
      // `command_rejected` ALSO carries it (when the seed declares one) as the
      // SYNTACTIC marker that lets an out-of-order rejection buffer behind the
      // sequence gap — the reducer recognizes it on STATIC frame data
      // (`_isRecognizedAuthoritative`: a correlated `command_id` OR an attached
      // confirmation) before the ordering path, then enforces the state-dependent
      // pending-confirmation check only when it is applied IN ORDER. Non-intake
      // seeds declare no `canonical.confirmation`, so their `command_rejected`
      // carries none and stays fail-closed (byte-identical) — the confirmation is
      // inert in the `command_rejected` apply path, so the in-order fold is
      // unchanged.
      final bool carriesConfirmation = eventType == 'workflow_result' ||
          eventType == 'lifecycle_transition' ||
          eventType == 'command_rejected';

      frames.add(
        Avc04EventFrame(
          sequence: sequence,
          eventType: eventType,
          // The seed's `authority` field IS the reducer's `eventClass`
          // (authoritative | observation).
          eventClass: _optString(event['authority']),
          producer: _optString(event['producer']),
          payload: _optMap(event['payload']),
          commandId: commandId,
          commandSlot: commandSlot,
          commandValue: commandValue,
          reason: _optString(event['reason']),
          sessionOutcomeSignal: _optString(event['session_outcome']),
          confirmation: carriesConfirmation ? confirmation : null,
        ),
      );
    }
  }

  final Object? snapshot = seed.canonical['snapshot'];
  if (snapshot is Map) {
    final Object? workflow = snapshot['workflow'];
    List<Object?>? filledSlots;
    List<Object?>? gapSlots;
    if (workflow is Map) {
      filledSlots = _optObjList(workflow['filled_slots']);
      gapSlots = _optObjList(workflow['gap_slots']);
    }
    frames.add(
      Avc12SnapshotFrame(
        stateRevision: _optInt(snapshot['state_revision']) ?? 0,
        // A seed that omits an explicit recovery cursor fixes the barrier at the
        // last applied event — never a regression below the folded events.
        lastEventSequence: _optInt(snapshot['last_event_sequence']) ?? sequence,
        sessionEpoch: _optInt(snapshot['session_epoch']),
        controlHealth: _normalizeControlHealth(_optString(snapshot['control_health'])),
        presentationMode: _optString(snapshot['presentation_mode']),
        sessionOutcome: _optString(snapshot['session_outcome']),
        workflowFilledSlots: filledSlots,
        workflowGapSlots: gapSlots,
      ),
    );
  }

  return frames;
}

/// Fold the ordered frames [transport] replays through the pure [reduce],
/// starting from [initial] (defaults to [m0InitialSessionState]); return the
/// final immutable [SessionState]. Effects are discarded here (the M0 replay
/// compares only the normalized view-state); the transport owns the injected
/// virtual Clock, so this fold reads no wall clock.
Future<SessionState> foldTransport(
  SessionTransport transport, {
  SessionState? initial,
}) async {
  SessionState state = initial ?? m0InitialSessionState();
  await for (final InboundFrame frame in transport.frames()) {
    final (SessionState next, List<Effect> _) = reduce(state, frame);
    state = next;
  }
  return state;
}

// ---------------------------------------------------------------------------
// Verbatim-preserving field readers (never reshape the parsed seed).
// ---------------------------------------------------------------------------

/// Normalize the UI-flavoured control-health spelling to the reducer's kernel
/// enum: `control_lost` ⇒ `lost`, `control_degraded` ⇒ `degraded` (data-model §4
/// / ci-gates.md gate ix(a)); `healthy`/`lost`/`degraded` pass through; any other
/// value passes through to fail-closed in the reducer.
String? _normalizeControlHealth(String? raw) {
  if (raw == null) {
    return null;
  }
  const String prefix = 'control_';
  return raw.startsWith(prefix) ? raw.substring(prefix.length) : raw;
}

String _requireString(Object? value, String field) {
  if (value is String) {
    return value;
  }
  throw FormatException('seed canonical: expected a string `$field` (was: $value)');
}

String? _optString(Object? value) => value is String ? value : null;

int? _optInt(Object? value) => value is int ? value : null;

Map<String, Object?>? _optMap(Object? value) {
  if (value is Map) {
    return <String, Object?>{
      for (final MapEntry<Object?, Object?> e in value.entries)
        e.key.toString(): e.value,
    };
  }
  return null;
}

List<Object?>? _optObjList(Object? value) =>
    value is List ? <Object?>[for (final Object? e in value) e] : null;
