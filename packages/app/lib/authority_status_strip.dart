// The always-on `AuthorityStatusStrip` (T050 — US2 / F1; FR-023/FR-029;
// data-model §8; contracts/shell-and-ui.md § AuthorityStatusStrip).
//
// Settled law (data-model §8 / shell-and-ui.md / the task's "settled law"): the
// strip binds EXACTLY the FOUR authoritative runtime axes, READ-ONLY —
//   1. session lifecycle    (broker-owned)
//   2. control health        (lease-derived; the pinned `control_health` enum)
//   3. media state           (trusted-adapter observation constrained by
//                             authority)
//   4. workflow projection   (Hermes / workflow-authority-owned)
// The client NEVER authors the strip: it exposes NO interactive/mutating surface
// (standard §15 forbids the client authoring an authority axis). Presentation
// mode is client-local and is NEVER an axis. Every status state carries a
// DISTINCT non-color cue (FR-029) — surfaced here as text so it is legible
// without color and to a screen reader; the closed status-state sets
// (shell-and-ui.md § closed status set) are the FR-029 denominator.
//
// The strip is a pure projection of the read-only normalized view-state: it
// reads the four axes and renders them. It never re-folds, mutates, or authors
// any axis. Reflow-safe: the tiles WRAP and each is width-bounded to the viewport
// (via an internal LayoutBuilder) so authoritative status is never clipped at
// 400% zoom.
library;

import 'package:flutter/widgets.dart';

import 'package:avc_session/avc_session.dart' show ControlState, NormalizedViewState;

/// The FOUR authoritative runtime axes the strip binds, in declared order
/// (data-model §8). Presentation mode is deliberately absent — it is NOT an axis.
const List<String> kBoundAuthorityAxes = <String>[
  'session_lifecycle',
  'control_health',
  'media_state',
  'workflow_projection',
];

/// The ten closed kernel `media.states` (shell-and-ui.md § closed status set) —
/// the FR-012 denominator and the per-state non-color-cue set for the media axis.
const List<String> kClosedMediaStates = <String>[
  'permission',
  'capture_authorized',
  'capture_pending',
  'capture_active',
  'listening',
  'speaking',
  'control_degraded',
  'control_lost',
  'governed_action_pending',
  'retention_active',
];

/// The DISTINCT, non-color cue for a control-health status state (the pinned
/// `control_health` enum, plus the fail-closed `unknown`). Glyph + word — never
/// hue alone (FR-029).
String controlHealthCue(ControlState state) {
  // ASCII shape markers (render frame-exact in the bundled Latin font — never a
  // missing-glyph box) PLUS a distinct word: the cue is legible without hue.
  switch (state) {
    case ControlState.healthy:
      return 'steady [=]';
    case ControlState.degraded:
      return 'degraded [~]';
    case ControlState.lost:
      return 'lost [x]';
    case ControlState.unknown:
      return 'unknown [?]';
  }
}

/// The DISTINCT, non-color cue for a kernel `media.state`. The ten closed states
/// each get a unique glyph + word (FR-029); any other observed presentation
/// media value (e.g. `idle`/`revoked`/`blocked`) falls back to a labelled,
/// non-empty cue.
String mediaStateCue(String state) {
  // ASCII shape marker + distinct word per state (frame-exact, non-color).
  switch (state) {
    case 'permission':
      return 'permission [!]';
    case 'capture_authorized':
      return 'authorized [+]';
    case 'capture_pending':
      return 'pending [..]';
    case 'capture_active':
      return 'active [>]';
    case 'listening':
      return 'listening [o]';
    case 'speaking':
      return 'speaking [~]';
    case 'control_degraded':
      return 'ctrl-degraded [-]';
    case 'control_lost':
      return 'ctrl-lost [x]';
    case 'governed_action_pending':
      return 'gov-pending [*]';
    case 'retention_active':
      return 'retention [#]';
    default:
      return '$state [.]'; // labelled fallback; always non-empty
  }
}

