// F2 goldens (T064 — US3 / F2; gate iv, Linux; contracts/ci-gates.md gate iv;
// contracts/shell-and-ui.md § `ui_kit`; data-model §9).
//
// The F2 goldens lock the governed-interaction rendering: DENIAL vs FAILURE vs
// CANCELLATION each render DIFFERENTLY (distinct label + distinct non-color cue;
// a handoff shows its scope, carries no token), plus a PENDING-CONFIRMATION
// surface (the effect-bound confirmation that binds a caption-only consequential
// value to its exact effect). Pixel goldens are frame-exact and Linux-AUTHORITATIVE
// only (locked decision 5): every color/metric is fixed and no widget owns a
// clock, so any flake is a determinism bug — never a widened tolerance. The
// bundled pinned font is loaded by the package's `flutter_test_config.dart` (T044)
// so text is frame-exact.
//
// Skip guard (this file): non-Linux host → `skip` (goldens are Linux-only). On
// THIS Linux bench the goldens run for real and the baselines are generated here.
//
// `ui_kit` is a workspace sibling resolved via the shared pub workspace (not a
// declared `app` dependency — the app wires it at T100/Polish); the goldens
// borrow its cards straight through that workspace resolution — hence the
// single-line ignore below. Test-only borrow.
//
// ignore_for_file: depend_on_referenced_packages

@Tags(<String>['golden'])
// VM-ONLY (change harden-patient-intake-demo-release, design D5): this library
// imports `dart:io`, which does not exist on the browser platforms.
// `@TestOn('vm')` is evaluated BEFORE a suite is compiled — unlike a tag filter
// such as `-x golden`, which is applied only AFTER — so the web leg SKIPS this
// library instead of failing to compile it. Inert on the Linux and Windows VM
// legs, which run it exactly as they did before.
@TestOn('vm')
library;

import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ui_kit/effect_bound_confirmation.dart';
import 'package:ui_kit/governed_action_card.dart';
import 'package:ui_kit/outcome_view.dart';

/// The canonical proposed intake charge — a consequential effect rendered as
/// descriptive INTENT, never an executed fact.
const GovernedActionIntent _chargeIntent = GovernedActionIntent(
  actionId: 'act-charge-0001',
  summary: 'Charge the customer card 50.00 USD for the intake deposit',
  parameters: <String, Object?>{'amount': '50.00', 'currency': 'USD'},
);

/// The DENIAL (governed-action-denial.yaml, P4) — a faithful governed outcome
/// via the outcome/fallback slots, plus a handoff that shows scope, carries no
/// token.
const GovernedActionOutcome _denied = GovernedActionOutcome(
  kind: GovernedOutcomeKind.denied,
  reason: 'consent_missing',
  fallbackModes: <String>['text', 'human_handoff'],
  safeMessageKey: 'msg.consent_missing',
  handoff: HandoffScope(
    scope: 'intake:human_review',
    fallbackModes: <String>['text', 'human_handoff'],
  ),
);

/// The FAILURE (control-lost-failure.yaml, P5) — a fail-closed LOCAL failure
/// rendered OUTSIDE the governed outcome slots.
const GovernedActionOutcome _failed = GovernedActionOutcome(
  kind: GovernedOutcomeKind.failed,
  reason: 'control_lost',
  safeMessageKey: 'msg.control_lost',
);

/// A CANCELLATION — a governed cancellation rendered in the outcome slot with a
/// distinct cancelled/withdrawn label + cue.
const GovernedActionOutcome _cancelled = GovernedActionOutcome(
  kind: GovernedOutcomeKind.cancelled,
  cancellationLabel: 'withdrawn',
);

/// A consequential value seen only in caption text (the spoken "fifty dollars")
/// — the confirmation binds the STRUCTURED value to the exact effect.
const ConfirmationEffect _depositConfirmation = ConfirmationEffect(
  effectId: 'act-book-0007',
  label: 'Confirm the intake deposit charge',
  boundValues: <String, Object?>{'amount': '50.00', 'currency': 'USD'},
);

/// Frame a governed-interaction surface deterministically: a fixed dark canvas,
/// the bundled pinned Roboto font, no debug banner.
Widget _frame(Widget child) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(fontFamily: 'Roboto', useMaterial3: false),
      home: Scaffold(
        backgroundColor: const Color(0xFF10131A),
        body: Center(
          child: DefaultTextStyle(
            style: const TextStyle(
              fontFamily: 'Roboto',
              fontSize: 14,
              color: Color(0xFFE6ECF6),
              decoration: TextDecoration.none,
            ),
            child: child,
          ),
        ),
      ),
    );

Future<void> _sizeTo(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets(
    'F2-01 golden — a DENIAL renders as a governed outcome (reason + fallback + '
    'handoff scope, no token) via the outcome/fallback slots (gate iv)',
    (WidgetTester tester) async {
      await _sizeTo(tester, const Size(480, 640));
      await tester.pumpWidget(
        _frame(const GovernedActionCard(
          intent: _chargeIntent,
          approval: GovernedApprovalState.proposed,
          outcome: _denied,
        )),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('f2_governed_denial.png'),
      );
    },
    skip: !Platform.isLinux,
  );

  testWidgets(
    'F2-02 golden — a fail-closed LOCAL FAILURE renders OUTSIDE the governed '
    'outcome slots, visibly distinct from a denial (gate iv)',
    (WidgetTester tester) async {
      await _sizeTo(tester, const Size(480, 640));
      await tester.pumpWidget(
        _frame(const GovernedActionCard(
          intent: _chargeIntent,
          approval: GovernedApprovalState.proposed,
          outcome: _failed,
        )),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('f2_governed_failure.png'),
      );
    },
    skip: !Platform.isLinux,
  );

  testWidgets(
    'F2-03 golden — a CANCELLATION renders in the outcome slot with a distinct '
    'cancelled/withdrawn label + cue (gate iv)',
    (WidgetTester tester) async {
      await _sizeTo(tester, const Size(480, 640));
      await tester.pumpWidget(
        _frame(const GovernedActionCard(
          intent: _chargeIntent,
          approval: GovernedApprovalState.proposed,
          outcome: _cancelled,
        )),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('f2_governed_cancellation.png'),
      );
    },
    skip: !Platform.isLinux,
  );

  testWidgets(
    'F2-04 golden — a PENDING-CONFIRMATION surface binds the caption-only '
    'consequential value to its exact effect as a structured field (gate iv)',
    (WidgetTester tester) async {
      await _sizeTo(tester, const Size(480, 640));
      final FocusNode invoker = FocusNode(debugLabel: 'invoker');
      addTearDown(invoker.dispose);
      await tester.pumpWidget(
        _frame(EffectBoundConfirmation(
          effect: _depositConfirmation,
          returnFocusTo: invoker,
          onConfirm: (ConfirmationResult _) {},
          onCancel: () {},
          onAnnounce: (String _) {},
        )),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('f2_pending_confirmation.png'),
      );
    },
    skip: !Platform.isLinux,
  );
}
