// Intake view-state projection + byte-identity tests (Tier B; change
// enable-avatar-patient-intake-demo, tasks 3.1/3.3).
//
// Two properties, both authored RED-first against the pre-Tier-B reducer (which
// fail-closed the happy-path / idempotency / supersede terminals to `blocked`
// and carried none of the additive intake axes):
//
//   1. CONFORMANCE — each of the five `intake-*` deterministic seeds folds
//      through the M0 replay path (`m0FramesFromSeed` -> `FixtureScenarioTransport`
//      on a `VirtualClock` -> `foldTransport`) to a normalized view-state that
//      matches its declared `expected.view_state` on every declared axis
//      (the same property the `intake_view_state_conformance.dart` CI runner
//      asserts, mirrored here so `melos run test` covers it).
//
//   2. BYTE-IDENTITY — a released NON-intake seed's `toCanonical()` never carries
//      the additive intake axes (`outcome_slot` / `asked_slots` / `filled_slots`
//      / `command_results`); they default closed/empty and DO NOT APPEAR, so the
//      released non-intake seeds' canonical serialization is unchanged (gate iii
//      byte-identity preserved — spec scenario "Non-intake seeds keep their
//      canonical bytes").
//
// Purity: the pure package permits file reads + YAML parse in the TEST caller
// (matching m0_replay_test.dart); the reducer + loader stay pure normalizers.

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import 'package:avc_contracts/fixtures/fixtures.dart';
import 'package:avc_adapters_fixture/avc_adapters_fixture.dart';
import 'package:avc_session/avc_session.dart';

const String _deterministicRelPath =
    'assets/contract-v1.8/examples/avatar-first-ui/fixtures/deterministic';

const List<String> _intakeSeeds = <String>[
  'intake-happy-path.yaml',
  'intake-ask-only-the-gap.yaml',
  'intake-idempotency-conflict.yaml',
  'intake-supersede-correction.yaml',
  'intake-decline-withdraw.yaml',
];

String _resolveDir() {
  const List<String> candidates = <String>[
    '../avc_contracts/$_deterministicRelPath',
    'packages/avc_contracts/$_deterministicRelPath',
    _deterministicRelPath,
  ];
  for (final String c in candidates) {
    if (Directory(c).existsSync()) return c;
  }
  return candidates.first;
}

FixtureRecord _load(String dir, String name) {
  final Object? doc = loadYaml(File('$dir/$name').readAsStringSync());
  return const FixtureLoader().loadUiExampleFixture(doc);
}

Future<NormalizedViewState> _fold(SeedPayload seed) async {
  final List<InboundFrame> frames = m0FramesFromSeed(seed);
  final FixtureScenarioTransport transport = FixtureScenarioTransport(
    frames: frames,
    clock: VirtualClock(start: DateTime.utc(2026)),
  );
  final SessionState state = await foldTransport(transport);
  return state.viewState;
}

/// Fold an ORDERED-BY-DELIVERY [frames] list through the pure reducer, in exactly
/// the delivery order given (used to prove out-of-order buffering convergence).
SessionState _foldToState(List<InboundFrame> frames) {
  SessionState s = m0InitialSessionState();
  for (final InboundFrame f in frames) {
    final (SessionState next, List<Effect> _) = reduce(s, f);
    s = next;
  }
  return s;
}

Object? _foldedAxis(NormalizedViewState vs, String axis) {
  switch (axis) {
    case 'presentation_mode':
      return vs.presentationMode.name;
    case 'media_state':
      return vs.mediaState;
    case 'control_state':
      return vs.controlState.name;
    case 'workflow_projection':
      return vs.workflowProjection;
    case 'state_revision':
      return vs.stateRevision;
    case 'session_outcome':
      return vs.sessionOutcome;
    case 'governed_commands_enabled':
      return !vs.governedActionsPaused;
    case 'outcome_slot':
      return vs.outcomeSlot;
    case 'asked_slots':
      return vs.askedSlots;
    case 'filled_slots':
      return vs.filledSlots;
    case 'command_results':
      return vs.commandResults;
    case 'pending_confirmation':
      return vs.pendingConfirmation;
    default:
      return const _Unmapped();
  }
}

