// The ONE fixture loader — normalization test harness (T022, Phase 2
// Foundational).
//
// Locked decision 6: a SINGLE loader normalizes BOTH released on-disk fixture
// formats into one common in-memory `FixtureRecord` shape WITHOUT rewriting
// either file into the other's shape (data-model §2). The two formats are:
//
//   * the contract-v1.7 conformance INDEX
//     (`contracts/avatar-client/fixtures/index.yaml`) — one file carrying many
//     `cases:` (raw AVC `instance` payloads, `expect: valid|invalid` + `class`)
//     plus a `release_pin_cases:` list of pin descriptors; and
//   * the contract-v1.8 UI-EXAMPLE fixtures
//     (`examples/avatar-first-ui/fixtures/{negative,deterministic,compatibility}/*`)
//     — one file each, `fixture_id` + `evidence_ids`, being either an AFUV
//     `expect_error` negative (a `candidate:` profile), a deterministic
//     `expected` view-state seed (`inputs:`+`canonical:`), or a compatibility
//     `candidate:` scenario seed.
//
// This harness asserts the normalization contract of data-model §2:
//   - index.yaml `cases` → `schemaValid` / `schemaInvalid(class)` over an
//     `InstancePayload` (the raw AVC message, never rewritten);
//   - the twelve UI-example negatives → `expectError(rule)` over a
//     `CandidatePayload`;
//   - the UI-example deterministic seeds → `expectedViewState` over a
//     `SeedPayload` (inputs+canonical, never flattened into an instance);
//   - the `release_pin_cases` are ROUTED TO GATE II (surfaced separately, NEVER
//     mixed into the schema-conformance records);
//   - a single `evidence_id` (TEST-*) normalizes to a one-element list.
//
// TDD posture (LAW): authored RED-first. `package:avc_contracts/fixtures/…` does
// not exist until T023 (fixture_record.dart) + T024 (fixture_loader.dart) land,
// so this file fails to resolve its import today — the by-design red for "the
// loader does not exist yet". Once T023/T024 land it goes GREEN.
//
// Purity note: this pure package forbids wall-clock / entropy / network APIs
// (the determinism guard scans test/ too). File reads via dart:io + YAML parsing
// (dev-dep `yaml`, in the caller/test) are allowed; the loader itself stays a
// pure normalizer over already-parsed documents. Nothing here touches a clock,
// an entropy source, or the network.

import 'dart:io';

import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import 'package:avc_contracts/fixtures/fixtures.dart';

/// Vendoring convention (honored by sync_contracts.dart / T011): the
/// contract-v1.7 kernel is vendored under
/// `assets/contract-v1.7/<openxFactory-repo-relative-path>`; the contract-v1.8
/// UI-profile set under `assets/contract-v1.8/<…>`.
const String _indexAssetRelPath =
    'assets/contract-v1.7/contracts/avatar-client/fixtures/index.yaml';
const String _negativesDirRelPath =
    'assets/contract-v1.8/examples/avatar-first-ui/fixtures/negative';
const String _deterministicDirRelPath =
    'assets/contract-v1.8/examples/avatar-first-ui/fixtures/deterministic';
const String _compatibilityDirRelPath =
    'assets/contract-v1.8/examples/avatar-first-ui/fixtures/compatibility';

/// Resolve a vendored asset path across both invocation working directories:
/// `dart test` in-package (CWD = packages/avc_contracts) and from the app root
/// (CWD = apps/avatar-client-lab). Returns the first existing candidate, else
/// the primary so a not-found message names a sensible path.
String _resolve(String relPath) {
  final List<String> candidates = <String>[
    relPath,
    'packages/avc_contracts/$relPath',
  ];
  for (final String candidate in candidates) {
    if (FileSystemEntity.typeSync(candidate) != FileSystemEntityType.notFound) {
      return candidate;
    }
  }
  return candidates.first;
}

YamlMap _loadYamlMap(String path) {
  final File file = File(path);
  if (!file.existsSync()) {
    fail(
      'Vendored fixture not found at "$path". These are vendored under '
      'avc_contracts/assets/ by sync_contracts.dart (T011/T012), the only tool '
      'permitted to read a local openxFactory checkout.',
    );
  }
  final Object? doc = loadYaml(file.readAsStringSync());
  if (doc is! YamlMap) {
    fail('Vendored fixture is not a YAML mapping: "$path".');
  }
  return doc;
}

List<File> _yamlFilesIn(String relDir) {
  final Directory dir = Directory(_resolve(relDir));
  if (!dir.existsSync()) {
    fail('Vendored fixtures directory not found at "${dir.path}".');
  }
  return dir
      .listSync()
      .whereType<File>()
      .where((File f) => f.path.endsWith('.yaml'))
      .toList()
    ..sort((File a, File b) => a.path.compareTo(b.path));
}

