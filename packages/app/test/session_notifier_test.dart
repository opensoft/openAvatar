// SessionNotifier — thin-Notifier-over-pure-core tests (T039 — US1 / M0; locked
// decision 2).
//
// Proves the thin Riverpod Notifier folds an ordered scenario through the pure
// `reduce` SYNCHRONOUSLY and that PROVIDER OVERRIDES ARE THE SEAM: the scenario
// (fixture-replay) and the injected Clock/IdSource are supplied purely by
// `ProviderScope`/`ProviderContainer` overrides — no reducer or UI change. The
// M0 offline-acceptance scenario stops at `capture_authorized` and emits NO
// speaking event, so the derived avatar baseline is `listening` (settled law).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:avc_contracts/fixtures/fixtures.dart' show SeedPayload;
import 'package:avc_session/avc_session.dart';
import 'package:avc_adapters_fixture/avc_adapters_fixture.dart';

import 'package:app/session_notifier.dart';

/// The M0 offline-acceptance canonical inputs, folded through the SAME mapping
/// the gates use (`m0FramesFromSeed`) — built in-memory so the test needs no
/// file IO.
List<InboundFrame> _offlineAcceptanceFrames() => m0FramesFromSeed(
      SeedPayload(
        inputs: const <String, Object?>{},
        canonical: <String, Object?>{
          'events': <Object?>[
            <String, Object?>{
              'event_type': 'session_started',
              'authority': 'authoritative',
            },
            <String, Object?>{
              'event_type': 'media_authorized',
              'authority': 'authoritative',
            },
          ],
          'snapshot': <String, Object?>{
            'state_revision': 1,
            'presentation_mode': 'conversation',
          },
        },
      ),
    );

