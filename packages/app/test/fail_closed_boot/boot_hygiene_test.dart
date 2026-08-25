// Boot-hygiene test (T022 — US2; FR-002 log clause; SC-002 startup-log half).
//
// Delegation note: the tasks.md home `test/naked_mode/` belongs to another
// work stream; per delegation this suite lives at
// `test/fail_closed_boot/boot_hygiene_test.dart` with the SAME coverage.
//
// WHAT IS UNDER TEST: the production boot decision seam
// (`resolveProfileBoot`, extracted verbatim from main()'s inline probe so
// suites can drive it with injected bundles — same not-found-only ABSENT
// detection, same catalog resolution, same capability table, same null
// capability tables). The ABSENT-bundle arm MUST complete with NO warnings or
// errors referencing the profile anywhere in captured startup diagnostics:
// absence is a VALID choice of the neutral defaults ("naked mode", FR-002),
// never a degraded state to apologize for in the log.
//
// Diagnostics are captured through the two channels production startup output
// flows through — framework error reports ([FlutterError.onError]) and direct
// console prints ([debugPrint]); see [captureStartupDiagnostics].

// VM-ONLY (change harden-patient-intake-demo-release, design D5): this library
// imports `boot_test_support.dart`, which imports `dart:io`, which does not
// exist on the browser platforms. `@TestOn('vm')` is evaluated BEFORE a suite
// is compiled — unlike a tag filter such as `-x golden`, which is applied only
// AFTER — so the web leg SKIPS this library instead of failing to compile it.
// Inert on the Linux and Windows VM legs, which run it exactly as they did
// before.
@TestOn('vm')
library;

import 'package:flutter/foundation.dart' show FlutterError;
import 'package:flutter_test/flutter_test.dart';

import 'package:avc_contracts/avc_contracts.dart' show ProfileParseError;

import 'package:app/main.dart';

import 'boot_test_support.dart';

/// The conventional probed location (main.dart `_kProfileAssetPath`); named
/// here so a diagnostic regression can be asserted against it by name.
const String kProbedProfileAssetPath = 'assets/profile/profile.yaml';

void main() {
  test(
    'ABSENT-bundle production path resolves NAKED emitting NO warning/error '
    'referencing the profile (FR-002 log clause)',
    () async {
      final (ProfileBootOutcome outcome, List<String> diagnostics) =
          await captureStartupDiagnostics(
        () => resolveProfileBoot(absentProfileBundle()),
      );

      // The absent bundle is a VALID launch choice: the naked outcome, exactly
      // like today's neutral client.
      expect(outcome, isA<ProfileBootNaked>(),
          reason: 'FR-002: an ABSENT bundle MUST be treated as a valid '
              'choice of the neutral defaults');

      // Warning-free: NOTHING was emitted at all — and explicitly nothing that
      // references the probed profile location (belt and braces over the empty
      // capture, so a future regression names itself).
      expect(diagnostics, isEmpty,
          reason: 'FR-002: naked-mode startup logs carry no new warnings or '
              'errors about the absent profile');
      expect(
        diagnostics.where((String line) =>
            line.toLowerCase().contains('profile') ||
            line.contains(kProbedProfileAssetPath)),
        isEmpty,
      );
    },
  );

  test(
    'only the asset NOT-FOUND failure maps to ABSENT — any other asset '
    'failure stays INVALID (present-but-unreadable ⇒ parse class)',
    () async {
      final (ProfileBootOutcome outcome, List<String> diagnostics) =
          await captureStartupDiagnostics(
        () => resolveProfileBoot(ScriptedProfileBundle(
          const <String, String>{},
          failureOverride: (String key) => FlutterError(
            'Asset corrupt while decoding "$key"',
          ),
        )),
      );

      // Not-found-only law: a PRESENT-but-unreadable asset is INVALID, not
      // naked — the parse class names the conventional file.
      expect(outcome, isA<ProfileBootInvalid>());
      final ProfileBootInvalid invalid = outcome as ProfileBootInvalid;
      final ProfileParseError parseError = invalid.error as ProfileParseError;
      expect(parseError.file, 'profile.yaml');

      // The failure was handled INSIDE the seam (typed outcome, no raw dump):
      // still zero emitted diagnostics.
      expect(diagnostics, isEmpty);
    },
  );

  test(
    'extraction anchor: a SHIPPED valid bundle still resolves LOADED through '
    'the same seam under the production capability table',
    () async {
      final (ProfileBootOutcome outcome, List<String> diagnostics) =
          await captureStartupDiagnostics(
        () => resolveProfileBoot(profileBundleAsset(profileFixtureYaml(
          'happy/profile.yaml',
        ))),
      );

      expect(outcome, isA<ProfileBootLoaded>());
      final ProfileBootLoaded loaded = outcome as ProfileBootLoaded;
      expect(loaded.config.profileId, 'medx_patient_intake_avatar_first');
      expect(loaded.config.persona?.id, 'medx.patient_guide');
      expect(diagnostics, isEmpty);
      // The debug gate must stay silent for a healthy outcome too.
      expect(() => debugAssertNoBootError(outcome), returnsNormally);
    },
  );
}
