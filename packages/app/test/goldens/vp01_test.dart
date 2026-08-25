// VP-01 golden test (T033 — US1 / M0; gate iv; contracts/ci-gates.md gate iv).
//
// The M0 golden: the minimal avatar-first shell renders `avatar_stage` +
// `conversation_rail` from the M0 normalized view-state (the offline-acceptance
// listening baseline). Pixel goldens are frame-exact and Linux-AUTHORITATIVE
// only (locked decision 5): the animation phase is injected (the renderer owns no
// clock), so any flake is a determinism bug — never a widened tolerance.
//
// Skip guard (this file): Windows host → `skip` (host is not Linux). Web is
// excluded at the CI matrix by the `golden` tag (T101) and served by the
// cross-platform golden_config seam (T044). On THIS Linux bench the golden runs
// for real — the goldens run here.
//
// TDD posture (LAW): authored RED-first. The intended `AdaptiveAvatarShell`
// (`package:app/adaptive_avatar_shell.dart` — T041) does not exist yet, and its
// M0 view-state model + selector (`NormalizedViewState` / `deriveAvatarState` —
// avc_session T034/T037) are unbuilt → these imports fail to resolve TODAY. That
// is the by-design red for "the M0 shell does not exist yet"; T037/T040/T041 (+
// the T044 golden config) make this suite green. Even once compiling, the golden
// stays red until the VP-01 baseline PNG is generated (`--update-goldens`).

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
import 'package:avc_session/derive_avatar_state.dart';
import 'package:app/adaptive_avatar_shell.dart';

/// The M0 normalized view-state (offline-acceptance listening baseline —
/// data-model §4 / the seed's declared expected projection: conversation mode,
/// `capture_authorized` media, healthy control, `intake` workflow, the two
/// session_started/media_authorized records). VP-01 renders `avatar_stage` +
/// `conversation_rail` from exactly this state.
final NormalizedViewState _m0ViewState = NormalizedViewState(
  presentationMode: PresentationMode.conversation,
  mediaState: 'capture_authorized',
  controlState: ControlState.healthy,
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

void main() {
  testWidgets(
    'VP-01 golden — avatar_stage + conversation_rail rendered from the M0 '
    'listening view-state (gate iv)',
    (WidgetTester tester) async {
      // The M0 baseline derives the listening avatar (never speaking) — the
      // avatar the golden must depict.
      expect(deriveAvatarState(_m0ViewState), AvatarPresentationState.listening);

      await tester.pumpWidget(
        MaterialApp(home: AdaptiveAvatarShell(viewState: _m0ViewState)),
      );
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(AdaptiveAvatarShell),
        matchesGoldenFile('vp01.png'),
      );
    },
    // Linux-authoritative pixel goldens ONLY (locked decision 5 / gate iv).
    skip: !Platform.isLinux,
  );
}
