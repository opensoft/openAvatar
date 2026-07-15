// Auto-discovered `flutter test` bootstrap for the `avatar_view` package (T074 —
// US4 / F3; gate iv).
//
// `flutter test` runs this file's [testExecutable] once, wrapping every test in
// the package (including the F3 avatar goldens under `test/goldens/`). It
// initializes the test binding and loads the BUNDLED PINNED FONT via the SHARED,
// Linux-authoritative `test_config/golden_config.dart` — the SAME config the
// `app` package uses (locked decision 5), so the F3 baselines are generated under
// the identical font/binding as VP-01. The golden comparator is left at its
// DEFAULT (exact): a flake is a determinism bug to fix, never a tolerance to
// widen (the avatar renderer owns no clock — the phase is injected).
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import '../../../test_config/golden_config.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await loadPinnedFonts();
  await testMain();
}
