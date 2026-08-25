// Debug-assert parity tests (T028 — US3; design decision 3).
//
// Design decision 3: an INVALID bundle fails LOUD in development — the
// production bootstrap path assert-THROWS the typed load error in debug/lab
// builds — while production still fails CLOSED by rendering the static
// [ProfileBootErrorScreen]. Both behaviors are asserted here against THE SAME
// resolved input:
//
//   * the asserting arm calls the EXACT gate production `main()` runs at the
//     point its inline assert used to sit (`debugAssertNoBootError`, called
//     after resolution, before any mount branch) — calling `main()` itself is
//     not possible under a test binding (it unconditionally `runApp`s), so
//     parity is pinned at the seam main() delegates to;
//   * the non-asserting arm pumps the SAME typed error through the fail-closed
//     branch's wrapper (MaterialApp → Scaffold → [ProfileBootErrorScreen]).
//
// `flutter test` compiles with assertions ENABLED (kDebugMode true), which is
// exactly the debug-flavored posture this suite must exercise; the
// asserting-arm test self-guards with `skip: !kDebugMode` in the
// harness_absent_test.dart convention so a hypothetical release-mode run does
// not false-fail on a compiled-out assert.

// VM-ONLY (change harden-patient-intake-demo-release, design D5): this library
// imports `boot_test_support.dart`, which imports `dart:io`, which does not
// exist on the browser platforms. `@TestOn('vm')` is evaluated BEFORE a suite
// is compiled — unlike a tag filter such as `-x golden`, which is applied only
// AFTER — so the web leg SKIPS this library instead of failing to compile it.
// Inert on the Linux and Windows VM legs, which run it exactly as they did
// before.
@TestOn('vm')
library;

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:avc_contracts/avc_contracts.dart'
    show ProfileMissingFieldError;

import 'package:app/avatar_profile.dart'
    show
        ProfileBootErrorScreen,
        kProfileBootErrorDetailKey,
        kProfileBootErrorHeadlineKey;

import 'package:app/main.dart';

import 'boot_test_support.dart';

/// The invalid bundle input shared by BOTH arms of the parity assertion.
Future<ProfileBootInvalid> _resolveInvalidBundle() async {
  final ProfileBootOutcome outcome = await resolveProfileBoot(
    profileBundleAsset(profileFixtureYaml('neg-missing-required-block.yaml')),
  );
  return outcome as ProfileBootInvalid;
}

void main() {
  test(
    'debug builds: loading an INVALID bundle through the production '
    'bootstrap path trips the TYPED assert-throw (design decision 3)',
    () async {
      final ProfileBootInvalid invalid = await _resolveInvalidBundle();
      expect(invalid.error, isA<ProfileMissingFieldError>());

      // The gate main() invokes throws the typed error ITSELF (not a generic
      // AssertionError) so developers see the exact taxonomy class fail loud.
      expect(
        () => debugAssertNoBootError(invalid),
        throwsA(same(invalid.error)),
        reason: 'design decision 3: an invalid bundle fails loud in debug',
      );
    },
    skip: !kDebugMode,
  );

  testWidgets(
    'the SAME input renders the static boot screen in the non-asserting '
    '(release-parity) path (design decision 3)',
    (WidgetTester tester) async {
      final ProfileBootInvalid invalid = await _resolveInvalidBundle();

      // The release branch main() mounts for an INVALID outcome.
      await tester.pumpWidget(MaterialApp(
        title: 'Avatar Client',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(useMaterial3: false),
        home: Scaffold(body: ProfileBootErrorScreen(error: invalid.error)),
      ));
      await tester.pump();

      // Same failure surface as T024 pins down: headline + FULL typed detail,
      // no interaction needed.
      expect(find.byKey(kProfileBootErrorHeadlineKey), findsOneWidget);
      final Text detail =
          tester.widget<Text>(find.byKey(kProfileBootErrorDetailKey));
      expect(detail.data, '${invalid.error.runtimeType}: ${invalid.error.message}');
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'parity completeness: the debug gate stays SILENT for healthy outcomes '
    '(naked and loaded)',
    () async {
      expect(() => debugAssertNoBootError(const ProfileBootNaked()),
          returnsNormally);

      final ProfileBootOutcome loaded = await resolveProfileBoot(
        profileBundleAsset(profileFixtureYaml('happy/profile.yaml')),
      );
      expect(loaded, isA<ProfileBootLoaded>());
      expect(() => debugAssertNoBootError(loaded), returnsNormally);
    },
  );
}
