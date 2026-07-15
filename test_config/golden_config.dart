// Golden test configuration — Linux-authoritative + bundled pinned font (T044 —
// US1 / M0; contracts/ci-gates.md gate iv; locked decision 5).
//
// LINUX-AUTHORITATIVE ONLY: authoritative pixel goldens run on the Linux CI job
// (this bench IS Linux — the goldens run for real here). Windows/web skip pixel
// goldens via the per-test `skip: !Platform.isLinux` guard; the CI matrix also
// excludes web at the `golden` tag. This bench being Linux, [goldensAreAuthoritativeHere]
// is true and the VP-01 baseline is generated + committed here.
//
// BUNDLED PINNED FONT: a licensed `Roboto-Regular.ttf` is vendored under
// `test_config/fonts/` (copied from the Flutter SDK's `material_fonts` cache —
// Apache-2.0) and loaded under the family [kGoldenFontFamily] BEFORE any test, so
// text renders IDENTICALLY forever regardless of the host's installed fonts.
// Frame-exactness is achievable because the renderer owns no clock (phase
// injected); any flake is a determinism bug to FIX, never a tolerance to widen
// (locked decision 5) — so this config keeps the DEFAULT exact golden comparator
// and never installs a tolerant one.
//
// This helper is invoked from each Flutter package's `test/flutter_test_config.dart`
// (auto-discovered by `flutter test`), which initializes the test binding and
// then calls [loadPinnedFonts]. It borrows `package:flutter` from the shared pub
// workspace (the root workspace package does not itself declare Flutter — hence
// the single-line ignore below; the font-loading API lives only in Flutter).
//
// ignore_for_file: depend_on_referenced_packages
library;

import 'dart:io' show Directory, File, Platform;
import 'dart:typed_data' show ByteData, Uint8List;

import 'package:flutter/services.dart' show FontLoader;

/// The bundled, pinned font family goldens render text in. MUST match the family
/// the app renders text under (`kAvatarLabFontFamily` in the shell).
const String kGoldenFontFamily = 'Roboto';

/// The vendored, pinned font file name under `test_config/fonts/`.
const String _pinnedFontFile = 'Roboto-Regular.ttf';

/// Whether authoritative pixel goldens run for real on THIS host (Linux only).
/// Mirrors each golden test's `skip: !Platform.isLinux` guard.
bool get goldensAreAuthoritativeHere => Platform.isLinux;

/// Load the bundled pinned font under [kGoldenFontFamily] so golden text is
/// frame-exact. Call AFTER the test binding is initialized (the caller's
/// `flutter_test_config.dart` does that). Idempotent enough for one call per test
/// executable.
Future<void> loadPinnedFonts() async {
  final FontLoader loader = FontLoader(kGoldenFontFamily)
    ..addFont(_loadPinnedFontBytes());
  await loader.load();
}

/// Read the vendored pinned font bytes, resolving `test_config/fonts/<file>`
/// across the two `flutter test` working directories: in-package
/// (CWD = `packages/app`) and app-root (CWD = `apps/avatar-client-lab`).
Future<ByteData> _loadPinnedFontBytes() async {
  const List<String> candidates = <String>[
    '../../test_config/fonts/$_pinnedFontFile', // CWD = packages/<pkg>
    'test_config/fonts/$_pinnedFontFile', // CWD = app root
    '../test_config/fonts/$_pinnedFontFile', // CWD = packages/
  ];
  for (final String path in candidates) {
    final File file = File(path);
    if (file.existsSync()) {
      final Uint8List bytes = await file.readAsBytes();
      return ByteData.view(bytes.buffer, bytes.offsetInBytes, bytes.lengthInBytes);
    }
  }
  throw StateError(
    'golden_config: bundled pinned font "$_pinnedFontFile" not found under '
    'test_config/fonts/ from CWD "${Directory.current.path}". Candidates tried: '
    '$candidates',
  );
}
