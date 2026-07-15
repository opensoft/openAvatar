// Workiva-spike replay harness (T009 — Phase 2 Foundational).
//
// This is the CI ground-truth "exit gate" for locked decision 1 (the budgeted
// bounded Workiva `json_schema` draft-2020-12 spike, ci-gates.md § "The Workiva
// spike is a precondition to gate (i) Lane 1"). It REPLAYS the neutral
// conformance suite `contracts/avatar-client/fixtures/index.yaml` — asserting
// that a real draft-2020-12 evaluation reproduces every declared `expect`
// EXACTLY across all eight schema-conformance classes:
//
//   valid | invalid | boundary | compatibility |
//   unknown-field | unknown-authority | redaction | adversarial
//
// PLUS the `release_pin_cases` half (SCO-001-S03): a tag-only pin MUST fail
// conformance and a content-addressed pin (exact commit + per-file digests)
// MUST pass. The two halves are separately tagged so CI can run each on its own
// cadence:
//
//   * group "gate (i) Lane 1"  (tag: gate-i-lane1) — the eight classes; goes
//     GREEN with T010 (tool/schema_validator.dart) + T019
//     (tool/schema_conformance.dart, the Lane 1 runner).
//   * group "gate (ii)"        (tag: gate-ii)       — release_pin_cases; goes
//     GREEN only with T016 (tool/verify_pin.dart, the content-addressed pin
//     check). NOT schema validation — a different gate entirely.
//
// TDD posture (LAW): this harness is authored RED-first. It reads the suite from
// the VENDORED copy under `avc_contracts/assets/` — populated only by running
// sync_contracts.dart (T011/T012), the sole tool permitted to read a local
// openxFactory checkout. That directory DOES NOT EXIST until sync lands, so today
// every case FAILS CLEANLY at load with an explicit, comprehensible message
// (never a parse/compile error). Once the assets are vendored, the schema cases
// reach the T010/T019 seam and the pin cases reach the T016 seam — each still
// RED until its implementation lands, then GREEN. Nothing in this file depends
// on unwritten code at compile time; the seams are local and clearly marked.
//
// Purity note: this pure package forbids wall-clock / RNG / network APIs (the
// determinism guard scans test/ too). File reads via dart:io are explicitly
// allowed; nothing here touches a clock, an entropy source, or the network.

import 'dart:io';

import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import '../tool/schema_validator.dart';
import '../tool/verify_pin.dart';

/// The eight schema-conformance classes carried by `index.yaml` `cases`
/// (fixtures/index.yaml header; ci-gates.md gate i Lane 1). Statically known, so
/// each becomes its own test even before the vendored suite is present.
const List<String> _schemaConformanceClasses = <String>[
  'valid',
  'invalid',
  'boundary',
  'compatibility',
  'unknown-field',
  'unknown-authority',
  'redaction',
  'adversarial',
];

/// Vendoring convention (honored by sync_contracts.dart / T011): the
/// contract-v1.7 kernel semantic set is vendored under
/// `assets/contract-v1.7/<openxFactory-repo-relative-path>`. This is the
/// vendored copy of `contracts/avatar-client/fixtures/index.yaml`.
const String _indexAssetRelPath =
    'assets/contract-v1.7/contracts/avatar-client/fixtures/index.yaml';

/// Resolve the vendored index across both invocation working directories:
/// `dart test` in-package (CWD = packages/avc_contracts) and from the app root
/// (CWD = apps/avatar-client-lab). Returns the first existing candidate, else
/// the primary candidate so the not-found message names a sensible path.
File _resolveVendoredIndex() {
  const List<String> candidates = <String>[
    _indexAssetRelPath,
    'packages/avc_contracts/$_indexAssetRelPath',
  ];
  for (final String candidate in candidates) {
    final File file = File(candidate);
    if (file.existsSync()) {
      return file;
    }
  }
  return File(candidates.first);
}

/// Load + parse the vendored conformance suite, or FAIL CLEANLY (never a
/// crash/parse error) if it has not been vendored yet. This is the current,
/// by-design red state for every case in this harness.
YamlMap _loadVendoredIndex() {
  final File file = _resolveVendoredIndex();
  if (!file.existsSync()) {
    fail(
      'Vendored contract-v1.7 conformance suite not found at "${file.path}".\n'
      'This spike replays the neutral suite from the VENDORED copy under '
      'avc_contracts/assets/ — populated by running sync_contracts.dart '
      '(T011/T012), the only tool permitted to read a local openxFactory '
      'checkout. Until that sync lands, this harness FAILS BY DESIGN (TDD red): '
      'there is nothing vendored to replay yet.',
    );
  }
  final Object? doc = loadYaml(file.readAsStringSync());
  if (doc is! YamlMap) {
    fail('Vendored conformance suite is not a YAML mapping: "${file.path}".');
  }
  return doc;
}

/// The `cases` entries of the given `class`.
List<YamlMap> _casesOfClass(YamlMap index, String conformanceClass) {
  final Object? cases = index['cases'];
  if (cases is! YamlList) {
    fail('Vendored conformance suite has no `cases:` list.');
  }
  return cases
      .whereType<YamlMap>()
      .where((YamlMap c) => c['class'] == conformanceClass)
      .toList();
}

/// Verdict of a per-case evaluation, normalized to the suite's own `expect`
/// vocabulary ('valid' | 'invalid') so a case's declared `expect` can be
/// asserted to fire exactly.
class _Verdict {
  const _Verdict(this.outcome);
  final String outcome;
}

