// Intake-axis PRODUCTION-SHELL render test (Tier B; change
// enable-avatar-patient-intake-demo, spec R5 / R3).
//
// The fold-level conformance check (`intake_view_state_conformance*.dart`, task
// 3.1) proves the reducer PROJECTS the intake axes, and `adaptive_shell_test.dart`
// proves the five regions render for the NON-intake offline-acceptance seed. But
// no test drove the production shell's intake-AXIS rendering path — the keyed
// `outcome_slot` / `command_results` surfaces in `_ActionBar` and the `ui_kit`
// `EffectBoundConfirmation` mount on `pendingConfirmation` (adaptive_avatar_shell
// `_ActionBar`, spec R5). Those surfaces render ONLY when their axis is populated,
// and every populated-axis view-state comes from an intake seed, so the mount /
// render was verifiable only by code inspection — analyze passes but the widget
// is never executed under test.
//
// This test closes that gap: it folds the REAL intake seeds through the SAME M0
// SessionNotifier provider-override seam the app uses (locked decision 2) — never
// a hand-built view-state — and pumps the production `AdaptiveAvatarShell`,
// asserting the intake surfaces actually RENDER without error:
//   * `intake-supersede-correction` → the keyed `outcome_slot` surface renders
//     AND a `ui_kit` `EffectBoundConfirmation` is mounted on the pending v2
//     (spec R5 "the ui_kit effect-bound confirmation widget is mounted on it");
//   * `intake-idempotency-conflict` → the keyed `command_results` ledger renders
//     its three no-double-apply entries (`command_result:0..2`).
// It also asserts the non-intake offline-acceptance seed mounts NONE of these
// surfaces — the axes stay closed/empty, so the released goldens are unaffected.

// VM-ONLY (change harden-patient-intake-demo-release, design D5): this library
// imports `dart:io`, which does not exist on the browser platforms.
// `@TestOn('vm')` is evaluated BEFORE a suite is compiled — unlike a tag filter
// such as `-x golden`, which is applied only AFTER — so the web leg SKIPS this
// library instead of failing to compile it. Inert on the Linux and Windows VM
// legs, which run it exactly as they did before.
@TestOn('vm')
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yaml/yaml.dart';

import 'package:avc_contracts/fixtures/fixtures.dart'
    show FixtureLoader, FixturePayload, FixtureRecord, SeedPayload;
import 'package:avc_session/avc_session.dart';
import 'package:avc_adapters_fixture/avc_adapters_fixture.dart';
import 'package:ui_kit/effect_bound_confirmation.dart'
    show EffectBoundConfirmation;

import 'package:app/session_notifier.dart';
import 'package:app/adaptive_avatar_shell.dart';

/// Vendored deterministic-seeds dir, resolved across the invocation working
/// directories `flutter test` / `melos exec` use (CWD = packages/app or the
/// package root).
const String _deterministicRelPath =
    'assets/contract-v1.8/examples/avatar-first-ui/fixtures/deterministic';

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

/// Load an intake seed's [SeedPayload] through the REAL fixture loader.
SeedPayload _loadSeed(String dir, String name) {
  final Object? doc = loadYaml(File('$dir/$name').readAsStringSync());
  final FixtureRecord record = const FixtureLoader().loadUiExampleFixture(doc);
  final FixturePayload payload = record.payload;
  if (payload is! SeedPayload) {
    throw StateError('$name is not a deterministic seed');
  }
  return payload;
}

