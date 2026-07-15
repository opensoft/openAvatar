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

// ===========================================================================
// The renderer-independent presentation seam (T072 — US4 / F3; FR-021/FR-022;
// contracts/avatar-view.md § Renderer-swap golden contract).
//
// The three elements the renderer-swap golden contract MUST preserve — the
// derived-state selector wiring, the per-state non-color cue, and the
// reduced-motion static frame — live HERE, in a shared value seam every renderer
// consumes, NOT inside any one renderer. That shared-ness IS the FR-022
// guarantee: substituting a different `AvatarView` behind the interface cannot
// silently void them because it resolves the SAME [AvatarFrameSpec] from the SAME
// [AvatarInput]. The seam is a pure value query — no clock, no widget, no
// authority — so a golden over the resolved frame is frame-exact.
// ===========================================================================

/// A NON-COLOR channel a per-state cue is carried on — never hue. A cue is
/// distinguishable without colour (accessibility, FR-029/SC-006): by its shape,
/// a glyph, or its motion. Deliberately has no `color` member so a cue can never
/// be satisfied by hue alone.
enum AvatarCueChannel { shape, glyph, motion }

/// A per-state non-color cue: a stable [id] + the non-color [channel] it lives
/// on. Carries NO colour field by construction (FR-029) — "distinct cue" is a
/// property of the `id`, never a hue. Immutable with value equality.
@immutable
class AvatarCue {
  const AvatarCue({required this.id, required this.channel});

  /// A stable, per-state cue identifier (unique across the six states).
  final String id;

  /// The non-color channel the cue is carried on (shape | glyph | motion).
  final AvatarCueChannel channel;

  @override
  bool operator ==(Object other) =>
      other is AvatarCue && other.id == id && other.channel == channel;

  @override
  int get hashCode => Object.hash(id, channel);

  @override
  String toString() => 'AvatarCue($id, ${channel.name})';
}

/// The per-state non-color cue — the SINGLE source of truth every renderer
/// consumes (the v1 `LightweightPortraitAvatar`, the later text/Rive renderers).
/// Pure and deterministic: the same state always yields the same cue. Each of the
/// six states carries a DISTINCT cue (no two share an `id`), so the state is
/// legible on a colour-blind or greyscale surface (FR-029).
AvatarCue avatarNonColorCue(AvatarPresentationState state) {
  switch (state) {
    case AvatarPresentationState.listening:
      // An attentive listening arc ("ear") to the leading side.
      return const AvatarCue(id: 'listening.attentive_arc', channel: AvatarCueChannel.shape);
    case AvatarPresentationState.thinking:
      // A rising three-dot ellipsis above the head.
      return const AvatarCue(id: 'thinking.rising_ellipsis', channel: AvatarCueChannel.glyph);
    case AvatarPresentationState.speaking:
      // An open mouth whose aperture animates with the injected phase.
      return const AvatarCue(id: 'speaking.open_mouth', channel: AvatarCueChannel.motion);
    case AvatarPresentationState.interrupted:
      // A two-bar pause glyph.
      return const AvatarCue(id: 'interrupted.pause_bars', channel: AvatarCueChannel.glyph);
    case AvatarPresentationState.blocked:
      // A barred "no entry" ring — a distinct shape, not merely a red hue.
      return const AvatarCue(id: 'blocked.barred_ring', channel: AvatarCueChannel.shape);
    case AvatarPresentationState.handoff:
      // A forward exchange arrow (scope handed on; carries no token).
      return const AvatarCue(id: 'handoff.exchange_arrow', channel: AvatarCueChannel.glyph);
  }
}

/// The renderer-independent RESOLVED frame — the exact presentation every
/// renderer paints for a given [AvatarInput]. Carries the derived [state], the
/// per-state [cue], the [effectivePhase] (the injected phase under motion; PINNED
/// to `0.0` under reduced motion), and [staticRestFrame] (true iff reduced
/// motion). Immutable with value equality, so a swap that resolves an equal frame
/// spec is provably equivalent.
@immutable
class AvatarFrameSpec {
  const AvatarFrameSpec({
    required this.state,
    required this.cue,
    required this.effectivePhase,
    required this.staticRestFrame,
  });

  /// The derived avatar presentation state (the selector wiring — always
  /// `input.derivedState`, never re-derived here).
  final AvatarPresentationState state;

  /// The per-state non-color cue ([avatarNonColorCue] of [state]).
  final AvatarCue cue;

  /// The phase the renderer animates to: `input.phase` under motion, PINNED to
  /// `0.0` under reduced motion (the injected phase is ignored → a static frame).
  final double effectivePhase;

  /// True iff [AvatarInput.reducedMotion] — the renderer presents a single static
  /// rest frame and ignores the phase (avatar-view.md § Obligations).
  final bool staticRestFrame;

  @override
  bool operator ==(Object other) =>
      other is AvatarFrameSpec &&
      other.state == state &&
      other.cue == cue &&
      other.effectivePhase == effectivePhase &&
      other.staticRestFrame == staticRestFrame;

  @override
  int get hashCode => Object.hash(state, cue, effectivePhase, staticRestFrame);

  @override
  String toString() =>
      'AvatarFrameSpec(${state.name}, ${cue.id}, phase: $effectivePhase, '
      'static: $staticRestFrame)';
}

/// Resolve the renderer-independent [AvatarFrameSpec] from an [AvatarInput]. This
/// is the ONE place the three renderer-swap-contract elements are decided:
/// (1) the derived-state selector wiring (`input.derivedState`), (2) the per-state
/// non-color cue ([avatarNonColorCue]), and (3) the reduced-motion static frame
/// (phase pinned to `0.0`). Pure — no clock, no widget, no authority.
AvatarFrameSpec resolveAvatarFrame(AvatarInput input) {
  final bool staticRest = input.reducedMotion;
  return AvatarFrameSpec(
    state: input.derivedState,
    cue: avatarNonColorCue(input.derivedState),
    // Reduced motion IGNORES the injected phase → a single static rest frame.
    effectivePhase: staticRest ? 0.0 : input.phase,
    staticRestFrame: staticRest,
  );
}
