// Persona-continuity widget tests (T011 — US1; FR-007; spec US1 scenario 1).
//
// TESTS-FIRST (LAW): this suite is authored RED before its implementation seams
// land (T014–T016). Compile-stage red against the not-yet-existing
// `package:app/avatar_profile.dart` import and the not-yet-existing shell
// parameters IS the required red state; it goes green at T020.
//
// SEAM CONTRACT (data-model §5; implementer MUST satisfy exactly):
// * NEW FILE packages/app/lib/avatar_profile.dart exposes:
//     final Provider<AvatarProfileConfig?> avatarProfileProvider = Provider<AvatarProfileConfig?>((ref) => null);
//   (default body null = naked mode; production main overrides via .overrideWithValue)
// * AdaptiveAvatarShell gains OPTIONAL NAMED params (all default null ⇒ byte-identical naked rendering):
//     SessionPersona? profilePersona,
//     List<String>? profileHandoffRoles,
//     List<StandardControl>? profileStandardControls,   // avc_contracts type
//     List<ProfilePresentationMode>? profileSupportedEmphases,
// * sessionInitialStateProvider (session_notifier.dart) composes seedMode from
//   avatarProfileProvider and declares dependencies: [avatarProfileProvider].
//
// RENDER-KEY CONTRACT pinned by this suite (per existing shell keying
// conventions, adaptive_avatar_shell.dart): the persona surface stays keyed
// `ValueKey<String>('persona:<id>')` carrying the display name as visible text
// (`'Persona: <displayName>'` today) — the SAME key/text across presentation-
// emphasis switches, so continuity is a decidable assertion (FR-007).
//
// Coverage:
//   1. a resolved catalog persona renders keyed `persona:medx.patient_guide`
//      showing the catalog display name 'Patient Guide' (US1 scenario 1);
//   2. the identity SURVIVES conversation→work→review emphasis switches — same
//      key, same display name (FR-007 continuity);
//   3. NO bundle (default null provider) ⇒ today's neutral rendering unchanged:
//      no persona key/surface present (US2 spot-guard inside this suite).
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// `hide PresentationMode`: the avc_contracts barrel also carries the AVC-12
// envelope enum of that name (envelopes/shared.dart); these tests mean
// avc_session's view-state enum ONLY (the emphasis vocabulary the shell
// renders), while avc_contracts contributes ProfilePresentationMode.
import 'package:avc_contracts/avc_contracts.dart' hide PresentationMode;
import 'package:avc_session/avc_session.dart';

import 'package:app/adaptive_avatar_shell.dart';
import 'package:app/avatar_profile.dart';

/// The resolved medx persona under test (catalog-entry shape, data-model §1).
const ResolvedPersona kMedxPatientGuide = ResolvedPersona(
  id: 'medx.patient_guide',
  version: 1,
  displayName: 'Patient Guide',
);

/// The app-layer mapping the shell seam consumes (data-model §1: avc_contracts
/// stays SessionPersona-free; the APP layer converts ResolvedPersona →
/// SessionPersona field-for-field).
SessionPersona _toSessionPersona(ResolvedPersona p) => SessionPersona(
      id: p.id,
      version: p.version,
      displayName: p.displayName,
    );

/// A minimal listening view-state (mirrors the a11y-suite helper shape).
NormalizedViewState _view() => NormalizedViewState(
      mediaState: 'listening',
      controlState: ControlState.healthy,
      presentationMode: PresentationMode.conversation,
      sessionLifecycle: 'active',
      workflowProjection: 'intake',
      stateRevision: 1,
      lastEventSequence: 2,
    );

Future<void> _pumpShellWithPersona(WidgetTester tester, SessionPersona persona) async {
  await tester.pumpWidget(
    MaterialApp(
      home: AdaptiveAvatarShell(viewState: _view(), profilePersona: persona),
    ),
  );
  await tester.pumpAndSettle();
}

final Finder _medxPersonaSurface =
    find.byKey(const ValueKey<String>('persona:medx.patient_guide'));

