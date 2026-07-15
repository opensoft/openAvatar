// Effect-bound confirmation tests (T056 — US3 / F2; FR-017;
// contracts/shell-and-ui.md § `ui_kit` → Effect-bound confirmation, F2).
//
// Settled law (exact): a consequential value seen only in CAPTION text demands a
// STRUCTURED confirmation BOUND TO THE EXACT EFFECT before any governed write —
// the caption is never the record. (This F2 caption-confirmation concept is
// DISTINCT from US5's `captions` accessibility capability, FR-027/T083.)
//
// Plus the confirmation-modal a11y MUSTs (shell-and-ui.md § Effect-bound
// confirmation, F2), which the generic gating tests (T080 keyboard reachability /
// T083 announcer) do NOT decide:
//   * traps focus within itself while open;
//   * sets initial focus to the first field / primary action;
//   * returns focus to the invoking control on close;
//   * dismisses on Escape to a CANCEL (never an implicit confirm);
//   * announces its purpose via the live-region announcer on open.
//
// TDD posture (LAW — authored RED-first): the confirmation is
// `package:ui_kit/effect_bound_confirmation.dart` (T061) — it does not exist yet,
// so THIS SUITE FAILS TO COMPILE (unresolved import + undefined
// `EffectBoundConfirmation`, `ConfirmationEffect`, `ConfirmationResult`). T061
// makes it green. Test-only; no production code authored here.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';

// INTENDED (T061) — does not exist yet: the compile-red anchor.
import 'package:ui_kit/effect_bound_confirmation.dart';

/// A consequential value that appeared only in caption text (the spoken
/// "fifty dollars") — the confirmation must bind the STRUCTURED value to the
/// exact effect, never treat the caption as the record.
ConfirmationEffect _bookingDeposit() => const ConfirmationEffect(
      effectId: 'act-book-0007',
      label: 'Confirm the intake deposit charge',
      boundValues: <String, Object?>{
        'amount': '50.00',
        'currency': 'USD',
      },
    );

/// True when the current primary focus is within the subtree rooted at the
/// widget keyed [key].
bool _focusUnderKey(WidgetTester tester, String key) {
  final BuildContext? ctx = tester.binding.focusManager.primaryFocus?.context;
  if (ctx == null) {
    return false;
  }
  bool found = false;
  ctx.visitAncestorElements((Element e) {
    if (e.widget.key == ValueKey<String>(key)) {
      found = true;
      return false;
    }
    return true;
  });
  return found;
}

/// Pump a host with a focusable invoking control (`invoker`) and the
/// confirmation, wired to record confirms / cancels / announcements.
Future<({
  FocusNode invoker,
  List<ConfirmationResult> confirms,
  List<String> cancels,
  List<String> announcements,
})> _pumpConfirmation(WidgetTester tester, ConfirmationEffect effect) async {
  final FocusNode invoker = FocusNode(debugLabel: 'invoker');
  addTearDown(invoker.dispose);
  final List<ConfirmationResult> confirms = <ConfirmationResult>[];
  final List<String> cancels = <String>[];
  final List<String> announcements = <String>[];

  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Column(
          children: <Widget>[
            Focus(
              focusNode: invoker,
              child: const SizedBox(
                key: ValueKey<String>('invoker'),
                width: 40,
                height: 40,
              ),
            ),
            EffectBoundConfirmation(
              effect: effect,
              returnFocusTo: invoker,
              onConfirm: confirms.add,
              onCancel: () => cancels.add('cancel'),
              onAnnounce: announcements.add,
            ),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (
    invoker: invoker,
    confirms: confirms,
    cancels: cancels,
    announcements: announcements,
  );
}

void main() {
  testWidgets(
    'surfaces the consequential value as a STRUCTURED field bound to the effect '
    '(never the caption) — FR-017',
    (WidgetTester tester) async {
      await _pumpConfirmation(tester, _bookingDeposit());

      expect(find.byKey(const ValueKey<String>('effect_bound_confirmation')),
          findsOneWidget);
      // The bound value renders as a structured, keyed field (not free caption).
      expect(find.byKey(const ValueKey<String>('confirmation:field:amount')),
          findsOneWidget);
      expect(find.textContaining('50.00'), findsWidgets);
    },
  );

  testWidgets(
    'confirming emits a ConfirmationResult BOUND TO THE EXACT EFFECT (effectId + '
    'the structured value, not the caption) — FR-017',
    (WidgetTester tester) async {
      final h = await _pumpConfirmation(tester, _bookingDeposit());

      await tester.tap(find.byKey(const ValueKey<String>('confirmation:confirm')));
      await tester.pumpAndSettle();

      expect(h.confirms, hasLength(1));
      expect(h.confirms.single.effectId, 'act-book-0007',
          reason: 'the confirmation is bound to the exact effect');
      expect(h.confirms.single.boundValues['amount'], '50.00',
          reason: 'the STRUCTURED value is carried, never the caption text');
    },
  );

  testWidgets(
    'announces its purpose via the live-region announcer ON OPEN (modal a11y)',
    (WidgetTester tester) async {
      final h = await _pumpConfirmation(tester, _bookingDeposit());
      expect(h.announcements, isNotEmpty,
          reason: 'the confirmation announces its purpose on open');
    },
  );

  testWidgets(
    'sets INITIAL FOCUS to the first field / primary action on open (modal a11y)',
    (WidgetTester tester) async {
      await _pumpConfirmation(tester, _bookingDeposit());
      expect(_focusUnderKey(tester, 'effect_bound_confirmation'), isTrue,
          reason: 'initial focus lands inside the modal, not on the page');
    },
  );

  testWidgets(
    'TRAPS FOCUS within itself while open — Tab never escapes to the invoking '
    'control (modal a11y)',
    (WidgetTester tester) async {
      final h = await _pumpConfirmation(tester, _bookingDeposit());
      expect(h.invoker.hasFocus, isFalse,
          reason: 'the modal stole focus from the invoker on open');

      for (int i = 0; i < 5; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        expect(h.invoker.hasFocus, isFalse,
            reason: 'focus MUST NOT escape the modal to the invoker (tab $i)');
        expect(_focusUnderKey(tester, 'effect_bound_confirmation'), isTrue,
            reason: 'focus stays trapped within the modal (tab $i)');
      }
    },
  );

  testWidgets(
    'dismisses on ESCAPE to a CANCEL — never an implicit confirm (modal a11y)',
    (WidgetTester tester) async {
      final h = await _pumpConfirmation(tester, _bookingDeposit());

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(h.cancels, hasLength(1), reason: 'Escape cancels');
      expect(h.confirms, isEmpty,
          reason: 'Escape MUST NEVER imply a confirm (no governed write)');
    },
  );

  testWidgets(
    'returns focus to the INVOKING CONTROL on close (modal a11y)',
    (WidgetTester tester) async {
      final h = await _pumpConfirmation(tester, _bookingDeposit());

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(h.invoker.hasPrimaryFocus, isTrue,
          reason: 'closing returns focus to the invoking control');
    },
  );
}
