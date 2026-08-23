// Fail-closed boot-screen conformance tests (T024 — US3; clarify R1; FR-003;
// SC-003 rendering half).
//
// ONE static screen serves every taxonomy class (clarify R1 ruling C): a
// plain-language headline on top, the FULL typed technical detail
// (`${error.runtimeType}: ${error.message}`) visible beneath WITHOUT any
// interaction, and NO retry affordance anywhere — loading is a pure function
// of bundle bytes, so retrying reproduces the identical failure. Wording MUST
// frame a PACKAGING error and never imply an online channel nor a
// safety/permission denial (FR-003).
//
// Each test drives [ProfileBootErrorScreen] with one representative error per
// sealed taxonomy class (profile_load_error.dart) pumped through the SAME
// wrapper production main() mounts for the fail-closed branch.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:avc_contracts/avc_contracts.dart'
    show
        ProfileDanglingReferenceError,
        ProfileInvalidValueError,
        ProfileLoadError,
        ProfileMissingFieldError,
        ProfileParseError,
        ProfileUnknownValueError,
        ProfileUnresolvedPersonaError;

import 'package:app/avatar_profile.dart'
    show
        ProfileBootErrorScreen,
        kProfileBootErrorDetailKey,
        kProfileBootErrorHeadlineKey,
        kProfileBootErrorKey;

/// One representative structured error per SEALED taxonomy class — built from
/// structured fields exactly like the loader emits them (no string-matched
/// construction).
final Map<String, ProfileLoadError> _oneErrorPerClass =
    <String, ProfileLoadError>{
  'ProfileParseError': const ProfileParseError(file: 'profile.yaml'),
  'ProfileMissingFieldError': const ProfileMissingFieldError(
    path: 'presentation.surface_default',
    expectedType: 'String',
  ),
  'ProfileUnknownValueError': const ProfileUnknownValueError(
    path: 'presentation.surface_default',
    value: 'focus',
    acceptedValues: <String>['conversation', 'work', 'review'],
  ),
  'ProfileDanglingReferenceError': const ProfileDanglingReferenceError(
    locatorPath: 'missing/persona-catalog.yaml',
  ),
  'ProfileUnresolvedPersonaError': const ProfileUnresolvedPersonaError(
    personaId: 'medx.nobody',
    personaVersion: 9,
    catalogPath: 'happy/persona-catalog.yaml',
  ),
  'ProfileInvalidValueError': const ProfileInvalidValueError(
    path: 'accessibility_baseline.reduced_motion',
    neutralDefault: 'true',
  ),
};

/// Online-channel vocabulary FR-003 forbids on the failure surface (word-boundary
/// matched so e.g. "reconnect" inside unrelated prose still trips it).
final RegExp _onlineChannelVocabulary = RegExp(
  r'\b(network|server|connect|connected|connection|connectivity|upload|'
  r'download|online|internet)\b',
  caseSensitive: false,
);

/// Safety / permission-denial vocabulary FR-003 forbids on the failure surface.
final RegExp _permissionSafetyVocabulary = RegExp(
  r'\b(permission|denied|denial|forbidden|unauthorized|not allowed|security|'
  r'safety|blocked)\b',
  caseSensitive: false,
);

/// Retry-affordance LABELS: matched against whole Text data only — the static
/// explanation legitimately CONTAINS the word "restarting" ("restarting cannot
/// change this result"), which is not an affordance.
final RegExp _retryLabel = RegExp(
  r'^(retry|restart|reload|try again|re-try)$',
  caseSensitive: false,
);

/// Pump the boot-error screen through the SAME wrapper production `main()`
/// mounts for the fail-closed branch (MaterialApp → Scaffold → screen).
Future<void> _pumpBootScreen(WidgetTester tester, ProfileLoadError error) async {
  await tester.pumpWidget(MaterialApp(
    title: 'Avatar Client',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(useMaterial3: false),
    home: Scaffold(body: ProfileBootErrorScreen(error: error)),
  ));
  await tester.pump();
}

