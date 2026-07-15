// sync_contracts.dart (T011) — the ONLY tool permitted to read a local
// openxFactory checkout. It re-vendors the contract-v1.7 kernel semantic set +
// the contract-v1.8 UI-profile set (byte-identically; neither on-disk format
// rewritten — locked decision 6), byte-copies every standalone evidence input
// from its openxFactory `source:` (the P2 client acceptance map, the P1 avatar-
// state derivation table, and the P10 capability-scenario register — all
// content-addressed by recomputed per-file SHA-256), cross-checks every
// manifest-listed member against the currently published contracts/manifest.yaml
// (resolving the aggregate minor at sync time — NEVER hard-coded), and BAKES the
// exact 40-hex commit + per-file SHA-256 digests into
// apps/avatar-client-lab/contract_pin.yaml.
//
// The interim P10 22-capability checklist (a spec transcription with a sync-time
// verbatim `#### Scenario:` title-match faithfulness guard) is RETIRED: the
// upstream machine-readable capability-scenario register now lands + is pinned as
// a standalone evidence input, so it is vendored byte-identically like any other
// source and the transcription/guard machinery is gone
// (adopt-avatar-client-lab-candidates task 6.1; contract-pin.md rule 5).
//
// This tool is the SOLE computer/baker of the pin's digest values (locked
// decision 3). T014 authored only the pin's NON-digest structure/provenance;
// this tool fills the empty `commit:`/`sha256:`/`verified_against_version:`
// markers IN PLACE via a structure-preserving line walk (comments + ordering
// kept verbatim), so re-running is idempotent (no diff at a fixed HEAD).
//
// BOUNDARY RULE (gate vii): it NEVER edits any neutral artifact in openxFactory
// — it only reads sources and writes into avc_contracts/assets/ + the pin.
//
// PURITY: this pure package forbids wall-clock / entropy / network-class APIs.
// This tool uses only file I/O + a git subprocess (to resolve HEAD) + a sha
// digest — none of the forbidden non-deterministic constructs. It is a
// dev/sync-time tool; CI's verify_pin (T016) recomputes digests offline and
// never runs at sync time.
//
// Run from the app root:
//   dart run packages/avc_contracts/tool/sync_contracts.dart [--openx <path>]
// The openxFactory checkout is resolved from --openx, then $OPENXFACTORY_ROOT,
// then by searching ancestors of the app root for openxFactory/contracts/manifest.yaml.

import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:yaml/yaml.dart';

/// The published aggregate manifest (its minor DRIFTS between sessions — never
/// hard-code it; resolved from `contract_bundle_version` at sync time).
const String _manifestRelPath = 'contracts/manifest.yaml';

/// The vendoring root under the pure contracts package (relative to the app root).
const String _assetsPkgRel = 'packages/avc_contracts';

void main(List<String> args) {
  try {
    _run(args);
  } on _SyncFailure catch (e) {
    stderr.writeln('sync_contracts: FAILED — ${e.message}');
    exitCode = 1;
  }
}

