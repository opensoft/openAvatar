// Platform-correct resolution of an SDK launcher — the shared seam every tool
// in this package uses when it must spawn a Flutter/Dart SDK executable.
//
// WHY THIS EXISTS (CI bug 2, harden-patient-intake-demo-release D2). On Windows
// the Flutter SDK launcher is not a native binary: it is the batch shim
// `flutter.bat`. A non-shell `Process.runSync('flutter', …)` asks the OS to exec
// a file named exactly `flutter`, which does not exist there, so the spawn
// throws `ProcessException: The system cannot find the file specified` before
// any version comparison can happen — the verifier then fails for the wrong
// reason and gates nothing. Two platform-specific corrections are needed: the
// `.bat` launcher NAME, and a SHELL invocation (a batch file is interpreted by
// cmd.exe, never exec'd directly).
//
// The POSIX path stays byte-identical to a bare `Process.runSync('flutter', …)`:
// same executable name, `runInShell: false`, so no shell quoting semantics
// change on Linux or macOS. (Blanket `runInShell: true` was rejected for exactly
// that reason.)
//
// TESTABILITY. [resolveSdkLauncher] takes the platform as an ARGUMENT instead of
// reading `Platform.isWindows`, so both branches are asserted from this Linux
// bench and the defect class cannot silently return. Only [currentSdkLauncher]
// consults the ambient platform.
//
// NOTE on the precedent this does not disturb: `boundary_check.dart` and
// `sync_contracts.dart` spawn `git` bare, which resolves on Windows because
// `git.exe` is a real executable. The defect class is specific to `.bat`/`.cmd`
// shims, and the SDK launchers are exactly that.
//
// Purity/guards: pure Dart using subprocess + file I/O only — the same I/O class
// as `boundary_check.dart` / `sync_contracts.dart`. No wall-clock read, no
// entropy source, no network class, so it stays green under the determinism +
// import-split guards (both of which scan `tool/`).

import 'dart:io';

/// How one SDK launcher must be spawned on one platform.
final class SdkLauncher {
  const SdkLauncher({required this.executable, required this.runInShell});

  /// The file name the OS is asked to run (`flutter` / `flutter.bat`).
  final String executable;

  /// Whether the launcher must be interpreted by a shell. True ONLY where the
  /// launcher is a batch shim rather than a native executable.
  final bool runInShell;

  @override
  String toString() => 'SdkLauncher($executable, runInShell: $runInShell)';
}

/// Resolves the SDK tool named [tool] (`flutter`, `dart`, …) to the launcher
/// that platform actually provides.
///
/// PURE: [isWindows] is injected, never read from the ambient platform, so the
/// Windows resolution is assertable from a non-Windows bench.
SdkLauncher resolveSdkLauncher(String tool, {required bool isWindows}) {
  if (tool.isEmpty) {
    throw ArgumentError.value(tool, 'tool', 'SDK tool name must not be empty');
  }
  return isWindows
      ? SdkLauncher(executable: '$tool.bat', runInShell: true)
      : SdkLauncher(executable: tool, runInShell: false);
}

/// [resolveSdkLauncher] for the platform this process is executing on. The only
/// function here that touches the ambient platform.
SdkLauncher currentSdkLauncher(String tool) =>
    resolveSdkLauncher(tool, isWindows: Platform.isWindows);

/// Spawns the SDK tool [tool] with [args] through its platform-correct launcher.
///
/// [launcher] is an injection point for tests; production callers omit it and
/// get [currentSdkLauncher].
ProcessResult runSdkTool(
  String tool,
  List<String> args, {
  String? workingDirectory,
  SdkLauncher? launcher,
}) {
  final SdkLauncher resolved = launcher ?? currentSdkLauncher(tool);
  return Process.runSync(
    resolved.executable,
    args,
    workingDirectory: workingDirectory,
    runInShell: resolved.runInShell,
  );
}
