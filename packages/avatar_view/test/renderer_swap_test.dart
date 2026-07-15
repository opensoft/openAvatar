// Reduced-motion + renderer-swap contract tests (T068 — US4 / F3; FR-021/FR-022;
// contracts/avatar-view.md § Renderer-swap golden contract; spec.md US4 /
// Acceptance Scenarios 2+3).
//
// Two obligations, both a PURE FUNCTION OF THE `AvatarInput` (a value derived from
// authority) — NOT of the renderer, so a renderer swap cannot silently void them:
//   * FR-021 — reduced motion ⇒ a SINGLE STATIC REST FRAME that IGNORES the
//     injected animation `phase`;
//   * FR-022 — substituting a DIFFERENT renderer behind the `AvatarView`
//     interface MUST preserve, without changing application logic, the
//     (1) derived-state selector wiring, (2) per-state non-color cue, and
//     (3) reduced-motion static frame.
//
// REQUIRED SEAM (authored RED-first; implemented by T070/T072 in
// `avatar_view/lib/avatar_view.dart`). The cue + static-frame + effective-phase
// decisions live in a SHARED, renderer-independent seam so every renderer
// consumes the same values (that shared-ness IS the FR-022 guarantee):
//
//   enum AvatarCueChannel { shape, glyph, motion }   // a non-color channel; never hue
//   @immutable class AvatarCue { final String id; final AvatarCueChannel channel; }
//   AvatarCue avatarNonColorCue(AvatarPresentationState state);       // per-state cue
//   @immutable class AvatarFrameSpec {                                // the resolved frame
//     final AvatarPresentationState state;
//     final AvatarCue cue;
//     final double effectivePhase;   // == input.phase under motion; PINNED 0.0 under reduced motion
//     final bool staticRestFrame;    // true iff reduced motion
//   }
//   AvatarFrameSpec resolveAvatarFrame(AvatarInput input);
//
// `AvatarCue` and `AvatarFrameSpec` carry VALUE EQUALITY. These symbols do not
// exist yet → this suite fails to compile TODAY (RED-first, the same posture as
// the landed derive_avatar_state_test.dart). T072 makes it green.
//
// This is a FLUTTER package test; renderers are widgets. Pixel-exactness of the
// cue/static frame is the gate (iv) golden's job (T074) — here we assert the
// seam wiring + that a swapped renderer preserves it.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:avc_session/derive_avatar_state.dart'
    show AvatarPresentationState;
import 'package:avatar_view/avatar_view.dart';
import 'package:avatar_view/lightweight_portrait_avatar.dart';

/// A SECOND renderer behind the same `AvatarView` interface (the swap target — a
/// later Rive/text renderer stands in the same place). It consumes the SHARED
/// seam (`resolveAvatarFrame` / `avatarNonColorCue`) exactly as the v1 renderer
/// does; the APP passes it the SAME `AvatarInput` — no application-logic change.
class _AltAvatarView implements AvatarView {
  const _AltAvatarView();

  @override
  Widget build(AvatarInput input) {
    final AvatarFrameSpec spec = resolveAvatarFrame(input);
    // A deliberately different presentation (text, not a portrait) proving the
    // swap is a leaf-only change — but driven by the SAME derived state + shared
    // seam, so the selector wiring + cue + static-frame decision are preserved.
    return Semantics(
      container: true,
      // The alt renderer ALSO paints text (its distinct presentation), which is
      // itself a semantics leaf; `explicitChildNodes` keeps that text a separate
      // child node so THIS node carries exactly the derived-state a11y label
      // (rather than merging the two) — the label the swap must preserve.
      explicitChildNodes: true,
      label: input.semanticsLabel,
      child: Text(
        '${spec.state.name}:${spec.cue.id}',
        textDirection: TextDirection.ltr,
      ),
    );
  }
}

Widget _host(Widget child) => Directionality(
      textDirection: TextDirection.ltr,
      child: Center(child: SizedBox(width: 240, height: 240, child: child)),
    );

