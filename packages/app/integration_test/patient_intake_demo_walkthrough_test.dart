// The REAL-WINDOW patient-intake walkthrough (capability
// demo-walkthrough-evidence; change harden-patient-intake-demo-release § 5.1).
//
// WHY THIS IS NOT A WIDGET TEST. The limitation being closed is precisely the
// ABSENCE of a platform window and runner (docs/quickstart-validation.md
// limitations 1 and 2). This suite therefore runs on the Linux desktop DEVICE
// through `integration_test` — the checked-in GTK runner
// (`packages/app/linux/`) builds and launches the XF_LAB entrypoint as a real
// desktop application, and the walkthrough drives THAT window:
//
//   ./tool/run_linux_window_walkthrough.sh
//
// (equivalently `flutter test --device-id linux --dart-define=XF_LAB=true
// integration_test/patient_intake_demo_walkthrough_test.dart` under a virtual
// display). A widget-only run of this file would defeat its entire purpose, so
// it is deliberately kept OUT of `packages/app/test/` — `flutter test` (and
// therefore every melos aggregate) never picks it up.
//
// NEUTRALITY (§ 4). Nothing here names a domain persona, display name or domain
// title. The expected persona identity is RESOLVED FROM THE DEMO BUNDLE at run
// time, through `main_lab.dart`'s own boot seam, and the title assertions target
// the neutral harness constant [lab.kLabAppTitle]. If the bundle changed its
// persona tomorrow the walkthrough would follow it — which is the property being
// evidenced: domain identity is DATA, and it survives the whole walkthrough.
//
// CAPTURE MECHANISM (design D9). Flutter 3.44.4 implements no `integration_test`
// screenshot platform channel on Linux, so each named checkpoint is captured
// IN-PROCESS from the keyed [lab.kLabWindowCaptureBoundaryKey] `RepaintBoundary`
// that `LabApp`'s `MaterialApp.builder` mounts. The window, the runner, the
// disk-backed fixtures, the Linux device and the interactions are all real; the
// PNGs are the rendered Flutter surface and therefore exclude window-manager
// decoration and any compositor composition. The record states this plainly.

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:avc_contracts/avc_contracts.dart'
    show AvatarProfileConfig, ResolvedPersona;

import 'package:app/main.dart' show ProfileBootLoaded, ProfileBootOutcome;
import 'package:app/main_lab.dart' as lab;

/// The directory the named checkpoints are written to.
///
/// `AVATAR_WALKTHROUGH_CHECKPOINT_DIR` (exported by
/// `tool/run_linux_window_walkthrough.sh`) wins when present; the fallback is
/// the same build-output location relative to the app package, so a bare
/// `flutter test --device-id linux …` from `packages/app` lands its checkpoints
/// exactly where the script would have put them. Build output is gitignored —
/// the copies that accompany a dated record are committed BESIDE that record.
Directory _checkpointDirectory() {
  final String configured =
      Platform.environment['AVATAR_WALKTHROUGH_CHECKPOINT_DIR'] ??
          'build/window-walkthrough';
  return Directory(configured);
}

