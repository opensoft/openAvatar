// The harness compile-out guard (T086 + T088 — US5 / F4; FR-031;
// contracts/ci-gates.md gate vii).
//
// The developer lab harness ships behind a separate `main_lab.dart` entrypoint
// with an `XF_LAB` compile-out, MUST be compiled out of and asserted ABSENT from
// any production build, and a harness widget mounting in a non-lab (`XF_LAB` off)
// build MUST trip an assertion (FR-031). This guard is that boundary: every
// harness surface mounts behind a [HarnessBoundary], whose `build` fails closed
// with an [AssertionError] unless the harness is compiled in. The production
// `main.dart` (T088) compiles the harness OUT (it never imports `main_lab.dart`
// or a harness widget); gate vii additionally scans that the harness is absent.
library;

import 'package:flutter/widgets.dart';

/// Whether the lab harness is compiled IN — true only when built with
/// `--dart-define=XF_LAB=true`. A plain `flutter test` / a production build never
/// sets it, so this is `false` there and the [HarnessBoundary] fails closed.
const bool kHarnessCompiledIn = bool.fromEnvironment('XF_LAB');

/// Assert the harness is allowed to run in this build. Trips an [AssertionError]
/// in a non-lab (`XF_LAB` off) build — the fail-closed FR-031 guarantee. Called
/// from every harness surface's mount path.
void assertHarnessAllowed() {
  assert(
    kHarnessCompiledIn,
    'Lab harness widgets MUST NOT mount in a non-lab build (XF_LAB off) — '
    'FR-031. Build the harness with `--dart-define=XF_LAB=true` (main_lab.dart); '
    'the production entrypoint (main.dart) compiles the harness OUT.',
  );
}

/// The boundary every harness surface mounts behind. Its `build` asserts the
/// harness is compiled in, so mounting any harness widget in a non-lab build trips
/// an assertion (FR-031). When compiled in, it renders [child] unchanged.
class HarnessBoundary extends StatelessWidget {
  const HarnessBoundary({super.key, required this.child});

  /// The harness surface guarded by this boundary.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    assertHarnessAllowed();
    return child;
  }
}
