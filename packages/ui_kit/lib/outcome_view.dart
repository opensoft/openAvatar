// Governed-action outcome rendering (T060 — US3 / F2; FR-018; data-model §9;
// contracts/shell-and-ui.md § `ui_kit`).
//
// Settled law (exact): `denied` (a governed OUTCOME, surfaced via the
// outcome/fallback slots) != `failed` (a fail-closed LOCAL safe view-state,
// rendered OUTSIDE the governed slots) != `cancelled` (a governed cancellation —
// kernel `abandoned`/`revoked` or an AVC-06 supersede voiding a still-pending
// action). All three render DIFFERENTLY: each carries a distinct kind LABEL and a
// distinct non-color CUE (a per-state glyph — shape, never hue alone; FR-029). A
// handoff shows its SCOPE and carries NO token (AVC-02 makes a terminal
// structurally incapable of carrying a credential or SDP).
//
// The client authors NO outcome: [GovernedActionOutcome] is a render input
// authored upstream (the kernel `session_outcome` / an AVC-06 supersede). This
// widget only PROJECTS it — it never synthesizes, executes, or grants authority.
//
// Package boundary: `ui_kit` declares only `flutter` (its pubspec has no
// `avc_contracts` / `avc_session` / `yaml`), so this library is self-contained —
// the outcome shapes are plain Flutter value types the app maps its reducer
// view-state onto at the call site (never a kernel envelope imported here).
library;

import 'package:flutter/material.dart';

/// The closed set of governed-action outcome KINDS the client renders. Each
/// renders DIFFERENTLY (distinct label + distinct non-color cue; FR-018):
///   * [denied] — a faithful governed OUTCOME (via the outcome/fallback slots);
///   * [failed] — a fail-closed LOCAL failure (rendered OUTSIDE the governed
///     slots, as a labeled safe/unavailable surface — NOT a kernel outcome);
///   * [cancelled] — a governed cancellation (kernel `abandoned`/`revoked` or an
///     AVC-06 supersede voiding a still-pending action before approval).
enum GovernedOutcomeKind { denied, failed, cancelled }

/// A handoff's rendered SCOPE. AVC-02 makes a terminal structurally incapable of
/// carrying a credential/SDP — this value type has NO token field by design; it
/// surfaces the scope and the fallback modes only.
@immutable
final class HandoffScope {
  const HandoffScope({
    required this.scope,
    this.fallbackModes = const <String>[],
  });

  /// The handoff scope (e.g. `intake:human_review`) — WHAT is being handed off,
  /// never a credential.
  final String scope;

  /// The fallback modes the handoff offers (e.g. `text`, `human_handoff`).
  final List<String> fallbackModes;
}

/// A canonical governed-action OUTCOME — authored upstream, projected by
/// [OutcomeView]. The client never synthesizes one (FR-015/§9).
@immutable
final class GovernedActionOutcome {
  const GovernedActionOutcome({
    required this.kind,
    this.reason,
    this.fallbackModes,
    this.safeMessageKey,
    this.cancellationLabel,
    this.handoff,
  });

  /// The outcome kind (denied / failed / cancelled).
  final GovernedOutcomeKind kind;

  /// The governed reason (e.g. `consent_missing` for a denial, `control_lost`
  /// for a local failure), when present.
  final String? reason;

  /// The offered fallback modes (denial's `fallback_slot`; e.g. `text`,
  /// `human_handoff`), when present.
  final List<String>? fallbackModes;

  /// The safe (display-safe, localizable) message key, when present — never a
  /// raw credential or free caption.
  final String? safeMessageKey;

  /// The cancellation label (e.g. `withdrawn`) for a [GovernedOutcomeKind.cancelled].
  final String? cancellationLabel;

  /// The handoff scope, when the outcome hands off — shows scope, carries NO
  /// token.
  final HandoffScope? handoff;
}

