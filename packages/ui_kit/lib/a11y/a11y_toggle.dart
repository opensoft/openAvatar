// A user-facing accessibility toggle (T083 — US5 / F4; FR-027/FR-028;
// contracts/ci-gates.md gate v).
//
// The production a11y toggles the shell surfaces to end users — text-only,
// reduced-motion, high-contrast, pseudo-locale — each keyed `a11y_toggle:<flag>`,
// KEYBOARD-OPERABLE (Space/Enter activates), carrying the `isToggled` semantics
// flag, with a VISIBLE focus indicator (a thicker border) and a NON-COLOR on/off
// cue (`[x]` / `[ ]`) so the toggle state is legible without hue (FR-029). These
// are the F4 required-control set (FR-028); the developer-harness-only controls
// are out of scope (FR-031).
library;

import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart'
    show KeyDownEvent, KeyEvent, LogicalKeyboardKey;

/// The stable key prefix for a production a11y toggle: `a11y_toggle:<flag>`.
String a11yToggleKey(String flag) => 'a11y_toggle:$flag';

/// A keyboard-operable, screen-reader-legible a11y toggle. The [flag] names the
/// accessibility flag it drives (`text_only` | `reduced_motion` | `high_contrast`
/// | `pseudo_locale`); [value] is its current state; [onChanged] flips it.
class A11yToggle extends StatelessWidget {
  const A11yToggle({
    super.key,
    required this.flag,
    required this.label,
    required this.value,
    required this.onChanged,
    this.focusNode,
  });

  /// The accessibility flag this toggle drives (used for the widget key +
  /// semantics). The widget is keyed `a11y_toggle:<flag>`.
  final String flag;

  /// The user-facing control label (e.g. "Text-only").
  final String label;

  /// The toggle's current on/off state (drives `isToggled`).
  final bool value;

  /// Flip callback — invoked with the negated value on tap / Space / Enter.
  final ValueChanged<bool> onChanged;

  /// An optional focus node (the shell may own one for deterministic traversal).
  final FocusNode? focusNode;

  void _toggle() => onChanged(!value);

  @override
  Widget build(BuildContext context) {
    return Semantics(
      key: ValueKey<String>(a11yToggleKey(flag)),
      container: true,
      button: true,
      toggled: value,
      label: label,
      child: Focus(
        focusNode: focusNode,
        onKeyEvent: (FocusNode node, KeyEvent event) {
          if (event is KeyDownEvent &&
              (event.logicalKey == LogicalKeyboardKey.enter ||
                  event.logicalKey == LogicalKeyboardKey.space)) {
            _toggle();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Builder(
          builder: (BuildContext context) {
            final bool focused = Focus.of(context).hasFocus;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _toggle,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: value
                      ? const Color(0xFF243247)
                      : const Color(0xFF1B212D),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: focused
                        ? const Color(0xFF6FA8FF)
                        : const Color(0xFF2C3547),
                    // A distinct (thicker) VISIBLE focus indicator.
                    width: focused ? 2 : 1,
                  ),
                ),
                child: Text(
                  // A NON-COLOR on/off cue (`[x]`/`[ ]`) + the label.
                  '${value ? '[x]' : '[ ]'} $label',
                  style: TextStyle(
                    fontSize: 13,
                    color: value
                        ? const Color(0xFFE6ECF6)
                        : const Color(0xFFB9C4D6),
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
