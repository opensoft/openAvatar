// Demo-release-surface gate (capability demo-release-packaging; change
// harden-patient-intake-demo-release §§ 3.4 + 4.5).
//
// A PLATFORM-AGNOSTIC STATIC gate: it only READS files, so it evaluates
// identically on Linux, Windows and the web runner and is therefore a safe
// member of BOTH the `ci` and the `ci-agnostic` aggregates. It never builds,
// never spawns a process, never touches the network, and never reads a clock.
//
// It proves, in one pass, that the release surface and the neutrality laws that
// ride on it are still intact:
//
//   1. RUNNER — the conventional Linux desktop runner file set is checked in and
//      carries the LOCKED Opensoft application id.
//   2. TARGETS — the release command builds BOTH entrypoints from that one
//      runner: production `lib/main.dart` WITHOUT the XF_LAB define and the lab
//      `lib/main_lab.dart` WITH the exact `--dart-define=XF_LAB=true` opt-in.
//   3. PACKAGED INPUTS — the release command copies the deterministic fixture
//      seeds AND the lab-only demo profile bundle beside the lab binary, and the
//      lab entrypoint resolves both relative to `Platform.resolvedExecutable`.
//   4. PRODUCTION BOUNDARY — the production entrypoint imports no harness
//      surface, references no demo bundle, and still carries its
//      `assert(!kHarnessCompiledIn)` compile-out assertion. (The pure-Dart
//      `production_boundary_gate` remains the AUTHORITY for compile-out; this is
//      an additional, cheaper static check of the same boundary.)
//   5. NOT BUNDLED — the app package declares the lab demo bundle under no
//      `assets:` key, so the production build cannot carry it.
//   6. NO HARDCODED DOMAIN IDENTITY — no domain persona id, display name or
//      domain title appears in this repository's Dart SOURCE (every
//      `packages/*/lib/**/*.dart`), and no entrypoint constructs a persona
//      identity from literals. Domain identity is DATA in a profile bundle, and
//      the harness keeps its NEUTRAL title.
//
// The validation is a PURE function ([validateDemoReleaseSurface]) over the file
// contents, so every condition is unit-testable without a repository layout;
// `main` is the thin file-reading shell around it.
//
// Run from the workspace root:
//   dart run packages/avc_contracts/tool/demo_release_surface_gate.dart

import 'dart:io';

/// The conventional Flutter Linux desktop runner file set, relative to the app
/// package. Generated once by the SDK, then checked in and pinned HERE: a
/// regenerate that drops or renames a file fails this gate rather than silently
/// breaking `flutter build linux`.
const List<String> requiredLinuxRunnerFiles = <String>[
  'linux/CMakeLists.txt',
  'linux/flutter/CMakeLists.txt',
  'linux/flutter/generated_plugin_registrant.cc',
  'linux/flutter/generated_plugin_registrant.h',
  'linux/flutter/generated_plugins.cmake',
  'linux/runner/CMakeLists.txt',
  'linux/runner/main.cc',
  'linux/runner/my_application.cc',
  'linux/runner/my_application.h',
];

/// The lab-only demo profile bundle's file set, relative to the app package.
const List<String> requiredDemoBundleFiles = <String>[
  'demo/profile/profile.yaml',
  'demo/profile/persona-catalog.yaml',
];

/// The LOCKED GTK application id of the checked-in runner.
const String lockedApplicationId = 'com.opensoft.xfactory_avatar_client';

/// The NEUTRAL harness window / app-bar title the lab entrypoint must keep.
///
/// Asserted verbatim (as a declared Dart string) so the ported
/// domain-titled harness cannot come back: the harness title is neutral, and a
/// domain title would have to arrive as bundle/overlay DATA instead.
const String neutralHarnessTitle = 'Avatar Client Lab — XF_LAB harness';

/// Domain-identity markers that MUST NOT appear anywhere in this repository's
/// Dart source (outside comments).
///
/// Matched case-INSENSITIVELY against comment-stripped code, so a doc comment
/// that merely NAMES a domain vocabulary never trips the gate, while a persona
/// id, display name, wordmark or domain title written into code always does.
/// Test trees are deliberately out of scope: a test legitimately asserts on the
/// bundle DATA it loads.
const List<String> forbiddenDomainIdentityMarkers = <String>[
  'medx',
  'patient_guide',
  'patient guide',
];

