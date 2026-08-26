// gate (v) — accessibility (T087; contracts/ci-gates.md gate v; FR-027/FR-028/
// FR-029; SC-005/SC-006).
//
// Runs the ELEVEN `accessibility_baseline` capabilities as GATING tests + the
// keyboard-only F1–F4 completion + the per-state non-color-cue presence, by
// executing the app's a11y widget suites through `flutter test`. Every a11y gating
// test asserts the IN-PROCESS Flutter semantics tree OFFLINE and deterministically
// (no live assistive technology, no network — SC-003/FR-003); the qualified AT
// target named for Windows desktop is Narrator (NVDA secondary). This runner is
// the standalone gate: it exits NON-ZERO on any capability failure and 0 only when
// every capability + keyboard-only + non-color-cue check passes.
//
// The three suites cover the whole gate-v surface:
//   * test/a11y/accessibility_baseline_test.dart — the eleven capabilities
//     (keyboard_operation, stable_focus, visible_focus,
//     screen_reader_announcements, captions, text_only_mode, reduced_motion,
//     high_contrast, non_color_cues, zoom_reflow, pseudo_locale_coverage) + the
//     per-state non-color-cue presence (the `non_color_cues` group);
//   * test/a11y/keyboard_only_test.dart — keyboard-only F1–F4 completion;
//   * test/a11y/text_only_and_locale_test.dart — the text-only peer + pseudo-locale
//     + 400% zoom-reflow.
//
// STANDALONE-RUNNABLE, NO melos wiring (deferred to T100/Polish):
//   dart run packages/app/tool/accessibility_gate.dart          # (from app root)
//   dart run tool/accessibility_gate.dart                       # (from packages/app)
//
// SELF-TEST (`--self-test`): proves the gate's fail-closed NON-ZERO exit path
// WITHOUT violating the real tree — it writes a deliberately-failing scratch
// capability test into a temp dir, runs it through the SAME `flutter test` runner,
// and exits with that (non-zero) code, then removes the scratch. Used only to
// demonstrate the gate; NEVER part of a normal gate run.
library;

import 'dart:io';

// The SHARED platform-correct SDK-launcher seam (change
// harden-patient-intake-demo-release, design D2). Imported by path rather than
// by `package:` URI because a package's `tool/` tree is not part of its
// importable `lib/` surface — and both of these files are themselves invoked by
// path (`dart run packages/app/tool/accessibility_gate.dart`), so the relative
// URI resolves against this library's own location under every documented
// working directory. ONE resolver, so the `.bat` defect class cannot be fixed in
// one spawner and left standing in another.
import '../../avc_contracts/tool/toolchain_executable.dart'
    show SdkLauncher, currentSdkLauncher;

/// The three a11y suites (relative to the package root) that comprise gate v.
const List<String> _a11ySuites = <String>[
  'test/a11y/accessibility_baseline_test.dart',
  'test/a11y/keyboard_only_test.dart',
  'test/a11y/text_only_and_locale_test.dart',
];

/// Resolve the `app` package root across the two invocation working directories:
/// `dart run` from the app root (CWD = apps/avatar-client-lab) and in-package
/// (CWD = packages/app).
Directory _resolvePackageRoot() {
  const List<String> candidates = <String>[
    '.', // CWD = packages/app
    'packages/app', // CWD = app root
  ];
  for (final String candidate in candidates) {
    if (File('$candidate/${_a11ySuites.first}').existsSync()) {
      return Directory(candidate);
    }
  }
  stderr.writeln(
    '[gate v] could not locate the app package root (test/a11y/ not found from '
    'CWD "${Directory.current.path}"). Run from the app root or packages/app.',
  );
  exit(2);
}

