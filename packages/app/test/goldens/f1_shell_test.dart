// F1 shell goldens (T053 — US2 / F1; gate iv, Linux; contracts/ci-gates.md gate
// iv; contracts/shell-and-ui.md § AdaptiveAvatarShell / Presentation modes).
//
// The F1 goldens: the five-region adaptive shell + the always-on
// `AuthorityStatusStrip` rendered across the responsive COMPACT and KIOSK
// surfaces, plus a client-local presentation-MODE switch (emphasis only). Pixel
// goldens are frame-exact and Linux-AUTHORITATIVE only (locked decision 5): the
// avatar phase is injected (the renderer owns no clock) and every color/metric is
// fixed, so any flake is a determinism bug — never a widened tolerance. The
// bundled pinned font is loaded by the package's `flutter_test_config.dart`
// (T044) so text is frame-exact.
//
// Skip guard (this file): non-Linux host → `skip` (goldens are Linux-only). On
// THIS Linux bench the goldens run for real and the baselines are generated here.

@Tags(<String>['golden'])
// VM-ONLY (change harden-patient-intake-demo-release, design D5): this library
// imports `dart:io`, which does not exist on the browser platforms.
// `@TestOn('vm')` is evaluated BEFORE a suite is compiled — unlike a tag filter
// such as `-x golden`, which is applied only AFTER — so the web leg SKIPS this
// library instead of failing to compile it. Inert on the Linux and Windows VM
// legs, which run it exactly as they did before.
@TestOn('vm')
library;

import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:avc_session/session_state.dart';
import 'package:app/adaptive_avatar_shell.dart';

/// A representative F1 view-state (the offline-acceptance listening baseline,
/// data-model §4): the two session_started/media_authorized records, healthy
/// control, `capture_authorized` media, `intake` workflow, conversation
/// surface_default, revision/trace cursors. The four authoritative axes are all
/// bound so the always-on strip renders every tile.
final NormalizedViewState _f1ViewState = NormalizedViewState(
  presentationMode: PresentationMode.conversation,
  mediaState: 'capture_authorized',
  controlState: ControlState.healthy,
  sessionLifecycle: 'session_started',
  workflowProjection: 'intake',
  stateRevision: 1,
  lastEventSequence: 2,
  records: const <ViewRecord>[
    ViewRecord(
        kind: 'session_started',
        fields: <String, Object?>{'session_id': 'sess-0001'}),
    ViewRecord(
        kind: 'media_authorized',
        fields: <String, Object?>{'session_id': 'sess-0001'}),
  ],
);

const SessionPersona _persona = SessionPersona(
  id: 'neutral.guide',
  version: 1,
  displayName: 'Neutral Guide',
);

Widget _shell() => MaterialApp(
      debugShowCheckedModeBanner: false,
      home: AdaptiveAvatarShell(viewState: _f1ViewState, persona: _persona),
    );

Future<void> _sizeTo(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets(
    'F1-01 golden — five-region shell + status strip on the COMPACT surface '
    '(gate iv)',
    (WidgetTester tester) async {
      await _sizeTo(tester, const Size(390, 844));
      await tester.pumpWidget(_shell());
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(AdaptiveAvatarShell),
        matchesGoldenFile('f1_shell_compact.png'),
      );
    },
    skip: !Platform.isLinux,
  );

  testWidgets(
    'F1-02 golden — five-region shell + status strip on the KIOSK surface '
    '(gate iv)',
    (WidgetTester tester) async {
      await _sizeTo(tester, const Size(1440, 900));
      await tester.pumpWidget(_shell());
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(AdaptiveAvatarShell),
        matchesGoldenFile('f1_shell_kiosk.png'),
      );
    },
    skip: !Platform.isLinux,
  );

  testWidgets(
    'F1-03 golden — a presentation-MODE switch re-weights emphasis over the same '
    'regions (conversation → work), authoritative status preserved (gate iv)',
    (WidgetTester tester) async {
      await _sizeTo(tester, const Size(390, 844));
      await tester.pumpWidget(_shell());
      await tester.pumpAndSettle();

      // Client-local emphasis switch — never a route, never a hidden axis.
      await tester.tap(find.byKey(const ValueKey<String>('set_mode:work')));
      await tester.pumpAndSettle();

      // Sanity: the switch took effect (the work surface is now active).
      expect(
        find.byKey(const ValueKey<String>('presentation_mode:work')),
        findsOneWidget,
      );

      await expectLater(
        find.byType(AdaptiveAvatarShell),
        matchesGoldenFile('f1_shell_mode_work.png'),
      );
    },
    skip: !Platform.isLinux,
  );
}
