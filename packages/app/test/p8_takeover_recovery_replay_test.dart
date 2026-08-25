// P8 lease/epoch-takeover + event-gap-recovery integration replay (T106 — US3 /
// F2; FR-008/FR-034; data-model §3; contracts/session-core.md § snapshot barrier).
//
// Session-lifecycle coverage for F2, mirroring how T105 replays a landed upstream
// seed. Two halves, per the T106 law (exact):
//
//   RECOVERY / EVENT-GAP HALF (RUNS — replay what IS evidenced): the event-gap →
//   AVC-12 snapshot recovery path per the fix / buffer / drain-once / overflow →
//   restart barrier — the reducer's EXISTING invariants (T036/T029), partially
//   evidenced by the landed `control-lost-failure.yaml` (P5, `recovery_required:
//   true`). Adds NO new impl surface: it replays the landed seed through the
//   fixture transport and exercises the barrier via constructed frames.
//
//   LEASE/EPOCH-TAKEOVER HALF (RUNS — P8 fixtures landed at contract-v1.12): a
//   stale `state_revision` / epoch MUST be fenced and a second concurrent instance
//   denied. The P8 lease/epoch-takeover + snapshot-barrier fixtures LANDED upstream
//   (adopt-avatar-client-lab-candidates) and are vendored, so these assertions —
//   authored against the reducer's existing epoch/revision fencing invariants + the
//   closed-default second-instance-denial policy — are now UN-SKIPPED and run.
//
// TDD posture: this suite uses ONLY landed symbols (the US1 reducer, transport,
// loader, and selector), so it COMPILES and its recovery half PASSES against the
// landed reducer invariants (an evidenced replay, like T105's seed replay). No
// production code is authored here. Touches no clock/entropy/network (the
// transport owns the injected virtual clock; the barrier sub-tests fold `reduce`
// directly).

// VM-ONLY (change harden-patient-intake-demo-release, design D5): this library
// imports `dart:io`, which does not exist on the browser platforms.
// `@TestOn('vm')` is evaluated BEFORE a suite is compiled — unlike a tag filter
// such as `-x golden`, which is applied only AFTER — so the web leg SKIPS this
// library instead of failing to compile it. Inert on the Linux and Windows VM
// legs, which run it exactly as they did before.
@TestOn('vm')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

import 'package:avc_contracts/fixtures/fixtures.dart';
import 'package:avc_adapters_fixture/avc_adapters_fixture.dart';
import 'package:avc_session/avc_session.dart';

// --- Landed P5 seed (partially evidences the recovery half) ------------------

const String _controlLostSeedRelPath =
    'assets/contract-v1.8/examples/avatar-first-ui/fixtures/deterministic/'
    'control-lost-failure.yaml';

String _resolveSeed(String rel) {
  final List<String> candidates = <String>[
    '../avc_contracts/$rel',
    'packages/avc_contracts/$rel',
    rel,
  ];
  for (final String candidate in candidates) {
    if (FileSystemEntity.typeSync(candidate) != FileSystemEntityType.notFound) {
      return candidate;
    }
  }
  return candidates.first;
}

SeedPayload _loadSeed(String rel) {
  final String path = _resolveSeed(rel);
  final File file = File(path);
  if (!file.existsSync()) {
    fail('Vendored seed not found at "$path" — vendored under '
        'avc_contracts/assets/ by sync_contracts.dart (T011).');
  }
  final Object? doc = loadYaml(file.readAsStringSync());
  return const FixtureLoader().loadUiExampleFixture(doc).payload as SeedPayload;
}

Future<SessionState> _replayViaTransport(SeedPayload seed) async {
  final FixtureScenarioTransport transport = FixtureScenarioTransport(
    frames: m0FramesFromSeed(seed),
    clock: VirtualClock(start: DateTime.utc(2026)),
  );
  return foldTransport(transport, initial: m0InitialSessionState());
}

/// A recognized authoritative event that advances the cursor without a specific
/// side-effecting transition (used to drive the ordering/buffer barrier).
Avc04EventFrame _authFrame(int sequence) => Avc04EventFrame(
      sequence: sequence,
      eventType: 'lifecycle_transition',
      eventClass: 'authoritative',
    );

