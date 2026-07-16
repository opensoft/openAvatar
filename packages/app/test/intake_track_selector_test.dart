// Curated patient-intake track + presenter overlay locking test (T2.1 — Tier A).
//
// The harness selector is a two-level control: a named "Patient intake" group
// listing the five `intake-*` seeds in a FIXED demo order (happy-path,
// ask-only-the-gap, idempotency-conflict, supersede-correction, decline-withdraw)
// that is the default presentation, and an "Advanced (all seeds)" toggle that
// reveals the remaining (non-intake) seeds — never deleting them. A presenter
// next/prev overlay reuses the existing step/play/reset/scrub controls to walk
// the current fixture.
//
// This FAILS against the current flat alphabetical dropdown (no "Patient intake"
// group, no "Advanced (all seeds)" toggle, no presenter Next/Prev overlay).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:avc_contracts/fixtures/fixtures.dart' show SeedPayload;
import 'package:avc_session/avc_session.dart';

import 'package:app/main_lab.dart';

List<InboundFrame> _seedFrames() => m0FramesFromSeed(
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

/// Scenarios in a SCRAMBLED (disk-alphabetical-like) order so the test proves the
/// intake track imposes its OWN fixed demo order, and includes non-intake seeds.
List<LabScenario> _scenarios() => <LabScenario>[
      LabScenario(id: 'control-lost-failure', frames: _seedFrames()),
      LabScenario(id: 'det-intake-ask-only-the-gap', frames: _seedFrames()),
      LabScenario(id: 'det-intake-decline-withdraw', frames: _seedFrames()),
      LabScenario(id: 'det-intake-happy-path', frames: _seedFrames()),
      LabScenario(id: 'det-intake-idempotency-conflict', frames: _seedFrames()),
      LabScenario(id: 'det-intake-supersede-correction', frames: _seedFrames()),
      LabScenario(id: 'det-media-state-listening', frames: _seedFrames()),
    ];

Future<void> _pump(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(1600, 1800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(child: MaterialApp(home: buildLabHomeForTest(_scenarios()))),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the five intake seeds form a named "Patient intake" group in a '
      'fixed demo order', (WidgetTester tester) async {
    await _pump(tester);

    expect(find.text('Patient intake'), findsOneWidget);

    const List<String> demoOrder = <String>[
      'Happy path',
      'Ask only the gap',
      'Idempotency conflict',
      'Supersede correction',
      'Decline / withdraw',
    ];
    for (final String label in demoOrder) {
      expect(find.text(label), findsOneWidget,
          reason: 'intake demo label "$label" must be present');
    }
    // Fixed top-to-bottom demo order (independent of the scrambled scenario list).
    for (int i = 0; i < demoOrder.length - 1; i++) {
      final double a = tester.getTopLeft(find.text(demoOrder[i])).dy;
      final double b = tester.getTopLeft(find.text(demoOrder[i + 1])).dy;
      expect(a < b, isTrue,
          reason: '"${demoOrder[i]}" must appear above "${demoOrder[i + 1]}"');
    }
  });

  testWidgets('non-intake seeds are hidden until the "Advanced (all seeds)" '
      'toggle is on, then remain selectable', (WidgetTester tester) async {
    await _pump(tester);

    // Non-intake seeds are NOT shown initially.
    expect(find.text('control-lost-failure'), findsNothing);
    expect(find.text('det-media-state-listening'), findsNothing);

    // Enable the advanced toggle.
    final Finder toggle =
        find.widgetWithText(SwitchListTile, 'Advanced (all seeds)');
    expect(toggle, findsOneWidget);
    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    await tester.tap(toggle);
    await tester.pumpAndSettle();

    // The advanced seed selector appears; open it and confirm the non-intake
    // seeds are selectable.
    final Finder advancedDropdown =
        find.byKey(const ValueKey<String>('advanced-seed-dropdown'));
    expect(advancedDropdown, findsOneWidget);
    await tester.ensureVisible(advancedDropdown);
    await tester.pumpAndSettle();
    await tester.tap(advancedDropdown);
    await tester.pumpAndSettle();
    expect(find.text('control-lost-failure').last, findsOneWidget);
    expect(find.text('det-media-state-listening').last, findsOneWidget);
  });

  testWidgets('the presenter next/prev overlay steps the current fixture',
      (WidgetTester tester) async {
    await _pump(tester);

    // Select the happy-path intake seed.
    await tester.tap(find.text('Happy path'));
    await tester.pumpAndSettle();

    // Presenter overlay Next advances the run cursor (reusing stepNext).
    final Finder next = find.widgetWithText(FilledButton, 'Next');
    expect(next, findsOneWidget);
    expect(find.text('Step 0 / 3'), findsOneWidget);
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(find.text('Step 1 / 3'), findsOneWidget,
        reason: 'presenter Next must step the current fixture');

    // Prev steps back.
    final Finder prev = find.widgetWithText(OutlinedButton, 'Prev');
    expect(prev, findsOneWidget);
    await tester.tap(prev);
    await tester.pumpAndSettle();
    expect(find.text('Step 0 / 3'), findsOneWidget,
        reason: 'presenter Prev must step the current fixture back');
  });
}