/// A literal persona construction: `SessionPersona(… id: '…')` or
/// `… displayName: "…"` — identity invented in code rather than resolved from a
/// catalog entry. The client MUST NOT invent persona identity.
final RegExp _literalPersonaConstruction = RegExp(
  r'''SessionPersona\s*\(\s*[^)]*?\b(?:id|displayName)\s*:\s*['"]''',
  dotAll: true,
);

/// A harness SURFACE import/export (`main_lab.dart` or any
/// `harness/…` module EXCEPT the compile-out guard, whose flag the production
/// entrypoint legitimately reads to assert the boundary).
final RegExp _harnessSurfaceImport = RegExp(
  r'''^\s*(?:import|export)\s+['"][^'"]*(?:main_lab\.dart|harness/(?!harness_guard\.dart\b)[^'"]*)['"]''',
  multiLine: true,
);

/// Strip Dart comments (line, block, and doc) from [source], leaving code and
/// string literals intact.
///
/// A deliberately small scanner rather than a regex: it tracks string state so a
/// `//` inside a string literal is not mistaken for a comment, and comment state
/// so a quote inside a comment does not open a string. Interpolation is treated
/// as ordinary string content — enough for the marker scan, and it never
/// UNDER-reports (comment-only text is the single thing being excused).
String stripDartComments(String source) {
  final StringBuffer out = StringBuffer();
  var i = 0;
  while (i < source.length) {
    final String c = source[i];
    final String next = i + 1 < source.length ? source[i + 1] : '';
    if (c == '/' && next == '/') {
      while (i < source.length && source[i] != '\n') {
        i++;
      }
      continue;
    }
    if (c == '/' && next == '*') {
      i += 2;
      while (i < source.length &&
          !(source[i] == '*' && i + 1 < source.length && source[i + 1] == '/')) {
        i++;
      }
      i += 2;
      continue;
    }
    if (c == "'" || c == '"') {
      final String quote = c;
      final bool triple = source.startsWith(quote * 3, i);
      final String terminator = triple ? quote * 3 : quote;
      out.write(terminator);
      i += terminator.length;
      while (i < source.length && !source.startsWith(terminator, i)) {
        if (source[i] == r'\' && i + 1 < source.length) {
          out.write(source.substring(i, i + 2));
          i += 2;
          continue;
        }
        if (!triple && source[i] == '\n') {
          break; // unterminated single-line string: bail out honestly
        }
        out.write(source[i]);
        i++;
      }
      if (i < source.length && source.startsWith(terminator, i)) {
        out.write(terminator);
        i += terminator.length;
      }
      continue;
    }
    out.write(c);
    i++;
  }
  return out.toString();
}

