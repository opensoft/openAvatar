// gate (i) Lane 2 — AFUV UI-profile semantic-conformance replay harness (T020).
//
// This is the prove-by-replay exit for gate (i) Lane 2 (PO RULING 1;
// ci-gates.md gate i Lane 2). It REPLAYS the TWELVE vendored
// `examples/avatar-first-ui/fixtures/negative/*` cases through the BOUNDED
// Dart AFUV port (`lib/afuv/afuv_rules.dart`, T021) and asserts that each
// fixture's declared `expect_error: AFUV-*` fires EXACTLY — i.e. the set of
// AFUV codes the port fires for a fixture equals exactly its one declared code.
//
// The twelve negatives name a closed, enumerable subset of TEN rule codes
// (`AFUV-CONTROL-FALLBACK-MISSING` and `AFUV-TIMING-OUT-OF-RANGE` each name two
// fixtures; the other eight name one apiece). The upstream
// `scripts/validate-avatar-first-ui.py` remains the AUTHORITATIVE neutral
// checker; the Dart port is a conformance MIRROR whose faithfulness is proven
// by this replay (the same hybrid prove-by-replay philosophy as the Workiva
// spike and the enum codegen `--check`).
//
// TDD posture (LAW): authored RED-first against the not-yet-implemented port —
// with the stub port returning no codes, every fixture FAILS the exact-fire
// assertion for the right reason (the declared code does not fire). Once T021
// lands the ten rules, every fixture goes GREEN.
//
// Purity note: this pure package forbids wall-clock / entropy / network APIs
// (the determinism guard scans test/ too). File reads via dart:io are allowed;
// nothing here touches a clock, an entropy source, or the network.

import 'dart:io';

import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import 'package:avc_contracts/afuv/afuv_rules.dart';

/// The TEN AFUV rule codes the twelve negatives name (ci-gates.md gate i Lane 2;
/// the bounded port's closed set). Statically asserted here so a drift in the
/// port's declared surface is caught independently of the replay.
const Set<String> _tenNamedCodes = <String>{
  'AFUV-ACCESSIBILITY-INVALID',
  'AFUV-AUTHORITY-TRANSITION',
  'AFUV-CONTROL-FALLBACK-MISSING',
  'AFUV-HELD-ANSWER-ACTIVE',
  'AFUV-MODE-RESERVED',
  'AFUV-PERSONA-UNRESOLVED',
  'AFUV-PURPOSE-INVALID',
  'AFUV-RETENTION-UNRESOLVED',
  'AFUV-TIMING-OUT-OF-RANGE',
  'AFUV-UNSAFE-RENDER',
};

/// Vendoring convention (honored by sync_contracts.dart / T011): the
/// contract-v1.8 UI-profile set is vendored under
/// `assets/contract-v1.8/<openxFactory-repo-relative-path>`. This is the
/// vendored copy of `examples/avatar-first-ui/fixtures/negative/`.
const String _negativesDirRelPath =
    'assets/contract-v1.8/examples/avatar-first-ui/fixtures/negative';

/// Resolve the vendored negatives directory across both invocation working
/// directories: `dart test` in-package (CWD = packages/avc_contracts) and from
/// the app root (CWD = apps/avatar-client-lab). Returns the first existing
/// candidate, else the primary candidate so a not-found message names a
/// sensible path.
Directory _resolveNegativesDir() {
  const List<String> candidates = <String>[
    _negativesDirRelPath,
    'packages/avc_contracts/$_negativesDirRelPath',
  ];
  for (final String candidate in candidates) {
    final Directory dir = Directory(candidate);
    if (dir.existsSync()) {
      return dir;
    }
  }
  return Directory(candidates.first);
}

/// All vendored `*.yaml` negative fixture files, sorted for deterministic order.
List<File> _negativeFixtureFiles() {
  final Directory dir = _resolveNegativesDir();
  if (!dir.existsSync()) {
    fail(
      'Vendored contract-v1.8 negative fixtures not found at "${dir.path}".\n'
      'These are vendored under avc_contracts/assets/ by sync_contracts.dart '
      '(T011/T012), the only tool permitted to read a local openxFactory '
      'checkout.',
    );
  }
  final List<File> files = dir
      .listSync()
      .whereType<File>()
      .where((File f) => f.path.endsWith('.yaml'))
      .toList()
    ..sort((File a, File b) => a.path.compareTo(b.path));
  return files;
}

/// Parse a fixture file, failing cleanly (never a crash) on a shape problem.
YamlMap _loadFixture(File file) {
  final Object? doc = loadYaml(file.readAsStringSync());
  if (doc is! YamlMap) {
    fail('Negative fixture is not a YAML mapping: "${file.path}".');
  }
  return doc;
}

void main() {
  final List<File> files = _negativeFixtureFiles();

  group('gate (i) Lane 2 — AFUV negative replay (twelve negatives fire exactly)',
      () {
    test('the bounded port declares exactly the ten named rule codes', () {
      expect(
        afuvRuleCodes,
        equals(_tenNamedCodes),
        reason:
            'the bounded AFUV port must expose exactly the ten rule codes the '
            'twelve negatives name (PO RULING 1: never port beyond them)',
      );
    });

    test('exactly twelve negative fixtures are vendored', () {
      expect(
        files,
        hasLength(12),
        reason: 'gate (i) Lane 2 replays the TWELVE negatives '
            '(ci-gates.md gate i Lane 2)',
      );
    });

    // One test per fixture so a single regressing negative is legible.
    for (final File file in files) {
      final String name = file.uri.pathSegments.last;
      test('negative "$name": its declared AFUV code fires exactly', () {
        final YamlMap fixture = _loadFixture(file);

        final Object? expected = fixture['expect_error'];
        expect(
          expected,
          isA<String>(),
          reason: '$name: must declare a string `expect_error`',
        );
        final String expectError = expected as String;
        expect(
          _tenNamedCodes,
          contains(expectError),
          reason:
              '$name: `expect_error` $expectError must be one of the ten named '
              'AFUV codes',
        );

        final Object? candidate = fixture['candidate'];
        final Set<String> fired = evaluateAfuvProfile(candidate);

        expect(
          fired,
          equals(<String>{expectError}),
          reason:
              '$name: the bounded AFUV port must fire EXACTLY {$expectError} — '
              'the single declared rule class, nothing more, nothing less '
              '(faithfulness-by-replay vs upstream validate-avatar-first-ui.py)',
        );
      });
    }

    test('the twelve negatives collectively exercise all ten codes', () {
      final Set<String> declared = <String>{
        for (final File file in files)
          _loadFixture(file)['expect_error'] as String,
      };
      expect(
        declared,
        equals(_tenNamedCodes),
        reason:
            'the union of the twelve negatives\' declared codes must be exactly '
            'the ten named rule codes (two codes are named by two fixtures each)',
      );
    });
  });
}
