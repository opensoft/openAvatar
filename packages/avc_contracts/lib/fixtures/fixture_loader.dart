// The ONE fixture loader (T024 — Phase 2 Foundational; locked decision 6).
//
// A SINGLE loader normalizes BOTH released on-disk fixture formats into the one
// common `FixtureRecord` shape (data-model §2) WITHOUT rewriting either file
// into the other's shape:
//
//   * `loadConformanceIndex(doc)` — the contract-v1.7 conformance `index.yaml`:
//     each `cases[]` entry → a `FixtureRecord` with a `SchemaValid` /
//     `SchemaInvalid(class)` expectation over an `InstancePayload`; the
//     `release_pin_cases[]` are ROUTED TO GATE II (returned as a separate
//     `releasePinCases` list, never mixed into the schema-conformance records).
//   * `loadUiExampleFixture(doc)` — one contract-v1.8 UI-example fixture:
//       - a negative (`expect_error: AFUV-*`) → `ExpectError(rule)` over a
//         `CandidatePayload`;
//       - a deterministic seed (`inputs`+`canonical`+`expected`) →
//         `ExpectedViewState` over a `SeedPayload`;
//       - a compatibility seed (`candidate`, no `expect_error`/`expected`) →
//         `ExpectedViewState` (no view-state) over a `CandidatePayload`.
//
// Purity: pure Dart, no imports beyond the record types. Operates over an
// ALREADY-PARSED document (`Object?` — a YAML mapping; a `YamlMap`/`YamlList`
// satisfies `Map`/`List`, so the loader never needs `package:yaml` itself). The
// caller owns the file read + parse (mirrors lib/afuv/afuv_rules.dart). No
// wall-clock, no entropy, no network — safe in the pure package.
library;

import 'fixture_record.dart';

/// The result of loading the contract-v1.7 conformance `index.yaml`: the
/// schema-conformance records (gate i Lane 1) and, kept SEPARATE, the release
/// pin descriptors (gate ii).
final class ConformanceIndexResult {
  const ConformanceIndexResult({
    required this.records,
    required this.releasePinCases,
  });

  /// One `FixtureRecord` per `cases[]` entry (schema-conformance, gate i Lane 1).
  final List<FixtureRecord> records;

  /// The `release_pin_cases[]` pin descriptors — ROUTED TO GATE II, never
  /// normalized into a schema-conformance `FixtureRecord`.
  final List<ReleasePinCase> releasePinCases;
}

/// A `release_pin_cases[]` entry — a content-addressing pin DESCRIPTOR (not a
/// schema `instance`). Consumed by gate (ii) / verify_pin, not by the gate (i)
/// Lane 1 schema runner (data-model §2; contract-pin.md).
final class ReleasePinCase {
  const ReleasePinCase({
    required this.id,
    required this.expect,
    required this.conformanceClass,
    required this.scenarioIds,
    required this.evidenceId,
    required this.pin,
  });

  /// `case_id` of the pin descriptor.
  final String id;

  /// `valid` | `invalid` — the declared content-addressing verdict.
  final String expect;

  /// The declared conformance class (e.g. `adversarial`), or null.
  final String? conformanceClass;

  /// Declared scenario ids (e.g. `SCO-001-S03`).
  final List<String> scenarioIds;

  /// The single `evidence_id` (TEST-*), or null.
  final String? evidenceId;

  /// The raw `pin:` descriptor, preserved for gate (ii).
  final Map<String, Object?> pin;
}

/// Thrown when a document does not match either released fixture format.
class FixtureFormatException implements Exception {
  const FixtureFormatException(this.message);

  final String message;

  @override
  String toString() => 'FixtureFormatException: $message';
}

/// The ONE fixture loader (locked decision 6). Stateless + const-constructible.
final class FixtureLoader {
  const FixtureLoader();

  /// Classify an already-parsed document by its released `kind`.
  FixtureSource classify(Object? doc) {
    if (doc is! Map) {
      throw const FixtureFormatException('fixture document is not a mapping');
    }
    final Object? kind = doc['kind'];
    if (kind == 'avatar-client-fixture-index') {
      return FixtureSource.conformanceIndex;
    }
    if (kind == 'xfactory_avatar_first_ui_fixture') {
      return FixtureSource.uiExample;
    }
    throw FixtureFormatException('unrecognized fixture kind: $kind');
  }

  /// Normalize the contract-v1.7 conformance `index.yaml` (already parsed).
  ///
  /// `cases[]` → schema-conformance `FixtureRecord`s; `release_pin_cases[]` →
  /// the separate [ConformanceIndexResult.releasePinCases] (gate ii).
  ConformanceIndexResult loadConformanceIndex(Object? doc) {
    if (doc is! Map) {
      throw const FixtureFormatException('index document is not a mapping');
    }

    final List<FixtureRecord> records = <FixtureRecord>[];
    final Object? cases = doc['cases'];
    if (cases is List) {
      for (final Object? entry in cases) {
        records.add(_indexCaseToRecord(entry));
      }
    }

    final List<ReleasePinCase> pinCases = <ReleasePinCase>[];
    final Object? pins = doc['release_pin_cases'];
    if (pins is List) {
      for (final Object? entry in pins) {
        pinCases.add(_toReleasePinCase(entry));
      }
    }

    return ConformanceIndexResult(records: records, releasePinCases: pinCases);
  }

