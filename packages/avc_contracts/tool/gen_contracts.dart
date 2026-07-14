// gen_contracts.dart (T017) — closed registry-enum code generator.
//
// The VOLATILE half of the R5 contracts-binding strategy: the nine closed
// registry enums are GENERATED from the vendored registry YAML
// (assets/contract-v1.7/contracts/avatar-client/registries/*.registry.yaml) into
// committed Dart under lib/registries/, and `--check` asserts NO divergence
// between the freshly regenerated output and the committed files (drift fails
// CI). The ~8 stable sealed AVC envelopes are hand-written (T018), NOT generated
// — pure codegen cannot express AVC-02's grant/non-grant oneOf or AVC-04's
// producer-authority if/then (research R5).
//
// Each enum's VALUES are the load-bearing closed vocabulary, taken verbatim (in
// YAML member order) from each registry's `members[].id`. The Dart TYPE name is
// a small, verified, fail-loud mapping keyed by `registry_id` (below): an
// unmapped registry_id is a hard error, so an upstream registry rename/addition
// surfaces immediately rather than silently mis-binding. `retention-classes`
// contributes only its active `members` — its `reserved:` block is deliberately
// excluded so the enum stays exactly the active closed set (mirrors the schema).
//
// Purity: pure package — this tool uses only file I/O + YAML parsing. No
// wall-clock, no entropy source, no network, no child process (the determinism +
// import-split guards also scan this file).
//
// Usage (offline; from the app root OR the avc_contracts package dir):
//   dart run packages/avc_contracts/tool/gen_contracts.dart          # (re)generate
//   dart run packages/avc_contracts/tool/gen_contracts.dart --check  # assert no drift
//   dart run packages/avc_contracts/tool/gen_contracts.dart --check --root <pkgDir>
// where <pkgDir> is the avc_contracts package root (carrying assets/ + lib/).

import 'dart:io';

import 'package:yaml/yaml.dart';

/// Vendored registry directory, relative to the avc_contracts package root.
const String _registriesRel =
    'assets/contract-v1.7/contracts/avatar-client/registries';

/// Generated-enum output directory, relative to the package root.
const String _outDirRel = 'lib/registries';

/// The barrel file name (also generated + checked).
const String _barrelBase = 'registries.dart';

/// registry_id → generated Dart enum TYPE name. Verified + fail-loud: a
/// registry_id absent here is a hard error (no silent mis-binding). The names
/// mirror the schema `x-vocab` vocabularies the registries are parity-checked
/// against, so the hand-written envelopes (T018) read naturally.
const Map<String, String> _enumTypeNames = <String, String>{
  'capabilities': 'Capability',
  'commands': 'CommandType',
  'consent-purposes': 'ConsentPurpose',
  'events': 'EventType',
  'fallback-modes': 'FallbackMode',
  'interaction-modes': 'InteractionMode',
  'retention-classes': 'RetentionClass',
  'session-outcomes': 'SessionOutcome',
  'session-result-reasons': 'SessionResultReason',
};

