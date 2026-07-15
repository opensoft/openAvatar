// The `LightweightPortraitAvatar` renderer — the six-state avatar leaf (T040
// static baseline → T070 the full six-state, phase-driven renderer; US4 / F3;
// contracts/avatar-view.md § v1 implementations + § Obligations).
//
// A PURE-Dart `CustomPainter` avatar: NO assets, NO network, non-photorealistic.
// It implements the [AvatarView] leaf seam — given an [AvatarInput] (a state
// derived from authority) it paints ONE of the six presentation states. The
// renderer OWNS NO CLOCK: the animation `phase` is INJECTED via the input, so a
// golden is frame-exact.
//
// SHARED SEAM (T072). The renderer decides NOTHING that the renderer-swap golden
// contract must preserve on its own: it resolves an [AvatarFrameSpec] via
// [resolveAvatarFrame] and paints exactly that. So the (1) derived-state selector
// wiring, (2) per-state non-color cue, and (3) reduced-motion static frame are the
// SHARED seam's decisions, and a later renderer (Rive/text) substituted behind the
// interface preserves them by construction (FR-022).
//
// MOTION (T070): the INJECTED `effectivePhase` drives per-state idle/speak motion
// (a pure function of phase — deterministic, no ticker). Under reduced motion the
// frame spec pins `effectivePhase` to `0.0` and marks `staticRestFrame`, so the
// avatar presents a SINGLE static rest frame that ignores the phase (FR-021).
//
// NON-COLOR CUE (avatar-view.md § Obligations; FR-029): every one of the six
// states carries a DISTINCT non-color cue — a distinct glyph/shape/motion drawn in
// the shared ink colour — IN ADDITION to a per-state hue, so the state is legible
// without relying on colour (accessibility). The cue IDENTITY is the shared
// [avatarNonColorCue]; this renderer paints that cue's shape. The six cues:
// listening = an attentive arc ("ear"); thinking = a rising three-dot ellipsis;
// speaking = an open mouth (aperture phase-driven); interrupted = a two-bar pause;
// blocked = a barred "no entry" ring; handoff = a forward exchange arrow.
//
// Purity note: this is a FLUTTER package (it imports the widget layer) — the
// pure/Flutter split forbids the reverse, not this. It reads no clock, draws no
// entropy (`sin`/`cos` over the injected phase are pure), and opens no socket.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'package:avc_session/derive_avatar_state.dart' show AvatarPresentationState;

import 'avatar_view.dart';

/// The pure-Dart `CustomPainter` avatar. Stateless and const-constructible; the
/// app owns any animation controller and injects the phase through [AvatarInput].
class LightweightPortraitAvatar implements AvatarView {
  const LightweightPortraitAvatar();

  @override
  Widget build(AvatarInput input) {
    // The renderer surfaces the derived state's semantics as an a11y node (the
    // text-only peer carries the same closed semantic set); presentation-only
    // fields (phase/styleToken) are excluded from semantics.
    return Semantics(
      container: true,
      label: input.semanticsLabel,
      child: CustomPaint(
        // Resolve the renderer-independent frame once (selector + cue + effective
        // phase + static-frame decision) — the shared seam, not this renderer.
        painter: _PortraitPainter(input, resolveAvatarFrame(input)),
        // Fill the region the shell hands the avatar_stage; the shell owns the
        // bounded box so the painted frame is deterministic for a given size.
        size: Size.infinite,
      ),
    );
  }
}

/// The per-state palette — a distinct HUE per state, paired with the distinct
/// non-color cue below. Fixed ARGB (no theme dependence) so a pixel golden is
/// deterministic.
const Map<AvatarPresentationState, Color> _stateHue =
    <AvatarPresentationState, Color>{
  AvatarPresentationState.listening: Color(0xFF2E7D6B), // calm teal
  AvatarPresentationState.thinking: Color(0xFF4A5AA8), // indigo
  AvatarPresentationState.speaking: Color(0xFF2F7D32), // active green
  AvatarPresentationState.interrupted: Color(0xFFB26A00), // amber
  AvatarPresentationState.blocked: Color(0xFF9A2C2C), // barred red
  AvatarPresentationState.handoff: Color(0xFF5E35A0), // handoff violet
};

/// The shared ink colour every non-color cue is drawn in (legible on every
/// per-state hue; the cue SHAPE, not its colour, distinguishes the state).
const Color _ink = Color(0xFFF4F4F2);

/// The face/head fill (a neutral non-photorealistic silhouette).
const Color _face = Color(0xFFE7E3DA);

/// Paints the non-photorealistic frame for one resolved avatar frame spec.
class _PortraitPainter extends CustomPainter {
  const _PortraitPainter(this.input, this.spec);

  /// The full derived input (state + opaque intensity/phase/style + a11y label).
  /// Held for value equality in [shouldRepaint].
  final AvatarInput input;

  /// The renderer-independent resolved frame (shared seam) — carries the derived
  /// state, the per-state cue, the effective (motion vs static-pinned) phase, and
  /// the static-rest-frame flag. This is the ONLY thing this renderer paints.
  final AvatarFrameSpec spec;

