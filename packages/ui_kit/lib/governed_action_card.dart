// Governed-action card (T059 — US3 / F2; FR-015/FR-018;
// contracts/shell-and-ui.md § `ui_kit`; data-model §9).
//
// Settled law (exact): the client executes NO tool call and emits NO
// authoritative event — a governed-action card renders canonical
// INTENT / APPROVAL / OUTCOME ONLY. It NEVER executes or implies execution of a
// model function call, never grants authority, never treats a caption as the
// record. The approve / decline / withdraw controls are GOVERNANCE affordances (a
// client-local decision routed upstream), NOT the tool call itself: the
// authoritative outcome is authored upstream and arrives as a separate render
// input ([GovernedActionOutcome]) — the card cannot synthesize one.
//
// Package boundary: `ui_kit` declares only `flutter`, so the card is
// self-contained — the intent/approval value types are plain Flutter models the
// app maps its reducer view-state onto at the call site, never a kernel envelope
// imported here. The outcome shape is shared with `outcome_view.dart`.
library;

import 'package:flutter/material.dart';

import 'package:ui_kit/outcome_view.dart';

/// A canonical proposed governed action — WHAT the agent proposes, rendered as
/// descriptive INTENT (never an executed fact, never an execute affordance).
@immutable
final class GovernedActionIntent {
  const GovernedActionIntent({
    required this.actionId,
    required this.summary,
    this.parameters = const <String, Object?>{},
  });

  /// The action id (correlates the intent to its upstream-authored outcome).
  final String actionId;

  /// The canonical intent summary — rendered verbatim as descriptive text.
  final String summary;

  /// The structured parameters (display-safe values; never a caption as record).
  final Map<String, Object?> parameters;
}

/// The canonical APPROVAL state of a governed action — a governance projection,
/// never an executed fact. `proposed` is AWAITING a governance decision.
enum GovernedApprovalState { proposed, approved, declined, withdrawn }

/// Renders a governed action as canonical INTENT + APPROVAL (+ an
/// upstream-authored OUTCOME when supplied) ONLY. Exposes governance affordances
/// (approve / decline / withdraw) that route a client-local decision upstream —
/// never a tool-execution affordance, never an authored outcome.
class GovernedActionCard extends StatelessWidget {
  const GovernedActionCard({
    super.key,
    required this.intent,
    required this.approval,
    this.outcome,
    this.onApprove,
    this.onDecline,
    this.onWithdraw,
  });

  /// The canonical proposed intent.
  final GovernedActionIntent intent;

  /// The canonical approval state.
  final GovernedApprovalState approval;

  /// The upstream-authored outcome, when one has arrived. NULL until upstream
  /// authors it — the client never synthesizes one (FR-015/§9).
  final GovernedActionOutcome? outcome;

  /// Governance decision signals routed upstream (NOT a tool call). A null
  /// callback disables its control.
  final VoidCallback? onApprove;
  final VoidCallback? onDecline;
  final VoidCallback? onWithdraw;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey<String>('governed_action_card'),
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _intentSlot(),
          const SizedBox(height: 8),
          _approvalSlot(),
          if (approval == GovernedApprovalState.proposed) ...<Widget>[
            const SizedBox(height: 8),
            _governanceControls(),
          ],
          // The outcome slot renders ONLY when an upstream-authored outcome
          // exists — the client cannot synthesize one.
          if (outcome != null) ...<Widget>[
            const SizedBox(height: 8),
            Container(
              key: const ValueKey<String>('governed_action:outcome'),
              child: OutcomeView(outcome: outcome!),
            ),
          ],
        ],
      ),
    );
  }

  /// The canonical INTENT slot — the proposed action rendered as descriptive
  /// text (the summary verbatim + its display-safe parameters).
  Widget _intentSlot() => Container(
        key: const ValueKey<String>('governed_action:intent'),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(intent.summary),
            for (final MapEntry<String, Object?> p in intent.parameters.entries)
              Text('${p.key}: ${p.value}'),
          ],
        ),
      );

  /// The canonical APPROVAL slot — the approval state as a text (non-color)
  /// label. A `proposed` action is AWAITING approval, never rendered as executed.
  Widget _approvalSlot() {
    final String label = switch (approval) {
      GovernedApprovalState.proposed => 'Awaiting approval',
      GovernedApprovalState.approved => 'Approved',
      GovernedApprovalState.declined => 'Declined',
      GovernedApprovalState.withdrawn => 'Withdrawn',
    };
    return Container(
      key: const ValueKey<String>('governed_action:approval'),
      child: Text(label),
    );
  }

  /// The GOVERNANCE affordances — approve / decline / withdraw. These route a
  /// client-local decision upstream; they NEVER execute a tool call and NEVER
  /// author an outcome.
  Widget _governanceControls() => Wrap(
        spacing: 8,
        children: <Widget>[
          TextButton(
            key: const ValueKey<String>('governed_action:approve'),
            onPressed: onApprove,
            child: const Text('Approve'),
          ),
          TextButton(
            key: const ValueKey<String>('governed_action:decline'),
            onPressed: onDecline,
            child: const Text('Decline'),
          ),
          TextButton(
            key: const ValueKey<String>('governed_action:withdraw'),
            onPressed: onWithdraw,
            child: const Text('Withdraw'),
          ),
        ],
      );
}
