// Golden test configuration — the ONE shared, EVERY-PLATFORM-COMPILABLE golden/
// test bootstrap (T044 — US1 / M0; contracts/ci-gates.md gate iv; locked
// decision 5). Relocated from the repo-root `test_config/golden_config.dart` into
// this dev-only workspace package by change harden-patient-intake-demo-release
// (design D5) so both Flutter packages reach it as
// `package:golden_config/golden_config.dart` — a package import resolves under the
// browser platform's `org-dartlang-app:///` rooting; the old
// `../../../test_config/…` path escape did not, and broke the web leg at compile
// time before any test ran.
//
// LINUX-AUTHORITATIVE PIXEL GOLDENS: the authoritative pixel goldens execute on
// the Linux CI job (and on this Linux bench), and are the reason the pinned font
// exists. Off Linux they are excluded WITHOUT this library needing to know the
// host OS: on Windows by each golden test's own `skip: !Platform.isLinux` guard,
// and on the browser platforms by the `golden` tag exclusion PLUS the library-level
// `@TestOn('vm')` selector every VM-only test library now carries (tag filtering
// alone is evaluated only AFTER a suite compiles).
//
// BUNDLED PINNED FONT: the licensed `Roboto-Regular.ttf` (copied from the Flutter
// SDK's `material_fonts` cache — Apache-2.0) is a DECLARED ASSET of this package
// (`fonts/Roboto-Regular.ttf` in its pubspec) and is loaded under the family
// [kGoldenFontFamily] through [rootBundle] BEFORE any test, so text renders
// IDENTICALLY forever regardless of the host's installed fonts. It is deliberately
// NOT read through `dart:io` `File` any more: `dart:io` does not exist on the
// browser platforms, so an unconditional import here would break the web leg a
// second time, independently of the path escape. The BYTES and the FAMILY are
// unchanged by the move, so no golden baseline moves.
//
// ON A BROWSER PLATFORM THE FONT LOAD IS SKIPPED ENTIRELY — see
// [loadPinnedFonts]. `flutter test --platform chrome` builds and serves NO asset
// bundle (flutter_tools passes `--flutter-assets-dir` only on the VM test path;
// its web platform has no asset route at all), and a `rootBundle` load of an
// unserved asset there NEVER COMPLETES — it neither resolves nor throws. Awaiting
// it from `testExecutable` would hang every browser suite at LOAD time, before any
// test timeout can apply. Nothing is lost: no pixel golden ever runs on the web
// leg, so nothing there needs the pinned font.
//
// Frame-exactness is achievable because the renderer owns no clock (phase
// injected); any flake is a determinism bug to FIX, never a tolerance to widen
// (locked decision 5) — so this config keeps the DEFAULT exact golden comparator
// and never installs a tolerant one.
//
// This helper is invoked from each Flutter package's `test/flutter_test_config.dart`
// (auto-discovered by `flutter test`), which initializes the test binding and then
// calls [loadPinnedFonts].
library;

import 'dart:typed_data' show ByteData;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show FontLoader, rootBundle;

/// The bundled, pinned font family goldens render text in. MUST match the family
/// the app renders text under (`kAvatarLabFontFamily` in the shell).
const String kGoldenFontFamily = 'Roboto';

/// The vendored, pinned font file name under this package's `fonts/`.
const String _pinnedFontFile = 'Roboto-Regular.ttf';

/// The asset keys [loadPinnedFonts] resolves the pinned font through, in order.
///
/// The first is the package-scoped key every CONSUMER sees (`packages/<name>/…` —
/// how a dependency's declared assets are keyed in the consuming package's asset
/// manifest). The second is the same file as keyed when THIS package is itself the
/// root project under test (its own self-test), where its assets are keyed by
/// their declared path with no package prefix. Exactly one of the two resolves in
/// any given run; both name the SAME bytes.
const List<String> kPinnedFontAssetKeys = <String>[
  'packages/golden_config/fonts/$_pinnedFontFile',
  'fonts/$_pinnedFontFile',
];

/// Whether pixel goldens can be COMPARED at all on the current test platform.
///
/// Web-safe by construction (change harden-patient-intake-demo-release, design
/// D5): it reads `kIsWeb` from `package:flutter/foundation`, never `Platform` from
/// `dart:io`, so this library compiles under `flutter test --platform chrome`. It
/// is false on the browser platforms, which never compare a pixel baseline.
///
/// It deliberately does NOT try to re-derive "the host OS is Linux" from
/// `defaultTargetPlatform`, which CANNOT express that inside a Flutter test:
/// `foundation/_platform_io.dart` masks the value to `TargetPlatform.android`
/// whenever `FLUTTER_TEST` is set (so it is android on the Linux AND the Windows
/// VM legs), while the web implementation derives it from the browser's user agent
/// (so a Chrome-on-Linux leg reports linux). A `== TargetPlatform.linux` check
/// would therefore be exactly inverted with respect to where the authoritative
/// goldens really run.
///
/// The AUTHORITY OF RECORD for "the goldens execute for real here" is unchanged
/// and stays where it always was: each golden test's own `skip: !Platform.isLinux`
/// guard, which is legal because every golden library is VM-only (`@TestOn('vm')`)
/// and so may import `dart:io`.
bool get goldensAreAuthoritativeHere => !kIsWeb;

/// Load the bundled pinned font under [kGoldenFontFamily] so golden text is
/// frame-exact. Call AFTER the test binding is initialized (the caller's
/// `flutter_test_config.dart` does that). Idempotent enough for one call per test
/// executable.
///
/// NO-OP ON A BROWSER PLATFORM, and the no-op is load-bearing rather than
/// cosmetic. `flutter test --platform chrome` serves no asset bundle, and a
/// `rootBundle` load of an unserved asset on that platform NEVER COMPLETES: it
/// neither resolves nor throws (proven on this bench — the two asset-dependent
/// assertions in this package's own self-test die by 30-second test timeout, and
/// awaiting the same load from `testExecutable`, which no timeout covers, hung
/// both Flutter packages' browser suites indefinitely at LOAD time). Returning
/// early keeps the browser leg honest and fast, and costs nothing: the pinned font
/// exists for the frame-exact PIXEL goldens, and those run on Linux only — the web
/// leg excludes them by tag AND by the `@TestOn('vm')` selector on every golden
/// library.
Future<void> loadPinnedFonts() async {
  if (kIsWeb) {
    return;
  }
  final FontLoader loader = FontLoader(kGoldenFontFamily)
    ..addFont(_loadPinnedFontBytes());
  await loader.load();
}

/// Read the pinned font bytes from the asset bundle, trying each of
/// [kPinnedFontAssetKeys] in order.
///
/// Fail-closed: if no key resolves, this THROWS with every key it tried rather
/// than silently letting the host's own fonts render the goldens.
Future<ByteData> _loadPinnedFontBytes() async {
  final List<String> failures = <String>[];
  for (final String key in kPinnedFontAssetKeys) {
    try {
      return await rootBundle.load(key);
    } catch (error) {
      failures.add('$key -> $error');
    }
  }
  throw StateError(
    'golden_config: bundled pinned font "$_pinnedFontFile" is not loadable from '
    'the asset bundle. Is it still declared under `flutter: assets:` in '
    'packages/golden_config/pubspec.yaml, and does the consuming package declare '
    'a dev dependency on golden_config? Keys tried: $failures',
  );
}
