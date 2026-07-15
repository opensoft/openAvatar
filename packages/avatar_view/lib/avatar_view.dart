// The replaceable `AvatarView` leaf seam + `AvatarInput` (T040 — US1 / M0;
// contracts/avatar-view.md).
//
// `AvatarView` is the LEAF interface every avatar renderer implements. The
// renderer receives ONLY a presentation state derived from authority (an
// [AvatarInput] carrying one of the six [AvatarPresentationState]s) — NO kernel
// state — and OWNS NO CLOCK: the animation `phase` is INJECTED, so goldens are
// frame-exact and a renderer cannot affect authority.
//
// v1 implementations (avatar-view.md § v1 implementations):
//   * [LightweightPortraitAvatar] (lightweight_portrait_avatar.dart) — the
//     pure-Dart `CustomPainter` avatar; the app owns the animation controller
//     (phase injected). M0: a static rest frame only (US4 adds the injected-phase
//     motion).
//   * `TextOnlyAvatar` — the peer text renderer (US4/F4).
//
// Renderer-swap golden contract (avatar-view.md § renderer-swap): substituting a
// different renderer behind this interface MUST preserve — without changing
// application logic — the derived-state selector wiring (`deriveAvatarState`),
// the per-state non-color cue, and the reduced-motion static frame. The golden
// contract is the static frame + selector wiring + non-color cue, NOT animated
// pixel equality.
library;

import 'package:flutter/widgets.dart';

import 'package:avc_session/derive_avatar_state.dart' show AvatarPresentationState;

/// The LEAF interface every avatar renderer implements. A renderer sees only an
/// [AvatarInput] (a presentation state derived from authority) and returns a
/// widget; it holds no kernel state and owns no clock (the phase is injected).
abstract interface class AvatarView {
  /// Build the avatar widget for the derived presentation [input]. Pure
  /// presentation — the returned widget observes no clock and cannot affect
  /// authority.
  Widget build(AvatarInput input);
}

/// The presentation input to the [AvatarView] seam — a value derived from
/// authority (contracts/avatar-view.md § Leaf interface). Carries NO kernel
/// state, ticker, RNG, or wall clock: exactly the derived state, the opaque
/// intensity/style token, the INJECTED animation `phase`, the reduced-motion
/// flag, and the semantics label. Immutable with value equality so the renderer
/// can cheaply decide `shouldRepaint`.
@immutable
class AvatarInput {
  const AvatarInput({
    required this.derivedState,
    required this.semanticsLabel,
    this.intensity = 1.0,
    this.phase = 0.0,
    this.reducedMotion = false,
    this.styleToken = defaultStyleToken,
  });

  /// The default opaque style token — the neutral portrait palette/geometry.
  static const Object defaultStyleToken = 'neutral';

  /// The derived avatar presentation state — one of the six. The renderer never
  /// sees kernel state; it presents exactly this.
  final AvatarPresentationState derivedState;

  /// The accessible label describing the current avatar state (the a11y node's
  /// label; the text-only peer carries the same semantics).
  final String semanticsLabel;

  /// An opaque presentation intensity (e.g. speaking energy) in `[0, 1]`. The
  /// renderer may modulate a cue by it; it carries no authority meaning.
  final double intensity;

  /// The INJECTED animation phase in `[0, 1)`. The renderer owns no clock: the
  /// app supplies the phase so a golden is frame-exact. Ignored when
  /// [reducedMotion] is set (a single static rest frame).
  final double phase;

  /// When set, present a SINGLE static rest frame and ignore [phase]
  /// (avatar-view.md § Obligations; the reduced-motion golden is the
  /// renderer-swap contract).
  final bool reducedMotion;

  /// An opaque style token (palette / geometry selector). Presentation-only —
  /// excluded from avatar semantics.
  final Object styleToken;

  AvatarInput copyWith({
    AvatarPresentationState? derivedState,
    String? semanticsLabel,
    double? intensity,
    double? phase,
    bool? reducedMotion,
    Object? styleToken,
  }) => AvatarInput(
    derivedState: derivedState ?? this.derivedState,
    semanticsLabel: semanticsLabel ?? this.semanticsLabel,
    intensity: intensity ?? this.intensity,
    phase: phase ?? this.phase,
    reducedMotion: reducedMotion ?? this.reducedMotion,
    styleToken: styleToken ?? this.styleToken,
  );

  @override
  bool operator ==(Object other) =>
      other is AvatarInput &&
      other.derivedState == derivedState &&
      other.semanticsLabel == semanticsLabel &&
      other.intensity == intensity &&
      other.phase == phase &&
      other.reducedMotion == reducedMotion &&
      other.styleToken == styleToken;

  @override
  int get hashCode => Object.hash(
    derivedState,
    semanticsLabel,
    intensity,
    phase,
    reducedMotion,
    styleToken,
  );

  @override
  String toString() =>
      'AvatarInput(${derivedState.name}, intensity: $intensity, '
      'phase: $phase, reducedMotion: $reducedMotion)';
}