/// Validate the whole demo-release surface, returning ONE error line per
/// violated condition (empty ⇒ the surface is intact).
///
/// Every input is file CONTENT, never a path, so each condition is unit-testable
/// in isolation:
///
/// * [runnerFiles] — app-package-relative paths of the checked-in Linux runner;
/// * [runnerCmake] — `linux/CMakeLists.txt` (the locked application id);
/// * [buildCommand] — `tool/build_linux_releases.sh`;
/// * [productionMain] / [labMain] — the two entrypoint sources;
/// * [demoBundleFiles] — app-package-relative paths of the demo bundle;
/// * [appPubspec] — the app package's pubspec (must not bundle the demo bundle);
/// * [librarySources] — every owned `packages/*/lib/**/*.dart`, keyed by a
///   human-readable relative path, for the no-hardcoded-identity scan.
List<String> validateDemoReleaseSurface({
  required Iterable<String> runnerFiles,
  required String runnerCmake,
  required String buildCommand,
  required String productionMain,
  required String labMain,
  Iterable<String> demoBundleFiles = requiredDemoBundleFiles,
  String appPubspec = '',
  Map<String, String> librarySources = const <String, String>{},
}) {
  final Set<String> files = runnerFiles.toSet();
  final Set<String> bundle = demoBundleFiles.toSet();
  final List<String> errors = <String>[];

  // 1. The checked-in runner and its locked identity.
  for (final String required in requiredLinuxRunnerFiles) {
    if (!files.contains(required)) {
      errors.add('missing Linux runner file: $required');
    }
  }
  if (!runnerCmake.contains('set(APPLICATION_ID "$lockedApplicationId")')) {
    errors.add('Linux runner application id is not the locked Opensoft id');
  }

  // 2 + 3. Both targets, the exact opt-in, and both packaged input payloads.
  for (final String requiredBuildToken in <String>[
    '--target lib/main.dart',
    '--target lib/main_lab.dart',
    '--dart-define=XF_LAB=true',
    'lab/fixtures/deterministic',
    'lab/demo/profile',
  ]) {
    if (!buildCommand.contains(requiredBuildToken)) {
      errors.add('release command is missing: $requiredBuildToken');
    }
  }
  if (!labMain.contains('Platform.resolvedExecutable') ||
      !labMain.contains('fixtures/deterministic')) {
    errors.add('lab main does not resolve bundled deterministic fixtures');
  }
  if (!labMain.contains('Platform.resolvedExecutable') ||
      !labMain.contains('demo/profile')) {
    errors.add('lab main does not resolve the bundled demo profile bundle');
  }
  for (final String required in requiredDemoBundleFiles) {
    if (!bundle.contains(required)) {
      errors.add('missing lab demo profile bundle file: $required');
    }
  }

  // 4. The demo identity flows through THE provider seam, fail-closed.
  if (!labMain.contains('avatarProfileProvider.overrideWithValue')) {
    errors.add(
      'lab main does not seed the demo profile through avatarProfileProvider',
    );
  }
  if (!labMain.contains('ProfileBootErrorScreen') ||
      !labMain.contains('ProfileBootInvalid')) {
    errors.add(
      'lab main does not fail closed on an invalid demo profile bundle',
    );
  }
  if (!labMain.contains("'$neutralHarnessTitle'")) {
    errors.add('lab main no longer carries the neutral harness title');
  }

  // 5. The production entrypoint: no harness surface, no demo bundle, boundary
  //    assertion intact; and the demo bundle is not a packaged asset.
  if (_harnessSurfaceImport.hasMatch(productionMain)) {
    errors.add('production main imports a lab harness surface');
  }
  if (!RegExp(r'assert\s*\(\s*!kHarnessCompiledIn').hasMatch(productionMain)) {
    errors.add('production main no longer asserts the harness is compiled out');
  }
  if (stripDartComments(productionMain).contains('demo/profile')) {
    errors.add('production main references the lab-only demo profile bundle');
  }
  if (appPubspec.contains('demo/profile')) {
    errors.add(
      'the app package declares the lab-only demo bundle as a packaged asset',
    );
  }
  if (buildCommand.contains('production/demo')) {
    errors.add(
      'the release command copies the lab-only demo bundle into the production '
      'bundle (production stays naked)',
    );
  }

  // 6. No hardcoded domain identity anywhere in the owned Dart source.
  librarySources.forEach((String path, String source) {
    final String code = stripDartComments(source).toLowerCase();
    for (final String marker in forbiddenDomainIdentityMarkers) {
      if (code.contains(marker.toLowerCase())) {
        errors.add(
          'hardcoded domain identity "$marker" in source: $path '
          '(domain identity belongs in a profile bundle, never in code)',
        );
      }
    }
    if (_literalPersonaConstruction.hasMatch(stripDartComments(source))) {
      errors.add(
        'persona identity constructed from literals in source: $path '
        '(resolve it from a profile bundle catalog entry instead)',
      );
    }
  });

  return errors;
}

Directory? _workspaceRoot() {
  for (final String candidate in <String>['.', '..', '../..', '../../..']) {
    final Directory root = Directory(candidate);
    if (File('${root.path}/packages/app/pubspec.yaml').existsSync() &&
        File('${root.path}/tool/build_linux_releases.sh').existsSync()) {
      return root;
    }
  }
  return null;
}

Never _fail(String message) {
  stderr.writeln('demo_release_surface_gate: FAIL — $message');
  exit(1);
}