  /// Normalize one contract-v1.8 UI-example fixture (already parsed).
  FixtureRecord loadUiExampleFixture(Object? doc) {
    if (doc is! Map) {
      throw const FixtureFormatException('UI-example fixture is not a mapping');
    }

    final String id = _requireString(doc['fixture_id'], 'fixture_id');
    final List<String> evidenceIds = _stringList(doc['evidence_ids']);

    // (a) negative — an AFUV rule must fire (gate i Lane 2).
    final Object? expectError = doc['expect_error'];
    if (expectError != null) {
      return FixtureRecord(
        id: id,
        source: FixtureSource.uiExample,
        evidenceIds: evidenceIds,
        expectation: ExpectError(rule: _requireString(expectError, 'expect_error')),
        payload: CandidatePayload(candidate: doc['candidate']),
      );
    }

    // (b) deterministic seed — a declared canonical view-state projection.
    final Object? expected = doc['expected'];
    if (expected is Map) {
      return FixtureRecord(
        id: id,
        source: FixtureSource.uiExample,
        evidenceIds: evidenceIds,
        expectation: ExpectedViewState(
          viewState: _optStringMap(expected['view_state']),
          records: _optList(expected['records']),
        ),
        payload: SeedPayload(
          inputs: _stringMap(doc['inputs']),
          canonical: _stringMap(doc['canonical']),
        ),
      );
    }

    // (c) compatibility seed — a validate-clean `candidate` scenario seed with
    //     no declared `expected` block (data-model §2: positive/compatibility
    //     bucket under expectedViewState; the view-state is simply null here).
    return FixtureRecord(
      id: id,
      source: FixtureSource.uiExample,
      evidenceIds: evidenceIds,
      expectation: const ExpectedViewState(),
      payload: CandidatePayload(candidate: doc['candidate']),
    );
  }

  // --- index case → record ---------------------------------------------------

  FixtureRecord _indexCaseToRecord(Object? entry) {
    if (entry is! Map) {
      throw const FixtureFormatException('index case is not a mapping');
    }
    final String id = _requireString(entry['case_id'], 'case_id');
    final String target = _requireString(entry['target'], 'target');
    final String expect = _requireString(entry['expect'], 'expect');

    final Expectation expectation;
    switch (expect) {
      case 'valid':
        expectation = SchemaValid(targetSchema: target);
      case 'invalid':
        expectation = SchemaInvalid(
          targetSchema: target,
          conformanceClass: _requireString(entry['class'], 'class'),
        );
      default:
        throw FixtureFormatException(
            '$id: `expect` must be valid|invalid (was: $expect)');
    }

    return FixtureRecord(
      id: id,
      source: FixtureSource.conformanceIndex,
      evidenceIds: _singleEvidenceId(entry['evidence_id']),
      expectation: expectation,
      payload: InstancePayload(instance: _stringMap(entry['instance'])),
    );
  }

  ReleasePinCase _toReleasePinCase(Object? entry) {
    if (entry is! Map) {
      throw const FixtureFormatException('release_pin_case is not a mapping');
    }
    return ReleasePinCase(
      id: _requireString(entry['case_id'], 'case_id'),
      expect: _requireString(entry['expect'], 'expect'),
      conformanceClass: entry['class']?.toString(),
      scenarioIds: _stringList(entry['scenario_ids']),
      evidenceId: entry['evidence_id']?.toString(),
      pin: _stringMap(entry['pin']),
    );
  }

  // --- normalization helpers -------------------------------------------------

  /// A single `evidence_id` (TEST-*) normalized to a one-element list; an
  /// absent one to an empty list (data-model §2).
  List<String> _singleEvidenceId(Object? value) =>
      value == null ? const <String>[] : <String>[value.toString()];

  List<String> _stringList(Object? value) {
    if (value is List) {
      return value.map((Object? e) => e.toString()).toList(growable: false);
    }
    return const <String>[];
  }

  /// Materialize an already-parsed mapping into a plain `Map<String, Object?>`
  /// (a YamlMap satisfies `Map`; keys in these fixtures are strings). Values are
  /// preserved as parsed (never reshaped) — the format is not rewritten.
  Map<String, Object?> _stringMap(Object? value) {
    if (value is Map) {
      return <String, Object?>{
        for (final MapEntry<Object?, Object?> e in value.entries)
          e.key.toString(): e.value,
      };
    }
    return const <String, Object?>{};
  }

  Map<String, Object?>? _optStringMap(Object? value) =>
      value is Map ? _stringMap(value) : null;

  List<Object?>? _optList(Object? value) =>
      value is List ? List<Object?>.of(value) : null;

  String _requireString(Object? value, String field) {
    if (value is String) {
      return value;
    }
    throw FixtureFormatException('expected a string `$field` (was: $value)');
  }
}