void main(List<String> args) {
  final bool check = args.contains('--check');
  final String pkgRoot = _resolvePackageRoot(args);

  final Directory registriesDir = Directory('$pkgRoot/$_registriesRel');
  if (!registriesDir.existsSync()) {
    stderr.writeln(
      'gen_contracts: registry dir not found: ${registriesDir.path}\n'
      '  (run from the app root or the avc_contracts package dir, or pass '
      '--root <avc_contracts package dir>)',
    );
    exitCode = 2;
    return;
  }

  // Enumerate registry files deterministically (sorted by path).
  final List<File> registryFiles =
      registriesDir
          .listSync()
          .whereType<File>()
          .where((File f) => f.path.endsWith('.registry.yaml'))
          .toList()
        ..sort((File a, File b) => a.path.compareTo(b.path));

  if (registryFiles.isEmpty) {
    stderr.writeln(
      'gen_contracts: no *.registry.yaml files under '
      '${registriesDir.path}',
    );
    exitCode = 2;
    return;
  }

  // Build the (fileBase -> content) map for every generated artifact.
  final Map<String, String> generated = <String, String>{};
  final List<String> barrelExports = <String>[];

  for (final File f in registryFiles) {
    final _Registry reg;
    try {
      reg = _parseRegistry(f);
    } on _GenError catch (e) {
      stderr.writeln('gen_contracts: ${e.message}');
      exitCode = 2;
      return;
    }
    final String fileBase = '${reg.fileStem}.dart';
    generated[fileBase] = _emitEnumFile(reg);
    barrelExports.add(fileBase);
  }

  barrelExports.sort();
  generated[_barrelBase] = _emitBarrel(barrelExports);

  final Directory outDir = Directory('$pkgRoot/$_outDirRel');

  if (check) {
    final List<String> divergences = <String>[];

    // Any committed .dart not in the generated set is stale/unexpected.
    if (outDir.existsSync()) {
      final Set<String> expected = generated.keys.toSet();
      for (final File f in outDir.listSync().whereType<File>().where(
        (File f) => f.path.endsWith('.dart'),
      )) {
        final String base = f.uri.pathSegments.last;
        if (!expected.contains(base)) {
          divergences.add(
            'unexpected committed file (no source registry): '
            '$_outDirRel/$base',
          );
        }
      }
    }

    generated.forEach((String base, String want) {
      final File committed = File('${outDir.path}/$base');
      if (!committed.existsSync()) {
        divergences.add(
          'missing committed file: $_outDirRel/$base '
          '(run gen_contracts without --check to generate)',
        );
        return;
      }
      final String have = committed.readAsStringSync();
      if (have != want) {
        divergences.add(
          'divergence in $_outDirRel/$base '
          '(committed enum differs from the vendored registry YAML — '
          'regenerate)',
        );
      }
    });

    if (divergences.isEmpty) {
      stdout.writeln(
        'gen_contracts --check: OK — ${generated.length} generated file(s) '
        '(${registryFiles.length} registry enums + barrel) match the vendored '
        'registry YAML; no divergence.',
      );
      return;
    }

    stderr.writeln(
      'gen_contracts --check: FAILED — ${divergences.length} divergence(s) '
      'between the committed enums and the vendored registry YAML:',
    );
    for (final String d in divergences) {
      stderr.writeln('  - $d');
    }
    exitCode = 1;
    return;
  }

  // Generate mode: write every artifact (create the dir if needed).
  outDir.createSync(recursive: true);
  var wrote = 0;
  generated.forEach((String base, String content) {
    final File out = File('${outDir.path}/$base');
    final bool changed = !out.existsSync() || out.readAsStringSync() != content;
    if (changed) {
      out.writeAsStringSync(content);
      wrote++;
    }
  });
  stdout.writeln(
    'gen_contracts: generated ${generated.length} file(s) into $_outDirRel '
    '($wrote written/updated) from ${registryFiles.length} registries.',
  );
}

/// A parsed registry: its stable identifiers + the ordered closed member set.
class _Registry {
  _Registry({
    required this.registryId,
    required this.registryVersion,
    required this.enumType,
    required this.fileStem,
    required this.sourceRel,
    required this.members,
  });

  final String registryId;
  final int registryVersion;
  final String enumType;
  final String fileStem;
  final String sourceRel;

  /// Ordered (wire-id, description) pairs — YAML `members[]` order preserved.
  final List<_Member> members;
}

class _Member {
  _Member(this.wire, this.dartName, this.description);
  final String wire;
  final String dartName;
  final String description;
}

class _GenError implements Exception {
  _GenError(this.message);
  final String message;
}