/// Run `flutter test <args>` in [packageRoot], streaming its output; return the
/// process exit code.
///
/// WINDOWS (CI bug 2, design D2). The launcher is resolved through the shared
/// [currentSdkLauncher] seam rather than spawned as the bare name `flutter`: on
/// Windows the SDK launcher is the batch shim `flutter.bat`, and a non-shell
/// spawn of a `.bat` throws `ProcessException: The system cannot find the file
/// specified` before a single capability is evaluated — so gate (v), which the
/// CI matrix QUALIFIES on Windows desktop, could not run there at all. On POSIX
/// the seam returns `('flutter', runInShell: false)`, i.e. byte-identical
/// behaviour to the bare spawn this replaces; the Linux and macOS paths do not
/// change. `inheritStdio` is preserved, so the suite's output still streams
/// straight through and the gate still exits on the child's real code.
///
/// OFFLINE (`--no-pub`). A bare `flutter test` runs an implicit `pub get` first,
/// which queries pub.dev for its "newer versions available" advisory even when
/// the workspace is already resolved — a network call inside the gate phase,
/// which the offline law forbids. The workspace is resolved once during
/// provisioning (`flutter pub get --enforce-lockfile`), so the gate suppresses
/// the implicit resolve rather than depending on it.
Future<int> _runFlutterTest(
  Directory packageRoot,
  List<String> testTargets,
) async {
  final SdkLauncher launcher = currentSdkLauncher('flutter');
  final Process proc = await Process.start(
    launcher.executable,
    <String>['test', '--no-pub', ...testTargets],
    workingDirectory: packageRoot.path,
    mode: ProcessStartMode.inheritStdio,
    runInShell: launcher.runInShell,
  );
  return proc.exitCode;
}

Future<void> main(List<String> args) async {
  final Directory packageRoot = _resolvePackageRoot();

  if (args.contains('--self-test')) {
    await _selfTest(packageRoot);
    return; // _selfTest exits with the demonstrated non-zero code.
  }

  stderr.writeln('[gate v] running the eleven accessibility_baseline '
      'capabilities + keyboard-only F1–F4 + per-state non-color cues …');
  final int code = await _runFlutterTest(packageRoot, _a11ySuites);
  if (code != 0) {
    stderr.writeln('[gate v] FAIL — an accessibility capability did not pass '
        '(exit $code). A11y is a GATING obligation (SC-005/SC-006).');
    exit(code);
  }
  stdout.writeln('[gate v] PASS — all eleven capabilities + keyboard-only + '
      'per-state non-color cues green (offline, in-process semantics tree).');
  exit(0);
}

/// Prove the gate's fail-closed non-zero exit path without violating the real
/// tree: write a deliberately-failing scratch capability test, run it through the
/// SAME runner, and exit with that (non-zero) code. The scratch is ALWAYS removed
/// BEFORE exiting — `exit()` bypasses `finally`, so cleanup is explicit here (the
/// real tree is never left with a residual scratch file).
Future<void> _selfTest(Directory packageRoot) async {
  final Directory scratchDir =
      Directory('${packageRoot.path}/test/_gate_v_selftest');
  final File scratch = File('${scratchDir.path}/injected_violation_test.dart');

  void cleanup() {
    if (scratchDir.existsSync()) {
      scratchDir.deleteSync(recursive: true);
    }
  }

  int code;
  try {
    scratchDir.createSync(recursive: true);
    scratch.writeAsStringSync('''
// EPHEMERAL gate-v self-test scratch — a deliberately-failing capability check
// proving the gate surfaces a violation as a NON-ZERO exit. Auto-generated and
// auto-deleted by accessibility_gate.dart --self-test; never committed.
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('injected capability violation (self-test)', () {
    expect(true, isFalse, reason: 'deliberate gate-v self-test failure');
  });
}
''');
    stderr.writeln('[gate v --self-test] running an INJECTED failing capability '
        'through the runner (expect a non-zero exit) …');
    code = await _runFlutterTest(
      packageRoot,
      <String>['test/_gate_v_selftest/injected_violation_test.dart'],
    );
  } finally {
    cleanup();
  }

  // Cleanup has run; `exit()` below is safe to bypass any further finally.
  if (code == 0) {
    stderr.writeln('[gate v --self-test] UNEXPECTED: the runner returned 0 on '
        'an injected failure — the gate would NOT fail closed.');
    exit(1);
  }
  stderr.writeln('[gate v --self-test] OK — the gate exits NON-ZERO on a '
      'capability violation (demonstrated exit $code). The real tree is '
      'untouched.');
  exit(code);
}
