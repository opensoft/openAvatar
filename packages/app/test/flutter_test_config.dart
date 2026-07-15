// Auto-discovered `flutter test` bootstrap for the `app` package (T044 — US1 /
// M0; gate iv).
//
// `flutter test` runs this file's [testExecutable] once, wrapping every test in
// the package. It initializes the test binding and loads the BUNDLED PINNED FONT
// (via the Linux-authoritative `test_config/golden_config.dart`) so golden text
// renders identically forever (locked decision 5). The golden comparator is left
// at its DEFAULT (exact) — a flake is a determinism bug to fix, never a tolerance
// to widen.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import '../../../test_config/golden_config.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await loadPinnedFonts();
  await testMain();
}
