// AuthorityStatusStrip tests (T046 — US2 / F1; FR-023/FR-029; data-model §8;
// contracts/shell-and-ui.md § AuthorityStatusStrip).
//
// Settled law (data-model §8 / shell-and-ui.md): the strip is ALWAYS ON and
// binds EXACTLY the FOUR authoritative runtime axes, READ-ONLY —
//   1. session lifecycle (broker-owned)
//   2. control health   (lease-derived; the pinned `control_health` enum)
//   3. media state       (trusted-adapter observation constrained by authority)
//   4. workflow projection (Hermes/workflow-authority-owned)
// The client NEVER authors the strip (standard §15 forbids the client authoring
// an authority axis); presentation mode is client-local and is NEVER an axis.
// Every status state carries a DISTINCT non-color cue (FR-029).
//
// M0 SEAM (no parallel state path): the four axes are read from a view-state
// folded through the SessionNotifier provider-override seam over vendored
// AVC-12-bearing seeds (mirrored below from `offline-acceptance.yaml` and
// `control-lost-failure.yaml`; their AVC-12 `snapshot:` blocks carry the
// authoritative axes). The strip is constructed from that read-only view-state.
//
// TDD posture (LAW — authored RED-first): the AuthorityStatusStrip and its
// per-state non-color-cue functions are T050 (`package:app/authority_status_strip.dart`)
// — that library does NOT exist yet, so THIS SUITE FAILS TO COMPILE (unresolved
// import + undefined names `AuthorityStatusStrip`, `kBoundAuthorityAxes`,
// `controlHealthCue`, `mediaStateCue`, `sessionLifecycleCue`,
// `workflowProjectionCue`, `kClosedMediaStates`). Compile-failure against the
// intended API is the by-design red for "the strip does not exist yet"; T050
// makes it green.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:avc_contracts/fixtures/fixtures.dart' show SeedPayload;
import 'package:avc_session/avc_session.dart';
import 'package:avc_adapters_fixture/avc_adapters_fixture.dart';

import 'package:app/session_notifier.dart';
// INTENDED (T050) — does not exist yet: the compile-red anchor of this suite.
import 'package:app/authority_status_strip.dart';

/// Vendored-mirroring seed. `offline-acceptance.yaml` shape: two authoritative
/// events + an AVC-12 snapshot; optional `controlHealth` mirrors
/// `control-lost-failure.yaml` (snapshot `control_health: control_lost`).
SeedPayload _seed({String? controlHealth}) => SeedPayload(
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
          if (controlHealth != null) 'control_health': controlHealth,
        },
      },
    );

NormalizedViewState _foldViaM0Seam(SeedPayload seed) {
  final ProviderContainer container = ProviderContainer(
    overrides: <Override>[
      sessionScenarioProvider.overrideWithValue(m0FramesFromSeed(seed)),
      clockProvider.overrideWithValue(VirtualClock()),
      idSourceProvider.overrideWithValue(DeterministicIdSource()),
    ],
  );
  addTearDown(container.dispose);
  container.read(sessionRunProvider.notifier).stepAll();
  return container.read(sessionRunProvider).viewState;
}

/// True when [w] is an interactive/mutating widget (a client-authoring surface).
bool _isInteractive(Widget w) =>
    w is EditableText ||
    w is ButtonStyleButton ||
    w is Slider ||
    w is Switch ||
    w is Checkbox ||
    (w is GestureDetector && w.onTap != null) ||
    (w is InkWell && w.onTap != null);

