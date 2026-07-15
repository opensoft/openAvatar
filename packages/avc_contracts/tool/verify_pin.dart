// verify_pin.dart (T016) — gate (ii): content-addressed pin. RUNS FIRST in CI.
//
// Enforces, FAIL-CLOSED and entirely OFFLINE, the CI-locus subset of
// contract-pin.md's rules over the vendored assets + the baked contract_pin.yaml.
// A non-zero exit on ANY violation, before any other gate runs. The rules
// (contract-pin.md / data-model §1 / ci-gates.md gate ii):
//
//   * rule 1  — a tag-only / commit-less pin (no exact 40-hex commit) is NOT
//               content-addressed → reject.
//   * rule 2  — recompute each vendored file's SHA-256; ANY drift from the
//               recorded per-file digest fails before any test. This is the
//               ONLY digest check performed at CI, applied UNIFORMLY to every
//               vendored member — the manifest-listed ones (the v1.7 kernel set
//               + the v1.8 profile schema) AND the non-manifest ones
//               (redaction/*, kernel-handoff, the v1.8 examples acceptance map +
//               fixtures, the two evidence inputs) alike. verify_pin never
//               distinguishes them here and never consults an aggregate index.
//   * rule 4  — the v1.8 UI-profile set is present + enumerated (profile schema
//               + acceptance map + at least one fixture); a missing/omitted v1.8
//               member fails.
//
// RULE 5 (interim P10 checklist faithfulness) IS RETIRED. The interim capability
// checklist + its split-locus title-match guard are gone: the machine-readable
// capability-scenario register now lands upstream + is pinned as a standalone
// content-addressed evidence input (digest-checked by rule 2 like any other), and
// gate (ix)(b) counts + per-scenario-resolves the 9/22 register directly. There is
// no CI-time count check here anymore (adopt-avatar-client-lab-candidates task 6.1;
// contract-pin.md rule 5).
//
// RULE 3 IS NOT PERFORMED HERE. The live cross-check of manifest-listed members
// against the currently published aggregate index is a SYNC-TIME obligation
// discharged in sync_contracts.dart (T011); verify_pin at CI never reads the
// published aggregate index, the upstream source tree, the upstream spec, nor
// any network endpoint (offline law — no sibling upstream checkout exists at CI
// time). It decides gate ii from the pin + the vendored assets alone. The
// `manifest_cross_checked` per-file flag is a SYNC-time hint that verify_pin
// deliberately IGNORES — at CI every member is digest-checked identically.
//
// Purity: this pure package forbids wall-clock / entropy / network APIs. This
// tool uses only file I/O + a sha digest — none of the forbidden constructs, and
// no child process. Its capability surface is bounded to dart:io + crypto + yaml
// by construction (the determinism guard also scans this file).
//
// Usage (offline; wired FIRST among the gates in `melos run ci`):
//   dart run packages/avc_contracts/tool/verify_pin.dart
//   dart run packages/avc_contracts/tool/verify_pin.dart --app-root <dir>
// where <dir> carries contract_pin.yaml + packages/avc_contracts/assets/
// (defaults to walking up from the current directory).

import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:yaml/yaml.dart';

/// The pure contracts package under the app root (where assets/ lives).
const String _contractsPkgRel = 'packages/avc_contracts';

final RegExp _commitHex = RegExp(r'^[0-9a-fA-F]{40}$');
final RegExp _digestHex = RegExp(r'^[0-9a-fA-F]{64}$');

// ---------------------------------------------------------------------------
// Library API (imported by the T009 spike's gate (ii) seam)
// ---------------------------------------------------------------------------

/// Classify an `index.yaml` `release_pin_cases[].pin:` descriptor (SCO-001-S03)
/// as `'valid'` (content-addressed) or `'invalid'` (not) — rule 1 applied to the
/// portable pin-descriptor shape `{ bundle_tag, commit?, file_digests? }`.
///
/// Content-addressed iff it records BOTH an exact 40-hex commit AND a non-empty
/// per-file digest map whose every value is a 64-hex SHA-256. A tag-only
/// descriptor (bundle_tag alone) is NOT content-addressed and MUST fail.
String classifyReleasePinDescriptor(Object? pin) =>
    _isContentAddressedDescriptor(pin) ? 'valid' : 'invalid';

