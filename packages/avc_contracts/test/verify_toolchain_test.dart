// Toolchain-pin verification tests (harden-patient-intake-demo-release §1;
// capability demo-release-packaging "One exact, machine-verified toolchain" +
// cross-platform-ci-gating "Toolchain tools spawn executables safely on every
// platform").
//
// Three obligations are covered here:
//
//   (1) ACCEPT — the exact pinned quintuple (`.fvmrc`, framework version,
//       bundled Dart, framework revision, executing Dart) validates clean.
//   (2) INDEPENDENT DRIFT — each of the five surfaces fails ON ITS OWN, naming
//       itself, and a multi-surface drift reports one line PER surface rather
//       than collapsing them.
//   (3) WINDOWS SPAWN RESOLUTION — the platform-correct launcher seam is
//       asserted for BOTH platforms from this Linux bench, because the ported
//       branch's Windows CI leg died on a non-shell spawn of the `flutter.bat`
//       shim and a Linux-only bench would never notice it coming back.
//
// The validation function is pure (every surface injected), so (1) and (2) need
// no SDK present; (3) injects the platform rather than reading
// `Platform.isWindows`, so neither case needs a Windows runner. The committed
// pin files are additionally cross-checked against each other from disk — no
// spawn, no network.

import 'dart:io';

import 'package:test/test.dart';

import '../tool/toolchain_executable.dart';
import '../tool/verify_toolchain.dart';

/// The committed pin, restated as the expectation under test. Kept honest
/// against `toolchain.lock.json` itself by the "committed pin files" group.
const ToolchainExpectation _expected = ToolchainExpectation(
  flutter: '3.44.4',
  dart: '3.12.2',
  flutterRevision: 'ad70ec4617166f1c38e5d2bfd388af71fda14f06',
);

/// A `flutter --version --machine` payload, defaulting to the pinned toolchain.
Map<String, Object?> _machine({
  String flutter = '3.44.4',
  String dart = '3.12.2',
  String revision = 'ad70ec4617166f1c38e5d2bfd388af71fda14f06',
}) => <String, Object?>{
  'frameworkVersion': flutter,
  'dartSdkVersion': dart,
  'frameworkRevision': revision,
};

/// Validate with only the surfaces a caller names perturbed.
List<String> _validate({
  String fvmFlutter = '3.44.4',
  Map<String, Object?>? flutterMachine,
  String executingDart = '3.12.2 (stable) on linux_x64',
}) => validateToolchainVersions(
  expected: _expected,
  fvmFlutter: fvmFlutter,
  flutterMachine: flutterMachine ?? _machine(),
  executingDart: executingDart,
);

