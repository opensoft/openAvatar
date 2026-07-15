// Untrusted-content sanitizer (T062 — US3 / F2; AFU-007; FR-025;
// contracts/shell-and-ui.md § `ui_kit` → Untrusted-content sanitizer).
//
// Settled law (exact): untrusted content — model markup, dangerous links, and
// command-like text — is SANITIZED BEFORE render (AFU-007; FR-025). This mirrors
// the neutral `AFUV-UNSAFE-RENDER` rule: the only allowed render modes are
// plain-text / narrowly-sanitized (never `raw_html`). Sanitization NEUTRALIZES
// (never silently drops content the user should see):
//   * model MARKUP is stripped to literal text (never interpreted as HTML);
//   * DANGEROUS-scheme links (`javascript:`/`data:`/`file:`/`vbscript:`) are
//     stripped from the safe-link set;
//   * COMMAND-like text (`rm -rf`, `$(...)`, backticks, `sudo`, `DROP TABLE`) is
//     flagged and rendered inert — never an actionable/clickable affordance.
// SAFE-scheme links (`https:`/`http:`/`mailto:`) survive as inert references.
//
// Package boundary: `ui_kit` declares only `flutter`; this is a pure sanitizer
// value type + a [SafeText] leaf that renders the sanitized text.
library;

import 'package:flutter/widgets.dart';

/// The result of sanitizing untrusted content.
@immutable
final class SanitizedContent {
  const SanitizedContent({
    required this.text,
    required this.neutralized,
    required this.safeLinks,
  });

  /// The display-safe text (markup stripped to literal text). Never raw HTML.
  final String text;

  /// True when ANYTHING was neutralized (markup stripped, a dangerous link
  /// stripped, or command-like text flagged) — false only for benign text.
  final bool neutralized;

  /// The safe-scheme links surfaced as INERT references (dangerous schemes and
  /// command-like content yield none).
  final List<String> safeLinks;
}

/// Sanitizes untrusted content (model markup / dangerous links / command-like
/// text) before render (AFU-007; FR-025).
@immutable
final class UntrustedContentSanitizer {
  const UntrustedContentSanitizer();

  /// Any HTML-ish tag — stripped to literal text (never interpreted).
  static final RegExp _tag = RegExp(r'<[^>]*>');

  /// A `scheme:rest` link (scheme captured in group 1), stopping at whitespace.
  static final RegExp _url =
      RegExp(r'([A-Za-z][A-Za-z0-9+.\-]*):(?://)?[^\s]+');

  /// Command-like signatures — presence flags the content inert.
  static final List<RegExp> _commandPatterns = <RegExp>[
    RegExp(r'\brm\s+-rf\b'),
    RegExp(r'\$\('), // $( ... ) command substitution
    RegExp('`'), // backtick command
    RegExp(r'\bsudo\b'),
    RegExp(r'\bshutdown\b'),
    RegExp(r'\|\s*sh\b'), // pipe to a shell
    RegExp(r'\bDROP\s+TABLE\b', caseSensitive: false),
  ];

  /// Dangerous URL schemes — stripped from the safe-link set + neutralized.
  static const Set<String> _dangerousSchemes = <String>{
    'javascript',
    'data',
    'file',
    'vbscript',
  };

  /// Safe URL schemes — surfaced as inert references.
  static const Set<String> _safeSchemes = <String>{'http', 'https', 'mailto'};

  /// Sanitize [input] into display-safe [SanitizedContent].
  SanitizedContent sanitize(String input) {
    bool neutralized = false;
    String text = input;

    // 1. Strip model markup to literal text.
    if (_tag.hasMatch(text)) {
      text = text.replaceAll(_tag, '');
      neutralized = true;
    }

    // 2. Command-like text ⇒ flagged + rendered inert; NO actionable links.
    final bool commandLike =
        _commandPatterns.any((RegExp r) => r.hasMatch(input));
    if (commandLike) {
      return SanitizedContent(
        text: text,
        neutralized: true,
        safeLinks: const <String>[],
      );
    }

    // 3. Classify links by scheme: dangerous ⇒ stripped + neutralized; safe ⇒
    //    surfaced as an inert reference.
    final List<String> safeLinks = <String>[];
    for (final RegExpMatch match in _url.allMatches(input)) {
      final String url = match.group(0)!;
      final String scheme = match.group(1)!.toLowerCase();
      if (_dangerousSchemes.contains(scheme)) {
        neutralized = true;
      } else if (_safeSchemes.contains(scheme)) {
        safeLinks.add(url);
      }
    }

    return SanitizedContent(
      text: text,
      neutralized: neutralized,
      safeLinks: safeLinks,
    );
  }
}

/// A text leaf that renders SANITIZED (never raw) content — markup shows as
/// literal text, not interpreted (AFU-007; AFUV-UNSAFE-RENDER).
class SafeText extends StatelessWidget {
  const SafeText(this.raw, {super.key, this.style});

  /// The untrusted raw content to sanitize + render.
  final String raw;

  /// The optional text style.
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final SanitizedContent content =
        const UntrustedContentSanitizer().sanitize(raw);
    return Text(content.text, style: style);
  }
}