/// Renders a [GovernedActionOutcome] faithfully: denial/cancellation in the
/// governed outcome slot, a fail-closed failure OUTSIDE it (a labeled
/// safe/unavailable surface), each with a distinct label + non-color cue.
class OutcomeView extends StatelessWidget {
  const OutcomeView({super.key, required this.outcome});

  final GovernedActionOutcome outcome;

  @override
  Widget build(BuildContext context) {
    final Widget body = switch (outcome.kind) {
      GovernedOutcomeKind.denied => _governedSlot(),
      GovernedOutcomeKind.cancelled => _governedSlot(),
      GovernedOutcomeKind.failed => _failureSurface(),
    };
    return Container(
      key: const ValueKey<String>('outcome_view'),
      padding: const EdgeInsets.all(8),
      child: body,
    );
  }

  /// The GOVERNED outcome slot (denial / cancellation) — a faithful governed
  /// outcome surfaced via the outcome/fallback slots.
  Widget _governedSlot() => Container(
        key: const ValueKey<String>('outcome:governed_slot'),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            _kindLabel(),
            _cue(),
            if (outcome.reason != null) Text(outcome.reason!),
            if (outcome.safeMessageKey != null) Text(outcome.safeMessageKey!),
            if (outcome.cancellationLabel != null) Text(outcome.cancellationLabel!),
            if (outcome.fallbackModes != null &&
                outcome.fallbackModes!.isNotEmpty)
              _fallbackSlot(outcome.fallbackModes!),
            if (outcome.handoff != null) _handoffScope(outcome.handoff!),
          ],
        ),
      );

  /// The fail-closed LOCAL failure surface — a labeled safe/unavailable surface
  /// rendered OUTSIDE the governed outcome slots (visibly distinct from a
  /// denial). NOT a kernel outcome (FR-018b).
  Widget _failureSurface() => Container(
        key: const ValueKey<String>('outcome:failure_surface'),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            _kindLabel(),
            _cue(),
            const Text('This action is unavailable right now.'),
            if (outcome.safeMessageKey != null) Text(outcome.safeMessageKey!),
          ],
        ),
      );

  /// The distinct kind LABEL, keyed `outcome:kind:<name>` (wraps a Text so the
  /// label text is a decidable descendant).
  Widget _kindLabel() {
    final String label = switch (outcome.kind) {
      GovernedOutcomeKind.denied => 'Denied',
      GovernedOutcomeKind.failed => 'Unavailable',
      GovernedOutcomeKind.cancelled => 'Cancelled',
    };
    return Container(
      key: ValueKey<String>('outcome:kind:${outcome.kind.name}'),
      child: Text(label),
    );
  }

  /// The distinct NON-COLOR cue (a per-state glyph — shape, never hue alone),
  /// keyed `outcome:cue:<name>`. Glyphs are chosen from the bundled pinned font's
  /// covered set so each renders as a DISTINCT shape (not a shared notdef box) —
  /// the golden locks three visibly-different cues, not three tofu squares.
  Widget _cue() {
    final String glyph = switch (outcome.kind) {
      GovernedOutcomeKind.denied => 'Ø', // circle-slash — refused
      GovernedOutcomeKind.failed => '!', // exclamation — unavailable
      GovernedOutcomeKind.cancelled => '×', // multiplication X — withdrawn
    };
    return Container(
      key: ValueKey<String>('outcome:cue:${outcome.kind.name}'),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: Text(glyph),
    );
  }

  /// The denial FALLBACK slot — the offered fallback modes as inert references.
  Widget _fallbackSlot(List<String> modes) => Container(
        key: const ValueKey<String>('outcome:fallback_slot'),
        child: Wrap(
          spacing: 6,
          children: <Widget>[for (final String mode in modes) Text(mode)],
        ),
      );

  /// The handoff SCOPE — shows the scope, carries NO token (AVC-02).
  Widget _handoffScope(HandoffScope handoff) => Container(
        key: const ValueKey<String>('outcome:handoff_scope'),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('Handoff: ${handoff.scope}'),
            for (final String mode in handoff.fallbackModes) Text(mode),
          ],
        ),
      );
}
