// Shell-region tests (T045 — US2 / F1; FR-023; contracts/shell-and-ui.md).
//
// F1 obligation (shell-and-ui.md § AdaptiveAvatarShell): the adaptive shell
// presents FIVE persistent regions —
//   1. avatar_stage
//   2. conversation_rail
//   3. context_panel
//   4. action_bar
//   5. handoff/settings (side-sheets)
// all persistent + reachable, seeded from `profile.surface_default` (FR-023).
//
// M0 SEAM (no parallel state path): the rendered view-state is produced by
// folding a vendored AVC-12-bearing deterministic seed through the SAME
// SessionNotifier provider-override seam the app uses (locked decision 2) —
// `sessionScenarioProvider` overridden with `m0FramesFromSeed(seed)`, the
// injected `clockProvider`/`idSourceProvider` bound to the fixture adapters
// (`VirtualClock` / `DeterministicIdSource`), then `stepAll` folds through the
// pure `reduce`. The canonical seed block below is transcribed verbatim from the
// vendored `contract-v1.8/.../deterministic/offline-acceptance.yaml` (its AVC-12
// `snapshot:` block carries `presentation_mode`, i.e. `profile.surface_default`).
//
// TDD posture (LAW — authored RED-first): the M0 `AdaptiveAvatarShell`
// (T041/US1) renders ONLY `avatar_stage` + `conversation_rail` and applies no
// presentation-mode surface. The five-region build-out is T049 and the
// surface_default seeding is T052 (US2). Until they land this suite FAILS at
// runtime:
//   * `context_panel` / `action_bar` / `handoff_settings` region keys are absent
//     (findsNothing where findsOneWidget is required);
//   * the shell surfaces no active presentation mode (the `surface_default`
//     seeding assertion finds nothing);
//   * the shell exposes no scroll/reflow path, so no region is reachable when the
//     surface is constrained.
// It compiles today (it uses only the existing shell API) — this is a runtime
// red, not a compile red.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:avc_contracts/fixtures/fixtures.dart' show SeedPayload;
import 'package:avc_session/avc_session.dart';
import 'package:avc_adapters_fixture/avc_adapters_fixture.dart';

import 'package:app/session_notifier.dart';
import 'package:app/adaptive_avatar_shell.dart';

/// The five persistent shell regions, by their stable region key (declared
/// order — shell-and-ui.md § AdaptiveAvatarShell / FR-028 focus order).
const List<String> kPersistentRegions = <String>[
  'avatar_stage',
  'conversation_rail',
  'context_panel',
  'action_bar',
  'handoff_settings',
];

/// A vendored-mirroring offline-acceptance seed. `surfaceDefault` maps to the
/// AVC-12 snapshot's `presentation_mode` (i.e. `profile.surface_default`) so a
/// non-`conversation` value proves the shell is *seeded*, not hard-coded.
SeedPayload _offlineAcceptanceSeed({String surfaceDefault = 'conversation'}) =>
    SeedPayload(
      inputs: const <String, Object?>{
        'ids': <String, Object?>{
          'session_id': 'sess-0001',
          'persona_id': 'neutral.guide',
          'persona_version': 1,
        },
      },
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
          'presentation_mode': surfaceDefault,
        },
      },
    );

/// Fold [seed] to a canonical view-state through the M0 SessionNotifier seam
/// (provider overrides + fixture adapters) — never an ad-hoc parallel path.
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

Widget _pumpableShell(NormalizedViewState viewState) =>
    MaterialApp(home: AdaptiveAvatarShell(viewState: viewState));

void main() {
  testWidgets(
    'all five persistent regions are present (FR-023)',
    (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();

      final NormalizedViewState vs = _foldViaM0Seam(_offlineAcceptanceSeed());
      await tester.pumpWidget(_pumpableShell(vs));
      await tester.pumpAndSettle();

      for (final String region in kPersistentRegions) {
        expect(
          find.byKey(ValueKey<String>(region)),
          findsOneWidget,
          reason: 'persistent region "$region" MUST be present in the shell',
        );
      }
      handle.dispose();
    },
  );

  testWidgets(
    'the shell is seeded from profile.surface_default, not hard-coded to '
    'conversation (FR-023)',
    (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();

      // A `work` surface_default rides the AVC-12 snapshot through the seam.
      final NormalizedViewState vs =
          _foldViaM0Seam(_offlineAcceptanceSeed(surfaceDefault: 'work'));
      // Sanity: the seam carried the seeded surface_default into the view-state.
      expect(vs.presentationMode, PresentationMode.work);

      await tester.pumpWidget(_pumpableShell(vs));
      await tester.pumpAndSettle();

      // The shell surfaces the seeded active presentation mode (emphasis only).
      expect(
        find.byKey(const ValueKey<String>('presentation_mode:work')),
        findsOneWidget,
        reason: 'shell MUST reflect the seeded profile.surface_default (work)',
      );
      handle.dispose();
    },
  );

  testWidgets(
    'every persistent region is reachable — the shell provides a scroll/reflow '
    'path so no region is clipped when the surface is constrained (FR-023)',
    (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();

      tester.view.physicalSize = const Size(420, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final NormalizedViewState vs = _foldViaM0Seam(_offlineAcceptanceSeed());
      await tester.pumpWidget(_pumpableShell(vs));
      await tester.pumpAndSettle();

      // Reachability requires a scroll path so every region can be brought into
      // view under a constrained surface (the reflow contract).
      expect(
        find.byType(Scrollable),
        findsWidgets,
        reason: 'shell MUST expose a scroll/reflow path so every region is '
            'reachable',
      );

      for (final String region in kPersistentRegions) {
        await tester.ensureVisible(find.byKey(ValueKey<String>(region)));
      }
      handle.dispose();
    },
  );
}
