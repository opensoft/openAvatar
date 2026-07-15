// AvatarView seam + LightweightPortraitAvatar tests (T040 — US1 / M0;
// contracts/avatar-view.md).
//
// Verifies the leaf seam contract for the M0 static renderer: it presents each
// of the six derived states as an a11y-labelled surface, owns no clock (the
// injected phase is a value input), and honours reduced-motion. Pixel-exactness
// is proven by the gate (iv) golden (VP-01); here we assert the seam wiring and
// that every state paints without error.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:avc_session/derive_avatar_state.dart';
import 'package:avatar_view/avatar_view.dart';
import 'package:avatar_view/lightweight_portrait_avatar.dart';

Widget _host(Widget child) => Directionality(
      textDirection: TextDirection.ltr,
      child: Center(child: SizedBox(width: 240, height: 240, child: child)),
    );

void main() {
  const AvatarView avatar = LightweightPortraitAvatar();

  testWidgets('presents the derived state as an a11y-labelled CustomPaint',
      (WidgetTester tester) async {
    const AvatarInput input = AvatarInput(
      derivedState: AvatarPresentationState.listening,
      semanticsLabel: 'Avatar status: listening',
    );
    await tester.pumpWidget(_host(avatar.build(input)));

    expect(find.byType(CustomPaint), findsWidgets);
    expect(
      find.bySemanticsLabel('Avatar status: listening'),
      findsOneWidget,
    );
  });

  testWidgets('every one of the six states paints without error',
      (WidgetTester tester) async {
    for (final AvatarPresentationState state in AvatarPresentationState.values) {
      final AvatarInput input = AvatarInput(
        derivedState: state,
        semanticsLabel: 'Avatar status: ${state.name}',
      );
      await tester.pumpWidget(_host(avatar.build(input)));
      expect(tester.takeException(), isNull, reason: 'state ${state.name} threw');
    }
  });

  testWidgets('reduced-motion builds a static frame (phase ignored)',
      (WidgetTester tester) async {
    const AvatarInput input = AvatarInput(
      derivedState: AvatarPresentationState.speaking,
      semanticsLabel: 'Avatar status: speaking',
      phase: 0.5,
      reducedMotion: true,
    );
    await tester.pumpWidget(_host(avatar.build(input)));
    expect(tester.takeException(), isNull);
    expect(find.byType(CustomPaint), findsWidgets);
  });

  test('AvatarInput has value equality and copyWith', () {
    const AvatarInput a = AvatarInput(
      derivedState: AvatarPresentationState.listening,
      semanticsLabel: 'x',
    );
    final AvatarInput b = a.copyWith();
    final AvatarInput c = a.copyWith(phase: 0.25);
    expect(a, equals(b));
    expect(a, isNot(equals(c)));
  });
}
