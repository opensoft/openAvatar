// gate (i) Lane 1 — AVC schema-conformance runner (T019).
//
// Replays every `contracts/avatar-client/fixtures/index.yaml` case through the
// REAL draft-2020-12 validator (tool/schema_validator.dart / T010, Workiva
// json_schema) and asserts each case's declared `expect` (valid|invalid) fires
// EXACTLY. This is the executable Lane 1 gate: the eight schema-conformance
// classes — valid | invalid | boundary | compatibility | unknown-field |
// unknown-authority | redaction | adversarial.
//
// `release_pin_cases` are DELIBERATELY EXCLUDED — they are content-addressed
// pin descriptors and belong to gate (ii) / verify_pin (T016), not schema
// validation (ci-gates.md gate i Lane 1).
//
// FAIL-CLOSED: exits non-zero if ANY case's verdict disagrees with its `expect`,
// if the vendored suite/schemas cannot be loaded, or if a class carries no
// cases. Exits 0 only when every schema-conformance case agrees.
//
// OFFLINE + deterministic: reads YAML from the vendored assets, evaluates
// in-process, opens no network resource and reads no clock/entropy. Wired into
// `melos run ci` (the gate-i-lane1 aggregation step).
//
// Usage:
//   dart run packages/avc_contracts/tool/schema_conformance.dart
//   dart run packages/avc_contracts/tool/schema_conformance.dart <avatar-client-dir>
// where <avatar-client-dir> is the directory that holds the *.schema.yaml files
// and fixtures/index.yaml (defaults to the vendored contract-v1.7 location,
// resolved across the in-package and app-root working directories).

import 'dart:io';

import 'package:yaml/yaml.dart';

import 'schema_validator.dart';

/// Vendored location of the contract-v1.7 avatar-client contracts directory
/// (schemas + fixtures/index.yaml), relative to the avc_contracts package root.
const String _avatarClientRelPath =
    'assets/contract-v1.7/contracts/avatar-client';

/// The eight schema-conformance classes carried by `index.yaml` `cases`
/// (fixtures/index.yaml header; ci-gates.md gate i Lane 1). Every class MUST be
/// present and every one of its cases MUST agree with the validator.
const List<String> schemaConformanceClasses = <String>[
  'valid',
  'invalid',
  'boundary',
  'compatibility',
  'unknown-field',
  'unknown-authority',
  'redaction',
  'adversarial',
];

/// One replayed case's outcome.
class CaseResult {
  const CaseResult({
    required this.caseId,
    required this.conformanceClass,
    required this.target,
    required this.expected,
    required this.actual,
    required this.errors,
  });

  final String caseId;
  final String conformanceClass;
  final String target;
  final String expected;
  final String actual;
  final List<String> errors;

  bool get ok => expected == actual;
}

/// Resolve the vendored avatar-client contracts directory across both invocation
/// working directories: `dart run` from the app root (CWD = apps/avatar-client-lab)
/// and `melos exec`/`dart test` in-package (CWD = packages/avc_contracts).
Directory resolveAvatarClientDir() {
  const List<String> candidates = <String>[
    _avatarClientRelPath,
    'packages/avc_contracts/$_avatarClientRelPath',
  ];
  for (final String candidate in candidates) {
    final Directory dir = Directory(candidate);
    if (dir.existsSync()) {
      return dir;
    }
  }
  return Directory(candidates.first);
}

/// Build a draft-2020-12 validator from every `*.schema.yaml` in [dir].
AvcSchemaValidator buildValidator(Directory dir) {
  final Map<String, String> sources = <String, String>{};
  for (final FileSystemEntity entity in dir.listSync(recursive: false)) {
    if (entity is File && entity.path.endsWith('.schema.yaml')) {
      sources[entity.uri.pathSegments.last] = entity.readAsStringSync();
    }
  }
  if (sources.isEmpty) {
    throw StateError('no *.schema.yaml files found under "${dir.path}"');
  }
  return AvcSchemaValidator.fromSources(sources);
}

