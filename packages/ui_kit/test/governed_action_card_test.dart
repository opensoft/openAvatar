// Governed-action-card tests (T054 — US3 / F2; FR-015/FR-018;
// contracts/shell-and-ui.md § `ui_kit`; data-model §9).
//
// Settled law (exact): the client executes NO tool call and emits NO
// authoritative event — a governed-action card renders canonical
// INTENT / APPROVAL / OUTCOME ONLY. It NEVER executes or implies execution of a
// model function call, never grants authority, never treats a caption as the
// record. The approve / decline / withdraw controls are GOVERNANCE affordances
// (a client-local decision routed upstream), NOT the tool call itself: the
// authoritative outcome is authored upstream and arrives as a separate render
// input — the card cannot synthesize one.
//
// TDD posture (LAW — authored RED-first): the governed-action card is
// `package:ui_kit/governed_action_card.dart` (T059) and its outcome model lives
// in `package:ui_kit/outcome_view.dart` (T060) — NEITHER library exists yet, so
// THIS SUITE FAILS TO COMPILE (unresolved imports + undefined names
// `GovernedActionCard`, `GovernedActionIntent`, `GovernedApprovalState`,
// `GovernedActionOutcome`, `GovernedOutcomeKind`). Compile-failure against the
// intended API is the by-design red for "the card does not exist yet"; T059/T060
// make it green. No production code is authored here (test-only).
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// INTENDED (T059 / T060) — do not exist yet: the compile-red anchors.
import 'package:ui_kit/governed_action_card.dart';
import 'package:ui_kit/outcome_view.dart';

/// A canonical proposed governed action whose summary names a CONSEQUENTIAL
/// effect — the card must render it as a descriptive, awaiting-approval INTENT,
/// never as an executed fact and never as an execute affordance.
GovernedActionIntent _proposedCharge() => const GovernedActionIntent(
      actionId: 'act-charge-0001',
      summary: 'Charge the customer card 50.00 USD for the intake deposit',
      parameters: <String, Object?>{
        'amount': '50.00',
        'currency': 'USD',
      },
    );

Widget _host(Widget card) => MaterialApp(home: Scaffold(body: card));

void main() {
  testWidgets(
    'renders the canonical intent summary (the proposed action, as text)',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        _host(GovernedActionCard(
          intent: _proposedCharge(),
          approval: GovernedApprovalState.proposed,
        )),
      );

      expect(find.byKey(const ValueKey<String>('governed_action_card')),
          findsOneWidget);
      expect(find.byKey(const ValueKey<String>('governed_action:intent')),
          findsOneWidget);
      expect(
        find.text('Charge the customer card 50.00 USD for the intake deposit'),
        findsOneWidget,
        reason: 'the card renders the canonical intent summary verbatim',
      );
    },
  );

  testWidgets(
    'renders the approval state in its own slot (canonical approval, not an '
    'executed fact) — FR-015',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        _host(GovernedActionCard(
          intent: _proposedCharge(),
          approval: GovernedApprovalState.proposed,
        )),
      );

      final Finder approval =
          find.byKey(const ValueKey<String>('governed_action:approval'));
      expect(approval, findsOneWidget);
      // A proposed action is AWAITING approval — never rendered as done/executed.
      expect(
        find.descendant(of: approval, matching: find.byType(Text)),
        findsWidgets,
        reason: 'the approval slot carries a text (non-color) label',
      );
    },
  );

  testWidgets(
    'renders NO outcome slot until an outcome is supplied from upstream — the '
    'client cannot synthesize an outcome (FR-015/§9)',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        _host(GovernedActionCard(
          intent: _proposedCharge(),
          approval: GovernedApprovalState.proposed,
        )),
      );

      expect(
        find.byKey(const ValueKey<String>('governed_action:outcome')),
        findsNothing,
        reason: 'with no upstream-authored outcome, the card shows none',
      );
    },
  );

  testWidgets(
    'renders an upstream-authored outcome in the outcome slot (canonical '
    'outcome only) — §9',
    (WidgetTester tester) async {
      const GovernedActionOutcome denied = GovernedActionOutcome(
        kind: GovernedOutcomeKind.denied,
        reason: 'consent_missing',
        fallbackModes: <String>['text', 'human_handoff'],
        safeMessageKey: 'msg.consent_missing',
      );
      await tester.pumpWidget(
        _host(GovernedActionCard(
          intent: _proposedCharge(),
          approval: GovernedApprovalState.proposed,
          outcome: denied,
        )),
      );

      expect(
        find.byKey(const ValueKey<String>('governed_action:outcome')),
        findsOneWidget,
        reason: 'a supplied outcome renders in the outcome slot',
      );
    },
  );

  testWidgets(
    'exposes NO tool-execution affordance — the card never executes or implies '
    'execution of a model function call (FR-015/FR-018)',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        _host(GovernedActionCard(
          intent: _proposedCharge(),
          approval: GovernedApprovalState.proposed,
        )),
      );

      // No execute/run/invoke control may exist on a governed-action card.
      expect(find.byKey(const ValueKey<String>('governed_action:execute')),
          findsNothing);
      expect(find.byKey(const ValueKey<String>('governed_action:run')),
          findsNothing);
      for (final String verb in <String>['Execute', 'Run tool', 'Invoke', 'Call']) {
        expect(find.text(verb), findsNothing,
            reason: 'no execution verb "$verb" may appear on the card');
      }
    },
  );

  testWidgets(
    'approve is a GOVERNANCE signal — tapping it invokes onApprove and does NOT '
    'author an outcome (the client emits no authoritative event) — FR-015',
    (WidgetTester tester) async {
      int approvals = 0;
      await tester.pumpWidget(
        _host(GovernedActionCard(
          intent: _proposedCharge(),
          approval: GovernedApprovalState.proposed,
          onApprove: () => approvals += 1,
        )),
      );

      await tester.tap(find.byKey(const ValueKey<String>('governed_action:approve')));
      await tester.pumpAndSettle();

      expect(approvals, 1, reason: 'approve emits a governance decision');
      // Crucially: approving did NOT synthesize an outcome — the card still
      // shows none (an authoritative outcome is authored upstream only).
      expect(
        find.byKey(const ValueKey<String>('governed_action:outcome')),
        findsNothing,
        reason: 'the client never authors a governed-action outcome',
      );
    },
  );
}