const FixtureLoader _loader = FixtureLoader();

void main() {
  // ---- Format 1: the contract-v1.7 conformance index ------------------------
  group('conformanceIndex — index.yaml `cases` normalize to schema records', () {
    late ConformanceIndexResult result;

    setUp(() {
      result = _loader.loadConformanceIndex(_loadYamlMap(_resolve(_indexAssetRelPath)));
    });

    test('every case is a conformanceIndex record over an InstancePayload '
        '(the raw AVC message, never rewritten)', () {
      expect(result.records, isNotEmpty);
      for (final FixtureRecord record in result.records) {
        expect(record.source, FixtureSource.conformanceIndex,
            reason: '${record.id}: index cases are conformanceIndex-sourced');
        expect(record.expectation, anyOf(isA<SchemaValid>(), isA<SchemaInvalid>()),
            reason: '${record.id}: an index case expects a schema verdict');
        expect(record.payload, isA<InstancePayload>(),
            reason: '${record.id}: an index case carries its raw `instance` — '
                'never a candidate/seed payload (locked decision 6: not rewritten)');
        expect((record.payload as InstancePayload).instance, isNotEmpty,
            reason: '${record.id}: the raw instance is preserved');
      }
    });

    test('expect: valid → SchemaValid(target); expect: invalid → '
        'SchemaInvalid(target, class)', () {
      final FixtureRecord valid = result.records.firstWhere(
          (FixtureRecord r) => r.id == 'avc01-valid');
      expect(valid.expectation, isA<SchemaValid>());
      expect((valid.expectation as SchemaValid).targetSchema,
          'avc-01-session-request.schema.yaml');

      final FixtureRecord unknownField = result.records.firstWhere(
          (FixtureRecord r) => r.id == 'avc01-unknown-field-in-closed-shape');
      expect(unknownField.expectation, isA<SchemaInvalid>());
      final SchemaInvalid invalid =
          unknownField.expectation as SchemaInvalid;
      expect(invalid.targetSchema, 'avc-01-session-request.schema.yaml');
      expect(invalid.conformanceClass, 'unknown-field');

      final FixtureRecord reserved = result.records.firstWhere(
          (FixtureRecord r) => r.id == 'avc07-reserved-class-refused');
      expect(reserved.expectation, isA<SchemaInvalid>());
      expect((reserved.expectation as SchemaInvalid).conformanceClass, 'invalid');
    });

    test('a single evidence_id (TEST-*) normalizes to a one-element list; an '
        'absent one to an empty list', () {
      final FixtureRecord withEvidence = result.records.firstWhere(
          (FixtureRecord r) => r.id == 'avc02-grant-valid');
      expect(withEvidence.evidenceIds, <String>['TEST-ACR-002-S01']);

      final FixtureRecord withoutEvidence = result.records.firstWhere(
          (FixtureRecord r) => r.id == 'avc01-valid');
      expect(withoutEvidence.evidenceIds, isEmpty);
    });

    test('release_pin_cases are ROUTED TO GATE II — surfaced separately, never '
        'mixed into the schema-conformance records', () {
      expect(result.releasePinCases, hasLength(2));
      final Set<String> pinIds =
          result.releasePinCases.map((ReleasePinCase c) => c.id).toSet();
      expect(pinIds, <String>{'pin-tag-only-rejected', 'pin-content-addressed-ok'});

      // A pin descriptor is data, not a schema case — none may leak into records.
      expect(
        result.records.where((FixtureRecord r) => r.id.startsWith('pin-')),
        isEmpty,
        reason: 'pin descriptors feed gate (ii), not the gate (i) Lane 1 records',
      );

      final ReleasePinCase tagOnly = result.releasePinCases
          .firstWhere((ReleasePinCase c) => c.id == 'pin-tag-only-rejected');
      expect(tagOnly.expect, 'invalid');
      expect(tagOnly.pin, isNotEmpty,
          reason: 'the pin descriptor is preserved for gate (ii)');
    });
  });

  // ---- Format 2a: the twelve UI-example negatives ---------------------------
  group('uiExample negatives — the twelve → expectError(rule)', () {
    test('exactly twelve negatives, each → ExpectError over a CandidatePayload',
        () {
      final List<File> files = _yamlFilesIn(_negativesDirRelPath);
      expect(files, hasLength(12));
      for (final File file in files) {
        final YamlMap doc = _loadYamlMap(file.path);
        final FixtureRecord record = _loader.loadUiExampleFixture(doc);
        final String name = file.uri.pathSegments.last;

        expect(record.source, FixtureSource.uiExample, reason: name);
        expect(record.id, doc['fixture_id'], reason: name);
        expect(record.expectation, isA<ExpectError>(),
            reason: '$name: a negative expects an AFUV rule to fire');
        expect((record.expectation as ExpectError).rule, doc['expect_error'],
            reason: '$name: the declared AFUV code is carried verbatim');
        expect(record.payload, isA<CandidatePayload>(),
            reason: '$name: a negative carries its `candidate` profile');
        expect(record.evidenceIds,
            (doc['evidence_ids'] as YamlList).map((Object? e) => '$e').toList(),
            reason: '$name: AFU-* evidence ids preserved');
      }
    });
  });

  // ---- Format 2b: the deterministic view-state seeds ------------------------
  group('uiExample deterministic seeds → expectedViewState over a SeedPayload',
      () {
    test('each deterministic seed → ExpectedViewState + SeedPayload '
        '(inputs+canonical never flattened into an instance)', () {
      final List<File> files = _yamlFilesIn(_deterministicDirRelPath);
      expect(files, isNotEmpty);
      for (final File file in files) {
        final YamlMap doc = _loadYamlMap(file.path);
        final FixtureRecord record = _loader.loadUiExampleFixture(doc);
        final String name = file.uri.pathSegments.last;

        expect(record.source, FixtureSource.uiExample, reason: name);
        expect(record.expectation, isA<ExpectedViewState>(),
            reason: '$name: a deterministic seed carries an expected view-state');
        final ExpectedViewState evs =
            record.expectation as ExpectedViewState;
        expect(evs.viewState, isNotNull, reason: '$name: expected.view_state');
        expect(evs.records, isNotNull, reason: '$name: expected.records');
        expect(record.payload, isA<SeedPayload>(),
            reason: '$name: a deterministic seed carries inputs+canonical, '
                'never rewritten into an instance (locked decision 6)');
        final SeedPayload seed = record.payload as SeedPayload;
        expect(seed.inputs, isNotEmpty, reason: '$name: inputs preserved');
        expect(seed.canonical, isNotEmpty, reason: '$name: canonical preserved');
      }
    });

    test('offline-acceptance seed exposes its canonical listening baseline '
        'view-state', () {
      final YamlMap doc = _loadYamlMap(
          _resolve('$_deterministicDirRelPath/offline-acceptance.yaml'));
      final FixtureRecord record = _loader.loadUiExampleFixture(doc);
      final ExpectedViewState evs = record.expectation as ExpectedViewState;
      expect(evs.viewState!['media_state'], 'capture_authorized');
      expect(evs.viewState!['control_state'], 'healthy');
    });
  });

  // ---- Format 2c: the compatibility scenario seed ---------------------------
  group('uiExample compatibility seed → expectedViewState (no view-state) over '
      'a CandidatePayload', () {
    test('a compatibility fixture normalizes to a positive scenario seed', () {
      final List<File> files = _yamlFilesIn(_compatibilityDirRelPath);
      expect(files, isNotEmpty);
      for (final File file in files) {
        final YamlMap doc = _loadYamlMap(file.path);
        final FixtureRecord record = _loader.loadUiExampleFixture(doc);
        final String name = file.uri.pathSegments.last;

        expect(record.source, FixtureSource.uiExample, reason: name);
        // data-model §2 buckets positive/compatibility under expectedViewState;
        // a compatibility fixture declares no `expected` block, so the view-state
        // is null while the `candidate` profile is the payload.
        expect(record.expectation, isA<ExpectedViewState>(), reason: name);
        expect((record.expectation as ExpectedViewState).viewState, isNull,
            reason: '$name: a compatibility seed has no declared view-state');
        expect(record.payload, isA<CandidatePayload>(),
            reason: '$name: a compatibility seed carries its `candidate` profile');
      }
    });
  });

  // ---- Cross-format: one record type; neither format rewritten --------------
  group('both on-disk formats normalize into ONE FixtureRecord, neither '
      'rewritten (locked decision 6)', () {
    test('an index record stays an InstancePayload; a deterministic seed stays '
        'a SeedPayload — the loader never converts one format into the other',
        () {
      final ConformanceIndexResult index = _loader
          .loadConformanceIndex(_loadYamlMap(_resolve(_indexAssetRelPath)));
      final FixtureRecord indexRecord = index.records.first;
      expect(indexRecord.payload, isA<InstancePayload>());
      expect(indexRecord.payload, isNot(isA<SeedPayload>()));
      expect(indexRecord.payload, isNot(isA<CandidatePayload>()));

      final FixtureRecord seedRecord = _loader.loadUiExampleFixture(_loadYamlMap(
          _resolve('$_deterministicDirRelPath/offline-acceptance.yaml')));
      expect(seedRecord.payload, isA<SeedPayload>());
      expect(seedRecord.payload, isNot(isA<InstancePayload>()));

      // Both are the SAME record type.
      expect(indexRecord, isA<FixtureRecord>());
      expect(seedRecord, isA<FixtureRecord>());
    });
  });
}
