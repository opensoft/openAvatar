// Effect-bound confirmation (T061 — US3 / F2; FR-017;
// contracts/shell-and-ui.md § `ui_kit` → Effect-bound confirmation, F2).
//
// Settled law (exact): a consequential value seen only in CAPTION text demands a
// STRUCTURED confirmation BOUND TO THE EXACT EFFECT before any governed write —
// the caption is NEVER the record. The confirmation carries the structured value
// (not the spoken/caption text) and, on confirm, emits a [ConfirmationResult]
// bound to the exact [ConfirmationEffect.effectId]. (This F2 caption-confirmation
// concept is DISTINCT from US5's `captions` accessibility capability.)
//
// Modal a11y MUSTs (shell-and-ui.md § Effect-bound confirmation, F2):
//   * TRAPS focus within itself while open (Tab never escapes to the invoker);
//   * sets INITIAL focus to the first field / primary action on open;
//   * RETURNS focus to the invoking control on close;
//   * dismisses on ESCAPE to a CANCEL (never an implicit confirm — no governed
//     write on dismiss);
//   * ANNOUNCES its purpose via the live-region announcer on open.
//
// Package boundary: `ui_kit` declares only `flutter`; the effect/result value
// types are plain Flutter models the app binds at the call site.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;

/// A consequential effect a confirmation binds — the STRUCTURED value that must
/// be confirmed before a governed write (never the caption text).
@immutable
final class ConfirmationEffect {
  const ConfirmationEffect({
    required this.effectId,
    required this.label,
    this.boundValues = const <String, Object?>{},
  });

  /// The exact effect id the confirmation is BOUND to (carried into the result).
  final String effectId;

  /// The human-readable purpose announced on open (the confirmation's purpose).
  final String label;

  /// The structured values bound to the effect (e.g. `{amount: '50.00',
  /// currency: 'USD'}`) — the record, never the spoken caption.
  final Map<String, Object?> boundValues;
}

/// The result of confirming — bound to the exact effect (its id + the structured
/// values), NEVER the caption.
@immutable
final class ConfirmationResult {
  const ConfirmationResult({
    required this.effectId,
    required this.boundValues,
  });

  /// The exact effect id this confirmation resolved.
  final String effectId;

  /// The structured values carried by the confirmation (never the caption text).
  final Map<String, Object?> boundValues;
}

/// A modal confirmation that binds a consequential (caption-only) value to its
/// exact effect before a governed write. Implements the F2 modal-a11y MUSTs
/// (focus trap, initial focus, return focus, Escape-to-cancel, announce on open).
class EffectBoundConfirmation extends StatefulWidget {
  const EffectBoundConfirmation({
    super.key,
    required this.effect,
    required this.returnFocusTo,
    required this.onConfirm,
    required this.onCancel,
    required this.onAnnounce,
  });

  /// The effect whose structured value is confirmed.
  final ConfirmationEffect effect;

  /// The invoking control focus — focus RETURNS here on close (modal a11y).
  final FocusNode returnFocusTo;

  /// Emitted with a [ConfirmationResult] bound to the exact effect on confirm.
  final ValueChanged<ConfirmationResult> onConfirm;

  /// Invoked on cancel / Escape (never an implicit confirm).
  final VoidCallback onCancel;

  /// Invoked ON OPEN with the effect's purpose — the live-region announcement.
  final ValueChanged<String> onAnnounce;

  @override
  State<EffectBoundConfirmation> createState() =>
      _EffectBoundConfirmationState();
}

class _EffectBoundConfirmationState extends State<EffectBoundConfirmation> {
  // A nested FocusScope confines Tab traversal to the modal's own controls — the
  // in-scope traversal wraps within this scope and never crosses to the invoker
  // (which lives in the ambient/root scope). This is the focus TRAP.
  final FocusScopeNode _scopeNode =
      FocusScopeNode(debugLabel: 'effect_bound_confirmation');

  @override
  void initState() {
    super.initState();
    // Announce the purpose ON OPEN (modal a11y).
    widget.onAnnounce(widget.effect.label);
  }

  @override
  void dispose() {
    _scopeNode.dispose();
    super.dispose();
  }

  void _confirm() {
    widget.onConfirm(
      ConfirmationResult(
        effectId: widget.effect.effectId,
        boundValues: widget.effect.boundValues,
      ),
    );
  }

  void _cancel() {
    widget.onCancel();
    // RETURN focus to the invoking control on close (modal a11y).
    widget.returnFocusTo.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    return FocusScope(
      node: _scopeNode,
      child: CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          // ESCAPE dismisses to a CANCEL — never an implicit confirm.
          const SingleActivator(LogicalKeyboardKey.escape): _cancel,
        },
        child: Container(
          key: const ValueKey<String>('effect_bound_confirmation'),
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(widget.effect.label),
              const SizedBox(height: 12),
              // The consequential value(s) as STRUCTURED, keyed fields — never a
              // free caption.
              for (final MapEntry<String, Object?> entry
                  in widget.effect.boundValues.entries)
                Container(
                  key: ValueKey<String>('confirmation:field:${entry.key}'),
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text('${entry.key}: ${entry.value}'),
                ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: <Widget>[
                  TextButton(
                    key: const ValueKey<String>('confirmation:confirm'),
                    // INITIAL focus lands on the primary action on open.
                    autofocus: true,
                    onPressed: _confirm,
                    child: const Text('Confirm'),
                  ),
                  TextButton(
                    key: const ValueKey<String>('confirmation:cancel'),
                    onPressed: _cancel,
                    child: const Text('Cancel'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