/// The non-color cue for the broker-owned session-lifecycle axis. Non-empty for
/// every value (including the pre-session null).
String sessionLifecycleCue(String? lifecycle) {
  switch (lifecycle) {
    case null:
      return 'no session [-]';
    case 'session_started':
      return 'started [>]';
    case 'active':
      return 'active [=]';
    case 'session_ended':
      return 'ended [.]';
    default:
      return '$lifecycle [~]';
  }
}

/// The non-color cue for the Hermes/workflow-authority-owned projection axis.
/// The projection is an opaque authority-owned node (a scalar tag or a structured
/// map); this renders a non-empty display cue without authoring it.
String workflowProjectionCue(Object? projection) {
  if (projection == null) {
    return 'no workflow [-]';
  }
  return '$projection [~]';
}

/// The (axis label, bound value, non-color cue) for one axis, read from the
/// read-only view-state. Never authored.
class _AxisBinding {
  const _AxisBinding(this.axis, this.label, this.value, this.cue);
  final String axis;
  final String label;
  final String value;
  final String cue;
}

List<_AxisBinding> _bindings(NormalizedViewState v) => <_AxisBinding>[
      _AxisBinding(
        'session_lifecycle',
        'Session',
        v.sessionLifecycle ?? '—',
        sessionLifecycleCue(v.sessionLifecycle),
      ),
      _AxisBinding(
        'control_health',
        'Control',
        v.controlState.name,
        controlHealthCue(v.controlState),
      ),
      _AxisBinding(
        'media_state',
        'Media',
        v.mediaState,
        mediaStateCue(v.mediaState),
      ),
      _AxisBinding(
        'workflow_projection',
        'Workflow',
        '${v.workflowProjection ?? '—'}',
        workflowProjectionCue(v.workflowProjection),
      ),
    ];

/// The always-on authoritative status strip. A pure, READ-ONLY projection of the
/// four authoritative axes — no interactive/mutating surface (the client never
/// authors an axis). Presentation mode is intentionally NOT rendered as an axis.
class AuthorityStatusStrip extends StatelessWidget {
  const AuthorityStatusStrip({super.key, required this.viewState});

  /// The read-only normalized view-state the four axes are projected from.
  final NormalizedViewState viewState;

  @override
  Widget build(BuildContext context) {
    final List<_AxisBinding> bindings = _bindings(viewState);
    return Semantics(
      container: true,
      label: 'Authoritative status',
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: Color(0xFF161C27),
          border: Border(
            bottom: BorderSide(color: Color(0xFF2C3547), width: 1),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              // Bound each tile to the viewport width so the axes wrap (never
              // clip / horizontally overflow) at 400% zoom.
              final double maxTileWidth = constraints.maxWidth.isFinite
                  ? constraints.maxWidth
                  : double.infinity;
              return Wrap(
                spacing: 10,
                runSpacing: 8,
                children: <Widget>[
                  for (final _AxisBinding b in bindings)
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: maxTileWidth),
                      child: _AxisTile(binding: b),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// One read-only axis tile: the axis label + the bound value + the DISTINCT
/// non-color cue (as text). No interactive surface.
class _AxisTile extends StatelessWidget {
  const _AxisTile({required this.binding});

  final _AxisBinding binding;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: ValueKey<String>('status_axis:${binding.axis}'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF1F2733),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFF313C4D), width: 1),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            binding.label,
            style: const TextStyle(fontSize: 10, color: Color(0xFF7E8CA6)),
          ),
          const SizedBox(height: 2),
          // The value + the non-color cue, together as legible text (no reliance
          // on hue). The cue substring is what the FR-029 render assertion finds.
          Text(
            '${binding.value} — ${binding.cue}',
            style: const TextStyle(fontSize: 13, color: Color(0xFFE6ECF6)),
          ),
        ],
      ),
    );
  }
}
