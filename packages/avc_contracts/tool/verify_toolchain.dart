// Fail-closed toolchain verification for this workspace (gate prerequisite;
// harden-patient-intake-demo-release D1).
//
// Run from the workspace root:
//   dart run packages/avc_contracts/tool/verify_toolchain.dart
//
// The Flutter distribution is the SOLE Dart provider: Flutter 3.44.4 bundles
// Dart 3.12.2, so a separately installed Dart SDK is a REJECTED configuration,
// not a supported one. A silently different SDK invalidates the frame-exact
// golden claim, so this command runs BEFORE the gate phase and rejects drift
// across FIVE independent surfaces, each on its own error line:
//
//   1. `.fvmrc` `flutter`                                → the human/FVM pin
//   2. `flutter --version --machine` `frameworkVersion`   → installed framework
//   3.   …                          `dartSdkVersion`      → the bundled Dart
//   4.   …                          `frameworkRevision`   → the exact revision
//   5. `Platform.version`                                → the Dart executing
//                                                          the gates
//
// Surfaces 2-5 are compared against `toolchain.lock.json`, the machine-readable
// pin committed beside `.fvmrc`; surface 1 is compared against the same lock, so
// `.fvmrc` and the lock can never disagree unnoticed either. Exit 0 prints the
// accepted triple; ANY drift exits 1 naming EVERY drifted surface (they are
// never collapsed into one line).
//
// The `flutter` spawn is routed through the platform-correct launcher seam in
// `toolchain_executable.dart`, so this is a real gate on Windows too, where the
// launcher is the batch shim `flutter.bat` rather than a native binary.
//
// Purity/guards: pure Dart using subprocess + file I/O only (the
// `boundary_check.dart` / `sync_contracts.dart` precedent). No wall-clock read,
// no entropy source, no network class — the only child process is the LOCAL SDK
// launcher, so the check makes zero network calls.

import 'dart:convert';
import 'dart:io';

import 'toolchain_executable.dart';

/// The committed expectation: one Flutter version, the Dart it bundles, and the
/// official framework revision that pairing came from.
final class ToolchainExpectation {
  const ToolchainExpectation({
    required this.flutter,
    required this.dart,
    required this.flutterRevision,
  });

  factory ToolchainExpectation.fromJson(Map<String, Object?> json) =>
      ToolchainExpectation(
        flutter: requiredLockString(json, 'flutter'),
        dart: requiredLockString(json, 'dart'),
        flutterRevision: requiredLockString(json, 'flutter_revision'),
      );

  final String flutter;
  final String dart;
  final String flutterRevision;
}

/// Reads a non-empty string field out of a pin file, failing closed on a missing
/// or wrong-typed field rather than comparing against `null`.
String requiredLockString(Map<String, Object?> json, String key) {
  final Object? value = json[key];
  if (value is! String || value.isEmpty) {
    throw FormatException(
      'toolchain pin field `$key` must be a non-empty string',
    );
  }
  return value;
}

/// The leading whitespace-delimited token of a version string, so
/// `Platform.version`'s `3.12.2 (stable) on "linux_x64"` compares against a bare
/// `3.12.2`.
String versionToken(String value) => value.trim().split(RegExp(r'\s+')).first;

/// Compares all five surfaces and returns ONE error line per drifted surface —
/// empty means accepted.
///
/// PURE: every input is injected, so each surface's independent failure is
/// assertable without an SDK present.
List<String> validateToolchainVersions({
  required ToolchainExpectation expected,
  required String fvmFlutter,
  required Map<String, Object?> flutterMachine,
  required String executingDart,
}) {
  final List<String> errors = <String>[];
  final String framework = versionToken(
    '${flutterMachine['frameworkVersion'] ?? ''}',
  );
  final String bundledDart = versionToken(
    '${flutterMachine['dartSdkVersion'] ?? ''}',
  );
  final String revision = '${flutterMachine['frameworkRevision'] ?? ''}'.trim();
  final String runningDart = versionToken(executingDart);

  void requireEqual(String label, String actual, String wanted) {
    if (actual != wanted) {
      final String shown = actual.isEmpty ? '<empty>' : actual;
      errors.add('$label mismatch: expected `$wanted`, got `$shown`');
    }
  }

  requireEqual('.fvmrc Flutter', fvmFlutter, expected.flutter);
  requireEqual('Flutter framework', framework, expected.flutter);
  requireEqual('Flutter bundled Dart', bundledDart, expected.dart);
  requireEqual('executing Dart', runningDart, expected.dart);
  requireEqual('Flutter revision', revision, expected.flutterRevision);
  return errors;
}

