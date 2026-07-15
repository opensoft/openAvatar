// The adaptive avatar-first shell — `AdaptiveAvatarShell` (T049 + T052 — US2 /
// F1; contracts/shell-and-ui.md § AdaptiveAvatarShell / Presentation modes).
//
// F1 build-out (from the M0 two-region subset, T041): FIVE persistent, reachable
// regions —
//   1. avatar_stage
//   2. conversation_rail
//   3. context_panel
//   4. action_bar
//   5. handoff_settings (handoff / settings side-sheets)
// — plus the ALWAYS-ON `AuthorityStatusStrip` (the four authoritative runtime
// axes, read-only; T050) and the three CLIENT-LOCAL presentation modes as
// view-EMPHASIS over the same regions (T051). Seeded from
// `profile.surface_default` (the AVC-12 snapshot's `presentation_mode`), the
// shell is responsive compact → kiosk, `textScaler`-aware, REFLOWS at 400% zoom
// without loss of authoritative status, and keeps persona identity CONTINUOUS
// across the rendered surfaces for the session (FR-023/FR-024/FR-026).
//
// Settled law: a presentation mode changes EMPHASIS only — never a route, never a
// hidden authoritative surface, and it preserves session / workflow / persona /
// focus / pending decision / state revision / trace across the switch (the switch
// is client-local `setState`, it NEVER re-folds or mutates the authoritative
// view-state). The client authors NO authority: it renders the read-only
// view-state and its derived avatar state; it emits no authoritative event.
//
// Presentation is DERIVED: the shell computes the avatar presentation state with
// the pure `deriveAvatarState` selector over the normalized view-state and hands
// the renderer an [AvatarInput] — the renderer sees no kernel state and owns no
// clock (the phase is injected here, 0 for the static rest frame).
//
// Reflow model: the whole shell is ONE vertical scroll (a single-direction reflow
// — the WCAG 2.2 reflow posture at 400% zoom). Every region is therefore
// reachable at every viewport size and text scale, and no fixed row can clip or
// horizontally overflow (the strip and mode switcher WRAP). The always-on strip
// is the first surface in that scroll — authoritative status is present and
// reachable at every size.
library;

import 'package:flutter/widgets.dart';

import 'package:avc_session/avc_session.dart'
    show
        AvatarPresentationState,
        NormalizedViewState,
        PresentationMode,
        deriveAvatarState;
import 'package:avatar_view/avatar_view.dart';
import 'package:avatar_view/lightweight_portrait_avatar.dart';

import 'package:app/authority_status_strip.dart';
import 'package:app/presentation_mode.dart';

/// The bundled, pinned font family the shell renders text in. The golden harness
/// (`test_config/golden_config.dart`, T044) loads the matching `.ttf` under this
/// exact family so text is frame-exact forever (locked decision 5). The real
/// production app (T088) bundles the same font as an asset.
const String kAvatarLabFontFamily = 'Roboto';

/// The session persona identity, held CONTINUOUS across the rendered surfaces for
/// the session (FR-026). Sourced from the replay's `inputs.ids`
/// (`persona_id` / `persona_version`) — never invented by the client, never
/// re-derived per surface.
@immutable
class SessionPersona {
  const SessionPersona({
    required this.id,
    required this.version,
    required this.displayName,
  });

  /// The stable persona id (e.g. `neutral.guide`). The persona surface is keyed
  /// `persona:<id>` so its continuity is a decidable assertion.
  final String id;

  /// The persona version (monotonic; part of the identity).
  final int version;

  /// The human-readable persona name shown on the persona surface.
  final String displayName;

  @override
  bool operator ==(Object other) =>
      other is SessionPersona &&
      other.id == id &&
      other.version == version &&
      other.displayName == displayName;

  @override
  int get hashCode => Object.hash(id, version, displayName);

  @override
  String toString() => 'SessionPersona($id v$version)';
}

/// A single rendered record on the conversation surface — the display shape the
/// `conversation_rail` renders. Held in `NormalizedViewState.records` (typed
/// `List<Object?>` in the pure core; the presentation layer owns this shape).
@immutable
class ViewRecord {
  const ViewRecord({required this.kind, this.fields = const <String, Object?>{}});

  /// The record kind (e.g. `session_started`, `media_authorized`).
  final String kind;

  /// The record's display fields (rendered in a deterministic key order).
  final Map<String, Object?> fields;

  @override
  bool operator ==(Object other) =>
      other is ViewRecord &&
      other.kind == kind &&
      _mapEquals(other.fields, fields);

  @override
  int get hashCode => Object.hash(kind, Object.hashAll(_sortedEntries(fields)));

  @override
  String toString() => 'ViewRecord($kind, $fields)';
}