/// Lazily-built draft-2020-12 validator over the vendored contract-v1.7 schema
/// set. Built once from the schema directory that holds the vendored index
/// (`.../contracts/avatar-client/`), so every cross-file `$ref` into
/// `shared-definitions.schema.yaml` resolves offline.
AvcSchemaValidator? _validatorCache;

AvcSchemaValidator _schemaValidator() =>
    _validatorCache ??= _buildSchemaValidator();

AvcSchemaValidator _buildSchemaValidator() {
  // The vendored index lives at `<avatar-client>/fixtures/index.yaml`; its
  // grandparent directory holds every `*.schema.yaml` in the set.
  final Directory schemaDir = _resolveVendoredIndex().parent.parent;
  final Map<String, String> sources = <String, String>{};
  for (final FileSystemEntity entity in schemaDir.listSync()) {
    if (entity is File && entity.path.endsWith('.schema.yaml')) {
      sources[entity.uri.pathSegments.last] = entity.readAsStringSync();
    }
  }
  return AvcSchemaValidator.fromSources(sources);
}

/// SEAM — gate (i) Lane 1. Evaluate `fixtureCase.instance` against the
/// draft-2020-12 schema named by `fixtureCase.target`, returning 'valid' or
/// 'invalid'. WIRED to the real validator (T010 tool/schema_validator.dart /
/// T019 tool/schema_conformance.dart, Workiva json_schema draft-2020-12); the
/// eight schema-conformance classes go GREEN here. Kept local so this file
/// owns its own seam call site.
_Verdict _evaluateSchemaCase(YamlMap fixtureCase) {
  final String target = fixtureCase['target'] as String;
  final SchemaEvaluation evaluation =
      _schemaValidator().evaluate(target, fixtureCase['instance']);
  return _Verdict(evaluation.outcome);
}

/// SEAM — gate (ii). Decide whether a `release_pin_cases` `pin:` descriptor is
/// content-addressed: an exact commit + per-file SHA-256 digests ⇒ 'valid';
/// a tag-only / commit-less descriptor ⇒ 'invalid' (SCO-001-S03). WIRED to
/// verify_pin's rule-1 predicate (T016 tool/verify_pin.dart) — the same
/// content-addressing law gate (ii) enforces over the real contract_pin.yaml.
_Verdict _evaluatePinCase(Object? pin) =>
    _Verdict(classifyReleasePinDescriptor(pin));

void main() {
  // ---- gate (i) Lane 1: the eight schema-conformance classes -----------------
  // Greens with T010 + T019. One test per class so a class going red is legible
  // and the "all eight classes replayed" obligation is structurally enforced.
  group('gate (i) Lane 1 — AVC schema conformance (index.yaml `cases`)', () {
    for (final String conformanceClass in _schemaConformanceClasses) {
      test('class "$conformanceClass": every case\'s `expect` fires exactly',
          () {
        final YamlMap index = _loadVendoredIndex();
        final List<YamlMap> cases = _casesOfClass(index, conformanceClass);
        expect(
          cases,
          isNotEmpty,
          reason:
              'the conformance suite must carry at least one "$conformanceClass" '
              'case (all eight classes are replayed by this spike)',
        );
        for (final YamlMap fixtureCase in cases) {
          final String caseId =
              (fixtureCase['case_id'] as String?) ?? '(unnamed case)';
          final String? expected = fixtureCase['expect'] as String?;
          expect(
            expected,
            anyOf('valid', 'invalid'),
            reason: '$caseId: `expect` must be valid|invalid',
          );
          final _Verdict verdict = _evaluateSchemaCase(fixtureCase);
          expect(
            verdict.outcome,
            expected,
            reason:
                '$caseId (class=$conformanceClass): draft-2020-12 verdict must '
                'equal the declared `expect`',
          );
        }
      });
    }
  }, tags: <String>['gate-i-lane1']);

  // ---- gate (ii): release_pin_cases (content-addressed pin) ------------------
  // Greens ONLY with T016 (verify_pin), NOT with the schema runner. Iterated in
  // one test because the pin-descriptor case ids are data, not statically known.
  group('gate (ii) — content-addressed pin (index.yaml `release_pin_cases`)',
      () {
    test('every release_pin_case\'s `expect` fires exactly (SCO-001-S03)', () {
      final YamlMap index = _loadVendoredIndex();
      final Object? pinCases = index['release_pin_cases'];
      if (pinCases is! YamlList) {
        fail('Vendored conformance suite has no `release_pin_cases:` list.');
      }
      final List<YamlMap> cases = pinCases.whereType<YamlMap>().toList();
      expect(
        cases,
        isNotEmpty,
        reason:
            'release_pin_cases must carry the SCO-001-S03 pin descriptors '
            '(tag-only ⇒ invalid; commit + per-file digests ⇒ valid)',
      );
      for (final YamlMap pinCase in cases) {
        final String caseId =
            (pinCase['case_id'] as String?) ?? '(unnamed pin case)';
        final String? expected = pinCase['expect'] as String?;
        expect(
          expected,
          anyOf('valid', 'invalid'),
          reason: '$caseId: `expect` must be valid|invalid',
        );
        final _Verdict verdict = _evaluatePinCase(pinCase['pin']);
        expect(
          verdict.outcome,
          expected,
          reason:
              '$caseId: content-addressing verdict must equal the declared '
              '`expect`',
        );
      }
    });
  }, tags: <String>['gate-ii']);
}
