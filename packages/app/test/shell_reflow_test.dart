// Shell reflow / zoom + persona-continuity tests (T048 — US2 / F1;
// FR-023/FR-026; contracts/shell-and-ui.md § AdaptiveAvatarShell).
//
// F1 obligations:
//   * responsive COMPACT → KIOSK; every region reachable at each size;
//   * `textScaler`-aware and REFLOWS AT 400% zoom without loss of authoritative
//     status (FR-023);
//   * persona identity remains CONTINUOUS across the rendered surfaces for the
//     session (FR-026).
//
// M0 SEAM (no parallel state path): the rendered view-state is folded through the
// SessionNotifier provider-override seam over a vendored AVC-12-bearing seed; the
// persona identity is taken from the same seed's `inputs.ids`
// (`persona_id: neutral.guide`, `persona_version: 1` — the vendored
// `offline-acceptance.yaml` persona), not invented.
//
// TDD posture (LAW — authored RED-first): the reflow/`textScaler`/400%-zoom
// build-out + persona continuity are T052 and the status strip is T050 — the
// intended `SessionPersona` type + `AdaptiveAvatarShell.persona` param + the
// `package:app/authority_status_strip.dart` library DO NOT EXIST yet, so THIS
// SUITE FAILS TO COMPILE (undefined `SessionPersona`, no `persona:` parameter on
// `AdaptiveAvatarShell`, unresolved import + undefined `AuthorityStatusStrip` /
// `kBoundAuthorityAxes`). Compile-failure against the intended API is the
// by-design red for "reflow + persona continuity do not exist yet"; T050+T052
// make it green.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:avc_contracts/fixtures/fixtures.dart' show SeedPayload;
import 'package:avc_session/avc_session.dart';
import 'package:avc_adapters_fixture/avc_adapters_fixture.dart';

import 'package:app/session_notifier.dart';
import 'package:app/adaptive_avatar_shell.dart';
// INTENDED (T050) — does not exist yet: a compile-red anchor.
import 'package:app/authority_status_strip.dart';

const List<String> _regions = <String>[
  'avatar_stage',
  'conversation_rail',
  'context_panel',
  'action_bar',
  'handoff_settings',
];

// The vendored persona (offline-acceptance.yaml § inputs.ids) — INTENDED
// `SessionPersona` (T052).
const SessionPersona _persona = SessionPersona(
  id: 'neutral.guide',
  version: 1,
  displayName: 'Neutral Guide',
);

SeedPayload _seed() => SeedPayload(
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
          'presentation_mode': 'conversation',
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

Widget _shell(NormalizedViewState vs, {double textScale = 1.0}) => MaterialApp(
      home: Builder(
        builder: (BuildContext context) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: AdaptiveAvatarShell(viewState: vs, persona: _persona),
        ),
      ),
    );

/// Assert the always-on authoritative status is intact and every region is
/// reachable (scrollable into view) with no overflow.
Future<void> _assertReachableWithStatus(WidgetTester tester) async {
  // No loss of authoritative status.
  expect(find.byType(AuthorityStatusStrip), findsOneWidget);
  for (final String axis in kBoundAuthorityAxes) {
    expect(find.byKey(ValueKey<String>('status_axis:$axis')), findsOneWidget,
        reason: 'axis "$axis" MUST remain visible after reflow');
  }
  // Every region reachable.
  for (final String region in _regions) {
    await tester.ensureVisible(find.byKey(ValueKey<String>(region)));
  }
  // No truncation/clipping/overlap manifests as a layout overflow exception.
  expect(tester.takeException(), isNull);
}

void main() {
  testWidgets(
    'reflows compact → kiosk with every region reachable and no loss of '
    'authoritative status (FR-023)',
    (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.devicePixelRatio = 1.0;

      final NormalizedViewState vs = _foldViaM0Seam(_seed());

      // Compact.
      tester.view.physicalSize = const Size(360, 640);
      await tester.pumpWidget(_shell(vs));
      await tester.pumpAndSettle();
      await _assertReachableWithStatus(tester);

      // Kiosk.
      tester.view.physicalSize = const Size(1920, 1080);
      await tester.pumpWidget(_shell(vs));
      await tester.pumpAndSettle();
      await _assertReachableWithStatus(tester);
      handle.dispose();
    },
  );

  testWidgets(
    'reflows at 400% zoom (textScaler-aware) with every region reachable and no '
    'loss of authoritative status (FR-023)',
    (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(800, 600);

      final NormalizedViewState vs = _foldViaM0Seam(_seed());
      await tester.pumpWidget(_shell(vs, textScale: 4.0));
      await tester.pumpAndSettle();

      await _assertReachableWithStatus(tester);
      handle.dispose();
    },
  );

  testWidgets(
    'persona identity is CONTINUOUS across compact, kiosk, and 400% zoom '
    '(FR-026)',
    (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.devicePixelRatio = 1.0;

      final NormalizedViewState vs = _foldViaM0Seam(_seed());
      final Finder personaSurface =
          find.byKey(const ValueKey<String>('persona:neutral.guide'));

      // Compact.
      tester.view.physicalSize = const Size(360, 640);
      await tester.pumpWidget(_shell(vs));
      await tester.pumpAndSettle();
      expect(personaSurface, findsOneWidget);

      // Kiosk — same persona identity, uninterrupted.
      tester.view.physicalSize = const Size(1920, 1080);
      await tester.pumpWidget(_shell(vs));
      await tester.pumpAndSettle();
      expect(personaSurface, findsOneWidget);

      // 400% zoom — same persona identity, uninterrupted.
      tester.view.physicalSize = const Size(800, 600);
      await tester.pumpWidget(_shell(vs, textScale: 4.0));
      await tester.pumpAndSettle();
      expect(personaSurface, findsOneWidget);
      handle.dispose();
    },
  );
}