/// Fold [seed] to a canonical view-state through the M0 SessionNotifier seam
/// (provider overrides + fixture adapters) — the SAME seam the app drives.
NormalizedViewState _foldViaM0Seam(WidgetTester tester, SeedPayload seed) {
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

/// A vendored-mirroring non-intake seed (no intake axis populated) — the folded
/// state must mount NONE of the intake surfaces.
SeedPayload _offlineAcceptanceSeed() => SeedPayload(
      inputs: const <String, Object?>{
        'ids': <String, Object?>{
          'session_id': 'sess-0001',
          'persona_id': 'neutral.guide',
          'persona_version': 1,
        },
      },
      canonical: const <String, Object?>{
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
    );

void main() {
  final String dir = _resolveDir();

  testWidgets(
    'intake-supersede-correction renders the outcome_slot surface and mounts '
    'the ui_kit EffectBoundConfirmation on the pending v2 (spec R5)',
    (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();

      final NormalizedViewState vs =
          _foldViaM0Seam(tester, _loadSeed(dir, 'intake-supersede-correction.yaml'));
      // The fold populated the axes the shell path renders (guards the seam).
      expect(vs.outcomeSlot, isNotNull,
          reason: 'supersede fold MUST carry an outcome_slot to render');
      expect(vs.pendingConfirmation, isNotNull,
          reason: 'supersede fold MUST carry the pending v2 confirmation');

      await tester.pumpWidget(_pumpableShell(vs));
      await tester.pumpAndSettle();

      // The keyed terminal outcome-slot surface renders.
      expect(
        find.byKey(const ValueKey<String>('outcome_slot')),
        findsOneWidget,
        reason: 'the _ActionBar outcome_slot surface MUST render when populated',
      );
      // The ui_kit effect-bound confirmation widget is MOUNTED on the pending v2
      // (spec R5: "the ui_kit effect-bound confirmation widget is mounted on it").
      expect(
        find.byType(EffectBoundConfirmation),
        findsOneWidget,
        reason: 'the EffectBoundConfirmation MUST be mounted on pendingConfirmation',
      );
      handle.dispose();
    },
  );

  testWidgets(
    'PR #18 F4 — dismissing the effect-bound confirmation returns focus to the '
    'mounted invoking region (the action-bar surface)',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 2400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final SemanticsHandle handle = tester.ensureSemantics();

      final NormalizedViewState vs = _foldViaM0Seam(
          tester, _loadSeed(dir, 'intake-supersede-correction.yaml'));
      expect(vs.pendingConfirmation, isNotNull,
          reason: 'supersede fold MUST carry the pending v2 confirmation');

      await tester.pumpWidget(_pumpableShell(vs));
      await tester.pumpAndSettle();

      // The modal is mounted (its cancel control is present).
      final Finder cancel =
          find.byKey(const ValueKey<String>('confirmation:cancel'));
      expect(cancel, findsOneWidget);

      // Dismiss to CANCEL — the modal a11y contract RETURNS focus to the invoking
      // control/region on close.
      await tester.ensureVisible(cancel);
      await tester.pumpAndSettle();
      await tester.tap(cancel);
      await tester.pumpAndSettle();

      // Focus must land on the MOUNTED invoking region (the action-bar surface the
      // return-focus node is attached to). RED today: the node is constructed but
      // never attached to any Focus widget, so `requestFocus()` is a no-op and the
      // primary focus never becomes the return-focus node.
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'confirmation_return_focus',
        reason: 'dismissal must return primary focus to the mounted invoking region',
      );
      handle.dispose();
    },
  );

  testWidgets(
    'intake-idempotency-conflict renders the command_results no-double-apply '
    'ledger with its three entries (spec R5)',
    (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();

      final NormalizedViewState vs =
          _foldViaM0Seam(tester, _loadSeed(dir, 'intake-idempotency-conflict.yaml'));
      expect(vs.commandResults, hasLength(3),
          reason: 'idempotency fold MUST carry the three ledger entries');

      await tester.pumpWidget(_pumpableShell(vs));
      await tester.pumpAndSettle();

      // The keyed command-results ledger surface renders.
      expect(
        find.byKey(const ValueKey<String>('command_results')),
        findsOneWidget,
        reason: 'the _ActionBar command_results surface MUST render when populated',
      );
      // Each of the three ledger entries renders as a keyed row.
      for (int i = 0; i < 3; i++) {
        expect(
          find.byKey(ValueKey<String>('command_result:$i')),
          findsOneWidget,
          reason: 'command_result:$i MUST render',
        );
      }
      handle.dispose();
    },
  );

  testWidgets(
    'a non-intake seed mounts none of the intake surfaces (released goldens '
    'unaffected)',
    (WidgetTester tester) async {
      final NormalizedViewState vs =
          _foldViaM0Seam(tester, _offlineAcceptanceSeed());

      await tester.pumpWidget(_pumpableShell(vs));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey<String>('outcome_slot')), findsNothing);
      expect(find.byKey(const ValueKey<String>('command_results')), findsNothing);
      expect(find.byType(EffectBoundConfirmation), findsNothing);
      expect(
        find.byKey(const ValueKey<String>('workflow:asked_slots')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('workflow:filled_slots')),
        findsNothing,
      );
    },
  );
}