/// The kiosk breakpoint — at or above this width the shell uses the roomier
/// kiosk metrics (a larger avatar stage, centered max-width content); below it,
/// the compact metrics. Both keep every region in the single vertical reflow.
const double _kioskBreakpoint = 900;

/// The adaptive avatar-first shell. A [StatefulWidget] because the ACTIVE
/// presentation mode is client-local state (seeded from
/// `profile.surface_default`, switched by the mode controls) — the authoritative
/// [viewState] is never mutated by a switch.
class AdaptiveAvatarShell extends StatefulWidget {
  const AdaptiveAvatarShell({
    super.key,
    required this.viewState,
    this.persona,
    this.avatar = const LightweightPortraitAvatar(),
    this.reducedMotion = false,
  });

  /// The normalized view-state the shell renders (data-model §4) — read-only.
  final NormalizedViewState viewState;

  /// The session persona (identity held continuous across surfaces; FR-026).
  /// Optional: the M0 golden path renders without one.
  final SessionPersona? persona;

  /// The avatar renderer behind the [AvatarView] seam (default: the M0
  /// [LightweightPortraitAvatar]). Swappable without changing shell logic.
  final AvatarView avatar;

  /// When set, the avatar presents a single static rest frame (phase ignored).
  final bool reducedMotion;

  @override
  State<AdaptiveAvatarShell> createState() => _AdaptiveAvatarShellState();
}

class _AdaptiveAvatarShellState extends State<AdaptiveAvatarShell> {
  /// The ACTIVE presentation mode — client-local; seeded from the view-state's
  /// `profile.surface_default` and switched by the mode controls. A switch NEVER
  /// re-folds or mutates the authoritative view-state.
  late PresentationMode _mode;

  /// Stable focus nodes for the mode controls (one per mode). Owned here so a
  /// mode switch preserves the focused control (FR-024) across the rebuild.
  late final List<FocusNode> _modeFocusNodes;

  @override
  void initState() {
    super.initState();
    _mode = widget.viewState.presentationMode;
    _modeFocusNodes = <FocusNode>[
      for (final PresentationMode m in PresentationMode.values)
        FocusNode(debugLabel: 'set_mode:${m.name}'),
    ];
  }

  @override
  void dispose() {
    for (final FocusNode node in _modeFocusNodes) {
      node.dispose();
    }
    super.dispose();
  }

  void _setMode(PresentationMode mode) {
    if (mode == _mode) {
      return;
    }
    // Client-local emphasis change ONLY — no re-fold, no route, no mutation of
    // the authoritative view-state.
    setState(() => _mode = mode);
  }

