// F3 avatar goldens (T074 — US4 / F3; gate iv, Linux; contracts/ci-gates.md
// gate iv; contracts/avatar-view.md § Renderer-swap golden contract).
//
// The frame-exact pixel baselines for the six avatar presentation states PLUS the
// reduced-motion static rest frame — the RENDERER-SWAP GOLDEN CONTRACT. Per
// avatar-view.md the golden contract is the "static frame + selector wiring +
// non-color cue, NOT animated pixel equality", so each state renders at a PINNED
// injected phase (the renderer owns no clock — the phase is a value input, so the
// frame is exact) and the reduced-motion frame proves the phase is IGNORED (a
// single static rest frame). A flake is ALWAYS a determinism bug to fix, never a
// widened tolerance (locked decision 5 / gate iv).
//
// Each state carries a DISTINCT non-color cue (FR-029): the six baselines differ
// by shape/glyph/motion, not hue alone. Substituting a different renderer behind
// the `AvatarView` interface must preserve the selector wiring, the per-state cue,
// and this static frame (the seam's `resolveAvatarFrame` decides all three).
//
// Skip guard: authoritative pixel goldens are Linux-ONLY (locked decision 5);
// Windows/web skip via `skip: !Platform.isLinux`, and the CI matrix excludes web
// at the `golden` tag. On THIS Linux bench the goldens run for real.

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

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:avc_session/derive_avatar_state.dart' show AvatarPresentationState;
import 'package:avatar_view/avatar_view.dart';
import 'package:avatar_view/lightweight_portrait_avatar.dart';

/// The v1 renderer under golden. A renderer swap behind the same interface must
/// preserve the selector wiring + per-state cue + static frame (avatar-view.md).
const AvatarView _renderer = LightweightPortraitAvatar();

/// A pinned, representative injected phase. Chosen mid-cycle so the phase-driven
/// per-state motion (speaking aperture, thinking rise, listening arc) is VISIBLE
/// in the baseline — and so the reduced-motion frame (which pins the phase to a
/// static rest) is provably distinct from the same state under motion.
const double _pinnedPhase = 0.5;

/// A keyed repaint boundary so the golden capture is exactly the bounded avatar
/// box (deterministic for the fixed size), never the whole screen.
Widget _host(Widget child) => Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: RepaintBoundary(
          key: const Key('f3-avatar'),
          child: SizedBox(width: 200, height: 200, child: child),
        ),
      ),
    );

AvatarInput _input(
  AvatarPresentationState state, {
  double phase = _pinnedPhase,
  bool reducedMotion = false,
}) =>
    AvatarInput(
      derivedState: state,
      semanticsLabel: 'Avatar status: ${state.name}',
      phase: phase,
      reducedMotion: reducedMotion,
    );

void main() {
  group('F3 six-state goldens (gate iv) — each state at a pinned injected phase',
      () {
    for (final AvatarPresentationState state in AvatarPresentationState.values) {
      testWidgets(
        'F3 golden — ${state.name} (distinct non-color cue; frame-exact)',
        (WidgetTester tester) async {
          await tester.pumpWidget(_host(_renderer.build(_input(state))));
          await tester.pumpAndSettle();
          await expectLater(
            find.byKey(const Key('f3-avatar')),
            matchesGoldenFile('f3_${state.name}.png'),
          );
        },
        // Linux-authoritative pixel goldens ONLY (locked decision 5 / gate iv).
        skip: !Platform.isLinux,
      );
    }
  });

  testWidgets(
    'F3 golden — reduced-motion static rest frame (ignores phase; the '
    'renderer-swap static-frame contract)',
    (WidgetTester tester) async {
      // The SAME state + phase as the speaking-motion baseline, but reduced
      // motion ⇒ a single static rest frame that IGNORES the phase — provably
      // distinct pixels from `f3_speaking.png` (FR-021).
      await tester.pumpWidget(
        _host(
          _renderer.build(
            _input(AvatarPresentationState.speaking,
                phase: _pinnedPhase, reducedMotion: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(const Key('f3-avatar')),
        matchesGoldenFile('f3_reduced_motion_static.png'),
      );
    },
    skip: !Platform.isLinux,
  );
}