/// The portion of [absolute] below [base], spelled with POSIX `/` separators on
/// EVERY platform.
///
/// WINDOWS (CI bug class 2's sibling — the same "the Linux bench cannot see it"
/// family as the `.bat` spawn defect). `Directory.listSync()` returns native
/// paths, so on Windows the listed segments come back separated by `\`
/// (`linux\runner\main.cc`) while every expected-file constant this gate is
/// checked against — and every path this gate quotes in an error — is written
/// with `/`. Without this normalization the gate reported ALL nine runner files
/// and BOTH demo-bundle documents as "missing" on Windows and only on Windows,
/// which is a spelling difference reported as a release-surface violation.
///
/// This is a path SPELLING fix: nothing about WHICH files must exist, or what
/// they must contain, changes. On POSIX the `replaceAll` is a no-op (a backslash
/// is a legal filename character there but appears nowhere in this tree), so the
/// Linux and web legs are byte-identical to before.
String _relativePosix(String absolute, String base) =>
    absolute.substring(base.length + 1).replaceAll(r'\', '/');

/// Collect every owned, production-shippable Dart library — the same scope the
/// production-boundary gate calls the owned surface: `packages/*/lib/**/*.dart`.
/// Build-time tooling (`tool/`, including this gate) and tests are NOT shipped
/// and are excluded, so this gate never scans its own marker table.
Map<String, String> _ownedLibrarySources(Directory root) {
  final Map<String, String> sources = <String, String>{};
  final Directory packages = Directory('${root.path}/packages');
  if (!packages.existsSync()) {
    return sources;
  }
  final List<Directory> members = packages
      .listSync()
      .whereType<Directory>()
      .toList()
    ..sort((Directory a, Directory b) => a.path.compareTo(b.path));
  for (final Directory member in members) {
    final Directory lib = Directory('${member.path}/lib');
    if (!lib.existsSync()) {
      continue;
    }
    final List<File> libraries = lib
        .listSync(recursive: true)
        .whereType<File>()
        .where((File file) => file.path.endsWith('.dart'))
        .toList()
      ..sort((File a, File b) => a.path.compareTo(b.path));
    for (final File library in libraries) {
      // Workspace-relative (`packages/<member>/lib/…`) regardless of which
      // candidate root the gate was invoked from, and `/`-separated regardless
      // of which platform listed it.
      final String relative = _relativePosix(library.path, root.path);
      sources[relative] = library.readAsStringSync();
    }
  }
  return sources;
}

void main() {
  final Directory root =
      _workspaceRoot() ??
      _fail('run from the workspace root or a member package');
  final Directory app = Directory('${root.path}/packages/app');
  final Directory linux = Directory('${app.path}/linux');
  if (!linux.existsSync()) {
    _fail('packages/app/linux does not exist');
  }
  final Directory demo = Directory('${app.path}/demo/profile');
  if (!demo.existsSync()) {
    _fail('packages/app/demo/profile does not exist');
  }

  List<String> appRelativeFiles(Directory dir) => dir
      .listSync(recursive: true)
      .whereType<File>()
      .map((File file) => _relativePosix(file.path, app.path))
      .toList()
    ..sort();

  final List<String> errors = validateDemoReleaseSurface(
    runnerFiles: appRelativeFiles(linux),
    runnerCmake: File('${linux.path}/CMakeLists.txt').readAsStringSync(),
    buildCommand:
        File('${root.path}/tool/build_linux_releases.sh').readAsStringSync(),
    productionMain: File('${app.path}/lib/main.dart').readAsStringSync(),
    labMain: File('${app.path}/lib/main_lab.dart').readAsStringSync(),
    demoBundleFiles: appRelativeFiles(demo),
    appPubspec: File('${app.path}/pubspec.yaml').readAsStringSync(),
    librarySources: _ownedLibrarySources(root),
  );

  if (errors.isNotEmpty) {
    _fail(errors.join('\n  - '));
  }
  stdout.writeln(
    'demo_release_surface_gate: OK — checked-in Linux runner, production/lab '
    'targets, packaged fixtures + lab demo bundle, production harness boundary, '
    'and no hardcoded domain identity in source',
  );
}
