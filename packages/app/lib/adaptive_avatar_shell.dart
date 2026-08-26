// The adaptive avatar-first shell — `AdaptiveAvatarShell` (T049 + T052 — US2 /
// F1; + the US5 / F4 production a11y surfaces, T083/T084/T085; contracts/
// shell-and-ui.md § AdaptiveAvatarShell / Presentation modes; contracts/
// ci-gates.md gate v).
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
// view-EMPHASIS over the same regions (T051).
//
// F4 production a11y surfaces (T083/T084/T085), all wired HERE on the production
// shell (never the compiled-out harness, FR-028 scope):
//   * KEYBOARD-OPERABLE controls with a DETERMINISTIC focus order — the always-on
//     status strip first, then the five regions in declared order, via an
//     `OrderedTraversalPolicy` over `focus_anchor:*` nodes (FR-028);
//   * a `live_region` announcer restating the avatar state + the four axes as
//     text (`screen_reader_announcements`, FR-027);
//   * a labeled `captions_surface` rendering the spoken transcript while speaking
//     (`captions`, FR-027 — distinct from F2's caption-only confirmation);
//   * four user-facing `a11y_toggle:*` toggles (text-only, reduced-motion,
//     high-contrast, pseudo-locale), keyboard-operable, `isToggled`-flagged;
//   * a HIGH-CONTRAST theme (>= 7:1 text) applied on `MediaQuery.highContrast` or
//     the toggle; a REDUCED-MOTION signal from `MediaQuery.disableAnimations` (the
//     SAME flag the harness toggle drives, FR-032) → the avatar's static frame;
//   * the `TextOnlyAvatar` PEER surfaced when the text-only toggle is on
//     (`text_only_mode`, carrying `{derivedState, semanticsLabel, intensity}`);
//   * a PSEUDO-LOCALE transform over user-facing strings (`pseudo_locale_coverage`).
//
// Settled law: a presentation mode changes EMPHASIS only — never a route, never a
// hidden authoritative surface, and it preserves session / workflow / persona /
// focus / pending decision / state revision / trace across the switch (the switch
// is client-local `setState`, it NEVER re-folds or mutates the authoritative
// view-state). The client authors NO authority: it renders the read-only
// view-state and its derived avatar state; it emits no authoritative event. The
// a11y toggles are CLIENT-LOCAL presentation flags — never authority.
//
// Reflow model: the whole shell is ONE vertical scroll (single-direction reflow —
// the WCAG 2.2 reflow posture at 400% zoom). Every region is reachable at every
// viewport size and text scale, and no fixed row can clip or horizontally overflow
// (the strip and the mode/toggle rows WRAP). The always-on strip is the first
// surface in that scroll — authoritative status is present and reachable at every
// size, and pseudo-localized (longer) strings wrap rather than truncate.
library;

import 'package:flutter/services.dart'
    show KeyDownEvent, KeyEvent, LogicalKeyboardKey;
// TraversalEdgeBehavior / FocusScope / FocusScopeNode (the declared-controls
// keyboard-edge scope, T016/FR-009) ship with flutter/widgets.
import 'package:flutter/widgets.dart';

import 'package:avc_contracts/avc_contracts.dart'
    show ProfilePresentationMode, ResolvedPersona, StandardControl;
import 'package:avc_session/avc_session.dart'
    show
        AvatarPresentationState,
        NormalizedViewState,
        PresentationMode,
        deriveAvatarState;
import 'package:avatar_view/avatar_view.dart';
import 'package:avatar_view/lightweight_portrait_avatar.dart';
import 'package:avatar_view/text_only_avatar.dart';
import 'package:ui_kit/a11y/a11y.dart';
import 'package:ui_kit/effect_bound_confirmation.dart'
    show ConfirmationEffect, EffectBoundConfirmation;

import 'package:app/authority_status_strip.dart';
import 'package:app/avatar_profile.dart' show presentationModeOf;
import 'package:app/localization/pseudo_locale.dart';
import 'package:app/presentation_mode.dart';

/// The bundled, pinned font family the shell renders text in. The golden harness
/// (`package:golden_config/golden_config.dart`, T044) loads the matching `.ttf`
/// under this exact family so text is frame-exact forever (locked decision 5).
/// The real production app (T088) bundles the same font as an asset.
const String kAvatarLabFontFamily = 'Roboto';

/// The ordered flags of the four production a11y toggles (declared order = focus
/// order within the toggle row). Each is surfaced as `a11y_toggle:<flag>`.
const List<String> kA11yToggleFlags = <String>[
  'text_only',
  'reduced_motion',
  'high_contrast',
  'pseudo_locale',
];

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

