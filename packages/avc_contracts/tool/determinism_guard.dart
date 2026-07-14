// Forbidden-API determinism guard (T006, FR-003; supports CI gate iii).
//
// Greps the THREE PURE packages (avc_contracts, avc_session,
// avc_adapters_fixture) for constructs that would break bit-exact determinism:
//
//   * DateTime.now      — ambient wall-clock reads (inject a Clock port instead)
//   * Random            — unseeded/ambient randomness (inject an IdSource instead)
//   * socket / network  — dart:io + dart:html network classes (Socket family,
//                         HttpClient/HttpServer, WebSocket). NOTE: dart:io FILE
//                         I/O (File/Directory) is NOT network and is allowed —
//                         only the network classes below are forbidden.
//
// FAILS CLOSED: any hit in any scanned .dart file exits non-zero. Runs offline,
// uses only file I/O (no network), and is platform-agnostic — it is wired into
// `melos run ci` and becomes a first-class static-guard CI step in T100/T101.
//
// Allowlist: the guard tool sources themselves legitimately contain the pattern
// literals (as search strings / diagnostic messages), so they are skipped by
// basename — this is the "narrow allowlist for its own source" the guard needs
// and nothing else is exempt.
//
// Run from the app root: `dart run packages/avc_contracts/tool/determinism_guard.dart`.

import 'dart:io';

const List<String> _purePackages = <String>[
  'packages/avc_contracts',
  'packages/avc_session',
  'packages/avc_adapters_fixture',
];

const List<String> _scanSubdirs = <String>['lib', 'test', 'tool'];

/// Guard sources that contain the forbidden pattern literals as data — skipped
/// so the determinism/import-split guards do not flag themselves.
const Set<String> _allowlistedBasenames = <String>{
  'determinism_guard.dart',
  'import_split_check.dart',
};

/// Forbidden identifiers/patterns, as a single word-bounded alternation.
final RegExp _forbidden = RegExp(
  r'\b(?:'
  r'DateTime\.now'
  r'|Random'
  r'|Socket'
  r'|RawSocket'
  r'|SecureSocket'
  r'|ServerSocket'
  r'|RawServerSocket'
  r'|SecureServerSocket'
  r'|RawDatagramSocket'
  r'|RawSynchronousSocket'
  r'|HttpClient'
  r'|HttpServer'
  r'|WebSocket'
  r')\b',
);

void main() {
  final List<String> violations = <String>[];
  var scannedFiles = 0;

  for (final String pkg in _purePackages) {
    if (!Directory(pkg).existsSync()) {
      stderr.writeln(
        'determinism_guard: expected pure package dir not found: $pkg\n'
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
          final RegExpMatch? match = _forbidden.firstMatch(lines[i]);
          if (match != null) {
            violations.add(
              '${entity.path}:${i + 1}: forbidden `${match.group(0)}` '
              '— ${lines[i].trim()}',
            );
          }
        }
      }
    }
  }

  if (violations.isEmpty) {
    stdout.writeln(
      'determinism_guard: OK — no forbidden APIs in the 3 pure packages '
      '($scannedFiles .dart files scanned).',
    );
    return;
  }

  stderr.writeln(
    'determinism_guard: FAILED — forbidden non-deterministic API(s) in a pure '
    'package (inject a Clock/IdSource port or move network use behind a seam):',
  );
  for (final String v in violations) {
    stderr.writeln('  $v');
  }
  exitCode = 1;
}
