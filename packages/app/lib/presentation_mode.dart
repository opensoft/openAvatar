// The three client-local presentation modes as view-EMPHASIS only (T051 — US2 /
// F1; FR-024; contracts/shell-and-ui.md § Presentation modes).
//
// Settled law (shell-and-ui.md / the task's "settled law"): the modes
// `conversation | work | review` change ONLY view emphasis over the SAME five
// regions —
//   * they are NEVER a route change;
//   * they NEVER hide authoritative status (the emphasis vocabulary has NO
//     `hidden` member — a region can be muted or emphasized, never removed);
//   * they preserve session / workflow / persona / focus / pending decision /
//     state revision / trace across a mode switch (proven by the shell holding
//     the mode client-local and never re-folding the authoritative view-state).
// Presentation mode is client-local and is NEVER an authority axis (the strip
// binds exactly the four runtime axes; presentation mode is not one of them).
//
// This module is the pure emphasis MODEL. `PresentationMode` itself is the
// avc_session view-state enum (seeded from `profile.surface_default`); this file
// maps each mode to a per-region [RegionEmphasis] over the closed [ShellRegion]
// set. The [AdaptiveAvatarShell] (T049/T052) applies the emphasis as styling
// only — the same regions, re-weighted, never a different route or a hidden
// authoritative surface.
library;

import 'package:avc_session/avc_session.dart' show PresentationMode;

/// The five persistent shell regions (shell-and-ui.md § AdaptiveAvatarShell),
/// in declared order (the FR-028 focus order after the always-on status strip).
/// [regionKey] is the stable widget-key string the shell tags each region with.
enum ShellRegion {
  avatarStage('avatar_stage'),
  conversationRail('conversation_rail'),
  contextPanel('context_panel'),
  actionBar('action_bar'),
  handoffSettings('handoff_settings');

  const ShellRegion(this.regionKey);

  /// The stable region key the shell uses (`ValueKey<String>`); also the axis
  /// name shared with tests.
  final String regionKey;
}

/// The emphasis a mode places on a region. Deliberately a CLOSED set with NO
/// `hidden` member — a presentation mode can down-weight a region ([muted]) or
/// up-weight it ([emphasized]) but can NEVER remove it, so authoritative status
/// is never hidden by a mode switch (FR-024).
enum RegionEmphasis { muted, normal, emphasized }

/// The per-region emphasis a single presentation mode applies. [byRegion] covers
/// EXACTLY the five [ShellRegion]s (the same regions for every mode — a mode
/// re-weights, it never adds or drops a region).
class ModeEmphasis {
  const ModeEmphasis(this.byRegion);

  /// The emphasis for each of the five regions (exhaustive over [ShellRegion]).
  final Map<ShellRegion, RegionEmphasis> byRegion;

  /// The emphasis for [region] (defaults to [RegionEmphasis.normal] defensively;
  /// the built-in maps are always exhaustive).
  RegionEmphasis of(ShellRegion region) =>
      byRegion[region] ?? RegionEmphasis.normal;
}

/// The emphasis profile for [mode] — exhaustive over the five regions. Every
/// profile covers the SAME five regions (emphasis only, never a route/region
/// change); the profiles genuinely differ so a switch changes emphasis, not
/// nothing.
///
/// * `conversation` — the talking surface: the conversation rail (and the avatar
///   stage) are emphasized.
/// * `work` — the doing surface: the context panel is emphasized.
/// * `review` — the outcome surface: the action bar is emphasized.
ModeEmphasis emphasisFor(PresentationMode mode) {
  switch (mode) {
    case PresentationMode.conversation:
      return const ModeEmphasis(<ShellRegion, RegionEmphasis>{
        ShellRegion.avatarStage: RegionEmphasis.emphasized,
        ShellRegion.conversationRail: RegionEmphasis.emphasized,
        ShellRegion.contextPanel: RegionEmphasis.muted,
        ShellRegion.actionBar: RegionEmphasis.normal,
        ShellRegion.handoffSettings: RegionEmphasis.muted,
      });
    case PresentationMode.work:
      return const ModeEmphasis(<ShellRegion, RegionEmphasis>{
        ShellRegion.avatarStage: RegionEmphasis.muted,
        ShellRegion.conversationRail: RegionEmphasis.normal,
        ShellRegion.contextPanel: RegionEmphasis.emphasized,
        ShellRegion.actionBar: RegionEmphasis.normal,
        ShellRegion.handoffSettings: RegionEmphasis.muted,
      });
    case PresentationMode.review:
      return const ModeEmphasis(<ShellRegion, RegionEmphasis>{
        ShellRegion.avatarStage: RegionEmphasis.muted,
        ShellRegion.conversationRail: RegionEmphasis.normal,
        ShellRegion.contextPanel: RegionEmphasis.normal,
        ShellRegion.actionBar: RegionEmphasis.emphasized,
        ShellRegion.handoffSettings: RegionEmphasis.normal,
      });
  }
}

/// A stable, non-color opacity weight for an emphasis (the shell renders emphasis
/// as weight, never as hue alone — FR-029 alignment). Muted regions stay fully
/// present (never hidden): the lowest weight is deliberately well above zero.
double emphasisOpacity(RegionEmphasis e) {
  switch (e) {
    case RegionEmphasis.muted:
      return 0.55;
    case RegionEmphasis.normal:
      return 0.85;
    case RegionEmphasis.emphasized:
      return 1.0;
  }
}