AvatarInput _input(
  AvatarPresentationState state, {
  double phase = 0.0,
  bool reducedMotion = false,
}) =>
    AvatarInput(
      derivedState: state,
      semanticsLabel: 'Avatar status: ${state.name}',
      phase: phase,
      reducedMotion: reducedMotion,
    );

void main() {
  group('FR-021 — reduced motion ⇒ a single static rest frame ignoring phase',
      () {
    test('reduced motion resolves a static rest frame with phase pinned to 0.0',
        () {
      final AvatarFrameSpec reduced = resolveAvatarFrame(
        _input(AvatarPresentationState.speaking, phase: 0.7, reducedMotion: true),
      );
      expect(reduced.staticRestFrame, isTrue);
      expect(reduced.effectivePhase, 0.0,
          reason: 'reduced motion IGNORES the injected phase (static frame)');
    });

    test('reduced motion is phase-invariant — two phases resolve an identical '
        'frame spec', () {
      final AvatarFrameSpec a = resolveAvatarFrame(
        _input(AvatarPresentationState.speaking, phase: 0.0, reducedMotion: true),
      );
      final AvatarFrameSpec b = resolveAvatarFrame(
        _input(AvatarPresentationState.speaking, phase: 0.7, reducedMotion: true),
      );
      expect(a, equals(b),
          reason: 'under reduced motion the phase is ignored → same static frame');
    });

    test('motion (reduced motion off) tracks the injected phase — NOT static',
        () {
      final AvatarFrameSpec p0 = resolveAvatarFrame(
        _input(AvatarPresentationState.speaking, phase: 0.0));
      final AvatarFrameSpec p7 = resolveAvatarFrame(
        _input(AvatarPresentationState.speaking, phase: 0.7));
      expect(p0.staticRestFrame, isFalse);
      expect(p0.effectivePhase, 0.0);
      expect(p7.effectivePhase, 0.7);
      expect(p0, isNot(equals(p7)),
          reason: 'motion is phase-driven — distinct phases are distinct frames');
    });
  });

  group('FR-022 — a renderer swap preserves selector + non-color cue + static '
      'frame without an application-logic change', () {
    const AvatarView v1 = LightweightPortraitAvatar();
    const AvatarView alt = _AltAvatarView();

    testWidgets('both renderers present every one of the six states as an '
        'a11y-labelled surface (same AvatarInput)', (WidgetTester tester) async {
      for (final AvatarPresentationState state
          in AvatarPresentationState.values) {
        final AvatarInput input = _input(state);
        for (final AvatarView renderer in <AvatarView>[v1, alt]) {
          await tester.pumpWidget(_host(renderer.build(input)));
          expect(tester.takeException(), isNull,
              reason: '${renderer.runtimeType} threw on ${state.name}');
          expect(find.bySemanticsLabel('Avatar status: ${state.name}'),
              findsOneWidget,
              reason: '${renderer.runtimeType} lost the a11y label on '
                  '${state.name}');
        }
      }
    });

    test('the resolved frame spec is renderer-INDEPENDENT — cue + static-frame + '
        'effective phase are a pure function of the AvatarInput', () {
      // The swap preserves the three contract elements precisely because they
      // live in the shared seam (resolveAvatarFrame), not in either renderer.
      for (final AvatarPresentationState state
          in AvatarPresentationState.values) {
        final AvatarInput motion = _input(state, phase: 0.3);
        final AvatarInput reduced = _input(state, phase: 0.3, reducedMotion: true);

        // (1) selector wiring: the frame spec's state IS the derived input state.
        expect(resolveAvatarFrame(motion).state, state);
        // (2) per-state non-color cue: consistent with the standalone cue seam.
        expect(resolveAvatarFrame(motion).cue, avatarNonColorCue(state));
        // (3) reduced-motion static frame preserved for every state.
        expect(resolveAvatarFrame(reduced).staticRestFrame, isTrue);
      }
    });
  });
}
