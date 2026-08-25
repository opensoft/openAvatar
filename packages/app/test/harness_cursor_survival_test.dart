// Cursor-survival locking test (T1.3 — Tier A harness bug #2).
//
// With a failure mode active, `InjectingScenario.frames` returns
// `base.sublist(...)` — a FRESH list identity on every `_LabHomeState.build`
// (injecting_scenario.dart:62-65, main_lab.dart build). The keyed nested
// `ProviderScope` is PRESERVED across an unrelated `setState` (latency,
// viewport, pseudo-locale, reduced-motion) because its `ValueKey` is
// `scenario-<id>-<failureMode>` — unchanged by those toggles — so the SAME scope
// receives a NEW-identity override value, `SessionNotifier.build` re-runs, and
// the run cursor resets to 0 mid-demo.
//
// This suite pumps the REAL `_LabHome` (via the `buildLabHomeForTest` seam),
// arms `dropFirst`, advances past frame zero, then flips an UNRELATED toggle and
// asserts the cursor is preserved. It FAILS today (the cursor resets) and goes
// green once `_LabHomeState` memoizes the decorated frames by
// `(scenario, failureMode)` (T1.4). It arms only because T1.2's `dependencies:`
// fix makes the nested run live in the first place.

// VM-ONLY (change harden-patient-intake-demo-release, design D5): this library
// imports `package:app/main_lab.dart`, which imports `dart:io`, which does not
// exist on the browser platforms. `@TestOn('vm')` is evaluated BEFORE a suite
// is compiled — unlike a tag filter such as `-x golden`, which is applied only
// AFTER — so the web leg SKIPS this library instead of failing to compile it.
// Inert on the Linux and Windows VM legs, which run it exactly as they did
// before.
@TestOn('vm')
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:avc_contracts/fixtures/fixtures.dart' show SeedPayload;
import 'package:avc_session/avc_session.dart';

import 'package:app/main_lab.dart';

/// A three-frame in-memory seed (2 events + 1 snapshot) folded through the SAME
/// mapping the gates use. Under `dropFirst` this leaves TWO frames, so the run
/// can advance to cursor 1 (past frame zero).
List<InboundFrame> _threeFrameSeed() => m0FramesFromSeed(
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

void main() {
  testWidgets(
    'cursor survives an unrelated toggle under an active failure mode',
    (WidgetTester tester) async {
      // A tall surface so the full harness control panel is laid out and every
      // control is reachable (the panel is a SingleChildScrollView).
      await tester.binding.setSurfaceSize(const Size(1400, 1800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final List<LabScenario> scenarios = <LabScenario>[
        LabScenario(id: 'cursor-survival-seed', frames: _threeFrameSeed()),
      ];

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: buildLabHomeForTest(scenarios),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Arm the failure mode (drop-first): open the failure dropdown, pick it.
      await tester.tap(find.text('Failure: none'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Failure: drop first frame (gap)').last);
      await tester.pumpAndSettle();

      // dropFirst leaves 2 frames. Advance past frame zero.
      expect(find.text('Step 0 / 2'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Step'));
      await tester.pumpAndSettle();
      expect(find.text('Step 1 / 2'), findsOneWidget,
          reason: 'the run must advance past frame zero before the toggle');

      // Flip an UNRELATED control (reduced motion) — does not change the
      // scenario id or the failure mode, so the scope ValueKey is unchanged.
      final Finder reducedMotion =
          find.widgetWithText(SwitchListTile, 'Reduced motion');
      await tester.ensureVisible(reducedMotion);
      await tester.pumpAndSettle();
      await tester.tap(reducedMotion);
      await tester.pumpAndSettle();

      // The cursor MUST be preserved (today it resets to 0 because a new-identity
      // decorated list re-runs SessionNotifier.build).
      expect(find.text('Step 1 / 2'), findsOneWidget,
          reason: 'an unrelated rebuild must not reset the run cursor');
    },
  );
}