void main() {
  testWidgets(
    'the strip is ALWAYS ON — it renders under a healthy AVC-12 snapshot and '
    'under a control-lost snapshot alike (data-model §8)',
    (WidgetTester tester) async {
      for (final String? health in <String?>[null, 'control_lost']) {
        final NormalizedViewState vs = _foldViaM0Seam(_seed(controlHealth: health));
        await tester.pumpWidget(
          MaterialApp(home: AuthorityStatusStrip(viewState: vs)),
        );
        await tester.pumpAndSettle();
        expect(find.byType(AuthorityStatusStrip), findsOneWidget);
      }
    },
  );

  testWidgets(
    'binds EXACTLY the four authoritative axes — presentation mode is never an '
    'axis (data-model §8)',
    (WidgetTester tester) async {
      final NormalizedViewState vs = _foldViaM0Seam(_seed());
      await tester.pumpWidget(
        MaterialApp(home: AuthorityStatusStrip(viewState: vs)),
      );
      await tester.pumpAndSettle();

      // Exactly four axis tiles, keyed `status_axis:<axis>`.
      final Finder axisTiles = find.byWidgetPredicate(
        (Widget w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('status_axis:'),
      );
      expect(axisTiles, findsNWidgets(4));

      // The four bound axes are present…
      expect(kBoundAuthorityAxes, <String>[
        'session_lifecycle',
        'control_health',
        'media_state',
        'workflow_projection',
      ]);
      for (final String axis in kBoundAuthorityAxes) {
        expect(
          find.byKey(ValueKey<String>('status_axis:$axis')),
          findsOneWidget,
          reason: 'axis "$axis" MUST be bound',
        );
      }
      // …and presentation mode is NOT an axis.
      expect(
        find.byKey(const ValueKey<String>('status_axis:presentation_mode')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'the strip is consumed READ-ONLY and is never authored by the client — it '
    'exposes no interactive/mutating surface (data-model §8; standard §15)',
    (WidgetTester tester) async {
      final NormalizedViewState vs = _foldViaM0Seam(_seed());
      await tester.pumpWidget(
        MaterialApp(home: AuthorityStatusStrip(viewState: vs)),
      );
      await tester.pumpAndSettle();

      final Finder interactive = find.descendant(
        of: find.byType(AuthorityStatusStrip),
        matching: find.byWidgetPredicate(_isInteractive),
      );
      expect(
        interactive,
        findsNothing,
        reason: 'the read-only strip MUST carry no client-authoring control',
      );
    },
  );

  test(
    'every control-health status state carries a DISTINCT, non-empty non-color '
    'cue (FR-029)',
    () {
      final List<String> cues = <String>[
        controlHealthCue(ControlState.healthy),
        controlHealthCue(ControlState.degraded),
        controlHealthCue(ControlState.lost),
      ];
      for (final String cue in cues) {
        expect(cue, isNotEmpty);
      }
      expect(cues.toSet().length, cues.length,
          reason: 'two control-health states MUST NOT share a cue');
    },
  );

  test(
    'every one of the ten closed media.states carries a DISTINCT, non-empty '
    'non-color cue (FR-029; the FR-012 denominator)',
    () {
      // The ten closed kernel media.states (shell-and-ui.md § closed status set).
      expect(kClosedMediaStates, <String>[
        'permission',
        'capture_authorized',
        'capture_pending',
        'capture_active',
        'listening',
        'speaking',
        'control_degraded',
        'control_lost',
        'governed_action_pending',
        'retention_active',
      ]);
      final List<String> cues =
          kClosedMediaStates.map(mediaStateCue).toList(growable: false);
      for (final String cue in cues) {
        expect(cue, isNotEmpty);
      }
      expect(cues.toSet().length, cues.length,
          reason: 'two media.states MUST NOT share a cue');
    },
  );

  testWidgets(
    'the rendered control-health tile carries its non-color cue for the current '
    'state (FR-029) — driven from a control-lost AVC-12 snapshot',
    (WidgetTester tester) async {
      final NormalizedViewState vs =
          _foldViaM0Seam(_seed(controlHealth: 'control_lost'));
      // Sanity: the seam projected the lost control axis into the view-state.
      expect(vs.controlState, ControlState.lost);

      await tester.pumpWidget(
        MaterialApp(home: AuthorityStatusStrip(viewState: vs)),
      );
      await tester.pumpAndSettle();

      // The lost-state tile surfaces the non-color cue for `lost` (as text so it
      // is legible without color and to a screen reader).
      expect(
        find.descendant(
          of: find.byKey(const ValueKey<String>('status_axis:control_health')),
          matching: find.textContaining(controlHealthCue(ControlState.lost)),
        ),
        findsOneWidget,
      );
    },
  );
}
