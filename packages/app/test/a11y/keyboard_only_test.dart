// Keyboard-only F1-F4 completion (T080 — US5 / F4; FR-028; contracts/ci-gates.md
// gate v).
//
// Settled law (exact): the F1-F4 PRODUCTION workflows MUST be completable
// keyboard-only — every required control reachable/operable, a visible focus
// state, and a correct, DETERMINISTIC focus order. Scope is the production
// surfaces (the compiled-out `main_lab.dart` harness controls are OUT of scope,
// FR-028). Focus order (FR-028 rule): the always-on `AuthorityStatusStrip` first,
// then the five persistent shell regions in declared order
// (avatar_stage -> conversation_rail -> context_panel -> action_bar ->
// handoff_settings), then within each region in reading order. Required-control
// set per focus: F1 = mode switcher + region controls + status strip; F2 = the
// governed-action approve/decline/withdraw controls + the effect-bound
// confirmation's fields/confirm/cancel; F3 = the text-only-peer toggle;
// F4 = the production a11y toggles (text-only, reduced-motion, high-contrast,
// pseudo-locale).
//
// TDD posture (LAW — authored RED-first). This suite COMPILES against the landed
// production surfaces and FAILS AT RUNTIME on the not-yet-built keyboard/a11y
// wiring:
//   * F1 — the mode switch is a GestureDetector (not keyboard-operable) and there
//     is no deterministic focus-order anchor set yet (T083/T087/T088);
//   * F3/F4 — the production a11y toggles are not surfaced yet (T083/T088).
// The F2 governed-action + confirmation flows are already keyboard-operable
// (TextButton / EffectBoundConfirmation) and pass — the suite as a whole is RED
// until F1/F3/F4 are wired.
//
// RED conventions pinned for the implementers (test-first contract):
//   * The status strip + each region expose a keyboard focus anchor whose
//     FocusNode `debugLabel` is `focus_anchor:{status_strip,avatar_stage,
//     conversation_rail,context_panel,action_bar,handoff_settings}`, ordered via
//     an OrderedTraversalPolicy so Tab visits them in declared order.
//   * The a11y toggles are keyed `a11y_toggle:{text_only,reduced_motion,
//     high_contrast,pseudo_locale}`, keyboard-operable, carrying `isToggled`.
//   * Activating `a11y_toggle:text_only` surfaces the `text_only_avatar` peer.
library;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';

import 'package:avc_session/avc_session.dart';

import 'package:app/adaptive_avatar_shell.dart';

import 'package:ui_kit/ui_kit.dart';

// ---------------------------------------------------------------------------
// Helpers.
// ---------------------------------------------------------------------------

NormalizedViewState _view({
  String mediaState = 'listening',
  PresentationMode mode = PresentationMode.conversation,
}) =>
    NormalizedViewState(
      mediaState: mediaState,
      controlState: ControlState.healthy,
      presentationMode: mode,
      sessionLifecycle: 'active',
      workflowProjection: 'intake',
      stateRevision: 1,
      lastEventSequence: 2,
    );

Widget _shell(NormalizedViewState vs) =>
    MaterialApp(home: AdaptiveAvatarShell(viewState: vs));

/// Is the widget carrying [key] the currently primary-focused control (or an
/// ancestor of the primary-focused node's context)? Decidable keyboard-focus
/// probe that needs no typed API.
bool _keyedHasFocus(WidgetTester tester, String key) {
  final FocusNode? primary = FocusManager.instance.primaryFocus;
  final BuildContext? ctx = primary?.context;
  if (ctx == null) return false;
  final Finder keyed = find.byKey(ValueKey<String>(key));
  if (keyed.evaluate().isEmpty) return false;
  final Element keyedEl = keyed.evaluate().first;
  if (ctx == keyedEl) return true;
  bool found = false;
  ctx.visitAncestorElements((Element e) {
    if (e == keyedEl) {
      found = true;
      return false;
    }
    return true;
  });
  return found;
}

/// Tab (keyboard-only) until the widget carrying [key] holds focus, or give up
/// after [max] tabs. Returns whether it became focused (reachability).
Future<bool> _tabUntilFocused(
  WidgetTester tester,
  String key, {
  int max = 16,
}) async {
  for (int i = 0; i < max; i++) {
    if (_keyedHasFocus(tester, key)) return true;
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
  }
  return _keyedHasFocus(tester, key);
}

