// Per-state non-color-cue tests (T069 — US4 / F3; FR-029; SC-006;
// contracts/avatar-view.md § Obligations).
//
// FR-029: every one of the six avatar states MUST carry a DISTINCT non-color cue
// (a distinct shape, glyph, or MOTION) in addition to any hue — "the cues MUST be
// distinct per state (two states MUST NOT share a cue)", so the state is legible
// WITHOUT relying on colour (accessibility; a colour-blind or greyscale surface
// must still distinguish all six). The per-state cue PIXELS are locked by the
// gate (iv) golden (T074); THIS suite pins the machine-decidable seam contract:
// existence, distinctness, and the non-color CHANNEL (not hue).
//
// REQUIRED SEAM (authored RED-first; implemented by T070/T072 in
// `avatar_view/lib/avatar_view.dart` — see the fuller declaration in
// renderer_swap_test.dart / T068):
//
//   enum AvatarCueChannel { shape, glyph, motion }   // a non-color channel; never hue
//   @immutable class AvatarCue { final String id; final AvatarCueChannel channel; }
//   AvatarCue avatarNonColorCue(AvatarPresentationState state);
//
// The cue is HUE-FREE BY CONSTRUCTION: `AvatarCue` carries only a stable `id` and
// a non-color `channel` — it has NO colour field, so "distinct cue" can never be
// satisfied by hue alone. These symbols do not exist yet → this suite fails to
// compile TODAY (RED-first). T070 makes it green.
//
// This is a FLUTTER package; the test uses `flutter_test` (the only test dep the
// package declares), but the cue seam itself is a pure value query.
library;

import 'package:flutter_test/flutter_test.dart';

import 'package:avc_session/derive_avatar_state.dart'
    show AvatarPresentationState;
import 'package:avatar_view/avatar_view.dart';

void main() {
  test('every one of the six avatar states carries a non-color cue', () {
    for (final AvatarPresentationState state in AvatarPresentationState.values) {
      final AvatarCue cue = avatarNonColorCue(state);
      expect(cue.id, isNotEmpty,
          reason: '${state.name} must carry a non-color cue (FR-029)');
    }
    // The closed denominator IS exactly the six states.
    expect(AvatarPresentationState.values, hasLength(6));
  });

  test('the six cues are DISTINCT per state — two states never share a cue', () {
    final List<String> ids = <String>[
      for (final AvatarPresentationState state in AvatarPresentationState.values)
        avatarNonColorCue(state).id,
    ];
    expect(ids.toSet(), hasLength(ids.length),
        reason: 'every state MUST have a unique non-color cue (FR-029) — a '
            'shared cue is a fail');
  });

  test('each cue is a non-color channel (shape | glyph | motion), NOT hue', () {
    for (final AvatarPresentationState state in AvatarPresentationState.values) {
      final AvatarCue cue = avatarNonColorCue(state);
      expect(
        <AvatarCueChannel>[
          AvatarCueChannel.shape,
          AvatarCueChannel.glyph,
          AvatarCueChannel.motion,
        ],
        contains(cue.channel),
        reason: '${state.name} cue must be distinguishable without colour '
            '(shape/glyph/motion), not hue alone (FR-029/SC-006)',
      );
    }
  });

  test('the cue query is pure — the same state yields the same cue every call',
      () {
    for (final AvatarPresentationState state in AvatarPresentationState.values) {
      expect(avatarNonColorCue(state), avatarNonColorCue(state),
          reason: 'a per-state cue is deterministic (value equality)');
    }
  });
}