  @override
  void paint(Canvas canvas, Size size) {
    final AvatarPresentationState state = spec.state;
    final Color hue = _stateHue[state] ?? _stateHue[AvatarPresentationState.blocked]!;

    final double w = size.width;
    final double h = size.height;
    final Offset center = Offset(w / 2, h / 2);
    // A square drawing field centred in the region (keeps the portrait circular
    // regardless of the region's aspect ratio).
    final double field = w < h ? w : h;
    final double headR = field * 0.34;

    // Background wash (per-state hue) — the coloured leg of the cue pairing.
    final Paint bg = Paint()..color = hue;
    canvas.drawRect(Offset.zero & size, bg);

    // Head silhouette.
    final Paint facePaint = Paint()..color = _face;
    canvas.drawCircle(center, headR, facePaint);

    // Eyes (a fixed rest gaze — the same for every state; the STATE cue is the
    // distinct glyph below, never the eyes).
    final Paint eyePaint = Paint()..color = const Color(0xFF3A3A38);
    final double eyeDx = headR * 0.42;
    final double eyeDy = headR * 0.18;
    final double eyeR = headR * 0.11;
    canvas.drawCircle(center.translate(-eyeDx, -eyeDy), eyeR, eyePaint);
    canvas.drawCircle(center.translate(eyeDx, -eyeDy), eyeR, eyePaint);

    // The distinct per-state non-color cue, drawn in the shared ink colour.
    // `intensity` deterministically modulates the cue scale within a fixed band;
    // the INJECTED `effectivePhase` (pinned to 0.0 under reduced motion) drives
    // the per-state motion — a pure function of phase, so the frame is exact.
    final double cueScale = 0.85 + 0.30 * input.intensity.clamp(0.0, 1.0);
    // A single 0..1 oscillator over the injected phase (0 at a static rest frame).
    final double osc = spec.staticRestFrame
        ? 0.0
        : 0.5 - 0.5 * math.cos(2 * math.pi * spec.effectivePhase);
    _paintCue(canvas, center, headR, field, cueScale, osc, state);
  }

  void _paintCue(
    Canvas canvas,
    Offset center,
    double headR,
    double field,
    double scale,
    double osc,
    AvatarPresentationState state,
  ) {
    final Paint ink = Paint()
      ..color = _ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = field * 0.018
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    final Paint inkFill = Paint()
      ..color = _ink
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    switch (state) {
      case AvatarPresentationState.listening:
        // Non-color cue (shape): an attentive listening arc ("ear"). The arc
        // sweep breathes gently with the phase (idle motion).
        final double r = headR * 1.28 * scale;
        final Rect arcRect = Rect.fromCircle(center: center, radius: r);
        canvas.drawArc(arcRect, -0.9, 1.8 + 0.25 * osc, false, ink);
      case AvatarPresentationState.thinking:
        // Non-color cue (glyph): a rising three-dot ellipsis above the head. The
        // dots lift with the phase (a "thinking" rise).
        final double dot = headR * 0.16 * scale;
        final double baseY = center.dy - headR * 1.35;
        for (int i = 0; i < 3; i++) {
          final double dx = (i - 1) * headR * 0.5;
          final double dy = baseY - i * headR * 0.16 - osc * headR * 0.12;
          canvas.drawCircle(Offset(center.dx + dx, dy), dot, inkFill);
        }
      case AvatarPresentationState.speaking:
        // Non-color cue (motion): an open mouth (filled) whose aperture animates
        // with the injected phase — the phase-driven speak motion.
        final double mw = headR * 0.7 * scale;
        final double mh = headR * (0.22 + 0.30 * osc) * scale;
        final Rect mouth = Rect.fromCenter(
          center: center.translate(0, headR * 0.42),
          width: mw,
          height: mh,
        );
        canvas.drawOval(mouth, inkFill);
      case AvatarPresentationState.interrupted:
        // Non-color cue (glyph): a two-bar pause glyph above the head (still —
        // an interruption holds; no idle motion).
        final double barH = headR * 0.8 * scale;
        final double barW = headR * 0.22 * scale;
        final double gap = headR * 0.26;
        final double topY = center.dy - headR * 1.7;
        for (final double dx in <double>[-gap, gap]) {
          final Rect bar = Rect.fromLTWH(
            center.dx + dx - barW / 2,
            topY,
            barW,
            barH,
          );
          canvas.drawRRect(
            RRect.fromRectAndRadius(bar, Radius.circular(barW * 0.4)),
            inkFill,
          );
        }
      case AvatarPresentationState.blocked:
        // Non-color cue (shape): a barred ring (a "no entry" barrier) over the
        // head — a shape, so it reads without the red hue.
        final double r = headR * 1.15 * scale;
        canvas.drawCircle(center, r, ink);
        final double d = r * 0.72;
        canvas.drawLine(
          center.translate(-d, -d),
          center.translate(d, d),
          ink,
        );
      case AvatarPresentationState.handoff:
        // Non-color cue (glyph): a forward exchange arrow (scope handed on; no
        // token).
        final double len = headR * 1.5 * scale;
        final double y = center.dy + headR * 1.35;
        final Offset start = Offset(center.dx - len / 2, y);
        final Offset end = Offset(center.dx + len / 2, y);
        canvas.drawLine(start, end, ink);
        final double a = headR * 0.28 * scale;
        canvas.drawLine(end, end.translate(-a, -a), ink);
        canvas.drawLine(end, end.translate(-a, a), ink);
    }
  }

  @override
  bool shouldRepaint(_PortraitPainter oldDelegate) =>
      oldDelegate.input != input || oldDelegate.spec != spec;
}
