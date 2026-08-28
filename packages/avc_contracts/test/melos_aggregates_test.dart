// Melos aggregate-relationship tests (change `qualify-avatar-live-voice` §6.4.4).
//
// `gen_release_evidence.dart` runs `ci-release-evidence` rather than `ci` when
// it writes the artifact, because the freshness gate re-checks the COMMITTED
// `release_evidence.yaml` and the generator has not written it yet. That is a
// deliberate subtraction of exactly ONE gate — and a subtraction is exactly the
// kind of thing that rots: a gate added to `ci` later would simply never run
// inside the release act, and RE-07 would keep reporting a green suite that no
// longer covered it.
//
// So the relationship is asserted rather than trusted: `ci-release-evidence`
// MUST equal `ci` minus `gate-release-evidence-freshness`, in the same order.
//
// The second suite here enforces the rule the repository has stated in prose
// since the workspace was created — `melos.yaml` and the `melos:` block in the
// workspace-root `pubspec.yaml` must stay in sync — which until now nothing
// checked. Melos 8 executes the pubspec block; `melos.yaml` is the declared
// source of truth and human reference. A drift between them means the file
// people read is not the file that runs.

import 'dart:io';

import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

/// The workspace root, found by walking up from the CWD to the directory that
/// carries `contract_pin.yaml`.
///
/// Anchoring on a ROOT MARKER rather than trying a list of relative prefixes is
/// the point: `dart test` runs this from the repository root, while `melos
/// exec` runs it from `packages/avc_contracts`, where a bare `pubspec.yaml`
/// resolves to the PACKAGE's own pubspec — which has no `melos:` block at all.
/// The first version of this helper did exactly that and passed standalone
/// while failing inside the aggregate.
Directory _repoRoot() {
  Directory dir = Directory.current.absolute;
  while (true) {
    if (File('${dir.path}/contract_pin.yaml').existsSync()) return dir;
    final Directory parent = dir.parent;
    if (parent.path == dir.path) {
      throw StateError(
          'no contract_pin.yaml above ${Directory.current.path}');
    }
    dir = parent;
  }
}

File _repoFile(String relative) {
  final File f = File('${_repoRoot().path}/$relative');
  if (!f.existsSync()) {
    throw StateError('could not resolve $relative from ${_repoRoot().path}');
  }
  return f;
}

YamlMap _scriptsOf(String path, {required bool nested}) {
  final dynamic doc = loadYaml(_repoFile(path).readAsStringSync());
  final dynamic scripts =
      nested ? (doc as YamlMap)['melos']['scripts'] : (doc as YamlMap)['scripts'];
  return scripts as YamlMap;
}

List<String> _steps(YamlMap scripts, String name) {
  final dynamic script = scripts[name];
  expect(script, isNotNull, reason: 'no melos script named "$name"');
  final dynamic steps = (script as YamlMap)['steps'];
  expect(steps, isA<YamlList>(), reason: '"$name" declares no steps');
  return (steps as YamlList).cast<String>().toList();
}

const String _droppedGate = 'gate-release-evidence-freshness';

void main() {
  group('ci-release-evidence is ci minus exactly one gate', () {
    for (final MapEntry<String, bool> source in <String, bool>{
      'pubspec.yaml': true,
      'melos.yaml': false,
    }.entries) {
      test('in ${source.key}', () {
        final YamlMap scripts =
            _scriptsOf(source.key, nested: source.value);

        final List<String> ci = _steps(scripts, 'ci');
        final List<String> release = _steps(scripts, 'ci-release-evidence');

        expect(ci, contains(_droppedGate),
            reason: 'the freshness gate must still run in the full `ci`, which '
                'is where humans and CI meet it');
        expect(release, isNot(contains(_droppedGate)),
            reason: 'the release aggregate must not run a freshness check '
                'against the artifact it is generating');

        expect(release, equals(ci.where((String s) => s != _droppedGate).toList()),
            reason: 'ci-release-evidence must be ci minus $_droppedGate and '
                'NOTHING else, in the same order — otherwise a gate added to '
                '`ci` silently never runs inside the release act, and RE-07 '
                'reports a suite that no longer covers it');
      });
    }
  });

  group('melos.yaml and the pubspec melos block stay in sync', () {
    test('every script name matches', () {
      final YamlMap fromPubspec = _scriptsOf('pubspec.yaml', nested: true);
      final YamlMap fromMelos = _scriptsOf('melos.yaml', nested: false);

      expect(fromMelos.keys.map((dynamic k) => k as String).toSet(),
          equals(fromPubspec.keys.map((dynamic k) => k as String).toSet()),
          reason: 'melos 8 executes the pubspec block while melos.yaml is the '
              'declared source of truth — a name in one and not the other '
              'means the file people read is not the file that runs');
    });

    test('every aggregate declares identical steps', () {
      final YamlMap fromPubspec = _scriptsOf('pubspec.yaml', nested: true);
      final YamlMap fromMelos = _scriptsOf('melos.yaml', nested: false);

      for (final dynamic key in fromPubspec.keys) {
        final String name = key as String;
        final dynamic a = fromPubspec[name];
        if (a is! YamlMap || a['steps'] == null) continue;
        expect(_steps(fromMelos, name), equals(_steps(fromPubspec, name)),
            reason: 'aggregate "$name" differs between melos.yaml and the '
                'pubspec melos block');
      }
    });

    test('every script runs the identical command', () {
      final YamlMap fromPubspec = _scriptsOf('pubspec.yaml', nested: true);
      final YamlMap fromMelos = _scriptsOf('melos.yaml', nested: false);

      for (final dynamic key in fromPubspec.keys) {
        final String name = key as String;
        final dynamic a = fromPubspec[name];
        if (a is! YamlMap || a['run'] == null) continue;
        expect((fromMelos[name] as YamlMap)['run'], equals(a['run']),
            reason: 'script "$name" runs a different command in melos.yaml '
                'than in the pubspec melos block');
      }
    });
  });
}
