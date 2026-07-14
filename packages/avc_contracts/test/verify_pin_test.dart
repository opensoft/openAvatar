// verify_pin_test.dart (T015 — Phase 2 Foundational).
//
// Asserts the CI-locus (OFFLINE-decidable) behavior of gate (ii) `verify_pin`
// (tool/verify_pin.dart, T016 — the gate that runs FIRST in CI). Every rule
// exercised here is offline-decidable from the vendored assets + the baked
// contract_pin.yaml alone; NONE consults the published aggregate manifest, the
// upstream contract tree, or any network endpoint (contract-pin.md rules 1/2/4/5b;
// data-model §1; ci-gates.md gate ii). The live manifest cross-check (rule 3) is
// a SYNC-TIME obligation in sync_contracts.dart (T011) and is deliberately NOT a
// CI check — this suite proves verify_pin never performs it.
//
// DRIVEN AS A SUBPROCESS (the real CI contract): verify_pin is a fail-closed CLI
// with a non-zero exit on any violation, invoked FIRST by `melos run ci`. This
// suite runs the tool via `dart run tool/verify_pin.dart --app-root <root>` and
// asserts on exit code + a stable stdout/stderr signature — exactly how CI
// consumes it. Nothing here imports the tool at compile time, so this file
// compiles and runs RED (TDD) BEFORE tool/verify_pin.dart exists: the happy /
// sandbox cases expect exit 0 + `verify_pin: OK` (a missing tool exits non-zero
// with no such banner) and every negative case expects a specific `[rule N]`
// signature the real tool alone emits.
//
// NEVER mutates the real vendored assets / pin: every negative proof copies the
// pin + assets into a fresh /tmp scratch app-root and mutates THAT (checkpoint
// discipline). The clean-scratch sandbox — a /tmp tree carrying ONLY the pin +
// assets, with no upstream tree and no aggregate manifest anywhere in it —
// doubles as the "by construction" proof that verify_pin needs neither to pass.
//
// Purity: this pure package forbids wall-clock / entropy / network APIs. This
// test uses only file I/O, a child `dart` process, and a sha digest — none of
// the forbidden non-deterministic constructs (the determinism guard scans test/).

import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:test/test.dart';

// ---------------------------------------------------------------------------
// Fixed provenance from the baked contract_pin.yaml (already synced). These are
// data the tool must agree with; the suite mutates COPIES of them in /tmp.
// ---------------------------------------------------------------------------

/// The exact 40-hex commit baked into both bundles of the real pin.
const String _bakedCommit = '27b35568d8384cc62396939d1a039fcd9a11ba21';

/// A manifest-LISTED v1.8 member: the profile schema. At CI it is verified by
/// RECOMPUTED digest only (never manifest-cross-checked — that is a sync-time
/// obligation). Its vendored path under packages/avc_contracts.
const String _profileSchemaAssetRel =
    'assets/contract-v1.8/contracts/schemas/avatar-first-ui-profile.schema.yaml';

/// Non-manifest vendored members — verified at CI by RECOMPUTED digest ONLY,
/// never manifest-cross-checked (redaction/*, kernel-handoff.yaml, the v1.8
/// examples acceptance map + fixtures). Vendored paths under packages/avc_contracts.
const List<String> _nonManifestAssetRel = <String>[
  'assets/contract-v1.7/contracts/avatar-client/redaction/denylist-patterns.yaml',
  'assets/contract-v1.7/contracts/avatar-client/redaction/sentinels.yaml',
  'assets/contract-v1.7/contracts/avatar-client/kernel-handoff.yaml',
  'assets/contract-v1.8/examples/avatar-first-ui/avatar-first-ui-acceptance-map.yaml',
  'assets/contract-v1.8/examples/avatar-first-ui/fixtures/negative/unsafe-render.yaml',
];

