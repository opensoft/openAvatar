// Harness-absent-in-production assertion (T082 — US5 / F4; FR-031;
// contracts/ci-gates.md gate vii).
//
// Settled law (exact): the developer lab harness MUST ship behind a separate
// `main_lab.dart` entrypoint with an `XF_LAB` compile-out, MUST be compiled out
// of and asserted ABSENT from any production build, and a harness widget mounting
// in a non-lab (`XF_LAB` off) build MUST trip an assertion (FR-031). T088 authors
// the production `main.dart` with the harness compiled OUT and the mount-time
// assertion; T086 owns the harness surface under `packages/app/lib/harness/`.
//
// TDD posture (LAW — authored RED-first). This suite is COMPILE-red: the harness
// guard it imports — `package:app/harness/harness_guard.dart`, exposing
// `HarnessBoundary`, `assertHarnessAllowed()`, and `kHarnessCompiledIn` — is not
// built yet (T086/T088), so the suite does not compile. When those land it
// compiles and the guard's `assert(kHarnessCompiledIn)` trips in this non-lab
// test build (no `--dart-define=XF_LAB`), turning the suite green.
//
// A plain `flutter test` run does NOT set `--dart-define=XF_LAB=true`, so
// `bool.fromEnvironment('XF_LAB')` is false: mounting a harness widget MUST trip
// the assertion. The tests self-guard with `skip: kHarnessCompiledIn` so a lab
// build (where the harness is legitimately compiled in) does not run the negative
// assertion.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

// INTENDED (T086/T088) — does not exist yet: the compile-red anchor.
import 'package:app/harness/harness_guard.dart';

void main() {
  testWidgets(
    'a harness widget mounting in a non-lab (XF_LAB off) build trips an '
    'assertion (FR-031)',
    (WidgetTester tester) async {
      await tester.pumpWidget(const HarnessBoundary(child: SizedBox()));
      expect(
        tester.takeException(),
        isA<AssertionError>(),
        reason: 'FR-031: harness widgets MUST NOT mount when XF_LAB is off — '
            'mounting one MUST trip an assertion',
      );
    },
    skip: kHarnessCompiledIn,
  );

  test(
    'assertHarnessAllowed() throws in a non-lab build',
    () {
      expect(assertHarnessAllowed, throwsA(isA<AssertionError>()));
    },
    skip: kHarnessCompiledIn,
  );
}
