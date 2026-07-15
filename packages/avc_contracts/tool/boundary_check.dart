// Production-boundary check — T096 build-out (gate vii; FR-037).
//
// This tool enforces the load-bearing half of the repository boundary: the app
// (codexFactory `apps/avatar-client-lab/`) MUST NOT write an openxFactory-owned
// NEUTRAL artifact. Those artifacts live in the app only as the VENDORED,
// content-addressed mirror under `packages/avc_contracts/assets/` (the
// contract-v1.7 kernel + contract-v1.8 UI-profile sets + the standalone evidence
// inputs). That mirror is written ONLY by `sync_contracts.dart` (the sole tool
// permitted to read a local openxFactory checkout, locked decision 3); any OTHER
// write into it — a hand-edit of a tracked file, OR a brand-new file added
// outside a sync run — is a boundary violation and fails closed.
//
// The check inspects the codexFactory worktree for app-side writes into the
// neutral mirror and fails if any are found, UNLESS this is a sync run
// (`--sync`, or env `AVC_SYNC_CONTRACTS=1`), which `sync_contracts.dart` sets
// while it re-vendors + re-pins. Two write classes are classified (the T096
// build-out over the T028 scaffold, which caught only the first):
//   (1) TRACKED edits — `git diff --name-only <base>` (staged + unstaged);
//   (2) ADDED-OUTSIDE-SYNC writes — untracked files
//       (`git ls-files --others --exclude-standard`). The boundary is about WHAT
//       the app writes into the neutral mirror, not only what it modifies in an
//       already-tracked file; a smuggled brand-new neutral file that is never
//       `git add`-ed must be rejected too.
//
// The gate-vii owned-surface RBG-001 scan (no provider credential / live model
// call / WebRTC media plane / session-broker network client) + the harness
// compiled-out / asserted-absent assertion live in the companion
// `production_boundary_gate.dart`; the two tools together are gate vii.
//
// Purity/guards: pure Dart tool using file/subprocess I/O only (git). Uses no
// wall-clock read, no entropy source, and no network/socket class — it stays
// green under the determinism + import-split guards (which scan tool/).
//
// Run from the app root: `dart run packages/avc_contracts/tool/boundary_check.dart`.

import 'dart:io';

/// Substring markers of the vendored, openxFactory-owned NEUTRAL mirror. A
/// changed path containing any of these is neutral (only `sync_contracts` may
/// write it). Anchored on `avc_contracts/assets/<set>/` so app code never
/// false-positives.
const List<String> _neutralVendoredMarkers = <String>[
  'packages/avc_contracts/assets/contract-v1.7/',
  'packages/avc_contracts/assets/contract-v1.8/',
  'packages/avc_contracts/assets/evidence-inputs/',
];

bool _isNeutralVendoredPath(String path) =>
    _neutralVendoredMarkers.any(path.contains);

/// Whether this invocation is an authorized `sync_contracts` re-vendor run.
bool _isSyncRun(List<String> args) =>
    args.contains('--sync') ||
    Platform.environment['AVC_SYNC_CONTRACTS'] == '1';

/// The base ref to diff against (default HEAD). `--base <ref>` overrides.
String _baseRef(List<String> args) {
  final int i = args.indexOf('--base');
  if (i >= 0 && i + 1 < args.length) {
    return args[i + 1];
  }
  return 'HEAD';
}

/// Split git stdout into non-empty, repo-root-relative path lines.
List<String> _pathLines(String stdout) => stdout
    .split('\n')
    .map((String line) => line.trim())
    .where((String line) => line.isNotEmpty)
    .toList();

/// TRACKED working-tree changes vs [base] (staged + unstaged). git prints
/// repo-root-relative paths, which the neutral markers match on.
List<String> _trackedChanges(String base) {
  final ProcessResult result =
      Process.runSync('git', <String>['diff', '--name-only', base]);
  if (result.exitCode != 0) {
    stderr.writeln(
      'boundary_check: `git diff --name-only $base` failed '
      '(exit ${result.exitCode}): ${result.stderr}',
    );
    exitCode = 2;
    return const <String>[];
  }
  return _pathLines(result.stdout as String);
}

/// UNTRACKED (added-outside-sync) files — a brand-new file that was never
/// `git add`-ed still counts as an app-side write into the mirror. Honors
/// `.gitignore` (`--exclude-standard`) so build artifacts never false-positive.
List<String> _untrackedAdds() {
  final ProcessResult result = Process.runSync(
    'git',
    <String>['ls-files', '--others', '--exclude-standard'],
  );
  if (result.exitCode != 0) {
    stderr.writeln(
      'boundary_check: `git ls-files --others --exclude-standard` failed '
      '(exit ${result.exitCode}): ${result.stderr}',
    );
    exitCode = 2;
    return const <String>[];
  }
  return _pathLines(result.stdout as String);
}

/// The union of tracked edits + added-outside-sync writes vs [base].
List<String> _appWrites(String base) {
  final List<String> tracked = _trackedChanges(base);
  if (exitCode == 2) {
    return const <String>[];
  }
  final List<String> untracked = _untrackedAdds();
  if (exitCode == 2) {
    return const <String>[];
  }
  final Set<String> union = <String>{...tracked, ...untracked};
  final List<String> paths = union.toList()..sort();
  return paths;
}

void main(List<String> args) {
  final List<String> changed = _appWrites(_baseRef(args));
  if (exitCode == 2) {
    return; // git failed; message already emitted
  }

  final List<String> violations =
      changed.where(_isNeutralVendoredPath).toList();

  if (violations.isEmpty) {
    stdout.writeln(
      'boundary_check: OK — no app-side edit to a neutral vendored path '
      '(${changed.length} changed path(s) scanned).',
    );
    return;
  }

  if (_isSyncRun(args)) {
    stdout.writeln(
      'boundary_check: OK — sync run; the vendored neutral mirror may be '
      'rewritten by sync_contracts (${violations.length} vendored path(s)).',
    );
    return;
  }

  stderr.writeln(
    'boundary_check: FAILED — the app touched an openxFactory-owned NEUTRAL '
    'vendored artifact outside a sync_contracts run (gate vii). Neutral '
    'artifacts are edited in openxFactory and re-vendored via sync_contracts, '
    'never hand-edited in-app:',
  );
  for (final String v in violations) {
    stderr.writeln('  $v');
  }
  exitCode = 1;
}
