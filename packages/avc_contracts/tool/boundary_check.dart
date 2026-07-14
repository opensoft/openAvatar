// Production-boundary check — SCAFFOLD (T028, gate vii substrate; FR-037).
//
// Full build-out is T096. This scaffold enforces the load-bearing half of the
// repository boundary: the app (codexFactory `apps/avatar-client-lab/`) MUST NOT
// edit an openxFactory-owned NEUTRAL artifact. Those artifacts live in the app
// only as the VENDORED, content-addressed mirror under
// `packages/avc_contracts/assets/` (the contract-v1.7 kernel + contract-v1.8
// UI-profile sets + the standalone evidence inputs). That mirror is written ONLY
// by `sync_contracts.dart` (the sole tool permitted to read a local openxFactory
// checkout, locked decision 3); any OTHER change touching it — a hand-edit, a
// re-vendor outside a sync run — is a boundary violation and fails closed.
//
// The check reads the codexFactory worktree git diff (tracked changes vs a base
// ref, default HEAD) and fails if any changed path is a neutral vendored path,
// UNLESS this is a sync run (`--sync`, or env `AVC_SYNC_CONTRACTS=1`), which
// `sync_contracts.dart` sets while it re-vendors + re-pins.
//
// SCAFFOLD BOUNDS (finished in T096): the full gate also scans the owned surface
// for a provider credential / live model call / WebRTC media plane / session
// broker network client, asserts the harness is compiled out + absent from the
// production build (RBG-001), and classifies untracked/added-outside-sync writes.
// This scaffold covers only the diff-side neutral-path rejection.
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

/// Tracked working-tree changes vs [base] (staged + unstaged; NOT untracked —
/// an untracked first-vendoring is not a rewrite). git prints repo-root-relative
/// paths, which the neutral markers match on.
List<String> _changedPaths(String base) {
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
  return (result.stdout as String)
      .split('\n')
      .map((String line) => line.trim())
      .where((String line) => line.isNotEmpty)
      .toList();
}

void main(List<String> args) {
  final List<String> changed = _changedPaths(_baseRef(args));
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