void main() {
  // =========================================================================
  // RECOVERY / EVENT-GAP HALF — RUNS (evidenced replay of the landed barrier
  // invariants; the gap/recovery entry is partially evidenced by P5).
  // =========================================================================
  group('recovery / event-gap (evidenced — replayed)', () {
    test('replaying control-lost-failure.yaml requires recovery before '
        'consequential transitions resume — governed actions paused, media '
        'blocked (P5, recovery_required: true)', () async {
      final SessionState state =
          await _replayViaTransport(_loadSeed(_controlLostSeedRelPath));
      final NormalizedViewState v = state.viewState;
      // The recovery-required posture: consequential transitions are disabled
      // (paused + blocked) until snapshot recovery — the evidenced signal.
      expect(v.governedActionsPaused, isTrue);
      expect(v.mediaState, 'blocked');
      expect(v.controlState, ControlState.lost);
      expect(deriveAvatarState(v), AvatarPresentationState.blocked);
    });

    test('an event-sequence GAP buffers ahead events, then drains ONCE in order '
        'when the gap fills (fix / buffer / drain-once)', () {
      SessionState s = m0InitialSessionState();
      // Apply seq 1 in order.
      (s, _) = reduce(s, _authFrame(1));
      expect(s.lastEventSequence, 1);
      // Seq 3 arrives ahead of the expected 2 → buffered (cursor holds at 1).
      (s, _) = reduce(s, _authFrame(3));
      expect(s.lastEventSequence, 1, reason: 'a gap holds the cursor');
      expect(s.pendingEvents, isNotEmpty);
      // Seq 2 fills the gap → applies 2 then drains the buffered 3, exactly once.
      (s, _) = reduce(s, _authFrame(2));
      expect(s.lastEventSequence, 3, reason: 'drain-once to the contiguous tail');
      expect(s.pendingEvents, isEmpty);
    });

    test('an AVC-12 snapshot FIXES the barrier — adopts its cursors and clears '
        'the buffer', () {
      SessionState s = m0InitialSessionState();
      (s, _) = reduce(s, _authFrame(1));
      (s, _) = reduce(s, _authFrame(5)); // buffered ahead of the gap
      expect(s.pendingEvents, isNotEmpty);

      (s, _) = reduce(
        s,
        const Avc12SnapshotFrame(stateRevision: 1, lastEventSequence: 10),
      );
      expect(s.lastEventSequence, 10, reason: 'snapshot cursors are adopted');
      expect(s.stateRevision, 1);
      expect(s.pendingEvents, isEmpty, reason: 'a fresh barrier clears the buffer');
      expect(s.restartRequired, isFalse);
    });

    test('buffer OVERFLOW forces a restart — RequestSnapshotRecovery is emitted, '
        'never a silent drop', () {
      SessionState s = m0InitialSessionState();
      (s, _) = reduce(s, _authFrame(1)); // cursor 1; expected next is 2
      List<Effect> lastEffects = const <Effect>[];
      // Feed 33 events all ahead of the gap (seq 3..35) — one past the capacity.
      for (int seq = 3; seq <= 35; seq++) {
        (s, lastEffects) = reduce(s, _authFrame(seq));
      }
      expect(s.restartRequired, isTrue, reason: 'overflow forces a restart');
      expect(
        lastEffects.whereType<RequestSnapshotRecovery>(),
        isNotEmpty,
        reason: 'overflow requests snapshot recovery, never drops silently',
      );
    });
  });

  // =========================================================================
  // LEASE/EPOCH-TAKEOVER HALF — RUNS (P8 lease/epoch-takeover + snapshot-barrier
  // fixtures landed at contract-v1.12 and are vendored; un-skipped by
  // adopt-avatar-client-lab-candidates task 6.1). Authored against the reducer's
  // existing epoch/revision fencing invariants.
  // =========================================================================
  group('lease / epoch takeover (P8 landed — runs)', () {
    test('a stale state_revision is FENCED — the incumbent snapshot survives', () {
      SessionState s = m0InitialSessionState();
      (s, _) = reduce(
        s,
        const Avc12SnapshotFrame(
            stateRevision: 5, lastEventSequence: 5, sessionEpoch: 2),
      );
      final SessionState incumbent = s;
      // A lower revision from a competing instance is fenced.
      (s, _) = reduce(
        s,
        const Avc12SnapshotFrame(
            stateRevision: 3, lastEventSequence: 5, sessionEpoch: 2),
      );
      expect(s.stateRevision, 5, reason: 'a stale revision never regresses');
      expect(s, incumbent, reason: 'the incumbent state survives the takeover');
    });

    test('a stale epoch is FENCED even under a HIGHER revision — a second '
        'concurrent instance is denied by default', () {
      SessionState s = m0InitialSessionState();
      (s, _) = reduce(
        s,
        const Avc12SnapshotFrame(
            stateRevision: 5, lastEventSequence: 5, sessionEpoch: 2),
      );
      final SessionState incumbent = s;
      // A stale epoch (1 < 2) is fenced even though the revision (9) is higher —
      // the second instance's takeover is denied; the incumbent lease holds.
      (s, _) = reduce(
        s,
        const Avc12SnapshotFrame(
            stateRevision: 9, lastEventSequence: 9, sessionEpoch: 1),
      );
      expect(s.sessionEpoch, 2, reason: 'a stale epoch is fenced');
      expect(s.stateRevision, 5, reason: 'the higher revision does not win');
      expect(s, incumbent, reason: 'the second concurrent instance is denied');
    });
  });
}
