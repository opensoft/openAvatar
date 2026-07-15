// Repository-boundary rejection tests (T092 — US6 / Phase 8; FR-037, gate vii).
//
// FR-037 (settled law): the Flutter avatar-client app + its Dart bindings live
// ONLY in codexFactory `apps/avatar-client-lab/`; openxFactory retains ownership
// of the neutral contracts, registries, and shared conformance fixtures. A change
// to a neutral contract / registry / shared conformance fixture proposed FROM the
// app MUST be rejected and required in openxFactory (contributed upstream, never
// forked into the app). The app carries those artifacts only as the VENDORED,
// content-addressed mirror under `packages/avc_contracts/assets/`, written ONLY by
// `sync_contracts.dart`.
//
// This suite drives the T028 scaffold `tool/boundary_check.dart` to its FULL T096
// build-out semantics via ISOLATED scratch git repos under the system temp dir —
// it NEVER mutates the real worktree's vendored assets. Each case builds a throw-
// away repo mirroring the app tree, edits a path, runs the real tool with its CWD
// set to that scratch repo, and asserts the exit code / message.
//
// TDD posture (LAW — authored RED-first). Two T096 build-out obligations fail
// against the current scaffold and are the by-design RED:
//   (B) the scaffold diffs only TRACKED changes (`git diff --name-only`), so an
//       UNTRACKED newly-added neutral file slips through — T096 must classify
//       added-outside-sync writes (the scaffold's own "SCAFFOLD BOUNDS" note);
//   (C) `tool/production_boundary_gate.dart` (the gate-vii owned-surface RBG-001
//       scan for a provider credential / live model call / WebRTC media plane /
//       session-broker network client) is not authored yet.
// The already-correct scaffold semantics (Group A) pass today; the suite as a
// whole is RED until T096 lands both obligations.
//
// Purity: pure Dart tool driver — file + subprocess (git / dart) I/O only. No
// wall-clock, no entropy, no network/socket class (the determinism guard scans
// tool/, not this test; the test itself touches only /tmp + git).

import 'dart:io';

import 'package:test/test.dart';

// ---------------------------------------------------------------------------
// Tool-path resolution (across `dart test` CWDs: in-package vs app root).
// ---------------------------------------------------------------------------

String _resolveToolAbs(String toolFile) {
  final List<String> candidates = <String>[
    'tool/$toolFile', // cwd = packages/avc_contracts
    'packages/avc_contracts/tool/$toolFile', // cwd = apps/avatar-client-lab
  ];
  for (final String c in candidates) {
    final File f = File(c);
    if (f.existsSync()) {
      return f.absolute.path;
    }
  }
  // Not found (e.g. the not-yet-built production_boundary_gate.dart) — return the
  // absolute path it WILL live at, so the run fails with "file not found" (the
  // intended RED for that gate's T096 build-out).
  return File(candidates.first).absolute.path;
}

final String _boundaryCheckAbs = _resolveToolAbs('boundary_check.dart');
final String _productionGateAbs = _resolveToolAbs('production_boundary_gate.dart');

// ---------------------------------------------------------------------------
// Scratch git-repo scaffolding (isolated under the system temp dir).
// ---------------------------------------------------------------------------

/// A fresh, isolated git repo under the system temp dir, cleaned up after the
/// test. NEVER the real worktree.
Directory _newScratchRepo() {
  final Directory dir =
      Directory.systemTemp.createTempSync('avc_boundary_check_');
  addTearDown(() {
    if (dir.existsSync()) {
      dir.deleteSync(recursive: true);
    }
  });
  _git(dir, <String>['init', '-q']);
  _git(dir, <String>['config', 'user.email', 'boundary-test@example.com']);
  _git(dir, <String>['config', 'user.name', 'AVC Boundary Test']);
  _git(dir, <String>['config', 'commit.gpgsign', 'false']);
  return dir;
}

ProcessResult _git(Directory repo, List<String> args) {
  final ProcessResult r =
      Process.runSync('git', args, workingDirectory: repo.path);
  // `diff` may legitimately exit 1; every setup command must succeed.
  if (args.first != 'diff' && r.exitCode != 0) {
    fail('git ${args.join(' ')} failed (${r.exitCode}): ${r.stderr}');
  }
  return r;
}

void _write(Directory repo, String relPath, String content) {
  final File f = File('${repo.path}/$relPath');
  f.parent.createSync(recursive: true);
  f.writeAsStringSync(content);
}

void _commitAll(Directory repo, String message) {
  _git(repo, <String>['add', '-A']);
  _git(repo, <String>['commit', '-q', '-m', message]);
}

/// Run `tool/boundary_check.dart` with CWD = [repo] (so its `git diff` inspects
/// the scratch repo). [args] are passed through (e.g. `--sync`).
ProcessResult _runBoundaryCheck(
  Directory repo, {
  List<String> args = const <String>[],
  Map<String, String>? env,
}) {
  return Process.runSync(
    'dart',
    <String>['run', _boundaryCheckAbs, ...args],
    workingDirectory: repo.path,
    environment: env,
  );
}