_Registry _parseRegistry(File file) {
  final String base =
      file.uri.pathSegments.last; // e.g. capabilities.registry.yaml
  final dynamic doc = loadYaml(file.readAsStringSync());
  if (doc is! YamlMap) {
    throw _GenError('registry $base did not parse to a mapping');
  }
  final Object? registryId = doc['registry_id'];
  if (registryId is! String || registryId.isEmpty) {
    throw _GenError('registry $base missing a string `registry_id`');
  }
  final String? enumType = _enumTypeNames[registryId];
  if (enumType == null) {
    throw _GenError(
      'registry_id "$registryId" ($base) has no enum-type mapping — add it to '
      '_enumTypeNames in gen_contracts.dart (fail-loud: no silent mis-binding)',
    );
  }
  final Object? membersNode = doc['members'];
  if (membersNode is! YamlList || membersNode.isEmpty) {
    throw _GenError('registry $base has no non-empty `members` list');
  }

  final List<_Member> members = <_Member>[];
  final Set<String> seenWire = <String>{};
  final Set<String> seenDart = <String>{};
  for (final Object? m in membersNode) {
    if (m is! YamlMap) {
      throw _GenError('registry $registryId has a non-mapping member entry');
    }
    final Object? id = m['id'];
    if (id is! String || id.isEmpty) {
      throw _GenError(
        'registry $registryId has a member without a string `id`',
      );
    }
    if (!seenWire.add(id)) {
      throw _GenError('registry $registryId has a duplicate member id "$id"');
    }
    final String dartName = _toDartIdentifier(id);
    if (!seenDart.add(dartName)) {
      throw _GenError(
        'registry $registryId member id "$id" collides on the Dart name '
        '"$dartName" with another member',
      );
    }
    final Object? desc = m['description'];
    members.add(_Member(id, dartName, desc is String ? desc : ''));
  }

  final Object? version = doc['registry_version'];
  return _Registry(
    registryId: registryId,
    registryVersion: version is int ? version : 0,
    enumType: enumType,
    fileStem: registryId.replaceAll('-', '_'),
    sourceRel: '$_registriesRel/$base',
    members: members,
  );
}