void main() {
  // ================= F1 — adaptive shell navigation + mode switch ===========
  group('F1 shell navigation', () {
    testWidgets(
      'the presentation-mode switcher is keyboard-REACHABLE and OPERABLE',
      (WidgetTester tester) async {
        await tester.pumpWidget(_shell(_view()));
        await tester.pumpAndSettle();

        final FocusNode node = Focus.of(
          tester.element(find.byKey(const ValueKey<String>('set_mode:work'))),
        );
        expect(node.canRequestFocus, isTrue,
            reason: 'reachable: the mode control MUST be focusable');
        node.requestFocus();
        await tester.pump();
        expect(node.hasPrimaryFocus, isTrue);

        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey<String>('presentation_mode:work')),
          findsOneWidget,
          reason: 'operable: Enter on the focused mode control MUST switch mode',
        );
      },
    );

    testWidgets(
      'deterministic focus order: status strip FIRST, then the five regions in '
      'declared order',
      (WidgetTester tester) async {
        await tester.pumpWidget(_shell(_view()));
        await tester.pumpAndSettle();

        const List<String> expected = <String>[
          'status_strip',
          'avatar_stage',
          'conversation_rail',
          'context_panel',
          'action_bar',
          'handoff_settings',
        ];
        final List<String> visited = <String>[];
        for (int i = 0; i < 60 && visited.length < expected.length; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          final String? label =
              FocusManager.instance.primaryFocus?.debugLabel;
          if (label != null && label.startsWith('focus_anchor:')) {
            final String name = label.substring('focus_anchor:'.length);
            if (visited.isEmpty || visited.last != name) visited.add(name);
          }
        }
        expect(
          visited,
          expected,
          reason: 'FR-028: Tab MUST visit the status strip then the five regions '
              'in declared order (a deterministic focus order)',
        );
      },
    );
  });

  // ================= F2 — governed-action approve/decline + confirm =========
  group('F2 governed interaction', () {
    testWidgets('a governed action is APPROVED keyboard-only',
        (WidgetTester tester) async {
      bool approved = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GovernedActionCard(
              intent: const GovernedActionIntent(
                  actionId: 'a1', summary: 'Schedule the intake call'),
              approval: GovernedApprovalState.proposed,
              onApprove: () => approved = true,
              onDecline: () {},
              onWithdraw: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(await _tabUntilFocused(tester, 'governed_action:approve'), isTrue,
          reason: 'the approve control MUST be reachable by Tab');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(approved, isTrue,
          reason: 'the approve control MUST be operable by keyboard');
    });

    testWidgets('a governed action is DECLINED keyboard-only',
        (WidgetTester tester) async {
      bool declined = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GovernedActionCard(
              intent: const GovernedActionIntent(
                  actionId: 'a1', summary: 'Schedule the intake call'),
              approval: GovernedApprovalState.proposed,
              onApprove: () {},
              onDecline: () => declined = true,
              onWithdraw: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(await _tabUntilFocused(tester, 'governed_action:decline'), isTrue,
          reason: 'the decline control MUST be reachable by Tab');
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(declined, isTrue,
          reason: 'the decline control MUST be operable by keyboard');
    });

    testWidgets(
      'the effect-bound confirmation completes keyboard-only: initial focus, '
      'focus trap, Escape cancels + returns focus',
      (WidgetTester tester) async {
        final FocusNode invoker = FocusNode(debugLabel: 'invoker');
        addTearDown(invoker.dispose);
        bool cancelled = false;
        String? announced;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Column(
                children: <Widget>[
                  Focus(focusNode: invoker, child: const Text('invoker')),
                  EffectBoundConfirmation(
                    effect: const ConfirmationEffect(
                      effectId: 'e1',
                      label: 'Confirm payment',
                      boundValues: <String, Object?>{
                        'amount': '50.00',
                        'currency': 'USD',
                      },
                    ),
                    returnFocusTo: invoker,
                    onConfirm: (ConfirmationResult _) {},
                    onCancel: () => cancelled = true,
                    onAnnounce: (String m) => announced = m,
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(announced, 'Confirm payment',
            reason: 'the modal announces its purpose on open');
        expect(_keyedHasFocus(tester, 'confirmation:confirm'), isTrue,
            reason: 'initial focus lands on the primary action');

        // Focus trap — Tab cycles WITHIN the modal, never escaping to invoker.
        for (int i = 0; i < 4; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
        }
        expect(
          _keyedHasFocus(tester, 'confirmation:confirm') ||
              _keyedHasFocus(tester, 'confirmation:cancel'),
          isTrue,
          reason: 'focus is trapped within the modal',
        );
        expect(invoker.hasPrimaryFocus, isFalse);

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(cancelled, isTrue,
            reason: 'Escape dismisses to a cancel (never an implicit confirm)');
        expect(invoker.hasPrimaryFocus, isTrue,
            reason: 'focus returns to the invoking control on close');
      },
    );

    testWidgets('the effect-bound confirmation CONFIRMS keyboard-only, bound to '
        'the exact effect', (WidgetTester tester) async {
      final FocusNode invoker = FocusNode(debugLabel: 'invoker');
      addTearDown(invoker.dispose);
      ConfirmationResult? result;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EffectBoundConfirmation(
              effect: const ConfirmationEffect(
                effectId: 'e1',
                label: 'Confirm payment',
                boundValues: <String, Object?>{'amount': '50.00'},
              ),
              returnFocusTo: invoker,
              onConfirm: (ConfirmationResult r) => result = r,
              onCancel: () {},
              onAnnounce: (String _) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(_keyedHasFocus(tester, 'confirmation:confirm'), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(result, isNotNull);
      expect(result!.effectId, 'e1');
      expect(result!.boundValues['amount'], '50.00');
    });
  });

  // ================= F3 — text-only-peer toggle ============================
  group('F3 avatar seam', () {
    testWidgets(
      'the text-only-peer toggle is keyboard-reachable and operable',
      (WidgetTester tester) async {
        await tester.pumpWidget(_shell(_view()));
        await tester.pumpAndSettle();

        final Finder toggle =
            find.byKey(const ValueKey<String>('a11y_toggle:text_only'));
        expect(toggle, findsOneWidget,
            reason: 'F3: the text-only-peer toggle MUST be surfaced');
        expect(await _tabUntilFocused(tester, 'a11y_toggle:text_only'), isTrue,
            reason: 'F3: the toggle MUST be keyboard-reachable');
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey<String>('text_only_avatar')),
          findsOneWidget,
          reason: 'F3: activating the toggle MUST surface the text-only peer',
        );
      },
    );
  });

  // ================= F4 — production a11y toggles ==========================
  group('F4 a11y toggles', () {
    testWidgets(
      'each production a11y toggle (text-only, reduced-motion, high-contrast, '
      'pseudo-locale) is keyboard-reachable and operable',
      (WidgetTester tester) async {
        final SemanticsHandle handle = tester.ensureSemantics();
        for (final String name in const <String>[
          'text_only',
          'reduced_motion',
          'high_contrast',
          'pseudo_locale',
        ]) {
          await tester.pumpWidget(_shell(_view()));
          await tester.pumpAndSettle();
          final String key = 'a11y_toggle:$name';
          expect(find.byKey(ValueKey<String>(key)), findsOneWidget,
              reason: 'F4: the $name toggle MUST be surfaced');
          expect(await _tabUntilFocused(tester, key), isTrue,
              reason: 'F4: the $name toggle MUST be keyboard-reachable');

          final bool before = tester
              .getSemantics(find.byKey(ValueKey<String>(key)))
              .hasFlag(SemanticsFlag.isToggled);
          await tester.sendKeyEvent(LogicalKeyboardKey.space);
          await tester.pumpAndSettle();
          final bool after = tester
              .getSemantics(find.byKey(ValueKey<String>(key)))
              .hasFlag(SemanticsFlag.isToggled);
          expect(before, isNot(after),
              reason: 'F4: the $name toggle MUST be operable by keyboard');
        }
        handle.dispose();
      },
    );
  });
}
