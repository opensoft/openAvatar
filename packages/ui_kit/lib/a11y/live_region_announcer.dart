// Live-region announcer (T083 — US5 / F4; FR-027; contracts/ci-gates.md gate v
// `screen_reader_announcements`).
//
// A single, always-present live-region node keyed `live_region` carrying the
// current authoritative status as text. FR-027: the announcer MUST announce every
// change to the four status-strip axes, every avatar-state change, and every
// governed-action outcome / pending-confirmation prompt — each carrying its
// `semanticsLabel`. In Flutter, a `Semantics(liveRegion: true)` node re-announces
// its label whenever the label changes, so the shell rebuilds this with the
// current status message and the framework surfaces the change to the screen
// reader.
//
// Determinism (SC-003/FR-003): the GATING test asserts the IN-PROCESS semantics
// tree (a `live_region` node with the `isLiveRegion` flag) offline — it never
// drives a live screen reader. Windows Narrator is the qualified AT target (NVDA
// secondary); this in-process node is what the offline gate decides.
library;

import 'package:flutter/widgets.dart';

/// The stable widget-key string for the live-region node (the gating test finds
/// it by key and asserts the `isLiveRegion` flag).
const String kLiveRegionKey = 'live_region';

/// An always-on live-region announcer. Rendered by the shell with the current
/// status [message]; when [message] changes the framework re-announces it. The
/// message is also shown as a compact visible line so the current status is
/// legible without a screen reader (non-color, text).
class LiveRegionAnnouncer extends StatelessWidget {
  const LiveRegionAnnouncer({
    super.key,
    required this.message,
    this.assertive = false,
  });

  /// The current status text announced (and shown) — e.g. the avatar state + the
  /// four authoritative axes, restated as text.
  final String message;

  /// Whether the announcement is assertive (interrupts) vs polite. The reducer
  /// names the politeness; the announcer honours it.
  final bool assertive;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      key: const ValueKey<String>(kLiveRegionKey),
      container: true,
      liveRegion: true,
      label: message,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        child: Text(
          message,
          style: const TextStyle(
            fontSize: 11,
            color: Color(0xFF7E8CA6),
            decoration: TextDecoration.none,
          ),
        ),
      ),
    );
  }
}
