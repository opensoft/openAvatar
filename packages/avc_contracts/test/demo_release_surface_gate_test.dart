// Unit suite for the demo-release-surface gate (change
// harden-patient-intake-demo-release §§ 3.4 + 4.5).
//
// Drives the PURE validator with synthetic file contents, so every gated
// condition is proven to fire (and not to false-positive) without a repository
// layout — including the two neutrality conditions the ported diff did not have:
// no hardcoded domain identity in source, and a production entrypoint that
// neither references nor bundles the lab-only demo profile bundle.
library;

import 'package:test/test.dart';

import '../tool/demo_release_surface_gate.dart';

const String _cmake = '''
set(APPLICATION_ID "com.opensoft.xfactory_avatar_client")
''';

const String _build = '''
flutter build linux --release --target lib/main.dart
flutter build linux --release --target lib/main_lab.dart --dart-define=XF_LAB=true
cp -a fixtures/deterministic lab/fixtures/deterministic
cp -a demo/profile lab/demo/profile
''';

const String _lab = '''
const String kLabAppTitle = 'Avatar Client Lab — XF_LAB harness';
final executable = File(Platform.resolvedExecutable).parent.path;
final fixtures = '\$executable/fixtures/deterministic';
final demoBundle = '\$executable/demo/profile';
if (outcome case ProfileBootInvalid(:final error)) {
  return MaterialApp(home: Scaffold(body: ProfileBootErrorScreen(error: error)));
}
overrides: <Override>[avatarProfileProvider.overrideWithValue(config)],
''';

const String _production = '''
import 'harness/harness_guard.dart';
void main() {
  assert(!kHarnessCompiledIn, 'production boundary');
}
''';

const String _appPubspec = '''
name: app
dev_dependencies:
  integration_test:
    sdk: flutter
''';

/// A neutral owned library: it names a domain vocabulary in a DOC COMMENT (which
/// is legal — the gate excuses comments) and converts persona identity from
/// resolved bundle data (which is the only legal way to render it).
const String _neutralLibrary = '''
/// Consumes the declared control ids (no schema enum; e.g. the Medx vocabulary
/// start_session … view_workflow_state) and the resolved medx.patient_guide
/// catalog entry.
SessionPersona? sessionPersonaOf(ResolvedPersona? persona) => persona == null
    ? null
    : SessionPersona(
        id: persona.id,
        version: persona.version,
        displayName: persona.displayName,
      );
''';

List<String> _validate({
  Iterable<String>? runnerFiles,
  String? runnerCmake,
  String? buildCommand,
  String? productionMain,
  String? labMain,
  Iterable<String>? demoBundleFiles,
  String? appPubspec,
  Map<String, String>? librarySources,
}) =>
    validateDemoReleaseSurface(
      runnerFiles: runnerFiles ?? requiredLinuxRunnerFiles,
      runnerCmake: runnerCmake ?? _cmake,
      buildCommand: buildCommand ?? _build,
      productionMain: productionMain ?? _production,
      labMain: labMain ?? _lab,
      demoBundleFiles: demoBundleFiles ?? requiredDemoBundleFiles,
      appPubspec: appPubspec ?? _appPubspec,
      librarySources: librarySources ??
          <String, String>{'packages/app/lib/neutral.dart': _neutralLibrary},
    );