void _run(List<String> args) {
  final _Ctx ctx = _resolveContext(args);
  stdout.writeln('sync_contracts: app root   = ${ctx.appRoot}');
  stdout.writeln('sync_contracts: openx root = ${ctx.openxRoot}');

  // Resolve the exact 40-hex commit of the openxFactory checkout at THIS run.
  final String commit = _resolveHead(ctx.openxRoot);
  stdout.writeln('sync_contracts: openx HEAD  = $commit');

  // Load the currently-published aggregate manifest and resolve its minor.
  final _Manifest manifest = _loadManifest(ctx.openxRoot);
  stdout.writeln(
    'sync_contracts: manifest    = ${manifest.version} '
    '(${manifest.digestByPath.length} digest-bearing entries)',
  );

  // Read T014's authored pin structure (drives exactly WHAT is in scope).
  final File pinFile = File('${ctx.appRoot}/contract_pin.yaml');
  if (!pinFile.existsSync()) {
    throw _SyncFailure('contract_pin.yaml not found at ${pinFile.path}');
  }
  final YamlMap pin = _asMap(loadYaml(pinFile.readAsStringSync()), 'contract_pin.yaml');

  // digestByPinPath: keyed by the exact `path:` value the pin records — the
  // openx-repo-relative path for bundle files, the asset-relative path for
  // evidence inputs. The two namespaces are disjoint, so one map suffices.
  final Map<String, String> digestByPinPath = <String, String>{};
  var vendoredCount = 0;
  var crossCheckedCount = 0;

  // ---- Bundles (contract-v1.7 kernel + contract-v1.8 UI-profile) -----------
  final YamlList bundles = _asList(pin['bundles'], 'bundles');
  if (bundles.length != 2) {
    throw _SyncFailure(
      'bundles[] must be exactly two (locked decision 3); found ${bundles.length}',
    );
  }
  for (final Object? b in bundles) {
    final YamlMap bundle = _asMap(b, 'bundles[]');
    final String bundleName = _asString(bundle['bundle'], 'bundles[].bundle');
    final YamlList files = _asList(bundle['files'], 'bundles[$bundleName].files');
    for (final Object? f in files) {
      final YamlMap entry = _asMap(f, 'bundles[$bundleName].files[]');
      final String path = _asString(entry['path'], 'files[].path');
      final bool crossCheck = entry['manifest_cross_checked'] == true;

      final File src = File('${ctx.openxRoot}/$path');
      if (!src.existsSync()) {
        throw _SyncFailure('bundle source missing in openxFactory: $path');
      }
      final List<int> bytes = src.readAsBytesSync();
      final String digest = sha256.convert(bytes).toString();

      if (crossCheck) {
        // Manifest cross-check (rule 3) — ONLY for manifest-listed members.
        final String? manifestDigest = manifest.digestByPath[path];
        if (manifestDigest == null) {
          throw _SyncFailure(
            'manifest-listed member has NO entry in $_manifestRelPath '
            '(${manifest.version}): $path',
          );
        }
        if (manifestDigest != digest) {
          throw _SyncFailure(
            'manifest digest mismatch for $path\n'
            '  manifest (${manifest.version}): $manifestDigest\n'
            '  recomputed source          : $digest',
          );
        }
        crossCheckedCount++;
      }
      // Non-manifest members are content-addressed by recomputed digest only —
      // the manifest is intentionally NOT consulted for them (settled law).

      // Vendor byte-identically to assets/<bundle>/<openx-repo-relative-path>.
      _vendorBytes('${ctx.appRoot}/$_assetsPkgRel/assets/$bundleName/$path', bytes);
      digestByPinPath[path] = digest;
      vendoredCount++;
    }
  }

  // ---- Standalone vendored evidence inputs (NOT bundle members) ------------
  // Each is byte-copied from its openxFactory `source:` and content-addressed by
  // recomputed per-file SHA-256 (the P2 client acceptance map is the pattern; the
  // P1 avatar-state derivation table + the P10 capability-scenario register follow
  // it). bundles[] stays exactly two (locked decision 3); none of these is a
  // bundle member. No transcription/generation happens here (the interim P10
  // checklist + its title-match faithfulness guard are retired — the pinned
  // register is now the enumeration + fidelity source, machine-checked upstream by
  // validate-avatar-client.py::check_capability_scenario_register).
  final YamlList evidence =
      _asList(pin['vendored_evidence_inputs'], 'vendored_evidence_inputs');
  for (final Object? e in evidence) {
    final YamlMap entry = _asMap(e, 'vendored_evidence_inputs[]');
    final String assetPath = _asString(entry['path'], 'vendored_evidence_inputs[].path');
    final String source = _asString(entry['source'], 'vendored_evidence_inputs[].source');
    final File src = File('${ctx.openxRoot}/$source');
    if (!src.existsSync()) {
      throw _SyncFailure('evidence source missing in openxFactory: $source');
    }
    final List<int> bytes = src.readAsBytesSync();
    _vendorBytes('${ctx.appRoot}/$_assetsPkgRel/$assetPath', bytes);
    digestByPinPath[assetPath] = sha256.convert(bytes).toString();
    vendoredCount++;
  }

  // ---- Bake the pin IN PLACE (structure-preserving line walk) --------------
  _bakePin(
    pinFile: pinFile,
    commit: commit,
    manifestVersion: manifest.version,
    digestByPinPath: digestByPinPath,
  );

  stdout.writeln(
    'sync_contracts: OK — vendored $vendoredCount files '
    '($crossCheckedCount manifest-cross-checked), baked commit $commit + '
    '${digestByPinPath.length} digests into contract_pin.yaml.',
  );
}

