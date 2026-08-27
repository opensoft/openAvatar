// Pure/Flutter import-split guard (T005; the Determinism gate substrate).
//
// The analyzer alone cannot express "THIS subset of workspace packages must not
// import package:flutter", so this standalone guard enforces the split: it FAILS
// CLOSED if any of the FOUR PURE packages (avc_contracts, avc_session,
// avc_adapters_fixture, avc_adapters_live) imports (or exports) package:flutter.
// The three Flutter packages (avatar_view, ui_kit, app) are intentionally NOT
// scanned.
//
// `avc_adapters_live` joined the scanned set in `qualify-avatar-live-voice`
// §6.4.3. It is a PURE package by design and by requirement: the live transport
// is written platform-neutral, with the per-platform differences (the socket
// binding, and later the WebRTC media plane) pushed out to the embedder through
// injected seams. Scanning it here is what keeps that true — the gated delivery
// platforms are Windows desktop and web canvas, while CI runs Linux, so a
// Flutter or dart:ui dependency creeping into the adapter would not be caught by
// the platform it is qualified on.
//
// Runs offline, uses only file I/O, is platform-agnostic — wired into
// `melos run ci` and becomes a first-class static-guard CI step in T100/T101
// (invoked alongside `melos analyze`).
//
// Run from the app root: `dart run packages/avc_contracts/tool/import_split_check.dart`.

import 'dart:io';

const List<String> _purePackages = <String>[
  'packages/avc_contracts',
  'packages/avc_session',
  'packages/avc_adapters_fixture',
  'packages/avc_adapters_live',
];

const List<String> _scanSubdirs = <String>['lib', 'test', 'tool'];

/// Guard sources are skipped for parity with the determinism guard (they carry
/// the pattern literal as a search string, never as a real import).
const Set<String> _allowlistedBasenames = <String>{
  'determinism_guard.dart',
  'import_split_check.dart',
};

/// Matches an `import`/`export` directive whose target is package:flutter
/// (the flutter framework or any of its sub-libraries, e.g. package:flutter/…).
final RegExp _flutterDirective = RegExp(
  '''^\\s*(?:import|export)\\s+['"]package:flutter['/]''',
);

void main() {
  final List<String> violations = <String>[];
  var scannedFiles = 0;

  for (final String pkg in _purePackages) {
    if (!Directory(pkg).existsSync()) {
      stderr.writeln(
        'import_split_check: expected pure package dir not found: $pkg\n'
        '  (run this from the app root, e.g. apps/avatar-client-lab)',
      );
      exitCode = 2;
      return;
    }
    for (final String sub in _scanSubdirs) {
      final Directory dir = Directory('$pkg/$sub');
      if (!dir.existsSync()) {
        continue;
      }
      for (final FileSystemEntity entity
          in dir.listSync(recursive: true, followLinks: false)) {
        if (entity is! File || !entity.path.endsWith('.dart')) {
          continue;
        }
        final String basename = entity.uri.pathSegments.last;
        if (_allowlistedBasenames.contains(basename)) {
          continue;
        }
        scannedFiles++;
        final List<String> lines = entity.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          if (_flutterDirective.hasMatch(lines[i])) {
            violations.add('${entity.path}:${i + 1}: ${lines[i].trim()}');
          }
        }
      }
    }
  }

  if (violations.isEmpty) {
    stdout.writeln(
      'import_split_check: OK — no package:flutter import in the '
      '${_purePackages.length} pure packages '
      '($scannedFiles .dart files scanned).',
    );
    return;
  }

  stderr.writeln(
    'import_split_check: FAILED — a PURE package imports package:flutter '
    '(move the widget code into avatar_view/ui_kit/app):',
  );
  for (final String v in violations) {
    stderr.writeln('  $v');
  }
  exitCode = 1;
}
