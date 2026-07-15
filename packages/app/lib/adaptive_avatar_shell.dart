// The MINIMAL M0 adaptive shell — `AdaptiveAvatarShell` (T041 — US1 / M0;
// contracts/shell-and-ui.md).
//
// The full shell binds FIVE persistent regions (`avatar_stage`,
// `conversation_rail`, `context_panel`, `action_bar`, handoff/settings
// side-sheets) + an always-on `AuthorityStatusStrip` — that build-out is US2
// (T045+). M0 renders ONLY the first two regions (`avatar_stage` +
// `conversation_rail`) and deliberately LEAVES THE SEAM for the other three (a
// documented placeholder region, never a silent drop). VP-01 (gate iv / T033)
// is the golden over exactly this minimal surface.
//
// Presentation is DERIVED: the shell computes the avatar presentation state with
// the pure `deriveAvatarState` selector over the normalized view-state and hands
// the renderer an [AvatarInput] — the renderer sees no kernel state and owns no
// clock (the phase is injected here, 0 for the M0 static rest frame).
library;

import 'package:flutter/widgets.dart';

import 'package:avc_session/derive_avatar_state.dart';
import 'package:avc_session/session_state.dart';
import 'package:avatar_view/avatar_view.dart';
import 'package:avatar_view/lightweight_portrait_avatar.dart';

/// The bundled, pinned font family the shell renders text in. The golden harness
/// (`test_config/golden_config.dart`, T044) loads the matching `.ttf` under this
/// exact family so text is frame-exact forever (locked decision 5). The real
/// production app (T088) bundles the same font as an asset.
const String kAvatarLabFontFamily = 'Roboto';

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

/// The minimal M0 shell: `avatar_stage` (top) + `conversation_rail` (bottom).
/// A plain `StatelessWidget` (NOT Riverpod-bound) so the golden can render it
/// from a fixed view-state; the XF_LAB harness (T042) drives it from the thin
/// Notifier.
class AdaptiveAvatarShell extends StatelessWidget {
  const AdaptiveAvatarShell({
    super.key,
    required this.viewState,
    this.avatar = const LightweightPortraitAvatar(),
    this.reducedMotion = false,
  });

  /// The normalized view-state the shell renders (data-model §4).
  final NormalizedViewState viewState;

  /// The avatar renderer behind the [AvatarView] seam (default: the M0
  /// [LightweightPortraitAvatar]). Swappable without changing shell logic.
  final AvatarView avatar;

  /// When set, the avatar presents a single static rest frame (phase ignored).
  final bool reducedMotion;

  @override
  Widget build(BuildContext context) {
    final AvatarPresentationState derived = deriveAvatarState(viewState);
    final AvatarInput input = AvatarInput(
      derivedState: derived,
      semanticsLabel: _avatarSemanticsLabel(derived),
      // M0 static rest frame — phase injected as 0 (the renderer owns no clock).
      phase: 0.0,
      reducedMotion: reducedMotion,
    );

    return Directionality(
      textDirection: TextDirection.ltr,
      child: DefaultTextStyle(
        style: const TextStyle(
          fontFamily: kAvatarLabFontFamily,
          fontSize: 14,
          color: Color(0xFF20242B),
          decoration: TextDecoration.none,
        ),
        child: ColoredBox(
          color: const Color(0xFF10131A),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // --- Region 1: avatar_stage -----------------------------------
              Expanded(
                child: Semantics(
                  container: true,
                  label: 'avatar_stage',
                  child: _AvatarStage(
                    key: const ValueKey<String>('avatar_stage'),
                    avatar: avatar,
                    input: input,
                  ),
                ),
              ),
              // --- Region 2: conversation_rail ------------------------------
              Semantics(
                container: true,
                label: 'conversation_rail',
                child: _ConversationRail(
                  key: const ValueKey<String>('conversation_rail'),
                  records: _records(viewState),
                  avatarState: derived,
                ),
              ),
              // --- Seam: context_panel / action_bar / handoff+settings ------
              // The remaining three persistent regions build out in US2 (T045+).
              // Intentionally omitted at M0 (a left seam, not a dropped region).
            ],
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

/// The `avatar_stage` region — the bounded box the avatar renderer paints into.
class _AvatarStage extends StatelessWidget {
  const _AvatarStage({super.key, required this.avatar, required this.input});

  final AvatarView avatar;
  final AvatarInput input;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Center(
        // A fixed square stage keeps the portrait geometry deterministic across
        // region aspect ratios (frame-exact golden).
        child: AspectRatio(
          aspectRatio: 1,
          child: avatar.build(input),
        ),
      ),
    );
  }
}

/// The `conversation_rail` region — a labelled status header + the rendered
/// records. Text renders in the bundled pinned font (frame-exact).
class _ConversationRail extends StatelessWidget {
  const _ConversationRail({
    super.key,
    required this.records,
    required this.avatarState,
  });

  final List<ViewRecord> records;
  final AvatarPresentationState avatarState;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      decoration: const BoxDecoration(
        color: Color(0xFF1B212D),
        border: Border(top: BorderSide(color: Color(0xFF2C3547), width: 1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          // Header carries the avatar state as TEXT — a non-color, screen-reader-
          // legible restatement of the presented state.
          Text(
            'Conversation — avatar: ${avatarState.name}',
            style: const TextStyle(
              fontFamily: kAvatarLabFontFamily,
              fontSize: 13,
              color: Color(0xFF8FA0BC),
              decoration: TextDecoration.none,
            ),
          ),
          const SizedBox(height: 10),
          if (records.isEmpty)
            const Text(
              'No records yet.',
              style: TextStyle(
                fontFamily: kAvatarLabFontFamily,
                fontSize: 14,
                color: Color(0xFFB9C4D6),
                decoration: TextDecoration.none,
              ),
            )
          else
            for (final ViewRecord r in records)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  _renderRecord(r),
                  style: const TextStyle(
                    fontFamily: kAvatarLabFontFamily,
                    fontSize: 14,
                    color: Color(0xFFE6ECF6),
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
        ],
      ),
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
