// The `TextOnlyAvatar` PEER renderer (T084 — US5 / F4; FR-030;
// contracts/avatar-view.md § v1 implementations → TextOnlyAvatar).
//
// A PEER renderer behind the SAME [AvatarView] leaf seam the portrait renderer
// implements — NOT a degraded fallback page. It carries ALL avatar semantics —
// the closed set `{derivedState, semanticsLabel, intensity}` from [AvatarInput]
// (the opaque `phase` and `styleToken` are presentation-only and excluded;
// `reducedMotion` is a display concern, not a semantic) — as a LABELED STATUS
// SURFACE: each member is rendered with a visible text label AND is reachable to
// a screen reader via the surface's semantics node (FR-030).
//
// Objective "labeled status surface" (required) vs "degraded fallback page"
// (prohibited): this surface renders EVERY member of the closed set with an
// explicit text label + an a11y role/label, so the current avatar state is fully
// conveyed as text; it NEVER drops a member and NEVER shows a generic
// "unavailable"/blank surface. It is keyed `text_only_avatar`, and each closed-set
// member is keyed `text_only_avatar:{derived_state,semantics_label,intensity}`, so
// the peer's completeness is a decidable assertion (the T081/T083 gating tests).
//
// Renderer-swap contract (avatar-view.md § renderer-swap; FR-022): as a peer
// behind the interface, substituting this renderer for the portrait one changes
// no application logic — the shell hands it the SAME [AvatarInput] resolved by the
// SAME `deriveAvatarState` wiring, and the per-state non-color cue identity is the
// shared [avatarNonColorCue] (surfaced here as the cue id text, a non-color cue).
//
// Purity note: a FLUTTER package (imports the widget layer). It reads no clock,
// draws no entropy, opens no socket — a pure presentation of an already-derived
// input.
library;

import 'package:flutter/widgets.dart';

import 'package:avc_session/derive_avatar_state.dart' show AvatarPresentationState;

import 'avatar_view.dart';

/// The stable widget-key string for the peer status surface (the shell surfaces
/// this when the text-only a11y toggle is on; the gating tests find it by key).
const String kTextOnlyAvatarKey = 'text_only_avatar';

/// The ink + surface colours the peer renders in — fixed ARGB (no theme
/// dependence) so the labeled status surface is deterministic wherever it mounts.
const Color _peerInk = Color(0xFFE6ECF6);
const Color _peerLabelInk = Color(0xFF9FB0CC);
const Color _peerSurface = Color(0xFF161C27);
const Color _peerBorder = Color(0xFF2C3547);

/// The text-only PEER renderer — a labeled status surface carrying the closed
/// avatar semantic set `{derivedState, semanticsLabel, intensity}`. Implements the
/// [AvatarView] leaf seam, so it is a drop-in peer for the portrait renderer.
class TextOnlyAvatar implements AvatarView {
  const TextOnlyAvatar();

  @override
  Widget build(AvatarInput input) {
    // The a11y node LABEL names the avatar status (a LABELED status surface — the
    // screen reader reads the current avatar state as text). `input.semanticsLabel`
    // is the avatar's a11y label (e.g. "Avatar status: speaking").
    return Semantics(
      container: true,
      label: input.semanticsLabel,
      child: DecoratedBox(
        key: const ValueKey<String>(kTextOnlyAvatarKey),
        decoration: BoxDecoration(
          color: _peerSurface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: _peerBorder, width: 1),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const _PeerHeading('Avatar (text-only)'),
              const SizedBox(height: 10),
              // EVERY member of the closed semantic set, each a LABELED field.
              _PeerField(
                fieldKey: 'derived_state',
                label: 'State',
                value: _stateText(input.derivedState),
              ),
              _PeerField(
                fieldKey: 'semantics_label',
                label: 'Description',
                value: input.semanticsLabel,
              ),
              _PeerField(
                fieldKey: 'intensity',
                label: 'Intensity',
                value: input.intensity.toStringAsFixed(2),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The derived state as text — the enum `.name` is the presented state token
  /// (one of the six), so the surface conveys `derivedState` without color.
  static String _stateText(AvatarPresentationState s) => s.name;
}

/// A single labeled semantic field on the peer surface — keyed
/// `text_only_avatar:<fieldKey>` so its presence + text content are decidable, and
/// exposed as a semantics node (label + value) for a screen reader.
class _PeerField extends StatelessWidget {
  const _PeerField({
    required this.fieldKey,
    required this.label,
    required this.value,
  });

  final String fieldKey;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: label,
      value: value,
      child: Padding(
        key: ValueKey<String>('$kTextOnlyAvatarKey:$fieldKey'),
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              '$label: ',
              style: const TextStyle(
                fontSize: 13,
                color: _peerLabelInk,
                decoration: TextDecoration.none,
              ),
            ),
            Expanded(
              child: Text(
                value,
                style: const TextStyle(
                  fontSize: 13,
                  color: _peerInk,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The surface heading — a visible, non-color label naming the surface.
class _PeerHeading extends StatelessWidget {
  const _PeerHeading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 12,
        color: _peerLabelInk,
        decoration: TextDecoration.none,
      ),
    );
  }
}