// ---------------------------------------------------------------------------
// Pin baking (structure-preserving)
// ---------------------------------------------------------------------------

/// Fill the empty `commit:` / `sha256:` / `verified_against_version:` markers in
/// contract_pin.yaml IN PLACE, preserving every comment and the exact ordering
/// (T014's non-digest structure is authoritative). Idempotent: re-baking at a
/// fixed HEAD reproduces the same bytes.
void _bakePin({
  required File pinFile,
  required String commit,
  required String manifestVersion,
  required Map<String, String> digestByPinPath,
}) {
  final RegExp pathLine = RegExp(r'^(\s*)(?:- )?path:\s*(.+?)\s*$');
  final RegExp shaLine = RegExp(r'^(\s*)sha256:\s*(?:\S.*?)?\s*$');
  final RegExp commitLine = RegExp(r'^(\s*)commit:\s*(?:\S+)?(\s+#.*)?$');
  final RegExp versionLine =
      RegExp(r'^(\s*)verified_against_version:\s*(?:\S+)?(\s+#.*)?$');

  final List<String> lines = pinFile.readAsStringSync().split('\n');
  String? lastPath;
  final Set<String> bakedPaths = <String>{};

  for (var i = 0; i < lines.length; i++) {
    final String line = lines[i];

    final RegExpMatch? vm = versionLine.firstMatch(line);
    if (vm != null) {
      lines[i] = '${vm.group(1)}verified_against_version: "$manifestVersion"'
          '${vm.group(2) ?? ''}';
      continue;
    }

    final RegExpMatch? cm = commitLine.firstMatch(line);
    if (cm != null) {
      lines[i] = '${cm.group(1)}commit: "$commit"${cm.group(2) ?? ''}';
      continue;
    }

    final RegExpMatch? pm = pathLine.firstMatch(line);
    if (pm != null) {
      lastPath = pm.group(2);
      continue;
    }

    final RegExpMatch? sm = shaLine.firstMatch(line);
    if (sm != null) {
      if (lastPath == null) {
        throw _SyncFailure('pin bake: sha256 line with no preceding path (line ${i + 1})');
      }
      final String? digest = digestByPinPath[lastPath];
      if (digest == null) {
        throw _SyncFailure('pin bake: no computed digest for path "$lastPath"');
      }
      lines[i] = '${sm.group(1)}sha256: "$digest"';
      bakedPaths.add(lastPath);
      lastPath = null;
      continue;
    }
  }

  // Every computed digest must have found its home (no orphan sources).
  final Set<String> unbaked = digestByPinPath.keys.toSet().difference(bakedPaths);
  if (unbaked.isNotEmpty) {
    throw _SyncFailure(
      'pin bake: ${unbaked.length} computed digest(s) had no matching `path:` '
      'in the pin: ${unbaked.join(', ')}',
    );
  }

  pinFile.writeAsStringSync(lines.join('\n'));
}

// ---------------------------------------------------------------------------
// openxFactory + manifest resolution
// ---------------------------------------------------------------------------

String _resolveHead(String openxRoot) {
  final ProcessResult r =
      Process.runSync('git', <String>['-C', openxRoot, 'rev-parse', 'HEAD']);
  if (r.exitCode != 0) {
    throw _SyncFailure('git rev-parse HEAD failed in $openxRoot: ${r.stderr}');
  }
  final String head = (r.stdout as String).trim();
  if (!RegExp(r'^[0-9a-f]{40}$').hasMatch(head)) {
    throw _SyncFailure('resolved HEAD is not a 40-hex commit: "$head"');
  }
  return head;
}

class _Manifest {
  _Manifest(this.version, this.digestByPath);
  final String version;
  final Map<String, String> digestByPath;
}

