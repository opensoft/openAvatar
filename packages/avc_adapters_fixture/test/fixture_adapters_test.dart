// Fixture adapters — replay transport + command sink (T026, Phase 2
// Foundational; FR-014, contracts/ports.md).
//
// Two adapters bind the pure-core ports to deterministic fixtures in v1:
//   * FixtureScenarioTransport — implements SessionTransport, yielding an
//     ORDERED InboundFrame stream on a VIRTUAL Clock (never a wall clock);
//   * FixtureCommandSink — implements CommandSink, scripting accepted / rejected
//     / conflict responses and resolving `command_id` IDEMPOTENTLY (a repeat is
//     never double-applied).
//
// Support seams (deterministic by law): VirtualClock (a Clock advanced only by
// the adapter) and DeterministicIdSource (an IdSource with a fixed sequence) —
// neither reads a wall clock nor draws ambient randomness (the determinism
// guard scans this package).
//
// TDD posture (LAW): authored RED-first against the not-yet-implemented adapters
// (T027). `package:avc_adapters_fixture/...` exposes no adapters today, so this
// file fails to resolve — the by-design red for "the adapters do not exist yet".
// Once T027 lands the two adapters + the virtual clock/id source, it goes GREEN.
//
// Purity: pure Dart. `Stream`/`Future` are the transport/sink async surface
// (allowed — the forbidden construct is dart:async in the REDUCE path). No
// wall-clock, no entropy, no network — safe in the pure package.

import 'package:test/test.dart';

import 'package:avc_session/avc_session.dart';
import 'package:avc_adapters_fixture/avc_adapters_fixture.dart';

/// A small, mixed ordered scenario (event → event → snapshot → command result).
List<InboundFrame> _scenario() => <InboundFrame>[
      const Avc04EventFrame(
          sequence: 1, eventType: 'session_started', eventClass: 'authoritative'),
      const Avc04EventFrame(
          sequence: 2, eventType: 'media_authorized', eventClass: 'authoritative'),
      const Avc12SnapshotFrame(stateRevision: 1, lastEventSequence: 2),
      const CommandResultFrame(
          commandId: 'cmd-1', disposition: CommandDisposition.accepted),
    ];

void main() {
  group('FixtureScenarioTransport — ordered frame stream on a virtual clock',
      () {
    test('frames() yields exactly the scripted frames in order', () async {
      final List<InboundFrame> scenario = _scenario();
      final VirtualClock clock =
          VirtualClock(start: DateTime.utc(2026), step: const Duration(milliseconds: 100));
      final FixtureScenarioTransport transport =
          FixtureScenarioTransport(frames: scenario, clock: clock);

      final List<InboundFrame> emitted = await transport.frames().toList();

      expect(emitted, equals(scenario),
          reason: 'the transport replays the ordered scenario verbatim');
      // The frames must be the SAME instances, in the SAME order (no reshaping).
      for (var i = 0; i < scenario.length; i++) {
        expect(identical(emitted[i], scenario[i]), isTrue,
            reason: 'frame $i is emitted unchanged, in order');
      }
    });

    test('the virtual clock advances one step per frame — a deterministic '
        'timeline, never a wall clock', () async {
      final List<InboundFrame> scenario = _scenario();
      final DateTime start = DateTime.utc(2026);
      final VirtualClock clock =
          VirtualClock(start: start, step: const Duration(milliseconds: 100));
      final FixtureScenarioTransport transport =
          FixtureScenarioTransport(frames: scenario, clock: clock);

      expect(clock.now(), start, reason: 'clock starts at the injected instant');
      await transport.frames().toList();
      expect(clock.now(), start.add(const Duration(milliseconds: 400)),
          reason: 'advanced by step (100ms) × 4 frames — fully deterministic');
    });

    test('two independent replays of equal scenarios are byte-identical '
        '(determinism)', () async {
      Future<List<String>> replay() async {
        final FixtureScenarioTransport t = FixtureScenarioTransport(
          frames: _scenario(),
          clock: VirtualClock(start: DateTime.utc(2026), step: const Duration(seconds: 1)),
        );
        return <String>[
          for (final InboundFrame f in await t.frames().toList()) f.runtimeType.toString(),
        ];
      }

      expect(await replay(), equals(await replay()));
    });
  });

  group('FixtureCommandSink — scripted dispositions + command_id idempotency',
      () {
    test('scripts accepted / rejected / conflict by command_id', () async {
      final FixtureCommandSink sink = FixtureCommandSink(
        script: <String, CommandDisposition>{
          'cmd-ok': CommandDisposition.accepted,
          'cmd-no': CommandDisposition.rejected,
          'cmd-dup': CommandDisposition.conflict,
        },
      );

      final CommandResult ok = await sink
          .submit(const Command(commandId: 'cmd-ok', commandType: 'start_session'));
      expect(ok.commandId, 'cmd-ok');
      expect(ok.disposition, CommandDisposition.accepted);

      expect(
          (await sink.submit(
                  const Command(commandId: 'cmd-no', commandType: 'x')))
              .disposition,
          CommandDisposition.rejected);
      expect(
          (await sink.submit(
                  const Command(commandId: 'cmd-dup', commandType: 'x')))
              .disposition,
          CommandDisposition.conflict);
    });

    test('an unscripted command resolves to the default disposition', () async {
      final FixtureCommandSink sink = FixtureCommandSink(
        defaultDisposition: CommandDisposition.rejected,
      );
      final CommandResult r = await sink
          .submit(const Command(commandId: 'anything', commandType: 'x'));
      expect(r.disposition, CommandDisposition.rejected);
    });

    test('command_id is resolved IDEMPOTENTLY — a repeat returns the same '
        'result and is never double-applied', () async {
      final FixtureCommandSink sink = FixtureCommandSink(
        script: <String, CommandDisposition>{
          'cmd-ok': CommandDisposition.accepted,
        },
      );

      final CommandResult first = await sink
          .submit(const Command(commandId: 'cmd-ok', commandType: 'start_session'));
      final CommandResult again = await sink
          .submit(const Command(commandId: 'cmd-ok', commandType: 'start_session'));

      expect(again.disposition, first.disposition,
          reason: 'a repeated command_id resolves to the same disposition');
      expect(sink.appliedCommandIds, <String>['cmd-ok'],
          reason: 'the command is applied exactly once (never double-applied)');
    });
  });

  group('DeterministicIdSource — fixed sequence, no entropy', () {
    test('next() yields a deterministic sequence; two sources agree', () {
      final DeterministicIdSource a = DeterministicIdSource();
      final DeterministicIdSource b = DeterministicIdSource();
      final List<String> seqA = <String>[a.next(), a.next(), a.next()];
      final List<String> seqB = <String>[b.next(), b.next(), b.next()];
      expect(seqA, equals(seqB));
      expect(seqA.toSet(), hasLength(3), reason: 'ids are unique within a run');
    });
  });
}