void main() {
  group('accepts the exact pin', () {
    test('all five surfaces agree with the lock', () {
      expect(_validate(), isEmpty);
    });

    test('the executing-Dart surface tolerates the SDK version suffix', () {
      // Platform.version is `3.12.2 (stable) (<date>) on "linux_x64"`; only the
      // leading token is the version.
      expect(
        _validate(
          executingDart:
              '3.12.2 (stable) (Tue Jun 9 01:11:39 2026 -0700) on "linux_x64"',
        ),
        isEmpty,
      );
    });
  });

  group('rejects each version surface independently', () {
    test('.fvmrc Flutter pin drift', () {
      final List<String> errors = _validate(fvmFlutter: '3.44.3');
      expect(errors, hasLength(1));
      expect(errors.single, contains('.fvmrc Flutter mismatch'));
      expect(errors.single, contains('expected `3.44.4`, got `3.44.3`'));
    });

    test('installed Flutter framework drift', () {
      final List<String> errors = _validate(
        flutterMachine: _machine(flutter: '3.44.5'),
      );
      expect(errors, hasLength(1));
      expect(errors.single, contains('Flutter framework mismatch'));
    });

    test('bundled Dart drift', () {
      final List<String> errors = _validate(
        flutterMachine: _machine(dart: '3.12.3'),
      );
      expect(errors, hasLength(1));
      expect(errors.single, contains('Flutter bundled Dart mismatch'));
    });

    test('framework revision drift', () {
      final List<String> errors = _validate(
        flutterMachine: _machine(revision: 'deadbeefdeadbeefdeadbeefdeadbeef'),
      );
      expect(errors, hasLength(1));
      expect(errors.single, contains('Flutter revision mismatch'));
    });

    test('executing Dart drift (a mixed SDK is a rejected configuration)', () {
      final List<String> errors = _validate(
        executingDart: '3.12.1 (stable) on linux_x64',
      );
      expect(errors, hasLength(1));
      expect(errors.single, contains('executing Dart mismatch'));
    });

    test('an absent machine-output field fails closed, it does not pass', () {
      final List<String> errors = _validate(
        flutterMachine: <String, Object?>{
          'dartSdkVersion': '3.12.2',
          'frameworkRevision': 'ad70ec4617166f1c38e5d2bfd388af71fda14f06',
        },
      );
      expect(errors, hasLength(1));
      expect(errors.single, contains('Flutter framework mismatch'));
      expect(errors.single, contains('got `<empty>`'));
    });

    test('a multi-surface drift reports one line per surface', () {
      final List<String> errors = _validate(
        fvmFlutter: '3.44.3',
        flutterMachine: _machine(
          flutter: '3.44.5',
          dart: '3.12.3',
          revision: 'wrong-revision',
        ),
        executingDart: '3.12.1 (stable) on linux_x64',
      );

      expect(errors, hasLength(5));
      final String joined = errors.join('\n');
      expect(joined, contains('.fvmrc Flutter mismatch'));
      expect(joined, contains('Flutter framework mismatch'));
      expect(joined, contains('Flutter bundled Dart mismatch'));
      expect(joined, contains('executing Dart mismatch'));
      expect(joined, contains('Flutter revision mismatch'));
    });
  });

  group('spawns the SDK launcher correctly on every platform', () {
    // CI bug 2: on Windows `flutter` is the batch shim `flutter.bat`, which a
    // non-shell spawn cannot resolve — `ProcessException: The system cannot
    // find the file specified`. Asserted here, from Linux, by injecting the
    // platform instead of reading it.
    test('Windows resolves the .bat shim and spawns through a shell', () {
      final SdkLauncher launcher = resolveSdkLauncher(
        'flutter',
        isWindows: true,
      );
      expect(launcher.executable, 'flutter.bat');
      expect(launcher.runInShell, isTrue);
    });

    test('non-Windows keeps the bare launcher and no shell', () {
      final SdkLauncher launcher = resolveSdkLauncher(
        'flutter',
        isWindows: false,
      );
      expect(launcher.executable, 'flutter');
      expect(launcher.runInShell, isFalse);
    });

    test('the rule is per-tool, not hardcoded to flutter', () {
      expect(resolveSdkLauncher('dart', isWindows: true).executable, 'dart.bat');
      expect(resolveSdkLauncher('dart', isWindows: false).executable, 'dart');
    });

    test('an empty tool name is rejected rather than spawned', () {
      expect(
        () => resolveSdkLauncher('', isWindows: false),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('the ambient resolver agrees with the injected rule', () {
      final SdkLauncher ambient = currentSdkLauncher('flutter');
      final SdkLauncher injected = resolveSdkLauncher(
        'flutter',
        isWindows: Platform.isWindows,
      );
      expect(ambient.executable, injected.executable);
      expect(ambient.runInShell, injected.runInShell);
    });
  });

  group('the committed pin files are machine-readable and mutually consistent', () {
    test('.fvmrc and toolchain.lock.json agree on the Flutter version', () {
      final Directory root = resolveAppRoot();
      final Map<String, Object?> fvm = decodeJsonObject(
        File('${root.path}/.fvmrc').readAsStringSync(),
        label: '.fvmrc',
      );
      final ToolchainExpectation lock = ToolchainExpectation.fromJson(
        decodeJsonObject(
          File('${root.path}/toolchain.lock.json').readAsStringSync(),
          label: 'toolchain.lock.json',
        ),
      );

      expect(requiredLockString(fvm, 'flutter'), lock.flutter);
      expect(lock.flutter, _expected.flutter);
      expect(lock.dart, _expected.dart);
      expect(lock.flutterRevision, _expected.flutterRevision);
    });

    test('a pin field that is missing or non-string fails closed', () {
      expect(
        () => ToolchainExpectation.fromJson(<String, Object?>{
          'flutter': '3.44.4',
          'dart': '3.12.2',
        }),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => ToolchainExpectation.fromJson(<String, Object?>{
          'flutter': '3.44.4',
          'dart': '3.12.2',
          'flutter_revision': 42,
        }),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => requiredLockString(<String, Object?>{'flutter': ''}, 'flutter'),
        throwsA(isA<FormatException>()),
      );
    });

    test('a non-object pin payload is rejected', () {
      expect(
        () => decodeJsonObject('["3.44.4"]', label: 'scratch pin'),
        throwsA(isA<FormatException>()),
      );
    });
  });
}
