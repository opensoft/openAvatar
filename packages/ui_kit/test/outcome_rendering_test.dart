// Denial-vs-failure-vs-cancellation render tests (T055 — US3 / F2; FR-018;
// data-model §9; contracts/shell-and-ui.md § `ui_kit`).
//
// Settled law (exact): `denied` (a governed OUTCOME, surfaced via the
// outcome/fallback slots) != `failed` (a fail-closed LOCAL safe view-state,
// rendered OUTSIDE the governed slots) != `cancelled` (a governed cancellation —
// kernel `abandoned`/`revoked` or an AVC-06 supersede voiding a still-pending
// action). All three MUST render DIFFERENTLY, each with a distinct label AND a
// distinct non-color cue. A handoff shows its scope and carries NO token.
//
// DRIVEN BY the two landed deterministic seeds (transcribed VERBATIM below,
// mirroring how the app-side replay suites consume them — `ui_kit` is a
// dependency-free Flutter package by design (its pubspec declares only
// `flutter`/`flutter_test`; no `avc_contracts`, no `yaml`), so it cannot load the
// vendored YAML at test time; the fixture-derived values are transcribed with
// their source path cited, NOT re-loaded):
//   * `governed-action-denial.yaml` (P4, landed) — the DENIAL half:
//     outcome_slot {result_kind: denial, reason: consent_missing,
//     safe_message_key: msg.consent_missing}, fallback_slot {fallback_modes:
//     [text, human_handoff]}.
//   * `control-lost-failure.yaml` (P5, landed) — the FAILURE half: a fail-closed
//     LOCAL safety transition (control_state: lost, media_state: blocked,
//     governed_commands_enabled: false) — NOT a kernel outcome.
// Both are vendored under
//   packages/avc_contracts/assets/contract-v1.8/examples/avatar-first-ui/
//   fixtures/deterministic/.
//
// TDD posture (LAW — authored RED-first): the outcome renderer is
// `package:ui_kit/outcome_view.dart` (T060) — it does not exist yet, so THIS
// SUITE FAILS TO COMPILE (unresolved import + undefined `OutcomeView`,
// `GovernedActionOutcome`, `GovernedOutcomeKind`, `HandoffScope`). T060 makes it
// green. Test-only; no production code authored here.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// INTENDED (T060) — does not exist yet: the compile-red anchor.
import 'package:ui_kit/outcome_view.dart';

// --- Fixture-derived outcome shapes (transcribed verbatim; see header) -------

/// The DENIAL (governed-action-denial.yaml, P4) — a faithful governed OUTCOME.
const GovernedActionOutcome _denied = GovernedActionOutcome(
  kind: GovernedOutcomeKind.denied,
  reason: 'consent_missing',
  fallbackModes: <String>['text', 'human_handoff'],
  safeMessageKey: 'msg.consent_missing',
);

/// The FAILURE (control-lost-failure.yaml, P5) — a fail-closed LOCAL failure,
/// NOT a kernel outcome (rendered OUTSIDE the governed outcome slots).
const GovernedActionOutcome _failed = GovernedActionOutcome(
  kind: GovernedOutcomeKind.failed,
  reason: 'control_lost',
  safeMessageKey: 'msg.control_lost',
);

/// A CANCELLATION — a governed cancellation (kernel `abandoned`/`revoked` or an
/// AVC-06 supersede voiding a still-pending action before approval).
const GovernedActionOutcome _cancelled = GovernedActionOutcome(
  kind: GovernedOutcomeKind.cancelled,
  cancellationLabel: 'withdrawn',
);

Widget _host(GovernedActionOutcome outcome) =>
    MaterialApp(home: Scaffold(body: OutcomeView(outcome: outcome)));

/// Read the concatenated text under a keyed slot (for distinctness assertions).
String _textUnder(WidgetTester tester, String key) => tester
    .widgetList<Text>(find.descendant(
      of: find.byKey(ValueKey<String>(key)),
      matching: find.byType(Text),
    ))
    .map((Text t) => t.data ?? '')
    .join('|');

