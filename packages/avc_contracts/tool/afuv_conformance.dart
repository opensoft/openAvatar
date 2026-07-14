// gate (i) Lane 2 — AFUV UI-profile semantic-conformance runner (T021).
//
// Replays the TWELVE vendored `examples/avatar-first-ui/fixtures/negative/*`
// cases through the BOUNDED AFUV Dart port (lib/afuv/afuv_rules.dart) and
// asserts each fixture's declared `expect_error: AFUV-*` fires EXACTLY — the
// set of AFUV codes the port fires for a fixture equals exactly its one
// declared code (ci-gates.md gate i Lane 2; PO RULING 1).
//
// This is the executable Lane 2 sibling of tool/schema_conformance.dart (Lane 1)
// — neither lane subsumes the other. The upstream
// openxFactory/scripts/validate-avatar-first-ui.py stays AUTHORITATIVE; this
// runner proves the bounded mirror faithful by replay.
//
// FAIL-CLOSED: exits non-zero if ANY negative's fired set disagrees with its
// declared code, if the vendored negatives cannot be loaded, if the count is not
// twelve, or if the twelve do not collectively name the ten codes. Exits 0 only
// when every negative agrees.
//
// OFFLINE + deterministic: reads YAML from the vendored assets, evaluates
// in-process, opens no network resource and reads no clock/entropy. Wired into
// `melos run ci` (the gate-i-lane2 aggregation step).
//
// Usage:
//   dart run packages/avc_contracts/tool/afuv_conformance.dart
//   dart run packages/avc_contracts/tool/afuv_conformance.dart <negatives-dir>

import 'dart:io';

import 'package:yaml/yaml.dart';

import 'package:avc_contracts/afuv/afuv_rules.dart';

/// Vendored location of the contract-v1.8 negative fixtures directory, relative
/// to the avc_contracts package root.
const String _negativesDirRelPath =
    'assets/contract-v1.8/examples/avatar-first-ui/fixtures/negative';

/// One replayed negative's outcome.
class NegativeResult {
  const NegativeResult({
    required this.name,
    required this.expected,
    required this.fired,
  });

  final String name;
  final String expected;
  final Set<String> fired;

  /// The negative agrees iff the port fires EXACTLY the one declared code.
  bool get ok => fired.length == 1 && fired.contains(expected);
}

/// Resolve the vendored negatives directory across both invocation working
/// directories: `dart run` from the app root (CWD = apps/avatar-client-lab) and
/// `melos exec`/`dart test` in-package (CWD = packages/avc_contracts).
Directory resolveNegativesDir() {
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

/// Replay every negative fixture in [dir] through the bounded AFUV port.
///
/// Returns one [NegativeResult] per fixture. Throws if the directory or a
/// fixture cannot be loaded, or a fixture is missing `expect_error` (both hard,
/// fail-closed errors).
List<NegativeResult> runLane2(Directory dir) {
  if (!dir.existsSync()) {
    throw StateError(
      'vendored negative fixtures not found at "${dir.path}" — run '
      'sync_contracts.dart (T011/T012) to vendor the contract-v1.8 UI-profile set',
    );
  }
  final List<File> files = dir
      .listSync()
      .whereType<File>()
      .where((File f) => f.path.endsWith('.yaml'))
      .toList()
    ..sort((File a, File b) => a.path.compareTo(b.path));

  final List<NegativeResult> results = <NegativeResult>[];
  for (final File file in files) {
    final String name = file.uri.pathSegments.last;
    final Object? doc = loadYaml(file.readAsStringSync());
    if (doc is! YamlMap) {
      throw StateError('negative fixture is not a YAML mapping: "${file.path}"');
    }
    final Object? expect = doc['expect_error'];
    if (expect is! String) {
      throw StateError('negative fixture "$name" is missing a string `expect_error`');
    }
    final Set<String> fired = evaluateAfuvProfile(doc['candidate']);
    results.add(NegativeResult(name: name, expected: expect, fired: fired));
  }
  return results;
}

void main(List<String> args) {
  final Directory dir =
      args.isNotEmpty ? Directory(args.first) : resolveNegativesDir();

  final List<NegativeResult> results;
  try {
    results = runLane2(dir);
  } on Object catch (e) {
    stderr.writeln('gate (i) Lane 2: FAILED to run — $e');
    exitCode = 2;
    return;
  }

  final List<String> problems = <String>[];

  // Structural: the closed suite is exactly the twelve negatives naming ten codes.
  if (results.length != 12) {
    problems.add(
      'expected exactly 12 negative fixtures, found ${results.length} '
      '(ci-gates.md gate i Lane 2)',
    );
  }
  final Set<String> declared =
      results.map((NegativeResult r) => r.expected).toSet();
  if (!_setEquals(declared, afuvRuleCodes)) {
    problems.add(
      'the twelve negatives must collectively name exactly the ten rule codes; '
      'declared ${_sorted(declared)} vs ten ${_sorted(afuvRuleCodes)}',
    );
  }

  // Per-fixture: the declared code fires EXACTLY.
  final List<NegativeResult> failures =
      results.where((NegativeResult r) => !r.ok).toList();

  for (final NegativeResult r in results) {
    final String mark = r.ok ? 'OK ' : 'BAD';
    stdout.writeln(
      '  [$mark] ${r.name} → fired ${_sorted(r.fired)} '
      '(expected {${r.expected}})',
    );
  }

  if (problems.isEmpty && failures.isEmpty) {
    stdout.writeln(
      'gate (i) Lane 2: OK — all ${results.length} AFUV negatives fire their '
      'declared code exactly (bounded port faithful to '
      'validate-avatar-first-ui.py by replay).',
    );
    return;
  }

  for (final String p in problems) {
    stderr.writeln('gate (i) Lane 2: FAILED — $p');
  }
  if (failures.isNotEmpty) {
    stderr.writeln(
      'gate (i) Lane 2: FAILED — ${failures.length} negative(s) did not fire '
      'their declared code exactly:',
    );
    for (final NegativeResult f in failures) {
      stderr.writeln(
        '  - ${f.name}: expected exactly {${f.expected}}, fired ${_sorted(f.fired)}',
      );
    }
  }
  exitCode = 1;
}

bool _setEquals(Set<String> a, Set<String> b) =>
    a.length == b.length && a.containsAll(b);

List<String> _sorted(Iterable<String> xs) => xs.toList()..sort();