class _Unmapped {
  const _Unmapped();
}

Object? _plain(Object? v) {
  if (v is Map) {
    return <String, Object?>{
      for (final MapEntry<Object?, Object?> e in v.entries)
        e.key.toString(): _plain(e.value),
    };
  }
  if (v is List) return <Object?>[for (final Object? e in v) _plain(e)];
  return v;
}

Object? _sort(Object? v) {
  if (v is Map) {
    final List<String> keys =
        v.keys.map((Object? k) => k.toString()).toList()..sort();
    return <String, Object?>{for (final String k in keys) k: _sort(v[k])};
  }
  if (v is List) return <Object?>[for (final Object? e in v) _sort(e)];
  return v;
}

String _canon(Object? v) => jsonEncode(_sort(_plain(v)));

void main() {
  final String dir = _resolveDir();

  group('intake seeds conform to expected.view_state (Tier B projection)', () {
    for (final String name in _intakeSeeds) {
      test('$name folds to its declared expected.view_state', () async {
        final FixtureRecord record = _load(dir, name);
        final Map<String, Object?> expected =
            (record.expectation as ExpectedViewState).viewState!;
        final NormalizedViewState vs = await _fold(record.payload as SeedPayload);

        for (final MapEntry<String, Object?> e in expected.entries) {
          final Object? got = _foldedAxis(vs, e.key);
          expect(got, isNot(isA<_Unmapped>()),
              reason: '${e.key} must map to a view-state axis');
          expect(_canon(got), _canon(e.value),
              reason: '$name axis ${e.key} must match expected.view_state');
        }
        // The intake terminals are NOT fail-closed.
        expect(vs.failClosed, isFalse, reason: '$name must not fail closed');
        expect(vs.mediaState, isNot('blocked'),
            reason: '$name terminal is never blocked');
      });
    }
  });

  group('PR #18 F2 — an out-of-order command_rejected buffers and converges', () {
    test('the supersede command_rejected delivered BEFORE its lifecycle_transition '
        'buffers, then converges to the in-order final view-state', () {
      final FixtureRecord record = _load(dir, 'intake-supersede-correction.yaml');
      final List<InboundFrame> ordered =
          m0FramesFromSeed(record.payload as SeedPayload);

      // In-order fold (the reference).
      final SessionState inOrder = _foldToState(ordered);
      expect(inOrder.viewState.failClosed, isFalse);
      expect(inOrder.viewState.pendingConfirmation, isNotNull);
      expect(inOrder.viewState.mediaState, 'capture_authorized');

      // Locate the lifecycle_transition (seq 5) and the command_rejected (seq 6),
      // which are adjacent, and DELIVER command_rejected AHEAD of the
      // lifecycle_transition (each keeps its own sequence number — only the arrival
      // order changes).
      final int liIdx = ordered.indexWhere((InboundFrame f) =>
          f is Avc04EventFrame && f.eventType == 'lifecycle_transition');
      final int crIdx = ordered.indexWhere((InboundFrame f) =>
          f is Avc04EventFrame && f.eventType == 'command_rejected');
      expect(liIdx >= 0 && crIdx == liIdx + 1, isTrue,
          reason: 'command_rejected must immediately follow lifecycle_transition');

      final List<InboundFrame> reordered = List<InboundFrame>.of(ordered);
      final InboundFrame cr = reordered.removeAt(crIdx);
      reordered.insert(liIdx, cr); // command_rejected now arrives first

      // Intermediate proof: after delivering every frame UP TO AND INCLUDING the
      // early command_rejected, it must be BUFFERED behind the sequence gap (never
      // fail-closed) — the cursor holds at the last in-order event and the
      // view-state is not fail-closed.
      SessionState mid = m0InitialSessionState();
      for (int i = 0; i <= liIdx; i++) {
        final (SessionState next, List<Effect> _) = reduce(mid, reordered[i]);
        mid = next;
      }
      expect(mid.viewState.failClosed, isFalse,
          reason: 'an out-of-order command_rejected must BUFFER, never fail-closed');
      expect(mid.lastEventSequence, 4,
          reason: 'the cursor holds at the last in-order event behind the gap');
      expect(mid.pendingEvents.any((Avc04EventFrame e) => e.sequence == 6), isTrue,
          reason: 'the early command_rejected sits in the pending buffer');

      // The full out-of-order fold converges to the SAME final view-state.
      final SessionState outOfOrder = _foldToState(reordered);
      expect(_canon(outOfOrder.viewState.toCanonicalMap()),
          _canon(inOrder.viewState.toCanonicalMap()),
          reason: 'the out-of-order fold must converge to the in-order view-state');
    });
  });

  group('released non-intake seeds keep their canonical bytes', () {
    final List<File> nonIntake = Directory(dir)
        .listSync()
        .whereType<File>()
        .where((File f) => f.path.endsWith('.yaml'))
        .where((File f) => !f.uri.pathSegments.last.startsWith('intake-'))
        .toList()
      ..sort((File a, File b) => a.path.compareTo(b.path));

    for (final File f in nonIntake) {
      final String name = f.uri.pathSegments.last;
      test('$name emits none of the additive intake axes', () async {
        final FixtureRecord record =
            const FixtureLoader().loadUiExampleFixture(loadYaml(f.readAsStringSync()));
        final FixturePayload payload = record.payload;
        if (payload is! SeedPayload) return; // compatibility/negative — skip
        final NormalizedViewState vs = await _fold(payload);
        final Map<String, Object?> canonical = vs.toCanonicalMap();
        expect(canonical.containsKey('outcome_slot'), isFalse,
            reason: '$name must not carry outcome_slot');
        expect(canonical.containsKey('asked_slots'), isFalse,
            reason: '$name must not carry asked_slots');
        expect(canonical.containsKey('filled_slots'), isFalse,
            reason: '$name must not carry filled_slots');
        expect(canonical.containsKey('command_results'), isFalse,
            reason: '$name must not carry command_results');
      });
    }

    test('lease-epoch-takeover command_rejected STAYS fail-closed (no command_id, '
        'no pending confirmation, ever)', () {
      final FixtureRecord record = _load(dir, 'lease-epoch-takeover.yaml');
      final SessionState s = _foldToState(m0FramesFromSeed(record.payload as SeedPayload));
      expect(s.viewState.failClosed, isTrue,
          reason: 'the out-of-flow epoch-fence rejection must fail closed');
      expect(s.viewState.mediaState, 'blocked');
    });

    test('avatar-handoff-escalation workflow_result STAYS fail-closed (no confirmed '
        'confirmation on the frame)', () {
      final FixtureRecord record = _load(dir, 'avatar-handoff-escalation.yaml');
      final SessionState s = _foldToState(m0FramesFromSeed(record.payload as SeedPayload));
      expect(s.viewState.failClosed, isTrue,
          reason: 'an unbound workflow_result must fail closed');
      expect(s.viewState.mediaState, 'blocked');
    });

    test('the default view-state projection is byte-identical to the pre-change '
        'thirteen-axis map (the additive axes never appear at default)', () {
      const NormalizedViewState v = NormalizedViewState();
      expect(
        v.toCanonical(),
        '{"control_state":"healthy","fail_closed":false,'
        '"governed_actions_paused":false,"handoff":false,'
        '"last_event_sequence":0,"media_state":"idle",'
        '"pending_confirmation":null,"presentation_mode":"conversation",'
        '"records":[],"session_lifecycle":null,"session_outcome":null,'
        '"state_revision":0,"workflow_projection":null}',
      );
    });
  });
}