/// Convert a registry wire id (`snake_case`, `kebab-case`, or dotted, e.g.
/// `avatar.media_capture`) into a lowerCamelCase Dart identifier.
String _toDartIdentifier(String wire) {
  final List<String> parts = wire
      .split(RegExp(r'[.\-_]'))
      .where((String p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return wire;
  final StringBuffer b = StringBuffer(parts.first.toLowerCase());
  for (final String p in parts.skip(1)) {
    b.write(p[0].toUpperCase());
    b.write(p.substring(1).toLowerCase());
  }
  return b.toString();
}

String _emitEnumFile(_Registry reg) {
  final StringBuffer b = StringBuffer();
  b.writeln('// GENERATED CODE — DO NOT EDIT BY HAND.');
  b.writeln('//');
  b.writeln('// Source:    ${reg.sourceRel}');
  b.writeln(
    '// Registry:  ${reg.registryId} (registry_version ${reg.registryVersion})',
  );
  b.writeln(
    '// Regenerate: dart run packages/avc_contracts/tool/gen_contracts.dart',
  );
  b.writeln(
    '// Verify:     dart run packages/avc_contracts/tool/gen_contracts.dart '
    '--check',
  );
  b.writeln('//');
  b.writeln(
    "// Closed enum generated from the registry's `members[].id` set (research",
  );
  b.writeln(
    '// R5). The wire values are the load-bearing closed vocabulary; any drift',
  );
  b.writeln('// from the vendored YAML is a CI failure via --check.');
  b.writeln('library;');
  b.writeln();
  b.writeln(
    '/// ${reg.enumType} — closed registry enum (registry `${reg.registryId}`).',
  );
  b.writeln('///');
  b.writeln(
    '/// Members carry their exact wire [${reg.enumType}.wire] string for JSON',
  );
  b.writeln(
    '/// round-trips; [${reg.enumType}.fromWire] fails closed on an '
    'unknown value.',
  );
  b.writeln('enum ${reg.enumType} {');
  for (var i = 0; i < reg.members.length; i++) {
    final _Member m = reg.members[i];
    final bool last = i == reg.members.length - 1;
    // dart format (tall style) separates doc-commented enum constants with a
    // blank line; emit one before every member except the first so the
    // generated output is already format-canonical (keeps --check stable).
    if (i > 0) b.writeln();
    if (m.description.isNotEmpty) {
      b.writeln('  /// ${_escapeDoc(m.description)}');
    }
    b.writeln("  ${m.dartName}('${m.wire}')${last ? ';' : ','}");
  }
  b.writeln();
  b.writeln('  const ${reg.enumType}(this.wire);');
  b.writeln();
  b.writeln('  /// The exact registry `id` string used on the wire / in JSON.');
  b.writeln('  final String wire;');
  b.writeln();
  b.writeln(
    '  /// Resolve a [wire] string to its enum value; throws [ArgumentError] on',
  );
  b.writeln(
    '  /// an unknown value (fail-closed — unknown members are never accepted).',
  );
  b.writeln('  static ${reg.enumType} fromWire(String value) {');
  b.writeln('    for (final ${reg.enumType} member in values) {');
  b.writeln('      if (member.wire == value) return member;');
  b.writeln('    }');
  // Keep the message short enough that this line stays single-line-stable under
  // dart format's tall style for every enum type name (the longest,
  // SessionResultReason, still fits under the page width) — so --check never
  // drifts on a re-format.
  b.writeln(
    "    throw ArgumentError.value(value, 'value', 'Unknown ${reg.enumType}');",
  );
  b.writeln('  }');
  b.writeln();
  b.writeln(
    '  /// Resolve a [wire] string, or `null` if it is not a known member.',
  );
  b.writeln('  static ${reg.enumType}? tryFromWire(String value) {');
  b.writeln('    for (final ${reg.enumType} member in values) {');
  b.writeln('      if (member.wire == value) return member;');
  b.writeln('    }');
  b.writeln('    return null;');
  b.writeln('  }');
  b.writeln('}');
  return b.toString();
}

String _emitBarrel(List<String> exportBases) {
  final StringBuffer b = StringBuffer();
  b.writeln('// GENERATED CODE — DO NOT EDIT BY HAND.');
  b.writeln('//');
  b.writeln('// Barrel for the closed registry enums generated by');
  b.writeln('// packages/avc_contracts/tool/gen_contracts.dart (T017).');
  b.writeln(
    '// Regenerate/verify: dart run '
    'packages/avc_contracts/tool/gen_contracts.dart [--check]',
  );
  b.writeln('library;');
  b.writeln();
  for (final String base in exportBases) {
    if (base == _barrelBase) continue;
    b.writeln("export '$base';");
  }
  return b.toString();
}

/// Collapse whitespace so a multi-line YAML description stays a single doc line.
String _escapeDoc(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

/// Resolve the avc_contracts package root: `--root <dir>` / `--root=<dir>`, else
/// the first ancestor/candidate carrying the vendored registry dir.
String _resolvePackageRoot(List<String> args) {
  for (var i = 0; i < args.length; i++) {
    final String a = args[i];
    if (a == '--root' && i + 1 < args.length) return args[i + 1];
    if (a.startsWith('--root=')) return a.substring('--root='.length);
  }
  bool hasRegistries(String dir) =>
      Directory('$dir/$_registriesRel').existsSync();

  Directory dir = Directory.current.absolute;
  for (var i = 0; i < 8; i++) {
    if (hasRegistries(dir.path)) return dir.path;
    // Running from the app root: the package lives under packages/avc_contracts.
    final String nested = '${dir.path}/packages/avc_contracts';
    if (hasRegistries(nested)) return nested;
    final Directory parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  // Fall back to CWD; main() reports the missing registry dir fail-closed.
  return Directory.current.path;
}