/// The visible text of the keyed persona surface (the key sits on the Text per
/// the existing convention; tolerate a wrapper without weakening the contract).
String _renderedTextOf(WidgetTester tester, Finder surface) {
  final Widget keyed = tester.widget(surface);
  if (keyed is Text) {
    return keyed.data ?? '';
  }
  final List<Text> inner = tester
      .widgetList<Text>(
        find.descendant(of: surface, matching: find.byType(Text)),
      )
      .toList();
  return inner.map((Text t) => t.data ?? '').join(' ');
}

void main() {
  testWidgets(
    'a resolved persona renders keyed persona:<id> with the catalog display '
    'name (FR-007; US1 scenario 1)',
    (WidgetTester tester) async {
      await _pumpShellWithPersona(tester, _toSessionPersona(kMedxPatientGuide));

      expect(
        _medxPersonaSurface,
        findsOneWidget,
        reason: 'the resolved persona surface MUST be keyed '
            '`persona:medx.patient_guide` (stable identity keying)',
      );
      expect(
        _renderedTextOf(tester, _medxPersonaSurface),
        contains('Patient Guide'),
        reason: 'the persona surface MUST show the CATALOG display name '
            '(never an invented one)',
      );
    },
  );

  testWidgets(
    'persona identity survives conversation→work→review emphasis switches '
    'unchanged — same key, same display name (FR-007)',
    (WidgetTester tester) async {
      await _pumpShellWithPersona(tester, _toSessionPersona(kMedxPatientGuide));

      final String before = _renderedTextOf(tester, _medxPersonaSurface);
      expect(before, contains('Patient Guide'));

      // conversation → work: client-local emphasis change ONLY.
      await tester.tap(find.byKey(const ValueKey<String>('set_mode:work')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('presentation_mode:work')),
        findsOneWidget,
        reason: 'sanity: the switch must actually have happened',
      );
      expect(
        _medxPersonaSurface,
        findsOneWidget,
        reason: 'the persona KEY must survive the work switch (FR-007)',
      );
      expect(
        _renderedTextOf(tester, _medxPersonaSurface),
        before,
        reason: 'the persona DISPLAY NAME must be identical after the work '
            'switch (FR-007 continuity)',
      );

      // work → review: identity still held continuous.
      await tester.tap(find.byKey(const ValueKey<String>('set_mode:review')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('presentation_mode:review')),
        findsOneWidget,
        reason: 'sanity: the switch must actually have happened',
      );
      expect(
        _medxPersonaSurface,
        findsOneWidget,
        reason: 'the persona KEY must survive the review switch (FR-007)',
      );
      expect(
        _renderedTextOf(tester, _medxPersonaSurface),
        before,
        reason: 'the persona DISPLAY NAME must be identical after the review '
            'switch (FR-007 continuity)',
      );
    },
  );

  testWidgets(
    'US2 spot-guard: NO bundle (default null provider) ⇒ today’s neutral '
    'rendering unchanged — no persona surface invented (FR-002/FR-007)',
    (WidgetTester tester) async {
      // The DEFAULT provider body is null = naked mode (no override here).
      final ProviderContainer container = ProviderContainer();
      addTearDown(container.dispose);
      expect(
        container.read(avatarProfileProvider),
        isNull,
        reason: 'the default avatarProfileProvider body MUST be null (naked '
            'mode) — production overrides it via overrideWithValue only',
      );

      await tester.pumpWidget(MaterialApp(home: AdaptiveAvatarShell(viewState: _view())));
      await tester.pumpAndSettle();

      expect(
        _medxPersonaSurface,
        findsNothing,
        reason: 'naked mode MUST NOT invent any persona identity '
            '(no persona:<id> key present)',
      );
      expect(
        find.textContaining('Persona:'),
        findsNothing,
        reason: 'naked mode renders exactly today’s neutral chrome — no '
            'persona label of any kind',
      );
    },
  );
}