/// Run `tool/production_boundary_gate.dart` with CWD = [repo] (owned-surface
/// scan). Not authored yet (T096) — the run fails until it lands.
ProcessResult _runProductionGate(Directory repo) {
  return Process.runSync(
    'dart',
    <String>['run', _productionGateAbs],
    workingDirectory: repo.path,
  );
}

String _out(ProcessResult r) => '${r.stdout}\n${r.stderr}';

// A representative path in each of the three vendored neutral sets the scaffold
// markers anchor on.
const String _neutralV17 =
    'packages/avc_contracts/assets/contract-v1.7/contracts/avatar-client/'
    'registries/events.registry.yaml';
const String _neutralV18 =
    'packages/avc_contracts/assets/contract-v1.8/contracts/schemas/'
    'avatar-first-ui-profile.schema.yaml';
const String _neutralEvidence =
    'packages/avc_contracts/assets/evidence-inputs/client-acceptance-map.yaml';

void main() {
  // -------------------------------------------------------------------------
  // Group A — FR-037 neutral-artifact rejection (already-correct scaffold).
  // -------------------------------------------------------------------------
  group('boundary_check rejects app-side edits to neutral vendored artifacts',
      () {
    test('a neutral contract-v1.7 registry edit is REJECTED and pointed upstream',
        () {
      final Directory repo = _newScratchRepo();
      _write(repo, _neutralV17, 'schema_version: 1\nmembers: []\n');
      _write(repo, 'packages/app/lib/main_lab.dart', '// app\n');
      _commitAll(repo, 'base');
      _write(repo, _neutralV17, 'schema_version: 1\nmembers: [tampered]\n');

      final ProcessResult r = _runBoundaryCheck(repo);
      expect(r.exitCode, isNot(0),
          reason: 'a neutral registry edit from the app is rejected (FR-037)');
      expect(_out(r), contains(_neutralV17),
          reason: 'the offending neutral path is named');
    });

    test('a neutral contract-v1.8 UI-profile schema edit is REJECTED', () {
      final Directory repo = _newScratchRepo();
      _write(repo, _neutralV18, 'schema_version: 1\n');
      _commitAll(repo, 'base');
      _write(repo, _neutralV18, 'schema_version: 2\n');

      final ProcessResult r = _runBoundaryCheck(repo);
      expect(r.exitCode, isNot(0),
          reason: 'a neutral v1.8 schema edit from the app is rejected (FR-037)');
    });

    test('a standalone vendored evidence-input edit is REJECTED', () {
      final Directory repo = _newScratchRepo();
      _write(repo, _neutralEvidence, 'scenarios: []\n');
      _commitAll(repo, 'base');
      _write(repo, _neutralEvidence, 'scenarios: [tampered]\n');

      final ProcessResult r = _runBoundaryCheck(repo);
      expect(r.exitCode, isNot(0),
          reason: 'a vendored evidence-input edit from the app is rejected');
    });

    test('an APP-OWNED edit (lib/tool, non-vendored) is ALLOWED', () {
      final Directory repo = _newScratchRepo();
      _write(repo, 'packages/app/lib/reduce_view.dart', '// v1\n');
      _write(repo, 'packages/avc_session/lib/reduce.dart', '// v1\n');
      // avc_contracts LIB is app-owned; only its assets/<set>/ mirror is neutral.
      _write(repo, 'packages/avc_contracts/lib/fixtures/fixture_loader.dart',
          '// v1\n');
      _commitAll(repo, 'base');
      _write(repo, 'packages/app/lib/reduce_view.dart', '// v2\n');
      _write(repo, 'packages/avc_session/lib/reduce.dart', '// v2\n');
      _write(repo, 'packages/avc_contracts/lib/fixtures/fixture_loader.dart',
          '// v2\n');

      final ProcessResult r = _runBoundaryCheck(repo);
      expect(r.exitCode, 0,
          reason: 'app-owned source is freely editable in-app (not a boundary '
              'violation) — the marker is anchored on assets/<set>/, not the '
              'whole avc_contracts package');
    });

    test('a --sync run may rewrite the vendored mirror (sync_contracts bypass)',
        () {
      final Directory repo = _newScratchRepo();
      _write(repo, _neutralV17, 'v: 1\n');
      _commitAll(repo, 'base');
      _write(repo, _neutralV17, 'v: 2\n');

      final ProcessResult r = _runBoundaryCheck(repo, args: <String>['--sync']);
      expect(r.exitCode, 0,
          reason: 'sync_contracts is the sole authorized re-vendorer of the '
              'neutral mirror (--sync bypass)');
    });

    test('the AVC_SYNC_CONTRACTS=1 env also authorizes the sync bypass', () {
      final Directory repo = _newScratchRepo();
      _write(repo, _neutralV17, 'v: 1\n');
      _commitAll(repo, 'base');
      _write(repo, _neutralV17, 'v: 2\n');

      final ProcessResult r = _runBoundaryCheck(
        repo,
        env: <String, String>{'AVC_SYNC_CONTRACTS': '1'},
      );
      expect(r.exitCode, 0,
          reason: 'the env flag sync_contracts sets while re-vendoring bypasses '
              'the boundary rejection');
    });
  });

  // -------------------------------------------------------------------------
  // Group B — the FULL T096 build-out of boundary_check (RED against scaffold).
  // -------------------------------------------------------------------------
  group('boundary_check FULL build-out (T096) — added-outside-sync writes', () {
    test('an UNTRACKED newly-added neutral file is REJECTED (not just tracked '
        'edits)', () {
      // The scaffold diffs only TRACKED changes, so a brand-new neutral file that
      // is never `git add`-ed slips through. T096 must classify added-outside-sync
      // writes — the boundary is about WHAT the app writes into the neutral
      // mirror, not only what it modifies in an existing tracked file.
      final Directory repo = _newScratchRepo();
      _write(repo, 'packages/app/lib/main_lab.dart', '// app\n');
      _commitAll(repo, 'base');
      // A new neutral file, left UNTRACKED (no git add) — an added-outside-sync
      // write into the vendored mirror.
      _write(
        repo,
        'packages/avc_contracts/assets/contract-v1.7/contracts/avatar-client/'
        'registries/smuggled.registry.yaml',
        'schema_version: 1\n',
      );

      final ProcessResult r = _runBoundaryCheck(repo);
      expect(r.exitCode, isNot(0),
          reason: 'an untracked/added-outside-sync write into the neutral mirror '
              'must be rejected (FR-037; the scaffold\'s T096 build-out). The '
              'scaffold passes it (git diff misses untracked) — this is the RED.');
    });
  });

  // -------------------------------------------------------------------------
  // Group C — gate vii production_boundary_gate owned-surface scan (T096 RED).
  // -------------------------------------------------------------------------
  group('production_boundary_gate (T096, gate vii) — owned-surface RBG-001 scan',
      () {
    test('a CLEAN owned surface passes the gate', () {
      final Directory repo = _newScratchRepo();
      _write(repo, 'packages/app/lib/main_lab.dart',
          "import 'package:flutter/material.dart';\n// clean lab harness\n");
      _write(repo, 'packages/avc_session/lib/reduce.dart', '// pure reducer\n');
      _commitAll(repo, 'base');

      // Gate not authored yet (T096) → this is the crisp RED reason.
      expect(File(_productionGateAbs).existsSync(), isTrue,
          reason: 'production_boundary_gate.dart is the gate-vii T096 build-out '
              '(owned-surface RBG-001 scan) — not authored yet');
      final ProcessResult r = _runProductionGate(repo);
      expect(r.exitCode, 0,
          reason: 'a clean owned surface (no credential / live model call / '
              'WebRTC / broker client) passes gate vii');
    });

    test('a WebRTC media plane in the owned surface is REJECTED (FR-002)', () {
      final Directory repo = _newScratchRepo();
      _write(repo, 'packages/app/lib/live_media.dart',
          'final pc = RTCPeerConnection();\n');
      _commitAll(repo, 'base');

      expect(File(_productionGateAbs).existsSync(), isTrue,
          reason: 'production_boundary_gate.dart (gate vii) not authored yet — T096');
      final ProcessResult r = _runProductionGate(repo);
      expect(r.exitCode, isNot(0),
          reason: 'a WebRTC media plane in the owned surface must fail gate vii '
              '(RBG-001/FR-002)');
      expect(_out(r), contains('packages/app/lib/live_media.dart'),
          reason: 'the gate names the offending owned-surface file');
    });

    test('a session-broker network client in the owned surface is REJECTED', () {
      final Directory repo = _newScratchRepo();
      _write(repo, 'packages/app/lib/broker_client.dart',
          "final s = WebSocket.connect('wss://broker.example/session');\n");
      _commitAll(repo, 'base');

      expect(File(_productionGateAbs).existsSync(), isTrue,
          reason: 'production_boundary_gate.dart (gate vii) not authored yet — T096');
      final ProcessResult r = _runProductionGate(repo);
      expect(r.exitCode, isNot(0),
          reason: 'a session-broker network client in the owned surface must fail '
              'gate vii (RBG-001/FR-002)');
      expect(_out(r), contains('packages/app/lib/broker_client.dart'),
          reason: 'the gate names the offending owned-surface file');
    });

    test('a provider credential in the owned surface is REJECTED', () {
      final Directory repo = _newScratchRepo();
      _write(repo, 'packages/app/lib/secrets.dart',
          "const apiKey = 'sk-live-DEADBEEFprovidercredential';\n");
      _commitAll(repo, 'base');

      expect(File(_productionGateAbs).existsSync(), isTrue,
          reason: 'production_boundary_gate.dart (gate vii) not authored yet — T096');
      final ProcessResult r = _runProductionGate(repo);
      expect(r.exitCode, isNot(0),
          reason: 'a provider credential in the owned surface must fail gate vii '
              '(RBG-001/FR-002)');
    });
  });
}