/// Capture one named checkpoint from the harness's keyed capture boundary.
///
/// In-process by necessity (design D9), and deliberately at `pixelRatio: 1` so a
/// checkpoint's pixel size IS its logical size and two runs of the same window
/// geometry are comparable.
Future<void> _capture(WidgetTester tester, String name) async {
  final RenderRepaintBoundary boundary =
      tester.renderObject<RenderRepaintBoundary>(
    find.byKey(lab.kLabWindowCaptureBoundaryKey),
  );
  final ui.Image image = await boundary.toImage();
  final ByteData? data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  if (data == null) {
    throw StateError('failed to encode walkthrough checkpoint $name');
  }
  final Directory output = _checkpointDirectory();
  output.createSync(recursive: true);
  final File file = File('${output.path}/$name.png');
  file.writeAsBytesSync(data.buffer.asUint8List(), flush: true);
  stdout.writeln('walkthrough checkpoint: ${file.path}');
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('walks the disk-backed patient intake demo in a Linux window',
      (WidgetTester tester) async {
    // The EXPECTED identity, resolved from the demo bundle through the harness's
    // own boot seam — never written down in this repository's source.
    final ProfileBootOutcome boot = await lab.resolveLabDemoProfileBoot();
    expect(
      boot,
      isA<ProfileBootLoaded>(),
      reason: 'the lab-only demo profile bundle must resolve from the running '
          'working directory (or from beside a packaged lab binary)',
    );
    final AvatarProfileConfig config = (boot as ProfileBootLoaded).config;
    final ResolvedPersona persona = config.persona!;
    final Key personaKey = ValueKey<String>('persona:${persona.id}');

    // Launch the harness exactly as the packaged lab binary does.
    lab.main();
    await tester.pumpAndSettle(const Duration(milliseconds: 100));

    // ---- The neutral harness title, and the BUNDLE-resolved persona ---------
    expect(
      find.text(lab.kLabAppTitle),
      findsOneWidget,
      reason: 'the harness window keeps its NEUTRAL title (§ 4.3)',
    );
    expect(
      find.byKey(personaKey),
      findsOneWidget,
      reason: 'the persona surface is keyed from the bundle-resolved id',
    );
    expect(
      find.text('Persona: ${persona.displayName}'),
      findsOneWidget,
      reason: 'the display name is bundle DATA, rendered verbatim',
    );

    // ---- The curated intake track, in its fixed presenter order -------------
    final List<String> intakeOrder = <String>[
      for (final (String _, String label) in lab.kIntakeDemoTrack) label,
    ];
    expect(intakeOrder.length, 5);
    for (final String label in intakeOrder) {
      expect(find.text(label), findsOneWidget);
    }
    for (int i = 0; i < intakeOrder.length - 1; i++) {
      expect(
        tester.getTopLeft(find.text(intakeOrder[i])).dy,
        lessThan(tester.getTopLeft(find.text(intakeOrder[i + 1])).dy),
        reason: 'seed "${intakeOrder[i]}" must precede "${intakeOrder[i + 1]}"',
      );
    }

    // The first curated seed is SELECTED at launch…
    final RadioGroup<int> track =
        tester.widget<RadioGroup<int>>(find.byType(RadioGroup<int>));
    final RadioListTile<int> firstSeed = tester.widget<RadioListTile<int>>(
      find.widgetWithText(RadioListTile<int>, intakeOrder.first),
    );
    expect(track.groupValue, firstSeed.value);

    // …with a NON-ZERO frame total (an empty track would read `Step 0 / 0`).
    final Finder initialStep = find.byWidgetPredicate(
      (Widget widget) =>
          widget is Text &&
          RegExp(r'^Step 0 / [1-9][0-9]*$').hasMatch(widget.data ?? ''),
    );
    expect(initialStep, findsOneWidget);
    await _capture(tester, '01-intake-track-ready');

    // ---- The happy path reaches its completed outcome ----------------------
    final Finder stepAll = find.widgetWithText(OutlinedButton, 'Step all');
    await tester.ensureVisible(stepAll);
    await tester.tap(stepAll);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey<String>('outcome_slot')), findsOneWidget);
    expect(
      find.text('avatar: blocked'),
      findsNothing,
      reason: 'the happy path never enters the fail-closed blocked state',
    );
    await _capture(tester, '02-happy-path-complete');

    // ---- Advanced seeds stay reachable ------------------------------------
    final Finder advanced =
        find.widgetWithText(SwitchListTile, 'Advanced (all seeds)');
    await tester.ensureVisible(advanced);
    await tester.tap(advanced);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('advanced-seed-dropdown')),
      findsOneWidget,
    );

    // ---- Kiosk renders at its EXACT declared size, chrome hidden -----------
    final Finder viewportSelector = find.text('Fill');
    await tester.ensureVisible(viewportSelector);
    await tester.tap(viewportSelector);
    await tester.pumpAndSettle();
    const String kioskLabel = 'Kiosk 1440×900';
    await tester.tap(find.text(kioskLabel).last);
    await tester.pumpAndSettle();

    final Finder kiosk = find.byKey(lab.labViewportKey(kioskLabel));
    expect(kiosk, findsOneWidget);
    expect(tester.getSize(kiosk), lab.kKioskViewport);
    expect(
      find.text(lab.kLabAppTitle),
      findsNothing,
      reason: 'kiosk presentation hides the harness app bar',
    );
    // Domain identity survived every emphasis and the move into kiosk.
    expect(find.byKey(personaKey), findsOneWidget);
    await _capture(tester, '03-kiosk-1440x900');
  });
}
