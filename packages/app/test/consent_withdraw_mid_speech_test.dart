// Consent-withdraw-mid-speech integration replay (T105 — US4 / F3; P6, landed;
// FR-016/FR-017; spec.md Edge Cases line ~141; Clarifications Q3; data-model §6;
// contracts/session-core.md § revocation bound).
//
// Replays the vendored deterministic seed `consent-withdraw-mid-speech.yaml`
// (P6, landed — an authoritative `revocation` arrives while the avatar is
// `speaking`; `control_state: healthy` / `media_state: revoked`) THROUGH THE
// FIXTURE TRANSPORT (`FixtureScenarioTransport`, the app's real replay seam),
// asserting the FOUR edge-case behaviors of spec Edge Cases "Consent withdrawn
// mid-speech":
//   (1) the reducer emits a `TerminateMediaLeg` effect WITHIN the revocation
//       bound (a bounded number of processed inbound frames, never wall-clock —
//       FR-008);
//   (2) `deriveAvatarState` LEAVES `speaking` to a NON-speaking, NON-`blocked`
//       state — this is a CLEAN AUTHORED REVOCATION TERMINAL, NOT a `blocked`
//       safety trip (settled law: `blocked` derives ONLY from
//       `control_lost`/`control_degraded`; Clarifications Q3; the fixture's
//       control axis is healthy, and spec Edge Cases line 141 asserts only "the
//       avatar MUST leave `speaking`");
//   (3) capture STOPS (the media-authorized barrier that unlocks capture is
//       cleared; the media leg terminates to a `revoked` terminal);
//   (4) media-gated governed-action commands DISABLE.
//
// TDD posture (LAW): authored RED-first. This suite COMPILES (every symbol it
// touches exists — the US1 reducer, transport, loader, and selector all landed),
// and it FAILS on its assertions today: the full six-state derivation (T071) is
// not built (so the avatar never reaches `speaking` before the withdrawal), and
// the reducer does not yet interpret the `revocation` event as the media-leg
// revocation path (it fails closed on the unrecognized enum → `blocked`, emitting
// NO `TerminateMediaLeg`). It is made green by the pure reducer's revocation path
// (T036 extended), the full six-state derivation (T071), and the governed-outcome/
// pause rendering (T060/T063) — adding no new impl surface of its own.
//
// This is the app package's ONE T105 file. It exercises the fixture-replay
// integration, not a widget golden; no clock/entropy/network is touched (the
// transport owns the injected virtual clock).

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

/// The revocation bound, expressed as a fixed inbound-frame-sequence delta
/// (FR-008 — event/sequence-bounded, NEVER wall-clock). The `TerminateMediaLeg`
/// effect MUST land within this many processed frames of the consent-withdrawal
/// frame; the reference runtime terminates ON the withdrawal frame (delta 0).
const int _kRevocationBoundFrames = 1;

const String _seedRelPath =
    'assets/contract-v1.8/examples/avatar-first-ui/fixtures/deterministic/'
    'consent-withdraw-mid-speech.yaml';

String _resolveSeed() {
  final List<String> candidates = <String>[
    '../avc_contracts/$_seedRelPath',
    'packages/avc_contracts/$_seedRelPath',
    _seedRelPath,
  ];
  for (final String candidate in candidates) {
    if (FileSystemEntity.typeSync(candidate) != FileSystemEntityType.notFound) {
      return candidate;
    }
  }
  return candidates.first;
}

SeedPayload _loadSeed() {
  final String path = _resolveSeed();
  final File file = File(path);
  if (!file.existsSync()) {
    fail('Vendored consent-withdraw-mid-speech seed not found at "$path" — it is '
        'vendored under avc_contracts/assets/ by sync_contracts.dart (T011).');
  }
  final Object? doc = loadYaml(file.readAsStringSync());
  return const FixtureLoader().loadUiExampleFixture(doc).payload as SeedPayload;
}

