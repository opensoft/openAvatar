// Self-test for the shared golden/test bootstrap (change
// harden-patient-intake-demo-release, design D5).
//
// It proves the ONE mechanism the relocation introduced: the pinned font travels
// INSIDE this package as a DECLARED ASSET and is loadable through `rootBundle`,
// with no `dart:io` anywhere in the bootstrap's compiled surface. If the asset
// declaration is dropped from this package's pubspec, or the file is moved or
// renamed, this suite fails HERE — instead of silently letting both Flutter
// packages' goldens render under whatever fonts the host happens to have.
//
// It is deliberately platform-agnostic at the LIBRARY level (no `@TestOn`): the
// bootstrap MUST compile and be callable on every platform the CI matrix compiles
// for. Individual assertions carry a per-test `testOn:` where the behaviour is
// genuinely platform-split — the asset itself is loadable only on the VM test
// platform, because `flutter test --platform chrome` serves no asset bundle at
// all. It asserts nothing about the product: no widget is pumped and no golden is
// compared here.
//
// It also gives `melos exec --flutter … -- flutter test` a suite to run in this
// member: `flutter test` errors in a package that has no `test/` directory, which
// is the "new workspace member perturbs melos scoping" wrinkle design D5 called
// out. Resolving it with a real self-test keeps `melos run ci` and the `melos:`
// script sources byte-identical to what they already are.
library;

import 'dart:typed_data' show ByteData;

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:golden_config/golden_config.dart';

void main() {
  setUpAll(TestWidgetsFlutterBinding.ensureInitialized);

  test('the pinned font family is the family the shell renders text under', () {
    // Mirrors `kAvatarLabFontFamily` in packages/app/lib/adaptive_avatar_shell.dart.
    // The two MUST agree or golden text renders under a fallback font.
    expect(kGoldenFontFamily, 'Roboto');
  });

  // VM-ONLY, deliberately: `flutter test --platform chrome` serves no asset
  // bundle, and a `rootBundle` load of an unserved asset there never completes
  // (it neither resolves nor throws — it just times out). The pinned font is
  // needed only where the pixel goldens run, which is the VM (Linux) leg.
  test('the pinned font asset resolves through rootBundle (no dart:io)', () async {
    ByteData? bytes;
    final List<String> tried = <String>[];
    for (final String key in kPinnedFontAssetKeys) {
      try {
        bytes = await rootBundle.load(key);
        tried.add('$key -> RESOLVED');
        break;
      } catch (error) {
        tried.add('$key -> $error');
      }
    }
    expect(
      bytes,
      isNotNull,
      reason: 'no pinned-font asset key resolved: $tried',
    );
    // A TrueType file, not an empty placeholder: the `glyf`-flavoured magic is
    // 0x00010000, so byte 1 is 0x01 and the payload is far larger than a stub.
    expect(bytes!.lengthInBytes, greaterThan(10000));
    expect(bytes.getUint32(0), 0x00010000);
  }, testOn: 'vm');

  test('loadPinnedFonts registers the family without throwing', () async {
    await expectLater(loadPinnedFonts(), completes);
  }, testOn: 'vm');

  test('loadPinnedFonts is a no-op on the browser platforms', () async {
    // It MUST return rather than await an asset load that can never complete —
    // otherwise every browser suite hangs in its `flutter_test_config.dart`
    // bootstrap, before any test timeout can apply.
    await expectLater(loadPinnedFonts(), completes);
  }, testOn: 'browser');

  test('golden authority is decided without dart:io', () {
    // `goldensAreAuthoritativeHere` is false on the browser platforms and true on
    // the VM legs; the Linux narrowing lives in each golden test's own
    // `skip: !Platform.isLinux` guard (see the library doc).
    expect(goldensAreAuthoritativeHere, isTrue);
  }, testOn: 'vm');

  test('golden authority is false on the browser platforms', () {
    expect(goldensAreAuthoritativeHere, isFalse);
  }, testOn: 'browser');
}