  @override
  Widget build(BuildContext context) {
    final NormalizedViewState vs = widget.viewState;
    final AvatarPresentationState derived = deriveAvatarState(vs);
    final AvatarInput input = AvatarInput(
      derivedState: derived,
      semanticsLabel: _avatarSemanticsLabel(derived),
      phase: 0.0,
      reducedMotion: widget.reducedMotion,
    );
    final ModeEmphasis emphasis = emphasisFor(_mode);

    return Directionality(
      textDirection: TextDirection.ltr,
      child: DefaultTextStyle(
        style: const TextStyle(
          fontFamily: kAvatarLabFontFamily,
          fontSize: 14,
          color: Color(0xFFE6ECF6),
          decoration: TextDecoration.none,
        ),
        child: ColoredBox(
          color: const Color(0xFF10131A),
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final bool isKiosk = constraints.maxWidth >= _kioskBreakpoint;
              final double stageHeight = isKiosk ? 320 : 220;
              final double contentMaxWidth = isKiosk ? 1120 : double.infinity;

              // ONE vertical reflow: the always-on strip, the client-local mode
              // controls + session info, then the five regions. Nothing can
              // clip / overflow; every region is reachable by scroll.
              return SingleChildScrollView(
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: contentMaxWidth),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        // --- Always-on authoritative status (read-only) -------
                        AuthorityStatusStrip(viewState: vs),
                        // --- Client-local mode controls + session info --------
                        _ShellChrome(
                          activeMode: _mode,
                          modeFocusNodes: _modeFocusNodes,
                          onSetMode: _setMode,
                          persona: widget.persona,
                          stateRevision: vs.stateRevision,
                          lastEventSequence: vs.lastEventSequence,
                        ),
                        // --- Region 1: avatar_stage ---------------------------
                        _RegionBox(
                          region: ShellRegion.avatarStage,
                          emphasis: emphasis.of(ShellRegion.avatarStage),
                          child: _AvatarStage(
                            avatar: widget.avatar,
                            input: input,
                            height: stageHeight,
                          ),
                        ),
                        // --- Region 2: conversation_rail ----------------------
                        _RegionBox(
                          region: ShellRegion.conversationRail,
                          emphasis: emphasis.of(ShellRegion.conversationRail),
                          child: _ConversationRail(
                            records: _records(vs),
                            avatarState: derived,
                          ),
                        ),
                        // --- Region 3: context_panel --------------------------
                        _RegionBox(
                          region: ShellRegion.contextPanel,
                          emphasis: emphasis.of(ShellRegion.contextPanel),
                          child: _LabelledPanel(
                            title: 'Context',
                            body: 'Workflow: ${vs.workflowProjection ?? '—'}',
                          ),
                        ),
                        // --- Region 4: action_bar -----------------------------
                        _RegionBox(
                          region: ShellRegion.actionBar,
                          emphasis: emphasis.of(ShellRegion.actionBar),
                          child: _LabelledPanel(
                            title: 'Actions',
                            body: vs.governedActionsPaused
                                ? 'Governed actions paused'
                                : 'No pending actions',
                          ),
                        ),
                        // --- Region 5: handoff_settings -----------------------
                        _RegionBox(
                          region: ShellRegion.handoffSettings,
                          emphasis: emphasis.of(ShellRegion.handoffSettings),
                          child: _LabelledPanel(
                            title: 'Handoff / Settings',
                            body: vs.handoff ? 'Handoff in progress' : 'Settings',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  /// The `records` projection as [ViewRecord]s — entries already of that type
  /// pass through; any other shape is skipped (fail-safe presentation).
  static List<ViewRecord> _records(NormalizedViewState v) => <ViewRecord>[
        for (final Object? r in v.records)
          if (r is ViewRecord) r,
      ];
}

/// The client-local shell chrome: the presentation-mode controls (emphasis only)
/// plus the session-info surfaces (active mode, persona, state revision, trace).
/// None of this is an authority axis; it is deliberately OUTSIDE the read-only
/// [AuthorityStatusStrip].
class _ShellChrome extends StatelessWidget {
  const _ShellChrome({
    required this.activeMode,
    required this.modeFocusNodes,
    required this.onSetMode,
    required this.persona,
    required this.stateRevision,
    required this.lastEventSequence,
  });

  final PresentationMode activeMode;
  final List<FocusNode> modeFocusNodes;
  final void Function(PresentationMode) onSetMode;
  final SessionPersona? persona;
  final int stateRevision;
  final int lastEventSequence;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          // --- Mode switcher (emphasis only — never a route) -----------------
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final PresentationMode mode in PresentationMode.values)
                _ModeButton(
                  mode: mode,
                  active: mode == activeMode,
                  focusNode: modeFocusNodes[mode.index],
                  onTap: () => onSetMode(mode),
                ),
            ],
          ),
          const SizedBox(height: 8),
          // --- Session info (active mode / persona / revision / trace) -------
          Wrap(
            spacing: 12,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              // The active presentation mode (emphasis marker), keyed so a switch
              // is a decidable assertion.
              Text(
                'Mode: ${activeMode.name}',
                key: ValueKey<String>('presentation_mode:${activeMode.name}'),
                style: const TextStyle(fontSize: 12, color: Color(0xFF9FB0CC)),
              ),
              if (persona != null)
                Semantics(
                  container: true,
                  label: 'Persona ${persona!.displayName}',
                  child: Text(
                    'Persona: ${persona!.displayName}',
                    key: ValueKey<String>('persona:${persona!.id}'),
                    style:
                        const TextStyle(fontSize: 12, color: Color(0xFF9FB0CC)),
                  ),
                ),
              Text(
                'rev $stateRevision',
                key: ValueKey<String>('revision:$stateRevision'),
                style: const TextStyle(fontSize: 12, color: Color(0xFF7E8CA6)),
              ),
              Text(
                'trace $lastEventSequence',
                key: ValueKey<String>('trace:$lastEventSequence'),
                style: const TextStyle(fontSize: 12, color: Color(0xFF7E8CA6)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A single presentation-mode control. A [GestureDetector] (NOT a button that
/// steals focus on tap) wrapped in a [Focus] with a stable node — so a mode
/// switch preserves the focused control (FR-024). It is client-local: tapping
/// only re-weights emphasis (never a route change).
class _ModeButton extends StatelessWidget {
  const _ModeButton({
    required this.mode,
    required this.active,
    required this.focusNode,
    required this.onTap,
  });

  final PresentationMode mode;
  final bool active;
  final FocusNode focusNode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: focusNode,
      child: Builder(
        builder: (BuildContext context) {
          final bool focused = Focus.of(context).hasFocus;
          return GestureDetector(
            key: ValueKey<String>('set_mode:${mode.name}'),
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: Semantics(
              button: true,
              selected: active,
              label: 'Presentation mode ${mode.name}',
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: active
                      ? const Color(0xFF243247)
                      : const Color(0xFF1B212D),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: focused
                        ? const Color(0xFF6FA8FF)
                        : (active
                            ? const Color(0xFF3D5A86)
                            : const Color(0xFF2C3547)),
                    width: focused ? 2 : 1,
                  ),
                ),
                child: Text(
                  // A non-color active marker (brackets — frame-exact, never a
                  // missing-glyph box) so the active mode is legible without hue.
                  active ? '[${mode.name}]' : mode.name,
                  style: TextStyle(
                    fontSize: 13,
                    color: active
                        ? const Color(0xFFE6ECF6)
                        : const Color(0xFFB9C4D6),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// A persistent shell region box — keyed by its stable region key so every
/// region is a decidable, reachable target, and emphasized/muted (never hidden)
/// per the active presentation mode.
class _RegionBox extends StatelessWidget {
  const _RegionBox({
    required this.region,
    required this.emphasis,
    required this.child,
  });

  final ShellRegion region;
  final RegionEmphasis emphasis;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      // Emphasis is a non-color weight; muted stays well above zero (never
      // hidden — authoritative status is never removed by a mode).
      opacity: emphasisOpacity(emphasis),
      child: Semantics(
        container: true,
        label: region.regionKey,
        child: Container(
          key: ValueKey<String>(region.regionKey),
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF1B212D),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFF2C3547), width: 1),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// The `avatar_stage` region content — the bounded box the avatar renderer paints
/// into (a fixed height so the portrait geometry is deterministic in the scroll).
class _AvatarStage extends StatelessWidget {
  const _AvatarStage({
    required this.avatar,
    required this.input,
    required this.height,
  });

  final AvatarView avatar;
  final AvatarInput input;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: Center(
        child: AspectRatio(
          aspectRatio: 1,
          child: avatar.build(input),
        ),
      ),
    );
  }
}

/// The `conversation_rail` region content — a labelled status header + the
/// rendered records. Text renders in the bundled pinned font (frame-exact).
class _ConversationRail extends StatelessWidget {
  const _ConversationRail({required this.records, required this.avatarState});

  final List<ViewRecord> records;
  final AvatarPresentationState avatarState;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        // Header carries the avatar state as TEXT — a non-color, screen-reader-
        // legible restatement of the presented state.
        Text(
          'Conversation — avatar: ${avatarState.name}',
          style: const TextStyle(fontSize: 13, color: Color(0xFF8FA0BC)),
        ),
        const SizedBox(height: 10),
        if (records.isEmpty)
          const Text(
            'No records yet.',
            style: TextStyle(fontSize: 14, color: Color(0xFFB9C4D6)),
          )
        else
          for (final ViewRecord r in records)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                _renderRecord(r),
                style: const TextStyle(fontSize: 14, color: Color(0xFFE6ECF6)),
              ),
            ),
      ],
    );
  }
}

/// A titled region panel (context / action / handoff-settings) — a labelled
/// surface so each of the five regions is present, reachable, and legible.
class _LabelledPanel extends StatelessWidget {
  const _LabelledPanel({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          title,
          style: const TextStyle(fontSize: 13, color: Color(0xFF8FA0BC)),
        ),
        const SizedBox(height: 6),
        Text(
          body,
          style: const TextStyle(fontSize: 14, color: Color(0xFFE6ECF6)),
        ),
      ],
    );
  }
}

/// Render one [ViewRecord] as a stable single line: `kind · k1: v1 · k2: v2`
/// with fields in sorted key order (deterministic for goldens).
String _renderRecord(ViewRecord r) {
  if (r.fields.isEmpty) return r.kind;
  final List<String> keys = r.fields.keys.toList()..sort();
  final String body =
      keys.map((String k) => '$k: ${r.fields[k]}').join(' · ');
  return '${r.kind} · $body';
}

/// The accessible label for a derived avatar state (the avatar's a11y node).
String _avatarSemanticsLabel(AvatarPresentationState s) =>
    'Avatar status: ${s.name}';

// --- deterministic map equality for ViewRecord.fields ----------------------

bool _mapEquals(Map<String, Object?> a, Map<String, Object?> b) {
  if (a.length != b.length) return false;
  for (final String k in a.keys) {
    if (!b.containsKey(k) || a[k] != b[k]) return false;
  }
  return true;
}

List<Object?> _sortedEntries(Map<String, Object?> m) {
  final List<String> keys = m.keys.toList()..sort();
  return <Object?>[for (final String k in keys) k, for (final String k in keys) m[k]];
}