/// THE conversion from a loaded bundle's resolved catalog entry
/// ([ResolvedPersona], the pure avc_contracts value) onto the app-layer
/// [SessionPersona] the shell renders — field-for-field (data-model §1:
/// avc_contracts stays SessionPersona-free, so the APP owns the conversion).
///
/// ONE conversion site, deliberately: BOTH entrypoints (production `main.dart`
/// and the `XF_LAB` `main_lab.dart`) resolve rendered persona identity through
/// this function, so identity can only ever arrive as bundle DATA. Returns null
/// for a null input (a profile declaring no `persona_reference`): the client
/// MUST NOT invent persona identity (FR-007; profile-driven-presentation § the
/// neutral client hardcodes no domain identity). No literal persona id, version,
/// or display name is authored anywhere in this repository's source.
SessionPersona? sessionPersonaOf(ResolvedPersona? persona) => persona == null
    ? null
    : SessionPersona(
        id: persona.id,
        version: persona.version,
        displayName: persona.displayName,
      );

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
/// presentation mode AND the client-local a11y toggles are client-local state —
/// the authoritative [viewState] is never mutated by a switch/toggle.
class AdaptiveAvatarShell extends StatefulWidget {
  const AdaptiveAvatarShell({
    super.key,
    required this.viewState,
    this.persona,
    this.avatar = const LightweightPortraitAvatar(),
    this.reducedMotion = false,
    this.profilePersona,
    this.profileHandoffRoles,
    this.profileStandardControls,
    this.profileSupportedEmphases,
    this.profileA11yToggleSeeds,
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
  /// ORed with `MediaQuery.disableAnimations` and the reduced-motion toggle.
  final bool reducedMotion;

  // --- T016/T017/T019 domain-profile seam (data-model §5; US1) ---------------
  //
  // All five parameters are OPTIONAL and default null ⇒ BYTE-IDENTICAL naked
  // rendering (FR-002 zero-regression law): every profile-derived region
  // falls back to exactly today's chrome when its parameter is absent.

  /// The RESOLVED persona identity from the loaded bundle's catalog entry
  /// (FR-007), already converted to the app-layer type by the caller. Rendered
  /// with today's continuity guarantees — keyed `persona:<id>`, display name
  /// as visible text, surviving emphasis switches. Takes precedence over the
  /// replay-sourced [persona] when both are supplied (a loaded bundle is the
  /// distribution's declared identity).
  final SessionPersona? profilePersona;

  /// The DECLARED patient-facing handoff roles (FR-008), rendered verbatim in
  /// DECLARED order inside the `handoff_settings` region. Null ⇒ today's fixed
  /// panel; present-empty ⇒ curated-empty panel (the escalation-only target
  /// vocabulary can never appear here — it is not part of the consumed subset).
  final List<String>? profileHandoffRoles;

  /// The DECLARED standard controls (FR-009). Implemented entries render
  /// enabled + keyboard-operable, keyed `profile_control:<id>`; unimplemented
  /// entries render DISABLED-with-explanation (their exact
  /// `fallbackExplanation` as visible text), perform no action on tap, and
  /// never take focus between working controls. Null ⇒ today's fixed bar.
  final List<StandardControl>? profileStandardControls;

  /// The DECLARED emphasis-switcher allowlist (FR-006; clarify R2), offered in
  /// DECLARED order. Null ⇒ the full neutral set (`PresentationMode.values`).
  /// Presentation-only: an emphasis switch never touches authority.
  final List<ProfilePresentationMode>? profileSupportedEmphases;

  /// STARTING values for the EXISTING a11y toggles (T019 — research R6
  /// ONE-source law), keyed by the `kA11yToggleFlags` vocabulary; derived by
  /// the caller via `a11yToggleSeedsOf`. Consumed as initial toggle state only
  /// — user toggles keep working unchanged, including below the seeded
  /// baseline (no clamp, no reversion; FR-012 sovereignty). Null/absent keys ⇒
  /// today's all-off start.
  final Map<String, bool>? profileA11yToggleSeeds;

  @override
  State<AdaptiveAvatarShell> createState() => _AdaptiveAvatarShellState();
}

class _AdaptiveAvatarShellState extends State<AdaptiveAvatarShell> {
  /// The ACTIVE presentation mode — client-local; seeded from the view-state's
  /// `profile.surface_default` and switched by the mode controls. A switch NEVER
  /// re-folds or mutates the authoritative view-state.
  late PresentationMode _mode;

  /// The client-local a11y toggle flags (text_only / reduced_motion /
  /// high_contrast / pseudo_locale). Presentation flags only — never authority.
  ///
  /// T019 ONE-source seeding: the STARTING values come from
  /// [AdaptiveAvatarShell.profileA11yToggleSeeds] when a bundle declares an
  /// accessibility baseline — behind these SAME flags, never a parallel
  /// channel. Absent seeds default to today's all-off start; user toggles keep
  /// working unchanged afterwards (FR-012 sovereignty).
  late final Map<String, bool> _toggles;

  /// Stable focus nodes for the DECLARED standard controls' IMPLEMENTED
  /// entries (T016), keyed by control id. Unimplemented entries are rendered
  /// disabled WITHOUT a node, so they can never take focus between working
  /// controls (FR-009). Owned here so they survive rebuilds and are disposed.
  late final Map<String, FocusNode> _profileControlFocusNodes;

  /// The keyboard-edge SCOPE of the declared-controls row (T016 — FR-009):
  /// mounted ONLY when a bundle declares controls. `TraversalEdgeBehavior.stop`
  /// parks Tab on the row's edge working control instead of cycling the whole
  /// chrome, so a Tab walk visits exactly the working controls in DECLARED
  /// order and the disabled entries can never reappear between them. Null in
  /// naked mode ⇒ today's focus behavior byte-identical.
  late final FocusScopeNode? _profileControlsScope;

  /// Stable focus nodes for the mode controls (one per mode). Owned here so a
  /// mode switch preserves the focused control (FR-024) across the rebuild.
  late final List<FocusNode> _modeFocusNodes;

  /// The deterministic keyboard focus ANCHORS (FR-028): the always-on status
  /// strip first, then each of the five regions. Owned here so they are stable
  /// across rebuilds (focus is never dropped by a view-state update).
  late final FocusNode _statusAnchor;
  late final Map<ShellRegion, FocusNode> _regionAnchors;

  /// The invoking control the effect-bound confirmation RETURNS focus to on
  /// close (modal a11y). Owned here so it is stable across rebuilds.
  late final FocusNode _confirmationReturnFocus;

  @override
  void initState() {
    super.initState();
    _mode = widget.viewState.presentationMode;
    _toggles = <String, bool>{
      for (final String f in kA11yToggleFlags)
        f: widget.profileA11yToggleSeeds?[f] ?? false,
    };
    _profileControlFocusNodes = <String, FocusNode>{
      for (final StandardControl c in widget.profileStandardControls ??
          const <StandardControl>[])
        if (c.implemented) c.id: FocusNode(debugLabel: 'profile_control:${c.id}'),
    };
    _profileControlsScope = widget.profileStandardControls == null
        ? null
        : FocusScopeNode(
            debugLabel: 'profile_controls_scope',
            traversalEdgeBehavior: TraversalEdgeBehavior.stop,
          );
    _modeFocusNodes = <FocusNode>[
      for (final PresentationMode m in PresentationMode.values)
        FocusNode(debugLabel: 'set_mode:${m.name}'),
    ];
    _statusAnchor = FocusNode(debugLabel: 'focus_anchor:status_strip');
    _regionAnchors = <ShellRegion, FocusNode>{
      for (final ShellRegion r in ShellRegion.values)
        r: FocusNode(debugLabel: 'focus_anchor:${r.regionKey}'),
    };
    _confirmationReturnFocus =
        FocusNode(debugLabel: 'confirmation_return_focus');
  }

  @override
  void dispose() {
    for (final FocusNode node in _modeFocusNodes) {
      node.dispose();
    }
    for (final FocusNode node in _profileControlFocusNodes.values) {
      node.dispose();
    }
    _profileControlsScope?.dispose();
    _statusAnchor.dispose();
    for (final FocusNode node in _regionAnchors.values) {
      node.dispose();
    }
    _confirmationReturnFocus.dispose();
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

  void _setToggle(String flag, bool value) {
    if (_toggles[flag] == value) {
      return;
    }
    setState(() => _toggles[flag] = value);
  }

  @override
  Widget build(BuildContext context) {
    final MediaQueryData mq = MediaQuery.of(context);
    final NormalizedViewState vs = widget.viewState;
    final AvatarPresentationState derived = deriveAvatarState(vs);

    // --- Client-local a11y flags (production surface honours the platform flags
    // AND the user-facing toggles; the harness drives the SAME flags, FR-032). ---
    final bool reducedMotion =
        widget.reducedMotion || mq.disableAnimations || _toggles['reduced_motion']!;
    final bool highContrast = mq.highContrast || _toggles['high_contrast']!;
    final bool pseudo =
        _toggles['pseudo_locale']! || PseudoLocaleScope.enabledOf(context);
    final bool textOnly = _toggles['text_only']!;

    final A11yPalette palette = A11yPalette.forContrast(highContrast: highContrast);
    String tr(String s) => pseudo ? pseudoLocalize(s) : s;

    final AvatarInput input = AvatarInput(
      derivedState: derived,
      semanticsLabel: _avatarSemanticsLabel(derived),
      phase: 0.0,
      reducedMotion: reducedMotion,
    );
    final ModeEmphasis emphasis = emphasisFor(_mode);

    // --- T016/T017 profile-derived surfaces (null ⇒ byte-identical today) ---
    // The rendered persona identity: the bundle-resolved entry wins when a
    // profile is loaded; the replay-sourced channel otherwise (unchanged).
    final SessionPersona? persona = widget.profilePersona ?? widget.persona;
    // The emphasis-switcher OFFER SET (FR-006; clarify R2): exactly the
    // declared supported emphases in DECLARED order when loaded; the FULL
    // neutral set otherwise. Presentation-only — never an authority axis.
    final List<PresentationMode> offeredModes = <PresentationMode>[
      ...(widget.profileSupportedEmphases == null
          ? PresentationMode.values
          : <PresentationMode>[
              for (final ProfilePresentationMode m
                  in widget.profileSupportedEmphases!)
                presentationModeOf(m),
            ]),
    ];

    return Directionality(
      textDirection: TextDirection.ltr,
      child: DefaultTextStyle(
        style: TextStyle(
          fontFamily: kAvatarLabFontFamily,
          fontSize: 14,
          color: palette.foreground,
          decoration: TextDecoration.none,
        ),
        child: ColoredBox(
          color: palette.background,
          child: FocusTraversalGroup(
            // Deterministic focus order over the `focus_anchor:*` nodes + the
            // interspersed mode/toggle controls (FR-028).
            policy: OrderedTraversalPolicy(),
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                final bool isKiosk = constraints.maxWidth >= _kioskBreakpoint;
                final double stageHeight = isKiosk ? 320 : 220;
                final double contentMaxWidth = isKiosk ? 1120 : double.infinity;

                // ONE vertical reflow: the always-on strip, the live-region
                // announcer, the client-local mode + a11y controls, then the five
                // regions. Nothing can clip / overflow; every region reachable.
                return SingleChildScrollView(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: contentMaxWidth),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          // --- Production a11y toggles (top toolbar) ------------
                          // VISUALLY first so they stay reachable/operable even at
                          // 400% zoom (the status strip is large under 4x zoom);
                          // the DETERMINISTIC focus order still visits the status
                          // strip FIRST via the OrderedTraversalPolicy (FR-028).
                          _A11yToggleBar(
                            toggles: _toggles,
                            onToggle: _setToggle,
                            tr: tr,
                          ),
                          // --- Always-on authoritative status (read-only) -------
                          // Anchor #1 in the deterministic focus order.
                          FocusTraversalOrder(
                            order: const NumericFocusOrder(1),
                            child: Focus(
                              focusNode: _statusAnchor,
                              child: AuthorityStatusStrip(viewState: vs),
                            ),
                          ),
                          // --- Live-region announcer (screen_reader) ------------
                          LiveRegionAnnouncer(
                            message: _liveRegionMessage(vs, derived),
                          ),
                          // --- Client-local mode controls + session info --------
                          _ShellChrome(
                            activeMode: _mode,
                            offeredModes: offeredModes,
                            modeFocusNodes: _modeFocusNodes,
                            onSetMode: _setMode,
                            persona: persona,
                            stateRevision: vs.stateRevision,
                            lastEventSequence: vs.lastEventSequence,
                          ),
                          // --- Region 1: avatar_stage ---------------------------
                          _RegionBox(
                            region: ShellRegion.avatarStage,
                            emphasis: emphasis.of(ShellRegion.avatarStage),
                            anchor: _regionAnchors[ShellRegion.avatarStage]!,
                            order: 30,
                            child: _AvatarStage(
                              avatar: widget.avatar,
                              input: input,
                              height: stageHeight,
                              textOnly: textOnly,
                            ),
                          ),
                          // --- Region 2: conversation_rail ----------------------
                          _RegionBox(
                            region: ShellRegion.conversationRail,
                            emphasis: emphasis.of(ShellRegion.conversationRail),
                            anchor: _regionAnchors[ShellRegion.conversationRail]!,
                            order: 40,
                            child: _ConversationRail(
                              records: _records(vs),
                              avatarState: derived,
                              showCaptions:
                                  derived == AvatarPresentationState.speaking,
                              spokenTranscript: _spokenTranscript(_records(vs)),
                              tr: tr,
                            ),
                          ),
                          // --- Region 3: context_panel --------------------------
                          _RegionBox(
                            region: ShellRegion.contextPanel,
                            emphasis: emphasis.of(ShellRegion.contextPanel),
                            anchor: _regionAnchors[ShellRegion.contextPanel]!,
                            order: 50,
                            child: _ContextPanel(
                              workflowProjection: vs.workflowProjection,
                              askedSlots: vs.askedSlots,
                              filledSlots: vs.filledSlots,
                              tr: tr,
                            ),
                          ),
                          // --- Region 4: action_bar -----------------------------
                          _RegionBox(
                            region: ShellRegion.actionBar,
                            emphasis: emphasis.of(ShellRegion.actionBar),
                            anchor: _regionAnchors[ShellRegion.actionBar]!,
                            order: 60,
                            child: _ActionBar(
                              governedActionsPaused: vs.governedActionsPaused,
                              outcomeSlot: vs.outcomeSlot,
                              commandResults: vs.commandResults,
                              pendingConfirmation: vs.pendingConfirmation,
                              confirmationReturnFocus: _confirmationReturnFocus,
                              standardControls: widget.profileStandardControls,
                              controlFocusNodes: _profileControlFocusNodes,
                              controlsScope: _profileControlsScope,
                              tr: tr,
                            ),
                          ),
                          // --- Region 5: handoff_settings -----------------------
                          _RegionBox(
                            region: ShellRegion.handoffSettings,
                            emphasis: emphasis.of(ShellRegion.handoffSettings),
                            anchor: _regionAnchors[ShellRegion.handoffSettings]!,
                            order: 70,
                            child: widget.profileHandoffRoles == null
                                // Naked mode (or omitted declaration, FR-013):
                                // EXACTLY today's fixed panel.
                                ? _LabelledPanel(
                                    title: tr('Handoff / Settings'),
                                    body: tr(vs.handoff
                                        ? 'Handoff in progress'
                                        : 'Settings'),
                                  )
                                // Loaded bundle declares the patient-facing
                                // roles (FR-008): rendered VERBATIM in
                                // DECLARED order. Escalation-only targets can
                                // never appear — they are not part of the
                                // consumed subset this seam receives.
                                : _HandoffRolesPanel(
                                    roles: widget.profileHandoffRoles!,
                                    handoffInProgress: vs.handoff,
                                    tr: tr,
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
      ),
    );
  }

  /// The `records` projection as [ViewRecord]s — entries already of that type
  /// pass through; any other shape is skipped (fail-safe presentation).
  static List<ViewRecord> _records(NormalizedViewState v) => <ViewRecord>[
        for (final Object? r in v.records)
          if (r is ViewRecord) r,
      ];

  /// The spoken transcript captioned while speaking — the concatenated `text`
  /// fields of the assistant/message records (the avatar's spoken content).
  static String _spokenTranscript(List<ViewRecord> records) {
    final List<String> parts = <String>[
      for (final ViewRecord r in records)
        if (r.fields['text'] is String) r.fields['text']! as String,
    ];
    return parts.join(' ');
  }

  /// The live-region message: the avatar state + the four authoritative axes,
  /// restated as text (FR-027 — the announcer conveys each status change).
  static String _liveRegionMessage(
    NormalizedViewState v,
    AvatarPresentationState derived,
  ) =>
      'Avatar ${derived.name}. '
      'Session ${v.sessionLifecycle ?? 'none'}, '
      'control ${v.controlState.name}, '
      'media ${v.mediaState}, '
      'workflow ${v.workflowProjection ?? 'none'}.';
}

/// The production a11y toggle toolbar (text-only / reduced-motion / high-contrast
/// / pseudo-locale) — the F4 required-control set (FR-028). Rendered at the visual
/// TOP of the shell so it stays on-screen/tappable even at 400% zoom; its focus
/// order (20–23) still falls AFTER the always-on status strip (1) and the mode
/// switcher (10–12) under the OrderedTraversalPolicy. Client-local presentation
/// flags — never an authority axis.
class _A11yToggleBar extends StatelessWidget {
  const _A11yToggleBar({
    required this.toggles,
    required this.onToggle,
    required this.tr,
  });

  final Map<String, bool> toggles;
  final void Function(String flag, bool value) onToggle;
  final String Function(String) tr;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: <Widget>[
          for (int i = 0; i < kA11yToggleFlags.length; i++)
            FocusTraversalOrder(
              order: NumericFocusOrder(20.0 + i),
              child: A11yToggle(
                flag: kA11yToggleFlags[i],
                label: tr(_toggleLabel(kA11yToggleFlags[i])),
                value: toggles[kA11yToggleFlags[i]]!,
                onChanged: (bool v) => onToggle(kA11yToggleFlags[i], v),
              ),
            ),
        ],
      ),
    );
  }

  static String _toggleLabel(String flag) {
    switch (flag) {
      case 'text_only':
        return 'Text-only';
      case 'reduced_motion':
        return 'Reduced motion';
      case 'high_contrast':
        return 'High contrast';
      case 'pseudo_locale':
        return 'Pseudo-locale';
      default:
        return flag;
    }
  }
}

/// The client-local shell chrome: the presentation-mode controls (emphasis only)
/// plus the session-info surfaces. None of this is an authority axis; it is
/// deliberately OUTSIDE the read-only [AuthorityStatusStrip].
class _ShellChrome extends StatelessWidget {
  const _ShellChrome({
    required this.activeMode,
    required this.offeredModes,
    required this.modeFocusNodes,
    required this.onSetMode,
    required this.persona,
    required this.stateRevision,
    required this.lastEventSequence,
  });

  final PresentationMode activeMode;

  /// The emphasis-switcher offer set, in render/traversal order: exactly the
  /// declared supported emphases in DECLARED order when a bundle loads
  /// (curation allowlist — FR-006; clarify R2), or the full neutral set in
  /// naked mode. An emphasis switch is client-local emphasis ONLY.
  final List<PresentationMode> offeredModes;

  final List<FocusNode> modeFocusNodes;
  final void Function(PresentationMode) onSetMode;
  final SessionPersona? persona;
  final int stateRevision;
  final int lastEventSequence;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          // --- Mode switcher (emphasis only — never a route) -----------------
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (int i = 0; i < offeredModes.length; i++)
                FocusTraversalOrder(
                  order: NumericFocusOrder(10.0 + i),
                  child: _ModeButton(
                    mode: offeredModes[i],
                    active: offeredModes[i] == activeMode,
                    focusNode: modeFocusNodes[offeredModes[i].index],
                    onActivate: () => onSetMode(offeredModes[i]),
                  ),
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
/// switch preserves the focused control (FR-024) — made KEYBOARD-OPERABLE via an
/// Enter/Space key handler (FR-027 `keyboard_operation`). Client-local: activating
/// only re-weights emphasis (never a route change).
class _ModeButton extends StatelessWidget {
  const _ModeButton({
    required this.mode,
    required this.active,
    required this.focusNode,
    required this.onActivate,
  });

  final PresentationMode mode;
  final bool active;
  final FocusNode focusNode;
  final VoidCallback onActivate;

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: focusNode,
      onKeyEvent: (FocusNode node, KeyEvent event) {
        if (event is KeyDownEvent &&
            (event.logicalKey == LogicalKeyboardKey.enter ||
                event.logicalKey == LogicalKeyboardKey.space)) {
          onActivate();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Builder(
        builder: (BuildContext context) {
          final bool focused = Focus.of(context).hasFocus;
          return GestureDetector(
            key: ValueKey<String>('set_mode:${mode.name}'),
            behavior: HitTestBehavior.opaque,
            onTap: onActivate,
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
                    decoration: TextDecoration.none,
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
/// region is a decidable, reachable target; emphasized/muted (never hidden) per
/// the active presentation mode; and carrying a keyboard focus ANCHOR (its
/// [anchor] node, debug-labelled `focus_anchor:<regionKey>`) ordered via
/// [order] so Tab visits the five regions in declared order (FR-028).
class _RegionBox extends StatelessWidget {
  const _RegionBox({
    required this.region,
    required this.emphasis,
    required this.anchor,
    required this.order,
    required this.child,
  });

  final ShellRegion region;
  final RegionEmphasis emphasis;
  final FocusNode anchor;
  final double order;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return FocusTraversalOrder(
      order: NumericFocusOrder(order),
      child: Focus(
        focusNode: anchor,
        child: Opacity(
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
        ),
      ),
    );
  }
}

/// The `avatar_stage` region content — the bounded box the avatar renderer paints
/// into. When [textOnly] is set, the [TextOnlyAvatar] PEER renders (a labeled
/// status surface carrying all avatar semantics); otherwise the portrait renderer
/// paints into a fixed-height square so its geometry is deterministic.
class _AvatarStage extends StatelessWidget {
  const _AvatarStage({
    required this.avatar,
    required this.input,
    required this.height,
    required this.textOnly,
  });

  final AvatarView avatar;
  final AvatarInput input;
  final double height;
  final bool textOnly;

  @override
  Widget build(BuildContext context) {
    if (textOnly) {
      // The PEER renderer — natural height (no square box) so it never clips.
      return Align(
        alignment: Alignment.topLeft,
        child: const TextOnlyAvatar().build(input),
      );
    }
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

/// The `conversation_rail` region content — a labelled status header, the
/// rendered records, and (while speaking) the labeled `captions_surface` spoken
/// transcript. Text renders in the bundled pinned font (frame-exact).
class _ConversationRail extends StatelessWidget {
  const _ConversationRail({
    required this.records,
    required this.avatarState,
    required this.showCaptions,
    required this.spokenTranscript,
    required this.tr,
  });

  final List<ViewRecord> records;
  final AvatarPresentationState avatarState;
  final bool showCaptions;
  final String spokenTranscript;
  final String Function(String) tr;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        // Header carries the avatar state as TEXT — a non-color, screen-reader-
        // legible restatement of the presented state.
        Text(
          tr('Conversation — avatar: ${avatarState.name}'),
          style: const TextStyle(fontSize: 13, color: Color(0xFF8FA0BC)),
        ),
        const SizedBox(height: 10),
        if (records.isEmpty)
          Text(
            tr('No records yet.'),
            style: const TextStyle(fontSize: 14, color: Color(0xFFB9C4D6)),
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
        // The labeled captions surface — present iff speaking (FR-027 captions).
        if (showCaptions)
          CaptionsSurface(
            label: tr('Captions'),
            transcript: spokenTranscript,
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

/// The `context_panel` region content — the workflow projection plus (when the
/// intake fixture carries them) the asked / filled workflow slots. The slot rows
/// render ONLY when non-empty, so a non-intake view-state is visually unchanged
/// (the released goldens are unaffected).
class _ContextPanel extends StatelessWidget {
  const _ContextPanel({
    required this.workflowProjection,
    required this.askedSlots,
    required this.filledSlots,
    required this.tr,
  });

  final Object? workflowProjection;
  final List<Object?> askedSlots;
  final List<Object?> filledSlots;
  final String Function(String) tr;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          tr('Context'),
          style: const TextStyle(fontSize: 13, color: Color(0xFF8FA0BC)),
        ),
        const SizedBox(height: 6),
        Text(
          tr('Workflow: ${workflowProjection ?? '—'}'),
          style: const TextStyle(fontSize: 14, color: Color(0xFFE6ECF6)),
        ),
        if (askedSlots.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              tr('Asked: ${_joinSlots(askedSlots)}'),
              key: const ValueKey<String>('workflow:asked_slots'),
              style: const TextStyle(fontSize: 13, color: Color(0xFFB9C4D6)),
            ),
          ),
        if (filledSlots.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              tr('Filled: ${_joinSlots(filledSlots)}'),
              key: const ValueKey<String>('workflow:filled_slots'),
              style: const TextStyle(fontSize: 13, color: Color(0xFFB9C4D6)),
            ),
          ),
      ],
    );
  }
}

/// The `action_bar` region content — the governed-action status plus (when the
/// intake fixture carries them) the terminal OUTCOME SLOT, the no-double-apply
/// COMMAND-RESULTS ledger, and the effect-bound PENDING CONFIRMATION. Every
/// intake surface renders ONLY when its axis is populated, so a non-intake
/// view-state is visually unchanged (the released goldens are unaffected). The
/// shell authors no authority: the confirmation's callbacks are inert (the
/// read-only replay client emits no authoritative decision).
class _ActionBar extends StatelessWidget {
  const _ActionBar({
    required this.governedActionsPaused,
    required this.outcomeSlot,
    required this.commandResults,
    required this.pendingConfirmation,
    required this.confirmationReturnFocus,
    this.standardControls,
    this.controlFocusNodes = const <String, FocusNode>{},
    this.controlsScope,
    required this.tr,
  });

  final bool governedActionsPaused;
  final Map<String, Object?>? outcomeSlot;
  final List<Object?> commandResults;
  final Map<String, Object?>? pendingConfirmation;
  final FocusNode confirmationReturnFocus;

  /// The DECLARED standard controls (T016 — FR-009), or null for today's fixed
  /// bar. Rendered in DECLARED order beneath the event-driven governed-action
  /// projections: implemented entries enabled + keyboard-operable; others
  /// disabled-with-explanation.
  final List<StandardControl>? standardControls;

  /// The shell-owned focus nodes for the IMPLEMENTED control ids (see
  /// [_AdaptiveAvatarShellState._profileControlFocusNodes]).
  final Map<String, FocusNode> controlFocusNodes;

  /// The keyboard-edge scope of the declared-controls row (see
  /// [_AdaptiveAvatarShellState._profileControlsScope]); null ⇒ no scope is
  /// mounted (naked mode).
  final FocusScopeNode? controlsScope;

  final String Function(String) tr;

  @override
  Widget build(BuildContext context) {
    final Map<String, Object?>? slot = outcomeSlot;
    final Map<String, Object?>? pending = pendingConfirmation;
    // ATTACH the effect-bound confirmation's return-focus node to the action-bar
    // surface that HOSTS the confirmation (F4). Without a mounting Focus widget the
    // node is orphaned, so `EffectBoundConfirmation`'s cancel/Escape
    // `returnFocusTo.requestFocus()` is a no-op and the modal a11y "return focus to
    // the invoking control" contract silently breaks. `skipTraversal: true` keeps
    // the region out of the deterministic Tab order (FR-028) while remaining a
    // programmatic focus target for dismissal.
    return Focus(
      focusNode: confirmationReturnFocus,
      skipTraversal: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
        Text(
          tr('Actions'),
          style: const TextStyle(fontSize: 13, color: Color(0xFF8FA0BC)),
        ),
        const SizedBox(height: 6),
        Text(
          tr(governedActionsPaused
              ? 'Governed actions paused'
              : 'No pending actions'),
          style: const TextStyle(fontSize: 14, color: Color(0xFFE6ECF6)),
        ),
        // --- Terminal outcome slot (completed OR withdrawn/cancelled) ---------
        if (slot != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Container(
              key: const ValueKey<String>('outcome_slot'),
              width: double.infinity,
              child: Text(
                // A non-color, glyph-based marker distinguishes the completed
                // terminal ([done]) from a withdrawn / cancelled one ([ended]).
                tr('${_outcomeMarker(slot)} ${_renderOutcomeSlot(slot)}'),
                style: const TextStyle(fontSize: 13, color: Color(0xFFB9C4D6)),
              ),
            ),
          ),
        // --- The no-double-apply command-results ledger ----------------------
        if (commandResults.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Column(
              key: const ValueKey<String>('command_results'),
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  tr('Command results'),
                  style:
                      const TextStyle(fontSize: 12, color: Color(0xFF8FA0BC)),
                ),
                for (int i = 0; i < commandResults.length; i++)
                  Text(
                    tr(_renderCommandResult(commandResults[i])),
                    key: ValueKey<String>('command_result:$i'),
                    style: const TextStyle(
                        fontSize: 13, color: Color(0xFFB9C4D6)),
                  ),
              ],
            ),
          ),
        // --- Effect-bound pending confirmation (AVC-06) ----------------------
        if (pending != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: EffectBoundConfirmation(
              effect: _confirmationEffect(pending, tr),
              returnFocusTo: confirmationReturnFocus,
              // The read-only replay client authors NO authority — the decision
              // callbacks are inert (no authoritative event is emitted here).
              onConfirm: (_) {},
              onCancel: () {},
              onAnnounce: (_) {},
            ),
          ),
        // --- DECLARED standard controls (T016 — FR-009) ----------------------
        // Rendered only when a bundle loads and declares the block; every
        // declared entry renders in DECLARED order (never-silently-missing):
        // implemented ⇒ enabled + keyboard-operable; unimplemented ⇒ DISABLED
        // with its exact fallback explanation visible, tap-inert, and outside
        // the working controls' focus order. The row lives in its OWN
        // keyboard-edge scope (`TraversalEdgeBehavior.stop`) so Tab parks on
        // its edge working control — a walk visits exactly the declared
        // working set in declared order, and disabled entries can never
        // reappear between them.
        if (standardControls != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            // The row's OWN keyboard-edge scope (`TraversalEdgeBehavior.stop`,
            // see [_AdaptiveAvatarShellState._profileControlsScope]): once Tab
            // enters the declared set, it visits exactly the working entries
            // in declared order and PARKS on the edge control instead of
            // cycling the surrounding chrome — disabled entries can never
            // reappear between working ones.
            child: FocusScope(
              node: controlsScope,
              child: Column(
                key: const ValueKey<String>('profile_controls'),
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    tr('Declared controls'),
                    style:
                        const TextStyle(fontSize: 12, color: Color(0xFF8FA0BC)),
                  ),
                  const SizedBox(height: 6),
                  for (int i = 0; i < standardControls!.length; i++)
                    if (!standardControls![i].implemented)
                      _ProfileControl(
                        control: standardControls![i],
                        focusNode: null,
                        tr: tr,
                      )
                    else
                      FocusTraversalOrder(
                        order: NumericFocusOrder(80.0 + i),
                        child: _ProfileControl(
                          control: standardControls![i],
                          focusNode: controlFocusNodes[standardControls![i].id],
                          tr: tr,
                        ),
                      ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One DECLARED standard-control entry (T016 — FR-009; US1 scenario 4), keyed
/// `ValueKey<String>('profile_control:<id>')`.
///
/// IMPLEMENTED ([StandardControl.implemented]): rendered ENABLED — the
/// semantics node carries `hasEnabledState` + `isEnabled` — keyboard-operable
/// via Enter/Space with a shell-owned stable node, and visibly focused per the
/// toggle convention.
///
/// UNIMPLEMENTED: rendered VISIBLY DISABLED (`hasEnabledState` on,
/// `isEnabled` off) showing its EXACT [StandardControl.fallbackExplanation] as
/// standalone visible text, performing NO action on tap, and carrying NO focus
/// node so it never disturbs the traversal order of working controls
/// (disabled-with-explanation, never silently missing, never falsely enabled).
class _ProfileControl extends StatelessWidget {
  const _ProfileControl({
    required this.control,
    required this.focusNode,
    required this.tr,
  });

  final StandardControl control;
  final FocusNode? focusNode;
  final String Function(String) tr;

  Widget _row(BuildContext context, bool focused) {
    final bool implemented = control.implemented;
    return GestureDetector(
      // No `onTap` when unimplemented: the entry performs NOTHING on tap
      // (a disabled entry is inert, not a hidden action).
      onTap: implemented ? () {} : null,
      behavior: HitTestBehavior.opaque,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: implemented ? const Color(0xFF243247) : const Color(0xFF1B212D),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: focused
                ? const Color(0xFF6FA8FF)
                : (implemented
                    ? const Color(0xFF3D5A86)
                    : const Color(0xFF2C3547)),
            // A VISIBLE focus indicator (thicker border), per convention.
            width: focused ? 2 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              // The declared id as the label (an identifier — rendered
              // verbatim, never localized).
              '${implemented ? '' : '[disabled] '}${control.id}',
              style: TextStyle(
                fontSize: 13,
                color: implemented
                    ? const Color(0xFFE6ECF6)
                    : const Color(0xFF7E8CA6),
                decoration: TextDecoration.none,
              ),
            ),
            if (!implemented)
              Text(
                // The EXACT fallback explanation, standalone and verbatim
                // (find.text-exact per the seam contract).
                control.fallbackExplanation,
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF9FB0CC),
                  decoration: TextDecoration.none,
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool implemented = control.implemented;

    if (!implemented) {
      return Semantics(
        key: ValueKey<String>('profile_control:${control.id}'),
        container: true,
        button: true,
        enabled: false,
        label: control.id,
        // NO Focus wrapper: an unimplemented entry never takes focus between
        // working controls (FR-009 traversal-order assertion).
        child: _row(context, false),
      );
    }

    // Keyboard-operable (FR-027 posture): Enter/Space activates, mirroring the
    // mode-button convention. Activation performs the client-local control
    // gesture only — it emits no authoritative event from this read-only
    // surface (the command-submit path rides the session transport seam).
    return Semantics(
      key: ValueKey<String>('profile_control:${control.id}'),
      container: true,
      button: true,
      enabled: true,
      label: control.id,
      child: Focus(
        focusNode: focusNode,
        onKeyEvent: (FocusNode node, KeyEvent event) {
          if (event is KeyDownEvent &&
              (event.logicalKey == LogicalKeyboardKey.enter ||
                  event.logicalKey == LogicalKeyboardKey.space)) {
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Builder(
          builder: (BuildContext innerContext) =>
              _row(innerContext, Focus.of(innerContext).hasFocus),
        ),
      ),
    );
  }
}

/// The `handoff_settings` region content when a loaded bundle DECLARES its
/// patient-facing roles (T016 — FR-008): the roles rendered VERBATIM, one row
/// each, in DECLARED order (deterministic render order = declared order). The
/// escalation-only target vocabulary can never appear here by construction —
/// it is not part of the consumed subset this seam receives (schema-paths M-4).
class _HandoffRolesPanel extends StatelessWidget {
  const _HandoffRolesPanel({
    required this.roles,
    required this.handoffInProgress,
    required this.tr,
  });

  final List<String> roles;
  final bool handoffInProgress;
  final String Function(String) tr;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          tr('Handoff / Settings'),
          style: const TextStyle(fontSize: 13, color: Color(0xFF8FA0BC)),
        ),
        const SizedBox(height: 6),
        Text(
          tr(handoffInProgress ? 'Handoff in progress' : 'Settings'),
          style: const TextStyle(fontSize: 14, color: Color(0xFFE6ECF6)),
        ),
        const SizedBox(height: 8),
        Text(
          tr('Offered handoff roles'),
          style: const TextStyle(fontSize: 12, color: Color(0xFF8FA0BC)),
        ),
        // A present-empty declaration renders EXACTLY zero rows — curated
        // emptiness (FR-008/FR-013); absent rows are the declaration's intent.
        for (final String role in roles)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              role,
              key: ValueKey<String>('handoff_role:$role'),
              style: const TextStyle(fontSize: 14, color: Color(0xFFE6ECF6)),
            ),
          ),
      ],
    );
  }
}

String _joinSlots(List<Object?> slots) =>
    slots.map((Object? s) => '$s').join(', ');

/// A non-color glyph marker for the outcome kind (completed vs ended) — legible
/// without hue and frame-exact (never a missing-glyph box).
String _outcomeMarker(Map<String, Object?> slot) =>
    slot.containsKey('effect_ref') ? '[done]' : '[ended]';

/// Render the outcome slot as a stable single line with keys in sorted order.
String _renderOutcomeSlot(Map<String, Object?> slot) {
  final List<String> keys = slot.keys.toList()..sort();
  return keys.map((String k) => '$k: ${slot[k]}').join(' · ');
}

/// Render one command-results ledger entry as a stable single line.
String _renderCommandResult(Object? entry) {
  if (entry is! Map) return '$entry';
  final List<String> keys = entry.keys.map((Object? k) => '$k').toList()..sort();
  return keys.map((String k) => '$k: ${entry[k]}').join(' · ');
}

/// Build the [ConfirmationEffect] the effect-bound confirmation binds from the
/// pending-confirmation projection (its structured fields — never a caption).
ConfirmationEffect _confirmationEffect(
  Map<String, Object?> pending,
  String Function(String) tr,
) {
  final Object? id = pending['confirmation_id'];
  final Object? summary = pending['effect_summary'];
  return ConfirmationEffect(
    effectId: id == null ? 'pending_confirmation' : '$id',
    label: tr(summary == null ? 'Confirm action' : '$summary'),
    boundValues: <String, Object?>{
      for (final MapEntry<String, Object?> e in pending.entries)
        if (e.key != 'effect_summary') e.key: e.value,
    },
  );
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