void main() {
  test(
    'accepts the checked-in runner, both targets, the lab demo bundle, closed '
    'production, and comment-only domain wording',
    () {
      expect(_validate(), isEmpty);
    },
  );

  test('rejects missing runner files, target drift, and a harness import', () {
    final String errors = _validate(
      runnerFiles: requiredLinuxRunnerFiles.skip(1),
      runnerCmake: 'set(APPLICATION_ID "example.invalid")',
      buildCommand: 'flutter build linux --target lib/main.dart',
      productionMain: "import 'main_lab.dart';",
      labMain: 'void main() {}',
    ).join('\n');

    expect(errors, contains('missing Linux runner file'));
    expect(errors, contains('locked Opensoft id'));
    expect(errors, contains('lib/main_lab.dart'));
    expect(errors, contains('XF_LAB=true'));
    expect(errors, contains('imports a lab harness'));
    expect(errors, contains('asserts the harness is compiled out'));
    expect(errors, contains('bundled deterministic fixtures'));
  });

  test('rejects a release command that does not carry the demo bundle', () {
    final String errors = _validate(
      buildCommand: '''
flutter build linux --release --target lib/main.dart
flutter build linux --release --target lib/main_lab.dart --dart-define=XF_LAB=true
cp -a fixtures/deterministic lab/fixtures/deterministic
''',
    ).join('\n');

    expect(errors, contains('release command is missing: lab/demo/profile'));
  });

  test('rejects a lab entrypoint that bypasses the profile provider seam', () {
    final String errors = _validate(
      labMain: '''
const String kLabAppTitle = 'Avatar Client Lab — XF_LAB harness';
final executable = File(Platform.resolvedExecutable).parent.path;
final fixtures = '\$executable/fixtures/deterministic';
final demoBundle = '\$executable/demo/profile';
''',
    ).join('\n');

    expect(errors, contains('seed the demo profile through avatarProfileProvider'));
    expect(errors, contains('fail closed on an invalid demo profile bundle'));
  });

  test('rejects a missing demo bundle file', () {
    final String errors = _validate(
      demoBundleFiles: <String>['demo/profile/profile.yaml'],
    ).join('\n');

    expect(
      errors,
      contains('missing lab demo profile bundle file: '
          'demo/profile/persona-catalog.yaml'),
    );
  });

  test('rejects a harness title that became a domain title', () {
    final String errors = _validate(
      labMain: _lab.replaceFirst(
        "'Avatar Client Lab — XF_LAB harness'",
        "'Patient Guide Demo'",
      ),
    ).join('\n');

    expect(errors, contains('neutral harness title'));
  });

  test('rejects a production entrypoint reaching for the demo bundle', () {
    final String errors = _validate(
      productionMain: '''
import 'harness/harness_guard.dart';
const String bundle = 'demo/profile/profile.yaml';
void main() {
  assert(!kHarnessCompiledIn, 'production boundary');
}
''',
    ).join('\n');

    expect(errors, contains('references the lab-only demo profile bundle'));
  });

  test('rejects the demo bundle being copied into the production bundle', () {
    final String errors = _validate(
      buildCommand: '$_build\ncp -a demo/profile production/demo/profile\n',
    ).join('\n');

    expect(errors, contains('production stays naked'));
  });

  test('rejects the demo bundle being declared as a packaged asset', () {
    final String errors = _validate(
      appPubspec: '''
name: app
flutter:
  assets:
    - demo/profile/
''',
    ).join('\n');

    expect(errors, contains('packaged asset'));
  });

  test('rejects a hardcoded domain persona id in owned source', () {
    final String errors = _validate(
      librarySources: <String, String>{
        'packages/app/lib/main_lab.dart': '''
const SessionPersona kDemoPersona = SessionPersona(
  id: 'medx.patient_guide',
  version: 1,
  displayName: 'Patient Guide',
);
''',
      },
    ).join('\n');

    expect(errors, contains('hardcoded domain identity "medx"'));
    expect(errors, contains('hardcoded domain identity "patient_guide"'));
    expect(errors, contains('persona identity constructed from literals'));
  });

  test('rejects a domain title hardcoded in owned source', () {
    final String errors = _validate(
      librarySources: <String, String>{
        'packages/app/lib/main_lab.dart':
            "const String title = 'Medx Patient Guide Demo';",
      },
    ).join('\n');

    expect(errors, contains('hardcoded domain identity'));
    expect(errors, contains('packages/app/lib/main_lab.dart'));
  });

  group('stripDartComments', () {
    test('drops line, doc and block comments', () {
      expect(
        stripDartComments('''
// a line comment naming medx
/// a doc comment naming medx.patient_guide
/* a block
   comment naming Patient Guide */
final int x = 1;
''').contains('medx'),
        isFalse,
      );
    });

    test('keeps string literals, including a // inside one', () {
      final String code =
          stripDartComments("const String u = 'https://example.invalid/x';");
      expect(code, contains('https://example.invalid/x'));
    });
  });
}