bool _isContentAddressedDescriptor(Object? pin) {
  if (pin is! Map) return false;
  final Object? commit = pin['commit'];
  if (commit is! String || !_commitHex.hasMatch(commit)) return false;
  final Object? digests = pin['file_digests'];
  if (digests is! Map || digests.isEmpty) return false;
  for (final Object? v in digests.values) {
    if (v is! String || !_digestHex.hasMatch(v)) return false;
  }
  return true;
}

/// Outcome of a full offline pin verification.
class VerifyPinResult {
  VerifyPinResult(this.violations, this.checkedFiles);

  /// Human-readable, `[rule N]`-tagged violations (empty ⇒ pass).
  final List<String> violations;

  /// Count of vendored files whose digest was recomputed (for the OK banner).
  final int checkedFiles;

  bool get ok => violations.isEmpty;
}

/// Verify the pin at [appRoot] against the vendored assets — offline, fail-closed.
VerifyPinResult verifyPin(String appRoot) {
  final List<String> violations = <String>[];
  final String pkgRoot = '$appRoot/$_contractsPkgRel';

  final File pinFile = File('$appRoot/contract_pin.yaml');
  if (!pinFile.existsSync()) {
    return VerifyPinResult(
      <String>['[fatal] contract_pin.yaml not found at ${pinFile.path}'],
      0,
    );
  }

  final Object? doc = loadYaml(pinFile.readAsStringSync());
  if (doc is! YamlMap) {
    return VerifyPinResult(
      <String>['[fatal] contract_pin.yaml is not a YAML mapping'],
      0,
    );
  }

  var checked = 0;

  // ---- Bundles: rule 1 (commit) + rule 2 (per-file digest) -----------------
  final Object? bundles = doc['bundles'];
  if (bundles is! YamlList) {
    violations.add('[fatal] `bundles:` is missing or not a list');
    return VerifyPinResult(violations, checked);
  }
  if (bundles.length != 2) {
    violations.add(
      '[rule 4] bundles[] must be exactly two (v1.7 kernel + v1.8 UI-profile); '
      'found ${bundles.length}',
    );
  }

  YamlMap? v18Bundle;
  for (final Object? b in bundles) {
    if (b is! YamlMap) {
      violations.add('[fatal] a bundles[] entry is not a mapping');
      continue;
    }
    final String bundleName = '${b['bundle']}';
    if (bundleName == 'contract-v1.8') v18Bundle = b;

    // rule 1 — an exact 40-hex commit is REQUIRED (tag-only / commit-less fails).
    final Object? commit = b['commit'];
    if (commit is! String || !_commitHex.hasMatch(commit)) {
      violations.add(
        '[rule 1] bundle "$bundleName" is not content-addressed: commit '
        '"${commit ?? ''}" is not an exact 40-hex commit '
        '(tag-only / commit-less pins are rejected)',
      );
    }

    final Object? files = b['files'];
    if (files is! YamlList) {
      violations.add('[fatal] bundle "$bundleName" has no `files:` list');
      continue;
    }
    for (final Object? f in files) {
      if (f is! YamlMap) continue;
      final String path = '${f['path']}';
      final Object? recorded = f['sha256'];
      final String vendored = '$pkgRoot/assets/$bundleName/$path';
      checked += _checkDigest(
        vendoredPath: vendored,
        displayPath: path,
        recorded: recorded,
        violations: violations,
      );
    }
  }

  // ---- rule 4 — the v1.8 UI-profile set is present + enumerated -------------
  if (v18Bundle == null) {
    violations.add('[rule 4] the contract-v1.8 UI-profile bundle is absent');
  } else {
    final Object? files = v18Bundle['files'];
    final List<String> paths = <String>[
      if (files is YamlList)
        for (final Object? f in files)
          if (f is YamlMap) '${f['path']}',
    ];
    final bool hasProfile =
        paths.any((String p) => p.endsWith('avatar-first-ui-profile.schema.yaml'));
    final bool hasAcceptanceMap =
        paths.any((String p) => p.endsWith('avatar-first-ui-acceptance-map.yaml'));
    final bool hasFixture =
        paths.any((String p) => p.contains('examples/avatar-first-ui/fixtures/'));
    if (!hasProfile) {
      violations.add('[rule 4] the v1.8 profile schema is not enumerated');
    }
    if (!hasAcceptanceMap) {
      violations.add('[rule 4] the v1.8 acceptance map is not enumerated');
    }
    if (!hasFixture) {
      violations.add('[rule 4] no v1.8 fixture is enumerated');
    }
  }

  // ---- Standalone evidence inputs: rule 2 (per-file digest) -----------------
  // The P2 client acceptance map, the P10 capability-scenario register, and the
  // P1 avatar-state derivation table — each content-addressed by recomputed
  // digest, identically to any other vendored member (no interim-checklist count
  // check; rule 5 retired).
  final Object? evidence = doc['vendored_evidence_inputs'];
  if (evidence is! YamlList) {
    violations.add('[fatal] `vendored_evidence_inputs:` is missing or not a list');
    return VerifyPinResult(violations, checked);
  }
  for (final Object? e in evidence) {
    if (e is! YamlMap) continue;
    final String assetPath = '${e['path']}'; // already `assets/...`-relative
    final Object? recorded = e['sha256'];
    final String vendored = '$pkgRoot/$assetPath';
    checked += _checkDigest(
      vendoredPath: vendored,
      displayPath: assetPath,
      recorded: recorded,
      violations: violations,
    );
  }

  return VerifyPinResult(violations, checked);
}

