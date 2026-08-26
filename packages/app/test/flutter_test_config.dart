// Auto-discovered `flutter test` bootstrap for the `app` package (T044 — US1 /
// M0; gate iv).
//
// `flutter test` runs this file's [testExecutable] once, wrapping every test in
// the package. It initializes the test binding and loads the BUNDLED PINNED FONT
// (via the shared `package:golden_config/golden_config.dart` bootstrap) so golden
// text renders identically forever (locked decision 5). The golden comparator is
// left at its DEFAULT (exact) — a flake is a determinism bug to fix, never a
// tolerance to widen.
//
// The bootstrap is reached as a PACKAGE import (change
// harden-patient-intake-demo-release, design D5). It used to be reached as
// `../../../test_config/golden_config.dart` — a relative import escaping this
// package's root, which `flutter test --platform chrome` cannot resolve (the
// browser platform roots the package at `org-dartlang-app:///`), so the whole
// package failed to compile on the web CI leg before a single test ran.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:golden_config/golden_config.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await loadPinnedFonts();
  await testMain();
}