/// One integration replay of the seed THROUGH the fixture transport: fold the
/// ordered frames the `FixtureScenarioTransport` emits (on a virtual clock)
/// through the pure `reduce`, collecting the final [SessionState], every emitted
/// [Effect], the derived avatar state observed after each event, and the
/// consent-withdrawal frame's sequence.
Future<({
  SessionState finalState,
  List<Effect> effects,
  Map<String, AvatarPresentationState> byEvent,
  int? revocationSeq,
})> _replay(SeedPayload seed) async {
  final List<InboundFrame> frames = m0FramesFromSeed(seed);
  int? revocationSeq;
  for (final InboundFrame f in frames) {
    if (f is Avc04EventFrame && f.eventType == 'revocation') {
      revocationSeq = f.sequence;
    }
  }

  final FixtureScenarioTransport transport = FixtureScenarioTransport(
    frames: frames,
    clock: VirtualClock(start: DateTime.utc(2026)),
  );

  SessionState state = m0InitialSessionState();
  final List<Effect> effects = <Effect>[];
  final Map<String, AvatarPresentationState> byEvent =
      <String, AvatarPresentationState>{};

  await for (final InboundFrame frame in transport.frames()) {
    final (SessionState next, List<Effect> stepEffects) = reduce(state, frame);
    state = next;
    effects.addAll(stepEffects);
    if (frame is Avc04EventFrame) {
      byEvent[frame.eventType] = deriveAvatarState(state.viewState);
    }
  }

  return (
    finalState: state,
    effects: effects,
    byEvent: byEvent,
    revocationSeq: revocationSeq,
  );
}

void main() {
  test('(1) the reducer emits TerminateMediaLeg within the revocation bound '
      '(FR-008 — sequence-bounded, never wall-clock)', () async {
    final replay = await _replay(_loadSeed());

    final List<TerminateMediaLeg> terminations =
        replay.effects.whereType<TerminateMediaLeg>().toList();
    expect(terminations, isNotEmpty,
        reason: 'consent withdrawal MUST emit a TerminateMediaLeg effect');

    final int? revocationSeq = replay.revocationSeq;
    expect(revocationSeq, isNotNull,
        reason: 'the seed carries an authoritative `revocation` event');

    final bool withinBound = terminations.any((TerminateMediaLeg t) =>
        t.atSequence != null &&
        t.atSequence! >= revocationSeq! &&
        (t.atSequence! - revocationSeq) <= _kRevocationBoundFrames);
    expect(withinBound, isTrue,
        reason: 'TerminateMediaLeg MUST land within $_kRevocationBoundFrames '
            'frame(s) of the withdrawal frame (seq $revocationSeq)');
  });

  test('(2) the avatar LEAVES speaking to a non-speaking, NON-blocked state '
      '(clean authored terminal, not a blocked safety trip)', () async {
    final replay = await _replay(_loadSeed());

    // It WAS speaking mid-stream (the six-state arc peak before withdrawal).
    expect(replay.byEvent['transcript_segment'],
        AvatarPresentationState.speaking,
        reason: 'the avatar is speaking when consent is withdrawn');

    final AvatarPresentationState finalDerived =
        deriveAvatarState(replay.finalState.viewState);
    expect(finalDerived, isNot(AvatarPresentationState.speaking),
        reason: 'the avatar MUST leave speaking (spec Edge Cases line 141)');
    expect(finalDerived, isNot(AvatarPresentationState.blocked),
        reason: 'a healthy-control authored revocation is NOT a blocked safety '
            'trip — blocked derives ONLY from control_lost/degraded '
            '(Clarifications Q3)');
  });

  test('(2b) control stays healthy and the outcome is a revoked terminal — the '
      'derivation never assumes authority', () async {
    final replay = await _replay(_loadSeed());
    final NormalizedViewState v = replay.finalState.viewState;

    expect(v.controlState, ControlState.healthy,
        reason: 'authoritative revocation is a clean terminal, not a control '
            'failure');
    expect(v.sessionOutcome, 'revoked');
  });

  test('(3) capture stops — the media-authorized barrier clears and the media '
      'leg terminates to a revoked terminal', () async {
    final replay = await _replay(_loadSeed());

    expect(replay.finalState.mediaAuthorized, isFalse,
        reason: 'the barrier that unlocks capture is cleared → capture stops');
    expect(replay.finalState.viewState.mediaState, 'revoked',
        reason: 'the media leg terminated to a revoked terminal');
  });

  test('(4) media-gated governed-action commands disable', () async {
    final replay = await _replay(_loadSeed());

    expect(replay.finalState.viewState.governedActionsPaused, isTrue,
        reason: 'media-gated governed commands disable on revocation');
  });

  test('the replay is deterministic — two independent replays are '
      'byte-identical', () async {
    final SeedPayload seed = _loadSeed();
    final a = await _replay(seed);
    final b = await _replay(seed);
    expect(a.finalState.viewState.toCanonical(),
        b.finalState.viewState.toCanonical());
  });
}
