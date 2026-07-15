// Six-state `deriveAvatarState` selector tests (T067 — US4 / F3; FR-019/FR-020;
// contracts/session-core.md § deriveAvatarState; data-model §6; spec.md US4 /
// Acceptance Scenario 1).
//
// A PURE-package `dart test` mirroring T032 (derive_avatar_state_test.dart), but
// DRIVING the two landed deterministic seeds through the real reducer to prove
// the SIX-STATE arc, not just the M0 listening/blocked subset:
//   * `six-state-transition-arc.yaml`  (P3, landed) — the listening → thinking →
//     speaking arc (the first three of the six states have a replayable proof
//     path; the seed extends `offline-acceptance.yaml` past `capture_authorized`
//     with a user-text command + its accepted/streamed response);
//   * `control-lost-failure.yaml`      (P5, landed) — control loss ⇒ `blocked`,
//     NEVER `speaking` (FR-020; the safety property).
//
// NORMATIVE invariants (settled law; normative until the upstream derivation
// table P1 lands — data-model §6/§7):
//   * `control_lost` / `control_degraded` ⇒ `blocked` — NEVER `speaking`;
//   * unknown control axis / a fail-closed safe view-state ⇒ the safe avatar
//     state (`blocked`);
//   * `handoff` ⇒ `handoff`;
//   * the listening → thinking → speaking arc is reachable (FR-019 six-state
//     presentability).
//
// TDD posture (LAW): authored RED-first. The full six-state derivation is US4
// impl (T071) over an extended reducer; TODAY the reducer does not interpret the
// arc's `command_accepted` (thinking) / `transcript_segment` (speaking) events
// as a thinking/speaking transition (it fails closed on the unrecognized
// `command_accepted`), and `deriveAvatarState` has no `thinking`/`speaking`
// mid-arc mapping — so the arc assertions below FAIL now. T071 (with the reducer
// extension) makes them green; the `control_lost` ⇒ `blocked` half is already
// normative and anchors the suite. The `interrupted`/`handoff` breadth is blocked
// on P11 (drafted in T077) and is NOT asserted here.
//
// Purity note: pure package — file reads (dart:io) + YAML parse live in the TEST
// caller (matching m0_replay_test.dart / fixture_loader_test.dart); the reducer +
// selector stay pure over already-parsed documents. No clock/entropy/network.

import 'dart:io';

import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import 'package:avc_contracts/fixtures/fixtures.dart';
import 'package:avc_session/avc_session.dart';

/// The vendored deterministic seeds live under the sibling `avc_contracts`
/// package (the sole vendoring owner). Resolve across `dart test` CWDs (in-package
/// = packages/avc_session; app root = apps/avatar-client-lab).
const String _seedDir =
    'assets/contract-v1.8/examples/avatar-first-ui/fixtures/deterministic';

String _resolveSeed(String fileName) {
  final List<String> candidates = <String>[
    '../avc_contracts/$_seedDir/$fileName',
    'packages/avc_contracts/$_seedDir/$fileName',
    '$_seedDir/$fileName',
  ];
  for (final String candidate in candidates) {
    if (FileSystemEntity.typeSync(candidate) != FileSystemEntityType.notFound) {
      return candidate;
    }
  }
  return candidates.first;
}

/// Load + NORMALIZE a UI-example deterministic seed through the REAL loader.
FixtureRecord _loadSeed(String fileName) {
  final String path = _resolveSeed(fileName);
  final File file = File(path);
  if (!file.existsSync()) {
    fail('Vendored seed not found at "$path" — it is vendored under '
        'avc_contracts/assets/ by sync_contracts.dart (T011).');
  }
  final Object? doc = loadYaml(file.readAsStringSync());
  return const FixtureLoader().loadUiExampleFixture(doc);
}

/// One deterministic fold of a seed's canonical block through the pure reducer,
/// capturing the derived avatar state observed AFTER each authoritative/observation
/// event (keyed by `event_type`) plus the final [SessionState]. Starts from the
/// M0 authoritative-workflow initial context (`m0InitialSessionState`), exactly as
/// the app replay does. Pure + synchronous — no transport async needed for the
/// stepwise capture.
({Map<String, AvatarPresentationState> byEvent, SessionState finalState})
    _foldArc(SeedPayload seed) {
  final List<InboundFrame> frames = m0FramesFromSeed(seed);
  final Map<String, AvatarPresentationState> byEvent =
      <String, AvatarPresentationState>{};
  SessionState state = m0InitialSessionState();
  for (final InboundFrame frame in frames) {
    final (SessionState next, List<Effect> _) = reduce(state, frame);
    state = next;
    if (frame is Avc04EventFrame) {
      byEvent[frame.eventType] = deriveAvatarState(state.viewState);
    }
  }
  return (byEvent: byEvent, finalState: state);
}

