// Shared support for the fail-closed boot conformance suites (T022/T024/T025/
// T028 — US2/US3; FR-002/FR-003; clarify R1; design decision 3):
//
//   * boot_hygiene_test.dart          — ABSENT bundle ⇒ warning-free naked mode
//   * boot_screen_test.dart           — fail-closed screen conformance per class
//   * boot_negative_distinctness_test.dart — each negative fixture ⇒ its typed class
//   * debug_assert_parity_test.dart   — debug assert-throw vs boot-screen parity
//
// This file is test infrastructure ONLY (no `_test.dart` suffix): it carries no
// tests itself, just the scripted [AssetBundle] stubs that drive the extracted
// production boot seam (`resolveProfileBoot`) and the dual-root fixture reader.
//
// It imports `dart:io` (the dual-root fixture reader), so every SUITE that imports
// it is VM-only and carries its OWN library-level `@TestOn('vm')`:
// boot_hygiene_test.dart, boot_negative_distinctness_test.dart and
// debug_assert_parity_test.dart (change harden-patient-intake-demo-release, design
// D5). No selector is placed HERE, deliberately: the test runner reads `@TestOn`
// only from the suite files it loads, so an annotation on this support library
// would be inert and would only invite the belief that it protects the web leg.
library;

import 'dart:io';

import 'package:flutter/foundation.dart'
    show DebugPrintCallback, FlutterError, FlutterErrorDetails, debugPrint;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart' show fail;

/// Read one file of the TEST-LOCAL profile fixture bundle under
/// `packages/avc_contracts/test/fixtures/profiles/` (T008). Mirrors the T009
/// suite's dual invocation-root resolution (`profile_bundle_loader_test.dart`
/// `_bundleYaml`): in-package `flutter test` runs with CWD = packages/app,
/// repo-root/melos runs with CWD = the repository root.
String profileFixtureYaml(String relPath) {
  final List<String> candidates = <String>[
    // CWD = packages/app (in-package `flutter test`): contracts is a SIBLING.
    '../avc_contracts/test/fixtures/profiles/$relPath',
    // CWD = repository root (repo-root/melos runs).
    'packages/avc_contracts/test/fixtures/profiles/$relPath',
  ];
  for (final String candidate in candidates) {
    if (FileSystemEntity.typeSync(candidate) != FileSystemEntityType.notFound) {
      return File(candidate).readAsStringSync();
    }
  }
  fail('profile fixture "$relPath" not found; tried:\n'
      '  ${candidates.join('\n  ')}');
}

/// An [AssetBundle] whose string loads are SCRIPTED: keys present in [strings]
/// resolve to their bytes verbatim (exactly what `rootBundle.loadString`
/// returns for a bundled asset); every other key fails with rootBundle's
/// canonical not-found failure — `FlutterError('Unable to load asset: "<key>"')`
/// — the ONLY signal the production boot seam maps to ABSENT (FR-002 vs
/// FR-003). Pass [failureOverride] to simulate a PRESENT-but-unreadable asset
/// (any OTHER FlutterError stays INVALID).
///
/// Extends [CachingAssetBundle] so the inherited structured-load helpers route
/// through THIS class's overridden string loads; only the two members the boot
/// seam actually exercises need overriding.
class ScriptedProfileBundle extends CachingAssetBundle {
  ScriptedProfileBundle(this.strings, {this.failureOverride});

  /// Asset-key → document-bytes map, keyed by FULL asset paths as the boot
  /// seam addresses them (`assets/profile/profile.yaml`,
  /// `assets/profile/happy/persona-catalog.yaml`, …).
  final Map<String, String> strings;

  /// When non-null, replaces the canonical not-found failure for MISSING keys
  /// (used only to prove the not-found-only ABSENT detection).
  final FlutterError Function(String key)? failureOverride;

  FlutterError _missingFailure(String key) =>
      failureOverride?.call(key) ??
      FlutterError('Unable to load asset: "$key"');

  @override
  Future<String> loadString(String key, {bool cache = true}) async {
    final String? bytes = strings[key];
    if (bytes == null) {
      throw _missingFailure(key);
    }
    return bytes;
  }

  @override
  Future<ByteData> load(String key) async => throw _missingFailure(key);
}

/// The ABSENT-bundle condition (FR-002): NO `assets/profile/` directory exists
/// in the neutral client's application package, so every probe misses.
ScriptedProfileBundle absentProfileBundle() =>
    ScriptedProfileBundle(const <String, String>{});

/// The conventional application-package layout of a SHIPPED profile bundle:
/// the profile document at its conventional location plus the catalog its
/// `persona_reference.catalog_locator` names (bundle-relative), served exactly
/// where the boot seam reads them.
///
/// The shipped catalog is the fixtures bundle's single
/// `happy/persona-catalog.yaml`; fixtures whose DEFECT is a dangling locator
/// name a DIFFERENT path (`missing/persona-catalog.yaml`), which this map
/// deliberately does not carry — so one universal layout serves every negative
/// fixture without masking its defect.
ScriptedProfileBundle profileBundleAsset(String profileYaml) =>
    ScriptedProfileBundle(<String, String>{
      'assets/profile/profile.yaml': profileYaml,
      'assets/profile/happy/persona-catalog.yaml':
          profileFixtureYaml('happy/persona-catalog.yaml'),
    });

/// Every diagnostic line captured while the wrapped body ran — both channels
/// production startup output flows through: framework error reports
/// ([FlutterError.onError] would otherwise dump to console via [debugPrint])
/// and direct console prints. Returns `(result, capturedLines)`.
///
/// The capture is scoped strictly around the wrapped body and ALWAYS restores
/// the previous handlers. An uncaught error escaping [body] surfaces through
/// the awaited future itself and fails the test — which is exactly right,
/// because an unhandled startup emission IS a diagnostic leak under test.
Future<(T, List<String>)> captureStartupDiagnostics<T>(
  Future<T> Function() body,
) async {
  final List<String> lines = <String>[];
  // Structural function type (not the version-sensitive typedef names): both
  // the saved and the replacing handler have exactly this shape.
  void Function(FlutterErrorDetails details)? previousOnError;
  previousOnError = FlutterError.onError;
  final DebugPrintCallback previousPrint = debugPrint;
  FlutterError.onError = (FlutterErrorDetails details) {
    lines.add(details.exceptionAsString());
  };
  debugPrint = (String? message, {int? wrapWidth}) {
    if (message != null) {
      lines.add(message);
    }
  };
  try {
    return (await body(), lines);
  } finally {
    FlutterError.onError = previousOnError;
    debugPrint = previousPrint;
  }
}