/// The recorded index.yaml digest (a manifest-listed member) — used to prove a
/// TAMPERED RECORDED digest also fails rule 2 (drift from the pin side).
const String _indexRecordedDigest =
    'c4372f1981b57c0e1fc62f71303ee1d831061caab729a34238aee1dd47765bb9';

/// The recorded checklist digest — repointed when the count test mutates the
/// checklist so rule 2 stays satisfied and rule 5b is isolated.
const String _checklistRecordedDigest =
    '1295af944cbe7ef1d3d594c77bf68c6e4708bc72398c93a3f808cc96de2f5099';

/// The v1.8 acceptance-map enumeration entry (removed to prove rule 4).
const String _acceptanceMapEntry = '''
      - path: examples/avatar-first-ui/avatar-first-ui-acceptance-map.yaml
        manifest_cross_checked: false
        sha256: "aeb04719bd69c29e955bc067cf1b60f00fc390e71486cdc773bbed945ea1490e"
''';

// ---------------------------------------------------------------------------
// Roots + subprocess driver
// ---------------------------------------------------------------------------

/// Resolve the real app root (dir carrying contract_pin.yaml + packages/
/// avc_contracts) by walking up from the test's CWD (packages/avc_contracts
/// under `dart test`; the app root under a from-root run).
String _resolveAppRoot() {
  Directory dir = Directory.current.absolute;
  for (var i = 0; i < 8; i++) {
    if (File('${dir.path}/contract_pin.yaml').existsSync() &&
        Directory('${dir.path}/packages/avc_contracts').existsSync()) {
      return dir.path;
    }
    final Directory parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  throw StateError('could not locate the app root from ${Directory.current.path}');
}

final String _appRoot = _resolveAppRoot();
final String _verifyPinPath =
    '$_appRoot/packages/avc_contracts/tool/verify_pin.dart';

/// Run verify_pin against [appRoot] (the tool file itself always resolves from
/// the real package so its deps load; --app-root points at the data root).
ProcessResult _runVerifyPin(String appRoot) => Process.runSync(
      'dart',
      <String>['run', _verifyPinPath, '--app-root', appRoot],
      workingDirectory: _appRoot,
    );

// ---------------------------------------------------------------------------
// Scratch: copy the pin + assets into a fresh /tmp app-root, then mutate THAT.
// ---------------------------------------------------------------------------

/// A minimal, self-contained scratch app-root under /tmp carrying ONLY
/// contract_pin.yaml + packages/avc_contracts/assets/ — no upstream tree, no
/// aggregate manifest anywhere in it.
String _makeScratchAppRoot() {
  final Directory scratch =
      Directory.systemTemp.createTempSync('avc_verify_pin_');
  File('${scratch.path}/contract_pin.yaml')
      .writeAsBytesSync(File('$_appRoot/contract_pin.yaml').readAsBytesSync());
  _copyDir(
    Directory('$_appRoot/packages/avc_contracts/assets'),
    Directory('${scratch.path}/packages/avc_contracts/assets'),
  );
  return scratch.path;
}

void _copyDir(Directory src, Directory dst) {
  dst.createSync(recursive: true);
  for (final FileSystemEntity e in src.listSync(recursive: true)) {
    final String rel = e.path.substring(src.path.length + 1);
    if (e is Directory) {
      Directory('${dst.path}/$rel').createSync(recursive: true);
    } else if (e is File) {
      final File target = File('${dst.path}/$rel');
      target.parent.createSync(recursive: true);
      target.writeAsBytesSync(e.readAsBytesSync());
    }
  }
}

String _scratchPin(String scratchRoot) => '$scratchRoot/contract_pin.yaml';
String _scratchAsset(String scratchRoot, String assetRel) =>
    '$scratchRoot/packages/avc_contracts/$assetRel';

void _rewritePin(String scratchRoot, String Function(String) edit) {
  final File pin = File(_scratchPin(scratchRoot));
  pin.writeAsStringSync(edit(pin.readAsStringSync()));
}

// ---------------------------------------------------------------------------
// Suite
// ---------------------------------------------------------------------------

void main() {
  // ---- Happy path: the real baked pin verifies offline (exit 0) -------------
  test('gate (ii): the real baked pin verifies clean (exit 0)', () {
    final ProcessResult r = _runVerifyPin(_appRoot);
    expect(r.exitCode, 0,
        reason: 'baked pin must verify offline\nSTDOUT:${r.stdout}\nSTDERR:${r.stderr}');
    expect(r.stdout, contains('verify_pin: OK'));
  });

  // ---- Rule 1: a tag-only / commit-less pin is rejected ---------------------
  group('rule 1 — not content-addressed → reject', () {
    test('a commit-less (empty commit) pin fails', () {
      final String root = _makeScratchAppRoot();
      _rewritePin(root, (String s) => s.replaceFirst('"$_bakedCommit"', '""'));
      final ProcessResult r = _runVerifyPin(root);
      expect(r.exitCode, isNonZero);
      expect(r.stderr, contains('verify_pin: FAILED'));
      expect(r.stderr, contains('[rule 1]'));
    });

    test('a tag-as-commit (non-40-hex) pin fails', () {
      final String root = _makeScratchAppRoot();
      _rewritePin(root,
          (String s) => s.replaceFirst('"$_bakedCommit"', '"avatar-client-contracts-v1.0.0"'));
      final ProcessResult r = _runVerifyPin(root);
      expect(r.exitCode, isNonZero);
      expect(r.stderr, contains('[rule 1]'));
    });
  });

  // ---- Rule 2: per-file digest drift fails before any test ------------------
  group('rule 2 — recomputed digest drift → fail', () {
    test('a mutated manifest-LISTED member (profile schema) fails by recomputed '
        'digest (manifest-checked at SYNC time only, never CI)', () {
      final String root = _makeScratchAppRoot();
      File(_scratchAsset(root, _profileSchemaAssetRel))
          .writeAsStringSync('\n# drift\n', mode: FileMode.append);
      final ProcessResult r = _runVerifyPin(root);
      expect(r.exitCode, isNonZero);
      expect(r.stderr, contains('[rule 2]'));
      expect(r.stderr, contains('avatar-first-ui-profile.schema.yaml'));
    });

    for (final String assetRel in _nonManifestAssetRel) {
      test('a mutated NON-manifest member (${assetRel.split('/').last}) fails by '
          'recomputed digest only', () {
        final String root = _makeScratchAppRoot();
        File(_scratchAsset(root, assetRel))
            .writeAsStringSync('\n# drift\n', mode: FileMode.append);
        final ProcessResult r = _runVerifyPin(root);
        expect(r.exitCode, isNonZero);
        expect(r.stderr, contains('[rule 2]'));
      });
    }

    test('a TAMPERED recorded digest (pin side) fails', () {
      final String root = _makeScratchAppRoot();
      // Flip the first hex nibble of the recorded index.yaml digest.
      final String tampered =
          (_indexRecordedDigest[0] == 'c' ? 'd' : 'c') + _indexRecordedDigest.substring(1);
      _rewritePin(root,
          (String s) => s.replaceFirst('"$_indexRecordedDigest"', '"$tampered"'));
      final ProcessResult r = _runVerifyPin(root);
      expect(r.exitCode, isNonZero);
      expect(r.stderr, contains('[rule 2]'));
    });

    test('a MISSING vendored file fails', () {
      final String root = _makeScratchAppRoot();
      File(_scratchAsset(root, _profileSchemaAssetRel)).deleteSync();
      final ProcessResult r = _runVerifyPin(root);
      expect(r.exitCode, isNonZero);
      expect(r.stderr, contains('[rule 2]'));
    });
  });

  // ---- Rule 4: the v1.8 UI-profile set is present & enumerated ---------------
  test('rule 4 — a v1.8 set missing its acceptance map (not enumerated) fails',
      () {
    final String root = _makeScratchAppRoot();
    _rewritePin(root, (String s) => s.replaceFirst(_acceptanceMapEntry, ''));
    final ProcessResult r = _runVerifyPin(root);
    expect(r.exitCode, isNonZero);
    expect(r.stderr, contains('[rule 4]'));
  });

  // ---- Rule 5b: exactly-22-entry count on the P10 checklist ------------------
  test('rule 5b — a P10 checklist with != 22 scenarios fails (digest kept '
      'consistent so rule 5b is isolated)', () {
    final String root = _makeScratchAppRoot();
    const String checklistRel =
        'assets/evidence-inputs/capability-scenarios-checklist.yaml';
    final File checklist = File(_scratchAsset(root, checklistRel));
    // Add a 23rd scenario, then repoint the recorded digest so rule 2 passes and
    // ONLY the count check (rule 5b) can fail.
    checklist.writeAsStringSync(
        '  - title: "Extra bogus scenario for the count test"\n',
        mode: FileMode.append);
    final String newDigest =
        sha256.convert(checklist.readAsBytesSync()).toString();
    _rewritePin(root,
        (String s) => s.replaceFirst('"$_checklistRecordedDigest"', '"$newDigest"'));
    final ProcessResult r = _runVerifyPin(root);
    expect(r.exitCode, isNonZero);
    expect(r.stderr, contains('[rule 5b]'));
    expect(r.stderr, contains('22'));
  });

  // ---- Offline law, BY CONSTRUCTION -----------------------------------------
  group('offline law — no aggregate-manifest / upstream-tree / network read', () {
    test('a /tmp sandbox app-root with ONLY the pin + assets (no upstream tree, '
        'no aggregate manifest) still verifies clean (exit 0)', () {
      final String root = _makeScratchAppRoot();
      final ProcessResult r = _runVerifyPin(root);
      expect(r.exitCode, 0,
          reason: 'verify_pin must decide gate ii from the pin + vendored assets '
              'alone\nSTDOUT:${r.stdout}\nSTDERR:${r.stderr}');
      expect(r.stdout, contains('verify_pin: OK'));
      // The sandbox truly carries no upstream tree / aggregate manifest.
      expect(Directory('$root/openxFactory').existsSync(), isFalse);
      expect(File('$root/contracts/manifest.yaml').existsSync(), isFalse);
    });

    test('the tool source exposes no upstream-tree / manifest / subprocess / '
        'network path (imports bounded to io + crypto + yaml)', () {
      final String src = File(_verifyPinPath).readAsStringSync();

      // Imports are bounded to the offline substrate only.
      const Set<String> allowedImports = <String>{
        'dart:io',
        'dart:convert',
        'package:crypto/crypto.dart',
        'package:yaml/yaml.dart',
      };
      final Iterable<RegExpMatch> imports =
          RegExp("import\\s+'([^']+)'").allMatches(src);
      expect(imports, isNotEmpty, reason: 'the tool must declare its imports');
      for (final RegExpMatch m in imports) {
        expect(allowedImports, contains(m.group(1)),
            reason: 'unexpected import "${m.group(1)}" widens the capability surface');
      }

      // No literal reference to the aggregate manifest, the upstream tree, the
      // upstream spec, a subprocess, or a network URL. (Word-level network
      // primitives are separately forbidden by the determinism guard, which
      // also scans this tool.)
      final String lower = src.toLowerCase();
      for (final String forbidden in <String>[
        'openxfactory',
        'openspec',
        'manifest.yaml',
        '.digests.yaml',
        'http',
      ]) {
        expect(lower.contains(forbidden), isFalse,
            reason: 'verify_pin must not reference "$forbidden" (offline law)');
      }
      // No subprocess (it must not shell out to resolve HEAD / read upstream).
      expect(src.contains('Process'), isFalse,
          reason: 'verify_pin must not spawn a subprocess at CI');
    });
  });
}