/// Recompute [vendoredPath]'s SHA-256 and compare to [recorded]. Returns 1 if the
/// file was present + read (so the OK banner can count it), 0 otherwise.
int _checkDigest({
  required String vendoredPath,
  required String displayPath,
  required Object? recorded,
  required List<String> violations,
}) {
  final File file = File(vendoredPath);
  if (!file.existsSync()) {
    violations.add('[rule 2] vendored file missing: $displayPath ($vendoredPath)');
    return 0;
  }
  if (recorded is! String || !_digestHex.hasMatch(recorded)) {
    violations.add(
      '[rule 2] $displayPath: recorded digest "${recorded ?? ''}" is not a '
      '64-hex SHA-256 (an unbaked / tag-only pin fails)',
    );
    return 1;
  }
  final String actual = sha256.convert(file.readAsBytesSync()).toString();
  if (actual.toLowerCase() != recorded.toLowerCase()) {
    violations.add(
      '[rule 2] digest drift for $displayPath\n'
      '    recorded  : $recorded\n'
      '    recomputed: $actual',
    );
  }
  return 1;
}

// ---------------------------------------------------------------------------
// CLI
// ---------------------------------------------------------------------------

void main(List<String> args) {
  final String appRoot = _resolveAppRoot(args);
  final VerifyPinResult result = verifyPin(appRoot);

  if (result.ok) {
    stdout.writeln(
      'verify_pin: OK — gate (ii) content-addressed pin verified offline '
      '(${result.checkedFiles} vendored files recomputed; exact commit + '
      'per-file SHA-256; v1.8 set enumerated).',
    );
    return;
  }

  stderr.writeln(
    'verify_pin: FAILED (gate ii) — ${result.violations.length} violation(s):',
  );
  for (final String v in result.violations) {
    stderr.writeln('  - $v');
  }
  exitCode = 1;
}

/// Resolve the app root: `--app-root <dir>` / `--app-root=<dir>`, else walk up
/// from the current directory to the dir carrying contract_pin.yaml +
/// packages/avc_contracts (supports running from the package dir).
String _resolveAppRoot(List<String> args) {
  for (var i = 0; i < args.length; i++) {
    final String a = args[i];
    if (a == '--app-root' && i + 1 < args.length) return args[i + 1];
    if (a.startsWith('--app-root=')) return a.substring('--app-root='.length);
  }
  Directory dir = Directory.current.absolute;
  for (var i = 0; i < 8; i++) {
    if (File('${dir.path}/contract_pin.yaml').existsSync() &&
        Directory('${dir.path}/$_contractsPkgRel').existsSync()) {
      return dir.path;
    }
    final Directory parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  // Fall back to CWD; verifyPin will report the missing pin fail-closed.
  return Directory.current.path;
}