/// Walks up from [explicitRoot] (or the CWD) to the directory carrying BOTH pin
/// files, so the tool works from the workspace root and from a package dir.
Directory resolveAppRoot([String? explicitRoot]) {
  if (explicitRoot != null) {
    return Directory(explicitRoot).absolute;
  }
  Directory dir = Directory.current.absolute;
  for (var i = 0; i < 8; i++) {
    if (File('${dir.path}/.fvmrc').existsSync() &&
        File('${dir.path}/toolchain.lock.json').existsSync()) {
      return dir;
    }
    final Directory parent = dir.parent;
    if (parent.path == dir.path) {
      break;
    }
    dir = parent;
  }
  throw StateError(
    'could not locate the workspace root (a directory carrying BOTH `.fvmrc` '
    'and `toolchain.lock.json`) from ${Directory.current.path}',
  );
}

/// Decodes [source] as a JSON object with string keys, failing closed on any
/// other shape. [label] names the source in the failure message.
Map<String, Object?> decodeJsonObject(String source, {required String label}) {
  final Object? decoded = jsonDecode(source);
  if (decoded is! Map) {
    throw FormatException('$label must contain a JSON object');
  }
  return decoded.map<String, Object?>((Object? key, Object? value) {
    if (key is! String) {
      throw FormatException('$label JSON object keys must be strings');
    }
    return MapEntry<String, Object?>(key, value);
  });
}

Map<String, Object?> _readJsonMap(File file) =>
    decodeJsonObject(file.readAsStringSync(), label: file.path);

String? _explicitRoot(List<String> args) {
  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--app-root' && i + 1 < args.length) {
      return args[i + 1];
    }
  }
  return null;
}

void main(List<String> args) {
  try {
    final Directory root = resolveAppRoot(_explicitRoot(args));
    final Map<String, Object?> fvm = _readJsonMap(File('${root.path}/.fvmrc'));
    final Map<String, Object?> lock = _readJsonMap(
      File('${root.path}/toolchain.lock.json'),
    );
    final String fvmFlutter = requiredLockString(fvm, 'flutter');
    final ToolchainExpectation expected = ToolchainExpectation.fromJson(lock);

    // Platform-correct spawn (see toolchain_executable.dart): `flutter.bat`
    // through a shell on Windows, bare `flutter` everywhere else.
    final ProcessResult result = runSdkTool('flutter', <String>[
      '--version',
      '--machine',
    ], workingDirectory: root.path);
    if (result.exitCode != 0) {
      stderr.writeln(
        'verify_toolchain: FAILED — `flutter --version --machine` exited '
        '${result.exitCode}: ${result.stderr}',
      );
      exitCode = 1;
      return;
    }
    final Map<String, Object?> flutterMachine = decodeJsonObject(
      '${result.stdout}',
      label: 'Flutter machine version output',
    );

    final List<String> errors = validateToolchainVersions(
      expected: expected,
      fvmFlutter: fvmFlutter,
      flutterMachine: flutterMachine,
      executingDart: Platform.version,
    );
    if (errors.isNotEmpty) {
      stderr.writeln('verify_toolchain: FAILED — exact SDK pin drift:');
      for (final String error in errors) {
        stderr.writeln('  $error');
      }
      exitCode = 1;
      return;
    }
    stdout.writeln(
      'verify_toolchain: OK — Flutter ${expected.flutter} '
      '(${expected.flutterRevision}) + Dart ${expected.dart}',
    );
  } on Object catch (error) {
    stderr.writeln('verify_toolchain: FAILED — $error');
    exitCode = 1;
  }
}