_Manifest _loadManifest(String openxRoot) {
  final File f = File('$openxRoot/$_manifestRelPath');
  if (!f.existsSync()) {
    throw _SyncFailure('published manifest not found: ${f.path}');
  }
  final YamlMap doc = _asMap(loadYaml(f.readAsStringSync()), _manifestRelPath);
  final String version =
      _asString(doc['contract_bundle_version'], 'contract_bundle_version');
  final Map<String, String> digestByPath = <String, String>{};
  final YamlList contracts = _asList(doc['contracts'], 'manifest.contracts');
  for (final Object? c in contracts) {
    if (c is! YamlMap) continue;
    final Object? path = c['path'];
    final Object? sha = c['sha256'];
    if (path is String && sha is String) {
      digestByPath[path] = sha;
    }
  }
  return _Manifest(version, digestByPath);
}

// ---------------------------------------------------------------------------
// Context resolution (app root + openxFactory root)
// ---------------------------------------------------------------------------

class _Ctx {
  _Ctx(this.appRoot, this.openxRoot);
  final String appRoot;
  final String openxRoot;
}

_Ctx _resolveContext(List<String> args) {
  final String appRoot = _resolveAppRoot();
  final String openxRoot = _resolveOpenxRoot(args, appRoot);
  return _Ctx(appRoot, openxRoot);
}

/// The app root is the directory carrying contract_pin.yaml + packages/. Found
/// from the current directory, walking up (supports running from the package
/// dir too).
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
  throw _SyncFailure(
    'could not locate the app root (a dir with contract_pin.yaml + '
    'packages/avc_contracts) from ${Directory.current.path}',
  );
}

/// Resolve the openxFactory checkout: --openx arg, then $OPENXFACTORY_ROOT, then
/// an ancestor search for openxFactory/contracts/manifest.yaml, then the known
/// workspace default. Validated by the presence of the published manifest.
String _resolveOpenxRoot(List<String> args, String appRoot) {
  final List<String> candidates = <String>[];

  for (var i = 0; i < args.length; i++) {
    final String a = args[i];
    if (a == '--openx' && i + 1 < args.length) {
      candidates.add(args[i + 1]);
    } else if (a.startsWith('--openx=')) {
      candidates.add(a.substring('--openx='.length));
    } else if (!a.startsWith('-') && (i == 0 || !args[i - 1].startsWith('--'))) {
      candidates.add(a);
    }
  }

  final String? env = Platform.environment['OPENXFACTORY_ROOT'];
  if (env != null && env.isNotEmpty) candidates.add(env);

  // Ancestor search from the app root.
  Directory dir = Directory(appRoot).absolute;
  for (var i = 0; i < 10; i++) {
    candidates.add('${dir.path}/openxFactory');
    final Directory parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }

  // Known workspace default (last resort).
  candidates.add('/workspace/projects/xFactory/openxFactory');

  for (final String c in candidates) {
    if (c.isEmpty) continue;
    final Directory d = Directory(c);
    if (d.existsSync() && File('${d.absolute.path}/$_manifestRelPath').existsSync()) {
      return d.absolute.path;
    }
  }
  throw _SyncFailure(
    'could not resolve the openxFactory checkout (tried ${candidates.length} '
    'candidates). Pass --openx <path> or set OPENXFACTORY_ROOT.',
  );
}

// ---------------------------------------------------------------------------
// I/O + typed-YAML helpers
// ---------------------------------------------------------------------------

void _vendorBytes(String targetPath, List<int> bytes) {
  final File target = File(targetPath);
  target.parent.createSync(recursive: true);
  target.writeAsBytesSync(bytes);
}

class _SyncFailure implements Exception {
  _SyncFailure(this.message);
  final String message;
}

YamlMap _asMap(Object? v, String what) {
  if (v is YamlMap) return v;
  throw _SyncFailure('$what: expected a mapping, got ${v.runtimeType}');
}

YamlList _asList(Object? v, String what) {
  if (v is YamlList) return v;
  throw _SyncFailure('$what: expected a list, got ${v.runtimeType}');
}

String _asString(Object? v, String what) {
  if (v is String) return v;
  throw _SyncFailure('$what: expected a string, got ${v.runtimeType}');
}
