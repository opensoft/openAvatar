// sync_contracts.dart (T011) — the ONLY tool permitted to read a local
// openxFactory checkout. It re-vendors the contract-v1.7 kernel semantic set +
// the contract-v1.8 UI-profile set (byte-identically; neither on-disk format
// rewritten — locked decision 6), vendors the two standalone evidence inputs
// (the P2 client acceptance map; the GENERATED P10 22-capability checklist),
// enforces the P10 sync-time verbatim `#### Scenario:` title-match faithfulness
// guard, cross-checks every manifest-listed member against the currently
// published contracts/manifest.yaml (resolving the aggregate minor at sync
// time — NEVER hard-coded), and BAKES the exact 40-hex commit + per-file
// SHA-256 digests into apps/avatar-client-lab/contract_pin.yaml.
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

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:yaml/yaml.dart';

/// The P10 transcription source loci (contract-pin.md §sync_contracts / rule 5a):
/// the transient pre-archive delta first, the promoted post-archive spec as the
/// fallback once the governing change archives.
const String _preArchiveSpec =
    'openspec/changes/implement-avatar-client-lab/specs/avatar-client-lab/spec.md';
const String _postArchiveSpec = 'openspec/specs/avatar-client-lab/spec.md';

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
  final YamlList evidence =
      _asList(pin['vendored_evidence_inputs'], 'vendored_evidence_inputs');
  for (final Object? e in evidence) {
    final YamlMap entry = _asMap(e, 'vendored_evidence_inputs[]');
    final String assetPath = _asString(entry['path'], 'vendored_evidence_inputs[].path');
    final bool isChecklist = entry.containsKey('expected_scenario_count');

    final List<int> bytes;
    if (isChecklist) {
      // P10: GENERATE the checklist by transcribing the spec's `#### Scenario:`
      // titles (transcription lives INSIDE this tool — never by hand), and
      // enforce the sync-time verbatim title-match faithfulness guard BEFORE
      // any pinning happens.
      final int expected =
          _asInt(entry['expected_scenario_count'], 'expected_scenario_count');
      bytes = _generateAndGuardChecklist(ctx.openxRoot, commit, expected);
      stdout.writeln(
        'sync_contracts: P10 checklist GENERATED + faithfulness guard PASSED '
        '($expected scenarios)',
      );
    } else {
      // P2: copy the client acceptance map byte-identically from openxFactory.
      final String source = _asString(entry['source'], 'vendored_evidence_inputs[].source');
      final File src = File('${ctx.openxRoot}/$source');
      if (!src.existsSync()) {
        throw _SyncFailure('evidence source missing in openxFactory: $source');
      }
      bytes = src.readAsBytesSync();
    }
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
// P10 checklist generation + faithfulness guard
// ---------------------------------------------------------------------------

/// Extract the ordered `#### Scenario:` titles from the promoted capability
/// spec (pre-archive locus first, post-archive fallback), GENERATE the checklist
/// asset, and enforce the verbatim title-match guard. Returns the checklist
/// bytes; throws (failing the whole sync before any pinning) on any mismatch.
List<int> _generateAndGuardChecklist(String openxRoot, String commit, int expected) {
  final _SpecSource spec = _resolveSpecSource(openxRoot);
  final List<String> sourceTitles = _scenarioTitles(spec.text);

  // Faithfulness guard, part 1 — exactly the expected count at the source.
  if (sourceTitles.length != expected) {
    throw _SyncFailure(
      'P10 guard: source `#### Scenario:` count is ${sourceTitles.length}, '
      'expected $expected (locus: ${spec.locus})',
    );
  }

  final String yamlText = _renderChecklistYaml(spec.locus, expected, sourceTitles);
  final List<int> bytes = utf8.encode(yamlText);

  // Faithfulness guard, part 2 — re-parse the GENERATED checklist and require a
  // verbatim, ordered title-match against the source scenario set. This proves
  // the transcription round-tripped intact (escaping/ordering) before pinning.
  final YamlMap parsed = _asMap(loadYaml(yamlText), 'generated checklist');
  final YamlList scenarios = _asList(parsed['scenarios'], 'checklist.scenarios');
  final List<String> checklistTitles = <String>[
    for (final Object? s in scenarios) _asString(_asMap(s, 'scenario')['title'], 'title'),
  ];
  if (checklistTitles.length != expected) {
    throw _SyncFailure(
      'P10 guard: generated checklist has ${checklistTitles.length} entries, '
      'expected $expected',
    );
  }
  for (var i = 0; i < expected; i++) {
    if (checklistTitles[i] != sourceTitles[i]) {
      throw _SyncFailure(
        'P10 guard: title mismatch at entry ${i + 1}\n'
        '  source   : "${sourceTitles[i]}"\n'
        '  checklist: "${checklistTitles[i]}"',
      );
    }
  }
  return bytes;
}

/// Resolve the transcription source: the transient pre-archive delta first, the
/// promoted post-archive spec as the fallback.
_SpecSource _resolveSpecSource(String openxRoot) {
  for (final String rel in <String>[_preArchiveSpec, _postArchiveSpec]) {
    final File f = File('$openxRoot/$rel');
    if (f.existsSync()) {
      return _SpecSource(rel, f.readAsStringSync());
    }
  }
  throw _SyncFailure(
    'P10 transcription source not found (neither pre-archive "$_preArchiveSpec" '
    'nor post-archive "$_postArchiveSpec")',
  );
}

/// The ordered titles of every `#### Scenario:` heading in the spec text.
List<String> _scenarioTitles(String specText) {
  final RegExp re = RegExp(r'^#### Scenario:[ \t]*(.+?)[ \t]*$', multiLine: true);
  return <String>[for (final RegExpMatch m in re.allMatches(specText)) m.group(1)!];
}

/// Deterministic YAML rendering of the interim checklist. Titles are emitted as
/// double-quoted scalars (backslash + quote escaped) so any punctuation is safe.
String _renderChecklistYaml(String sourceLocus, int expected, List<String> titles) {
  final StringBuffer b = StringBuffer()
    ..writeln('schema_version: 1')
    ..writeln('kind: avatar-client-lab-capability-scenarios-checklist')
    ..writeln('# GENERATED by sync_contracts.dart (T011) — DO NOT HAND-EDIT.')
    ..writeln('#')
    ..writeln('# Interim P10 evidence input: the 22 avatar-client-lab capability')
    ..writeln('# scenarios, transcribed at SYNC TIME from the promoted capability')
    ..writeln("# spec's `#### Scenario:` titles by the only tool permitted to read a")
    ..writeln('# local openxFactory checkout. sync_contracts enforces a verbatim')
    ..writeln('# title-match faithfulness guard against the source BEFORE pinning; at')
    ..writeln('# CI, verify_pin / gate ix checks ONLY the pinned digest + this')
    ..writeln('# exactly-$expected count (never transcription fidelity, never the')
    ..writeln('# openxFactory spec). Retired once the P10 machine-readable register')
    ..writeln('# lands upstream.')
    ..writeln('source: $sourceLocus')
    ..writeln('expected_scenario_count: $expected')
    ..writeln('scenarios:');
  for (final String t in titles) {
    b.writeln('  - title: "${_yamlDoubleQuoteEscape(t)}"');
  }
  return b.toString();
}

String _yamlDoubleQuoteEscape(String s) =>
    s.replaceAll(r'\', r'\\').replaceAll('"', r'\"');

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

class _SpecSource {
  _SpecSource(this.locus, this.text);
  final String locus;
  final String text;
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

int _asInt(Object? v, String what) {
  if (v is int) return v;
  throw _SyncFailure('$what: expected an int, got ${v.runtimeType}');
}