/// Replay the eight schema-conformance classes from [dir]/fixtures/index.yaml.
///
/// Returns one [CaseResult] per case. Throws if the suite/schemas cannot be
/// loaded or a required class is missing (both are hard, fail-closed errors).
List<CaseResult> runLane1(Directory dir) {
  final File indexFile = File('${dir.path}/fixtures/index.yaml');
  if (!indexFile.existsSync()) {
    throw StateError(
      'vendored conformance suite not found at "${indexFile.path}" — '
      'run sync_contracts.dart (T011/T012) to vendor the contract-v1.7 kernel',
    );
  }
  final Object? doc = loadYaml(indexFile.readAsStringSync());
  if (doc is! YamlMap) {
    throw StateError('conformance suite is not a YAML mapping: "${indexFile.path}"');
  }
  final Object? cases = doc['cases'];
  if (cases is! YamlList) {
    throw StateError('conformance suite has no `cases:` list');
  }

  final AvcSchemaValidator validator = buildValidator(dir);
  final List<CaseResult> results = <CaseResult>[];

  for (final String conformanceClass in schemaConformanceClasses) {
    final List<YamlMap> classCases = cases
        .whereType<YamlMap>()
        .where((YamlMap c) => c['class'] == conformanceClass)
        .toList();
    if (classCases.isEmpty) {
      throw StateError(
        'conformance class "$conformanceClass" has no cases — all eight '
        'schema-conformance classes must be exercised (ci-gates.md gate i Lane 1)',
      );
    }
    for (final YamlMap c in classCases) {
      final String caseId = (c['case_id'] as String?) ?? '(unnamed case)';
      final String? target = c['target'] as String?;
      final String? expected = c['expect'] as String?;
      if (target == null) {
        throw StateError('case "$caseId" is missing `target:`');
      }
      if (expected != 'valid' && expected != 'invalid') {
        throw StateError(
          'case "$caseId" has non-conformant `expect: $expected` '
          '(must be valid|invalid)',
        );
      }
      final String expectedVerdict = expected!;
      final SchemaEvaluation ev = validator.evaluate(target, c['instance']);
      results.add(CaseResult(
        caseId: caseId,
        conformanceClass: conformanceClass,
        target: target,
        expected: expectedVerdict,
        actual: ev.outcome,
        errors: ev.errors,
      ));
    }
  }
  return results;
}

void main(List<String> args) {
  final Directory dir =
      args.isNotEmpty ? Directory(args.first) : resolveAvatarClientDir();

  final List<CaseResult> results;
  try {
    results = runLane1(dir);
  } on Object catch (e) {
    stderr.writeln('gate (i) Lane 1: FAILED to run — $e');
    exitCode = 2;
    return;
  }

  final List<CaseResult> failures =
      results.where((CaseResult r) => !r.ok).toList();

  // Per-class summary (deterministic order).
  for (final String cls in schemaConformanceClasses) {
    final List<CaseResult> forClass =
        results.where((CaseResult r) => r.conformanceClass == cls).toList();
    final int bad = forClass.where((CaseResult r) => !r.ok).length;
    final String mark = bad == 0 ? 'OK ' : 'BAD';
    stdout.writeln(
      '  [$mark] class "$cls": ${forClass.length - bad}/${forClass.length} agree',
    );
  }

  if (failures.isEmpty) {
    stdout.writeln(
      'gate (i) Lane 1: OK — all ${results.length} schema-conformance cases '
      'across ${schemaConformanceClasses.length} classes agree with the '
      'draft-2020-12 validator.',
    );
    return;
  }

  stderr.writeln(
    'gate (i) Lane 1: FAILED — ${failures.length} case(s) disagree with their '
    'declared `expect`:',
  );
  for (final CaseResult f in failures) {
    stderr.writeln(
      '  - ${f.caseId} (class=${f.conformanceClass}, target=${f.target}): '
      'expected ${f.expected}, got ${f.actual}'
      '${f.errors.isEmpty ? '' : ' — ${f.errors.take(2).toList()}'}',
    );
  }
  exitCode = 1;
}
