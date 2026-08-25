// Control/policy-loss pause tests (T057 — US3 / F2; FR-016; data-model §6;
// contracts/session-core.md).
//
// Settled law (exact): on loss of the control or policy channel the client MUST
// pause governed actions IMMEDIATELY and fail closed, and MUST NOT continue as
// though authority is held — authority is never assumed.
//
// DRIVES the vendored landed seed `control-lost-failure.yaml` (P5) — the
// authoritative control channel is lost while media remains connected — replayed
// THROUGH THE FIXTURE TRANSPORT (`FixtureScenarioTransport`, the app's real
// replay seam), exactly as T105/T106 consume the landed seeds. Vendored at
//   packages/avc_contracts/assets/contract-v1.8/examples/avatar-first-ui/
//   fixtures/deterministic/control-lost-failure.yaml.
//
// TDD posture (LAW — authored RED-first): the reducer's fail-closed pause path
// (T036, US1) already drives the pause, but the F2 service-intake WORKFLOW surface
// that reflects it — `package:app/workflows/service_intake.dart`
// (`ServiceIntakeWorkflow`, T063) — does NOT exist yet, so THIS SUITE FAILS TO
// COMPILE (unresolved import + undefined `ServiceIntakeWorkflow`). T063 makes it
// green (its control-loss pause path). Test-only; no production code here. The
// integration replay touches no clock/entropy/network (the transport owns the
// injected virtual clock).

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
import 'package:avc_session/avc_session.dart';

// INTENDED (T063) — does not exist yet: the compile-red anchor.
import 'package:app/workflows/service_intake.dart';

const String _seedRelPath =
    'assets/contract-v1.8/examples/avatar-first-ui/fixtures/deterministic/'
    'control-lost-failure.yaml';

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
    fail('Vendored control-lost-failure seed not found at "$path" — it is '
        'vendored under avc_contracts/assets/ by sync_contracts.dart (T011).');
  }
  final Object? doc = loadYaml(file.readAsStringSync());
  return const FixtureLoader().loadUiExampleFixture(doc).payload as SeedPayload;
}

/// Fold the seed's ordered frames one at a time, recording the view-state AFTER
/// each frame (so "immediately on the control-loss frame" is decidable).
({List<NormalizedViewState> steps, SessionState finalState}) _foldSteps(
    SeedPayload seed) {
  final List<InboundFrame> frames = m0FramesFromSeed(seed);
  SessionState state = m0InitialSessionState();
  final List<NormalizedViewState> steps = <NormalizedViewState>[];
  for (final InboundFrame frame in frames) {
    final (SessionState next, List<Effect> _) = reduce(state, frame);
    state = next;
    steps.add(state.viewState);
  }
  return (steps: steps, finalState: state);
}

void main() {
  test('replaying control-loss ⇒ control lost, governed actions paused, media '
      'blocked (fail-closed) — FR-016', () {
    final r = _foldSteps(_loadSeed());
    final NormalizedViewState v = r.finalState.viewState;

    expect(v.controlState, ControlState.lost);
    expect(v.governedActionsPaused, isTrue,
        reason: 'governed actions pause on control loss');
    expect(v.mediaState, 'blocked');
  });

  test('the avatar derives `blocked`, NEVER `speaking`, on control loss '
      '(authority never assumed) — FR-016', () {
    final r = _foldSteps(_loadSeed());
    final AvatarPresentationState derived =
        deriveAvatarState(r.finalState.viewState);
    expect(derived, AvatarPresentationState.blocked);
    expect(derived, isNot(AvatarPresentationState.speaking));
  });

  test('the ServiceIntakeWorkflow reflects the pause — governed writes are '
      'DISALLOWED on control loss (T063 surface)', () {
    final r = _foldSteps(_loadSeed());
    final ServiceIntakeWorkflow wf = ServiceIntakeWorkflow(r.finalState.viewState);
    expect(wf.governedActionsPaused, isTrue);
    expect(wf.governedWriteAllowed, isFalse,
        reason: 'a governed write requires POSITIVE authority — never assumed');
  });

  test('the pause is IMMEDIATE — governed writes were allowed under healthy '
      'control before loss, and disallowed at the control-loss frame', () {
    final r = _foldSteps(_loadSeed());

    // Before the control-loss frame (the trailing AVC-12 snapshot) the workflow
    // was under healthy control with media authorized — a write was allowed.
    final NormalizedViewState beforeLoss = r.steps[r.steps.length - 2];
    expect(ServiceIntakeWorkflow(beforeLoss).governedWriteAllowed, isTrue,
        reason: 'healthy control + media authorized ⇒ a governed write is '
            'allowed before the loss');

    // At the control-loss frame the pause takes effect immediately.
    final NormalizedViewState atLoss = r.steps.last;
    expect(ServiceIntakeWorkflow(atLoss).governedActionsPaused, isTrue);
    expect(ServiceIntakeWorkflow(atLoss).governedWriteAllowed, isFalse);
  });

  test('authority is NEVER RE-ASSUMED — a later non-authoritative frame does '
      'not re-enable governed writes after control loss', () {
    final r = _foldSteps(_loadSeed());

    // Feed an in-order OBSERVATION-class frame after the loss (it applies, but
    // carries no authority — the next sequence after the adopted cursor of 3).
    final (SessionState after, List<Effect> _) = reduce(
      r.finalState,
      const Avc04EventFrame(
        sequence: 4,
        eventType: 'transcript_segment',
        eventClass: 'observation',
      ),
    );
    final ServiceIntakeWorkflow wf = ServiceIntakeWorkflow(after.viewState);
    expect(wf.governedActionsPaused, isTrue,
        reason: 'a non-authoritative signal never lifts the pause');
    expect(wf.governedWriteAllowed, isFalse);
    expect(deriveAvatarState(after.viewState), AvatarPresentationState.blocked);
  });
}