ProviderContainer _container(List<InboundFrame> frames) {
  final ProviderContainer container = ProviderContainer(
    overrides: <Override>[
      // THE fixture-replay seam.
      sessionScenarioProvider.overrideWithValue(frames),
      // THE injected-clock+id seam (deterministic bindings).
      clockProvider.overrideWithValue(VirtualClock()),
      idSourceProvider.overrideWithValue(DeterministicIdSource()),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('initial build is the listening baseline with the injected seams bound',
      () {
    final ProviderContainer c = _container(_offlineAcceptanceFrames());

    final SessionRun run = c.read(sessionRunProvider);
    expect(run.cursor, 0);
    expect(run.total, 3); // 2 events + 1 snapshot
    expect(run.hasNext, isTrue);
    // Baseline (initial context) derives the listening avatar, never speaking.
    expect(c.read(avatarPresentationProvider), AvatarPresentationState.listening);

    // The injected seams are the deterministic fixture bindings (override seam).
    final SessionNotifier notifier = c.read(sessionRunProvider.notifier);
    expect(notifier.clock, isA<VirtualClock>());
    expect(notifier.idSource, isA<DeterministicIdSource>());
  });

  test('stepNext folds one ordered frame at a time to the capture_authorized '
      'listening baseline', () {
    final ProviderContainer c = _container(_offlineAcceptanceFrames());
    final SessionNotifier notifier = c.read(sessionRunProvider.notifier);

    notifier.stepNext(); // session_started
    expect(c.read(sessionRunProvider).cursor, 1);
    expect(c.read(sessionRunProvider).viewState.sessionLifecycle,
        'session_started');

    notifier.stepNext(); // media_authorized (healthy control opens the barrier)
    expect(c.read(sessionRunProvider).viewState.mediaState, 'capture_authorized');

    notifier.stepNext(); // snapshot fixes the barrier
    final SessionRun run = c.read(sessionRunProvider);
    expect(run.isComplete, isTrue);
    expect(run.viewState.controlState, ControlState.healthy);
    expect(run.viewState.stateRevision, 1);
    // The seed stops at capture_authorized — the derived avatar stays listening.
    expect(c.read(avatarPresentationProvider), AvatarPresentationState.listening);
  });

  test('stepAll is deterministic — two independent folds are byte-identical',
      () {
    final ProviderContainer a = _container(_offlineAcceptanceFrames());
    final ProviderContainer b = _container(_offlineAcceptanceFrames());

    a.read(sessionRunProvider.notifier).stepAll();
    b.read(sessionRunProvider.notifier).stepAll();

    expect(
      a.read(sessionRunProvider).viewState.toCanonical(),
      b.read(sessionRunProvider).viewState.toCanonical(),
    );
  });

  test('reset returns the run to the initial listening baseline', () {
    final ProviderContainer c = _container(_offlineAcceptanceFrames());
    final SessionNotifier notifier = c.read(sessionRunProvider.notifier);

    notifier.stepAll();
    expect(c.read(sessionRunProvider).isComplete, isTrue);

    notifier.reset();
    final SessionRun run = c.read(sessionRunProvider);
    expect(run.cursor, 0);
    expect(run.lastEffects, isEmpty);
    expect(c.read(avatarPresentationProvider), AvatarPresentationState.listening);
  });

  // T1.1 — the NESTED-scope locking test (the "Step 0 / 0" bug). The harness
  // mounts the production shell inside a keyed CHILD ProviderScope that overrides
  // `sessionScenarioProvider` (main_lab.dart:197-204). In Riverpod 2.6.1 a
  // provider observes a nested override only if it declares `dependencies` on the
  // overridden provider, so it re-creates inside the child scope. Without the
  // `dependencies:` declarations `sessionRunProvider` roots in the PARENT scope,
  // reads the DEFAULT empty scenario, and reports `total: 0`. The existing
  // flat-container tests above never exercise re-scoping (they override on a flat
  // container), so this is the locking test that fails today.
  test('a nested scenario override yields a non-empty run (re-scoped)', () {
    final List<InboundFrame> frames = _offlineAcceptanceFrames();

    // A root container carrying the injected clock/id seams and the DEFAULT
    // (empty) scenario — modelling the harness top-level ProviderScope.
    final ProviderContainer root = ProviderContainer(
      overrides: <Override>[
        clockProvider.overrideWithValue(VirtualClock()),
        idSourceProvider.overrideWithValue(DeterministicIdSource()),
      ],
    );
    addTearDown(root.dispose);

    // The nested keyed demo scope: it overrides ONLY the fixture-replay seam,
    // exactly as `_LabHomeState.build` does.
    final ProviderContainer child = ProviderContainer(
      parent: root,
      overrides: <Override>[
        sessionScenarioProvider.overrideWithValue(frames),
      ],
    );
    addTearDown(child.dispose);

    // The run must re-scope into the child and observe the override — not resolve
    // the parent's empty default to `total: 0`.
    expect(child.read(sessionRunProvider).total, frames.length);

    // And the derived avatar presentation must derive from THAT overridden run,
    // not from a parent-rooted empty run.
    final SessionNotifier notifier = child.read(sessionRunProvider.notifier);
    notifier.stepAll();
    expect(
      child.read(avatarPresentationProvider),
      deriveAvatarState(child.read(sessionRunProvider).viewState),
    );
    expect(child.read(sessionRunProvider).cursor, frames.length);
  });

  // PR #18 F1 — the INCOMPLETE-DEPENDENCIES locking test. `sessionRunProvider`
  // declared `dependencies: [sessionScenarioProvider]` only, but `build()` also
  // watches `clockProvider`, `idSourceProvider`, and `sessionInitialStateProvider`.
  // A nested scope overriding one of those OTHER seams WITHOUT also overriding the
  // scenario leaves the notifier rooted in the parent scope, silently reading the
  // parent/default seam. This exercises a child scope overriding ONLY
  // `sessionInitialStateProvider` (a DISTINCT initial state): the run must reflect
  // the child-scoped initial state, not the parent default. RED until every watched
  // overridable seam is declared in `dependencies`.
  test('a nested override of ONLY sessionInitialStateProvider re-scopes the run '
      'to that initial state', () {
    // A distinct child initial state — a marker workflow projection the parent
    // default (`m0InitialSessionState`, `workflow_projection: intake`) never has.
    final SessionState childInitial = SessionState.initial().copyWith(
      viewState: SessionState.initial()
          .viewState
          .copyWith(workflowProjection: 'child-scope-marker'),
    );

    // The root carries the scenario + injected seams and the DEFAULT initial state.
    final ProviderContainer root = ProviderContainer(
      overrides: <Override>[
        sessionScenarioProvider.overrideWithValue(_offlineAcceptanceFrames()),
        clockProvider.overrideWithValue(VirtualClock()),
        idSourceProvider.overrideWithValue(DeterministicIdSource()),
      ],
    );
    addTearDown(root.dispose);

    // The nested demo scope overrides ONLY the initial-state seam (NOT the
    // scenario) — exactly the pattern a harness scope overriding a single seam
    // would use.
    final ProviderContainer child = ProviderContainer(
      parent: root,
      overrides: <Override>[
        sessionInitialStateProvider.overrideWithValue(childInitial),
      ],
    );
    addTearDown(child.dispose);

    // The run must re-create in the child and read the child-scoped initial state,
    // not the parent's default `m0InitialSessionState`.
    expect(
      child.read(sessionRunProvider).session.viewState.workflowProjection,
      'child-scope-marker',
      reason: 'the notifier must observe the nested initial-state override',
    );
  });
}
