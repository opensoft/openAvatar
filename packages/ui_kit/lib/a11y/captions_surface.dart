// The labeled captions surface (T083 — US5 / F4; FR-027 `captions`;
// contracts/ci-gates.md gate v).
//
// The `captions` ACCESSIBILITY capability: a LABELED surface rendering the
// avatar's `speaking`/spoken transcript content, tied to the `speaking` state and
// the `conversation_rail`'s spoken content. It is DISTINCT from the F2 caption-only
// consequential-value confirmation (FR-017 / EffectBoundConfirmation), which shares
// only the word "caption". This surface is present iff the avatar is speaking; it
// is keyed `captions_surface` and carries a semantics label, so its presence +
// content are decidable (the T079/T083 gating test).
library;

import 'package:flutter/widgets.dart';

/// The stable widget-key string for the captions surface.
const String kCaptionsSurfaceKey = 'captions_surface';

/// A labeled spoken-transcript surface — rendered while the avatar is speaking.
class CaptionsSurface extends StatelessWidget {
  const CaptionsSurface({
    super.key,
    required this.transcript,
    this.label = 'Captions',
  });

  /// The spoken transcript content to caption (the avatar's `speaking` content).
  final String transcript;

  /// The surface's accessible + visible label.
  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      key: const ValueKey<String>(kCaptionsSurfaceKey),
      container: true,
      liveRegion: true,
      label: label,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFF12171F),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xFF2C3547), width: 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                color: Color(0xFF8FA0BC),
                decoration: TextDecoration.none,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              transcript.isEmpty ? '…' : transcript,
              style: const TextStyle(
                fontSize: 14,
                color: Color(0xFFE6ECF6),
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
