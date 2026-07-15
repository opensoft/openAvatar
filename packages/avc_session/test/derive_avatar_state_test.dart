// deriveAvatarState invariant tests (T032 — US1 / M0; FR-020;
// contracts/session-core.md § deriveAvatarState; data-model §6).
//
// `deriveAvatarState` is a PURE selector over the normalized view-state
// (app-land): authority → one of the six avatar states. Its NORMATIVE invariants
// (settled law; normative until the upstream derivation table P1 lands):
//   * `control_lost`  ⇒ `blocked` — NEVER `speaking`;
//   * `control_degraded` ⇒ `blocked` — NEVER `speaking`;
//   * unknown (unknown control axis / fail-closed safe view-state) ⇒ the
//     fail-closed safe avatar state (`blocked`);
//   * `handoff` ⇒ `handoff`.
//
// M0 subset scope (T037): the seed exercises only `listening` / `blocked`; the
// full six-state derivation is US4 (T067/T071). This suite pins the normative
// invariants (including `handoff ⇒ handoff`, which T037 implements as a cheap
// invariant) and the M0 baseline (`listening`), and asserts `speaking` is NEVER
// derived across the control axis (the safety property).
//
// TDD posture (LAW): authored RED-first. `session_state.dart` (T034) and
// `derive_avatar_state.dart` (T037) do not exist yet → these imports fail to
// resolve TODAY. T037 (with T034) makes this suite green.
//
// Purity note: pure package — no clock/entropy/network; view-states are built
// in-line and the selector is a pure function.

import 'package:test/test.dart';

import 'package:avc_session/session_state.dart';
import 'package:avc_session/derive_avatar_state.dart';

/// A minimal normalized view-state for a single derivation signal.
NormalizedViewState _v({
  ControlState control = ControlState.healthy,
  bool failClosed = false,
  bool handoff = false,
  String media = 'capture_authorized',
}) =>
    NormalizedViewState(
      controlState: control,
      failClosed: failClosed,
      handoff: handoff,
      mediaState: media,
    );

void main() {
  test('control_lost ⇒ blocked, never speaking (even with a speaking media hint)',
      () {
    final AvatarPresentationState a =
        deriveAvatarState(_v(control: ControlState.lost, media: 'speaking'));
    expect(a, AvatarPresentationState.blocked);
    expect(a, isNot(AvatarPresentationState.speaking));
  });

  test('control_degraded ⇒ blocked, never speaking (even with a speaking media '
      'hint)', () {
    final AvatarPresentationState a =
        deriveAvatarState(_v(control: ControlState.degraded, media: 'speaking'));
    expect(a, AvatarPresentationState.blocked);
    expect(a, isNot(AvatarPresentationState.speaking));
  });

  test('unknown ⇒ fail-closed safe state (blocked)', () {
    expect(deriveAvatarState(_v(control: ControlState.unknown)),
        AvatarPresentationState.blocked,
        reason: 'an unknown control axis fails closed to the safe avatar state');
    expect(deriveAvatarState(_v(failClosed: true)),
        AvatarPresentationState.blocked,
        reason: 'a fail-closed safe view-state derives the safe avatar state');
  });

  test('handoff ⇒ handoff (normative invariant)', () {
    expect(deriveAvatarState(_v(handoff: true)),
        AvatarPresentationState.handoff);
  });

  test('M0 baseline (healthy control, capture_authorized, no speaking) ⇒ '
      'listening', () {
    expect(deriveAvatarState(_v()), AvatarPresentationState.listening);
  });

  test('speaking is NEVER derived across the control axis (safety property)', () {
    for (final ControlState control in ControlState.values) {
      expect(deriveAvatarState(_v(control: control)),
          isNot(AvatarPresentationState.speaking),
          reason: 'no control state may derive speaking in the M0 subset');
    }
  });
}