void main() {
  testWidgets(
    'denied, failed and cancelled render DIFFERENTLY — distinct kind label AND '
    'distinct non-color cue (FR-018)',
    (WidgetTester tester) async {
      final Map<GovernedOutcomeKind, GovernedActionOutcome> byKind =
          <GovernedOutcomeKind, GovernedActionOutcome>{
        GovernedOutcomeKind.denied: _denied,
        GovernedOutcomeKind.failed: _failed,
        GovernedOutcomeKind.cancelled: _cancelled,
      };
      final List<String> labels = <String>[];
      final List<String> cues = <String>[];

      for (final MapEntry<GovernedOutcomeKind, GovernedActionOutcome> e
          in byKind.entries) {
        await tester.pumpWidget(_host(e.value));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey<String>('outcome_view')),
            findsOneWidget);
        labels.add(_textUnder(tester, 'outcome:kind:${e.key.name}'));
        cues.add(_textUnder(tester, 'outcome:cue:${e.key.name}'));
      }

      expect(labels.toSet().length, 3,
          reason: 'each outcome kind carries a distinct label');
      expect(cues.where((String c) => c.isNotEmpty).toSet().length, 3,
          reason: 'each outcome kind carries a distinct non-color cue');
    },
  );

  testWidgets(
    'a DENIAL renders as a governed outcome via the outcome/fallback slots '
    '(reason + fallback_modes + safe_message_key) — §9',
    (WidgetTester tester) async {
      await tester.pumpWidget(_host(_denied));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey<String>('outcome:governed_slot')),
          findsOneWidget);
      expect(find.byKey(const ValueKey<String>('outcome:failure_surface')),
          findsNothing,
          reason: 'a denial is a governed outcome, never a local-failure surface');
      expect(find.textContaining('consent_missing'), findsWidgets);
      expect(find.textContaining('text'), findsWidgets);
      expect(find.textContaining('human_handoff'), findsWidgets);
    },
  );

  testWidgets(
    'a fail-closed LOCAL FAILURE renders OUTSIDE the governed outcome slots — a '
    'labeled safe/unavailable surface, visibly distinct from a denial (FR-018b)',
    (WidgetTester tester) async {
      await tester.pumpWidget(_host(_failed));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey<String>('outcome:failure_surface')),
          findsOneWidget);
      expect(find.byKey(const ValueKey<String>('outcome:governed_slot')),
          findsNothing,
          reason: 'a local failure is NOT a governed outcome — it renders '
              'outside the outcome/fallback slots');
    },
  );

  testWidgets(
    'a CANCELLATION renders in the outcome slot with a distinct '
    'cancelled/withdrawn label + cue (FR-018c)',
    (WidgetTester tester) async {
      await tester.pumpWidget(_host(_cancelled));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey<String>('outcome:governed_slot')),
          findsOneWidget);
      expect(find.byKey(const ValueKey<String>('outcome:kind:cancelled')),
          findsOneWidget);
      expect(find.textContaining('withdrawn'), findsWidgets);
    },
  );

  testWidgets(
    'a handoff shows its SCOPE and carries NO token (§9; AVC-02 makes a terminal '
    'structurally incapable of carrying a credential)',
    (WidgetTester tester) async {
      const GovernedActionOutcome denialWithHandoff = GovernedActionOutcome(
        kind: GovernedOutcomeKind.denied,
        reason: 'consent_missing',
        fallbackModes: <String>['text', 'human_handoff'],
        safeMessageKey: 'msg.consent_missing',
        handoff: HandoffScope(
          scope: 'intake:human_review',
          fallbackModes: <String>['text', 'human_handoff'],
        ),
      );
      await tester.pumpWidget(_host(denialWithHandoff));
      await tester.pumpAndSettle();

      final Finder handoff =
          find.byKey(const ValueKey<String>('outcome:handoff_scope'));
      expect(handoff, findsOneWidget);
      expect(find.textContaining('intake:human_review'), findsWidgets,
          reason: 'the handoff surfaces its scope');

      // No token may appear anywhere in the rendered outcome.
      final Iterable<String> allText = tester
          .widgetList<Text>(find.byType(Text))
          .map((Text t) => (t.data ?? '').toLowerCase());
      for (final String needle in <String>[
        'token',
        'bearer',
        'access_token',
        'credential',
        'sdp',
      ]) {
        expect(allText.any((String s) => s.contains(needle)), isFalse,
            reason: 'a handoff carries NO token ("$needle" must not render)');
      }
    },
  );
}