List<String> _renderedTexts(WidgetTester tester) =>
    tester
        .widgetList<Text>(find.byWidgetPredicate((Widget w) => w is Text))
        .map((Text t) => t.data ??
            (t.textSpan?.toPlainText() ??
                fail('rendered Text carries neither data nor span')))
        .toList(growable: false);

void main() {
  _oneErrorPerClass.forEach((
    String className,
    ProfileLoadError error,
  ) {
    testWidgets(
      '$className: single static screen — plain-language headline, FULL typed '
      'detail without interaction, no retry, packaging framing, no '
      'online-channel / permission vocabulary (clarify R1; FR-003)',
      (WidgetTester tester) async {
        await _pumpBootScreen(tester, error);

        // ONE static screen, keyed for decidable conformance assertions.
        expect(find.byKey(kProfileBootErrorKey), findsOneWidget,
            reason: 'clarify R1: one untiered single static screen');

        // Plain-language headline VISIBLE on top (no scroll needed for the
        // assertion target itself).
        final Text headline =
            tester.widget<Text>(find.byKey(kProfileBootErrorHeadlineKey));
        expect(headline.data, isNotNull);
        expect(headline.data, contains('cannot start'),
            reason: 'plain-language headline for whoever is present');
        expect(headline.data, contains('packaged incorrectly'),
            reason: 'FR-003: packaging-error framing in the headline');

        // The FULL typed technical detail — class name AND message — rendered
        // VERBATIM beneath, before ANY interaction.
        final Text detail =
            tester.widget<Text>(find.byKey(kProfileBootErrorDetailKey));
        expect(detail.data, '${error.runtimeType}: ${error.message}',
            reason: 'the full defect identity is shown without interaction');
        expect(detail.data, contains(className));

        // NO retry affordance anywhere: the static view mounts no interactive
        // control at all, and no Text is labeled as a retry/restart/reload
        // action (label match is WHOLE-data so explanatory sentences that
        // merely mention restarting are correctly NOT affordances).
        expect(
          find.byWidgetPredicate((Widget w) =>
              w is ButtonStyleButton ||
              w is IconButton ||
              w is InkWell ||
              w is GestureDetector),
          findsNothing,
          reason: 'FR-003: no retry affordance may exist',
        );
        expect(
          _renderedTexts(tester)
              .where((String text) => _retryLabel.hasMatch(text.trim())),
          isEmpty,
        );

        // Packaging framing present somewhere on the surface.
        expect(
          _renderedTexts(tester)
              .any((String text) => text.toLowerCase().contains('packag')),
          isTrue,
        );

        // ZERO online-channel and ZERO safety/permission vocabulary in ANY
        // rendered text (static copy + typed detail alike).
        final List<String> texts = _renderedTexts(tester);
        for (final String text in texts) {
          expect(text, isNot(matches(_onlineChannelVocabulary)),
              reason: 'FR-003: "$text" implies an online channel');
          expect(text, isNot(matches(_permissionSafetyVocabulary)),
              reason: 'FR-003: "$text" reads as a safety/permission denial');
        }

        // Nothing threw while mounting the static view.
        expect(tester.takeException(), isNull);
      },
    );
  });

  testWidgets(
    'distinctness: every taxonomy class renders ITS OWN human-readable detail '
    '(SC-003)',
    (WidgetTester tester) async {
      final Set<String> renderedDetails = <String>{};
      for (final ProfileLoadError error in _oneErrorPerClass.values) {
        await _pumpBootScreen(tester, error);
        renderedDetails.add(
          tester.widget<Text>(find.byKey(kProfileBootErrorDetailKey)).data!,
        );
      }
      expect(renderedDetails.length, _oneErrorPerClass.length,
          reason: 'SC-003: each negative class names its own distinct defect');
    },
  );
}