void main() {
  group('six-state-transition-arc.yaml (P3) — listening → thinking → speaking',
      () {
    test('the arc derives listening → thinking → speaking across its three '
        'authored events (FR-019)', () {
      final SeedPayload seed =
          _loadSeed('six-state-transition-arc.yaml').payload as SeedPayload;
      final byEvent = _foldArc(seed).byEvent;

      // media_authorized: capture authorized, no speaking event yet → listening.
      expect(byEvent['media_authorized'], AvatarPresentationState.listening,
          reason: 'capture authorized, no response streaming → listening');
      // command_accepted: user text accepted for processing → thinking.
      expect(byEvent['command_accepted'], AvatarPresentationState.thinking,
          reason: 'user text accepted for processing → thinking (six-state)');
      // transcript_segment: streamed response (observation) → speaking.
      expect(byEvent['transcript_segment'], AvatarPresentationState.speaking,
          reason: 'streamed response → speaking (six-state)');
    });

    test("the arc's final view-state matches the seed's own declared expected "
        'projection (self-describing) and derives speaking', () {
      final FixtureRecord record = _loadSeed('six-state-transition-arc.yaml');
      final Map<String, Object?> expected =
          (record.expectation as ExpectedViewState).viewState!;
      final SessionState fin = _foldArc(record.payload as SeedPayload).finalState;
      final NormalizedViewState v = fin.viewState;

      expect(v.mediaState, expected['media_state'],
          reason: 'the arc terminates in the speaking media state');
      expect(v.controlState.name, expected['control_state'],
          reason: 'healthy control throughout the arc');
      expect(deriveAvatarState(v), AvatarPresentationState.speaking,
          reason: 'the terminal view-state derives speaking');
    });
  });

  group('control-lost-failure.yaml (P5) — control loss ⇒ blocked (FR-020)', () {
    test('control_lost derives blocked, never speaking', () {
      final SeedPayload seed =
          _loadSeed('control-lost-failure.yaml').payload as SeedPayload;
      final SessionState fin = _foldArc(seed).finalState;
      final NormalizedViewState v = fin.viewState;

      expect(v.controlState, ControlState.lost);
      expect(deriveAvatarState(v), AvatarPresentationState.blocked,
          reason: 'control loss is a fail-closed safety transition → blocked');
      expect(deriveAvatarState(v), isNot(AvatarPresentationState.speaking),
          reason: 'control_lost MUST NEVER derive speaking (settled law)');
    });
  });

  group('safety property — speaking is never derived across a compromised '
      'control axis (mirrors T032)', () {
    NormalizedViewState v({
      ControlState control = ControlState.healthy,
      String media = 'speaking',
    }) =>
        NormalizedViewState(controlState: control, mediaState: media);

    test('control_lost ⇒ blocked, never speaking (even with a speaking media '
        'hint)', () {
      final AvatarPresentationState a =
          deriveAvatarState(v(control: ControlState.lost));
      expect(a, AvatarPresentationState.blocked);
      expect(a, isNot(AvatarPresentationState.speaking));
    });

    test('control_degraded ⇒ blocked, never speaking (interim invariant; P13 '
        'has no landed fixture)', () {
      final AvatarPresentationState a =
          deriveAvatarState(v(control: ControlState.degraded));
      expect(a, AvatarPresentationState.blocked);
      expect(a, isNot(AvatarPresentationState.speaking));
    });

    test('no control state may derive speaking under a stale speaking media '
        'hint', () {
      for (final ControlState control in ControlState.values) {
        if (control == ControlState.healthy) {
          continue; // healthy+speaking legitimately derives speaking
        }
        expect(deriveAvatarState(v(control: control)),
            isNot(AvatarPresentationState.speaking),
            reason: 'a non-healthy control axis never derives speaking');
      }
    });
  });
}
