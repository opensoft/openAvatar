// The M0 static avatar renderer — `LightweightPortraitAvatar` (T040 — US1 / M0;
// contracts/avatar-view.md § v1 implementations).
//
// A PURE-Dart `CustomPainter` avatar: NO assets, NO network, non-photorealistic.
// It implements the [AvatarView] leaf seam — given an [AvatarInput] (a state
// derived from authority) it paints ONE of the six presentation states. The
// renderer OWNS NO CLOCK: the animation `phase` is INJECTED via the input, so a
// golden is frame-exact.
//
// M0 SCOPE: a STATIC rest frame only — the injected `phase` does not yet drive
// motion (US4 / T071 wires the phase-driven idle/speak motion). The rest frame
// is therefore identical whether or not `reducedMotion` is set; the reduced-
// motion obligation (a single static frame, phase ignored) is already satisfied
// by construction and is the renderer-swap golden contract's static-frame leg.
//
// NON-COLOR CUE (avatar-view.md § Obligations): every one of the six states
// carries a DISTINCT non-color cue — a distinct glyph/shape drawn in the shared
// ink colour — IN ADDITION to a per-state hue, so the state is legible without
// relying on colour (accessibility). The six cues are: listening = an attentive
// arc ("ear"); thinking = a rising three-dot ellipsis; speaking = an open mouth;
// interrupted = a two-bar pause; blocked = a barred slash; handoff = a forward
// exchange arrow.
//
// Purity note: this is a FLUTTER package (it imports the widget layer) — the
// pure/Flutter split forbids the reverse, not this. It reads no clock, draws no
// entropy, and opens no socket.
library;

import 'package:flutter/widgets.dart';

import 'package:avc_session/derive_avatar_state.dart' show AvatarPresentationState;

import 'avatar_view.dart';

/// The pure-Dart `CustomPainter` avatar (M0 static rest frame). Stateless and
/// const-constructible; the app owns any animation controller and injects the
/// phase through [AvatarInput].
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
        painter: _PortraitPainter(input),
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

/// Paints the non-photorealistic M0 rest frame for one derived avatar state.
class _PortraitPainter extends CustomPainter {
  const _PortraitPainter(this.input);

  /// The full derived input (state + opaque intensity/phase/style + a11y label).
  /// Held whole so [shouldRepaint] is a single value comparison (AvatarInput has
  /// value equality) — this is the seam where the INJECTED phase would drive
  /// motion in US4.
  final AvatarInput input;

  @override
  void paint(Canvas canvas, Size size) {
    final AvatarPresentationState state = input.derivedState;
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
    // `intensity` deterministically modulates the cue scale within a fixed
    // band so the cue reads as more/less energetic without changing its shape.
    final double cueScale = 0.85 + 0.30 * input.intensity.clamp(0.0, 1.0);
    _paintCue(canvas, center, headR, field, cueScale, state);
  }

  void _paintCue(
    Canvas canvas,
    Offset center,
    double headR,
    double field,
    double scale,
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
        // Non-color cue: an attentive listening arc ("ear") to the leading side.
        final double r = headR * 1.28 * scale;
        final Rect arcRect = Rect.fromCircle(center: center, radius: r);
        canvas.drawArc(arcRect, -0.9, 1.8, false, ink);
      case AvatarPresentationState.thinking:
        // Non-color cue: a rising three-dot ellipsis above the head.
        final double dot = headR * 0.16 * scale;
        final double baseY = center.dy - headR * 1.35;
        for (int i = 0; i < 3; i++) {
          final double dx = (i - 1) * headR * 0.5;
          final double dy = baseY - i * headR * 0.16;
          canvas.drawCircle(Offset(center.dx + dx, dy), dot, inkFill);
        }
      case AvatarPresentationState.speaking:
        // Non-color cue: an open mouth (filled) on the lower face.
        final double mw = headR * 0.7 * scale;
        final double mh = headR * 0.42 * scale;
        final Rect mouth = Rect.fromCenter(
          center: center.translate(0, headR * 0.42),
          width: mw,
          height: mh,
        );
        canvas.drawOval(mouth, inkFill);
      case AvatarPresentationState.interrupted:
        // Non-color cue: a two-bar pause glyph above the head.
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
        // Non-color cue: a barred circle (a "no entry" barrier) over the head.
        final double r = headR * 1.15 * scale;
        canvas.drawCircle(center, r, ink);
        final double d = r * 0.72;
        canvas.drawLine(
          center.translate(-d, -d),
          center.translate(d, d),
          ink,
        );
      case AvatarPresentationState.handoff:
        // Non-color cue: a forward exchange arrow (scope handed on; no token).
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
  bool shouldRepaint(_PortraitPainter oldDelegate) => oldDelegate.input != input;
}
