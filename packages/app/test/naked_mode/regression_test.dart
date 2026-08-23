// Naked-mode regression widget tests (T021 — US2; FR-002 + the FR-006/007/008/
// FR-009 null branches; spec US2 scenario 1).
//
// ZERO-REGRESSION POSTURE (unlike the US1 trio these tests are NOT red-first):
// every assertion here PINS TODAY'S behavior. The profile seams already landed
// in US1-B (`avatarProfileProvider` default-null, the shell's five optional
// parameters, the composed initial state); this suite proves their NULL
// branches render byte-equivalent neutral chrome. Any failure is therefore a
// REAL regression finding against the landed seams — never papered over here.
//
// NAKED MODE UNDER TEST (data-model §5): NO provider override and NO bundle —
//   * `avatarProfileProvider` default body returns null (FR-002);
//   * `sessionInitialStateProvider` composes EXACTLY today's value
//     (`m0InitialSessionState()` — conversation start, intake projection);
//   * `AdaptiveAvatarShell` receives none of the five profile parameters,
//     so every profile-derived region falls back to today's chrome.
//
// Coverage (one decidable assertion cluster per contract branch):
//   1. boot completes with the neutral defaults: conversation starting
//      emphasis, byte-equivalent-to-M0 initial state (FR-006 null);
//   2. the mode-chip row offers the FULL neutral set, exactly
//      [conversation, work, review] — nothing more (FR-006 null allowlist);
//   3. the handoff/settings region renders exactly today's fixed panel — no
//      declared-role rows (FR-008 null);
//   4. today's action-bar rendering — no `profile_control:<id>` keyed widget
//      anywhere (FR-009 null);
//   5. NO persona surface present — no `persona:<id>` key, no invented
//      identity (FR-007 null);
//   6. the four production a11y toggles START at today's all-off defaults and
//      REMAIN user-operable (sovereignty round-trip, FR-012 posture).
//
// SC-002's pixel-level half of the same contract is proven separately by the
// tagged golden suite (T023) — this suite pins the structural/behavioral half.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:avc_session/avc_session.dart';

import 'package:app/adaptive_avatar_shell.dart';
import 'package:app/avatar_profile.dart';
import 'package:app/session_notifier.dart';

/// A finder matching ANY widget keyed with a `ValueKey<String>` whose value
/// starts with [prefix] — the sweep used to prove whole key families are
/// ABSENT in naked mode (`persona:*`, `profile_control:*`, `handoff_role:*`)
/// or counted EXACTLY (`set_mode:*`).
Finder _anyKeyed(String prefix) => find.byWidgetPredicate(
      (Widget w) {
        final Key? k = w.key;
        return k is ValueKey<String> && k.value.startsWith(prefix);
      },
      description: 'any widget keyed "$prefix*"',
    );

/// Read the NAKED BOOT composition through the real provider seam (locked
/// decision 2): a container with NO overrides — the default
/// [avatarProfileProvider] body (null) flows into
/// [sessionInitialStateProvider], which must yield exactly today's value.
SessionState _nakedInitialFromSeam() {
  final ProviderContainer container = ProviderContainer();
  addTearDown(container.dispose);
  expect(
    container.read(avatarProfileProvider),
    isNull,
    reason: 'the default avatarProfileProvider body MUST be null (naked mode) '
        '— production overrides it via overrideWithValue only',
  );
  return container.read(sessionInitialStateProvider);
}

/// Pump the shell exactly as the naked boot would mount it: the view-state is
/// the REAL composition from [sessionInitialStateProvider] under a
/// no-override container (never an ad-hoc parallel construction), passed
/// straight into the shell with NONE of the five profile parameters — the
/// ProviderScope-less direct-pumping convention of the US1 suites.
Future<void> _pumpNakedShell(WidgetTester tester) async {
  await tester.pumpWidget(
    MaterialApp(home: AdaptiveAvatarShell(viewState: _nakedInitialFromSeam().viewState)),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'boot completes with the neutral defaults: the composed initial state is '
    'EXACTLY today\'s value — conversation start, intake projection, '
    'byte-equivalent to m0InitialSessionState (FR-002; FR-006 null)',
    (WidgetTester tester) async {
      final SessionState initial = _nakedInitialFromSeam();

      expect(
        initial.viewState.presentationMode,
        PresentationMode.conversation,
        reason: 'with no bundle the starting emphasis MUST remain exactly '
            'today\'s default (conversation)',
      );
      expect(
        initial.viewState.workflowProjection,
        'intake',
        reason: 'the authoritative intake projection MUST survive unchanged '
            '(the naked composition is exactly m0InitialSessionState)',
      );
      expect(
        initial,
        m0InitialSessionState(),
        reason: 'the naked composition MUST be byte-equivalent to '
            'm0InitialSessionState() — the absent bundle changes NOTHING '
            'about the initial authority context',
      );

      // And the first rendered frame carries that emphasis.
      await _pumpNakedShell(tester);
      expect(
        find.byKey(const ValueKey<String>('presentation_mode:conversation')),
        findsOneWidget,
        reason: 'the FIRST screen must render in today\'s neutral starting '
            'emphasis (conversation)',
      );
    },
  );

  testWidgets(
    'the mode-chip row offers the FULL neutral set — exactly '
    '[conversation, work, review], nothing more (FR-006 null branch)',
    (WidgetTester tester) async {
      await _pumpNakedShell(tester);

      for (final String mode in const <String>[
        'conversation',
        'work',
        'review',
      ]) {
        expect(
          find.byKey(ValueKey<String>('set_mode:$mode')),
          findsOneWidget,
          reason: 'naked mode keeps today\'s FULL neutral emphasis set — '
              '"$mode" must be offered',
        );
      }
      expect(
        _anyKeyed('set_mode:'),
        findsExactly(3),
        reason: 'the offer set must be EXACTLY the neutral trio — no '
            'invented or filtered emphasis may appear without a bundle',
      );
    },
  );

  testWidgets(
    'the handoff/settings region renders EXACTLY today\'s fixed panel — no '
    'declared-role rows (FR-008 null branch)',
    (WidgetTester tester) async {
      await _pumpNakedShell(tester);

      final Finder region =
          find.byKey(const ValueKey<String>('handoff_settings'));
      expect(region, findsOneWidget);
      expect(
        find.descendant(of: region, matching: find.text('Handoff / Settings')),
        findsOneWidget,
        reason: 'today\'s fixed panel title must render verbatim',
      );
      expect(
        find.descendant(of: region, matching: find.text('Settings')),
        findsOneWidget,
        reason: 'today\'s fixed panel body ("Settings", handoff not in '
            'progress) must render verbatim',
      );
      expect(
        find.text('Offered handoff roles'),
        findsNothing,
        reason: 'the declared-roles panel header must NOT appear without a '
            'bundle (today\'s fixed panel has no role rows at all)',
      );
      expect(
        _anyKeyed('handoff_role:'),
        findsNothing,
        reason: 'naked mode renders ZERO declared-role rows — no '
            '`handoff_role:<role>` keyed widget anywhere',
      );
    },
  );

  testWidgets(
    'the action bar renders EXACTLY today\'s fixed bar — no '
    '`profile_control:<id>` keyed widget anywhere (FR-009 null branch)',
    (WidgetTester tester) async {
      await _pumpNakedShell(tester);

      final Finder region = find.byKey(const ValueKey<String>('action_bar'));
      expect(region, findsOneWidget);
      expect(
        find.descendant(of: region, matching: find.text('Actions')),
        findsOneWidget,
        reason: 'today\'s action-bar title must render verbatim',
      );
      expect(
        find.descendant(of: region, matching: find.text('No pending actions')),
        findsOneWidget,
        reason: 'today\'s governed-action status must render verbatim (a '
            'non-intake view-state shows no outcome slot / ledger either)',
      );
      expect(
        find.text('Declared controls'),
        findsNothing,
        reason: 'the DECLARED-controls row must NOT appear without a bundle',
      );
      expect(
        _anyKeyed('profile_control:'),
        findsNothing,
        reason: 'naked mode mounts NO profile-derived control — no '
            '`profile_control:<id>` keyed widget anywhere',
      );
      expect(
        find.byKey(const ValueKey<String>('profile_controls')),
        findsNothing,
        reason: 'the declared-controls scope container must NOT mount in '
            'naked mode',
      );
    },
  );

  testWidgets(
    'NO persona identity is invented — no `persona:<id>` keyed surface and no '
    'persona label anywhere (FR-007 null branch)',
    (WidgetTester tester) async {
      await _pumpNakedShell(tester);

      expect(
        _anyKeyed('persona:'),
        findsNothing,
        reason: 'absent a resolved catalog entry the client MUST NOT invent '
            'any persona identity — no `persona:<id>` key present',
      );
      expect(
        find.textContaining('Persona:'),
        findsNothing,
        reason: 'naked mode renders exactly today\'s neutral chrome — no '
            'persona label of any kind',
      );
    },
  );

  testWidgets(
    'the four production a11y toggles START at today\'s all-off defaults and '
    'REMAIN user-operable (FR-012 sovereignty posture over the null seeds)',
    (WidgetTester tester) async {
      await _pumpNakedShell(tester);

      // Today's start: every toggle present, every `[ ]` OFF cue exact (no
      // seed moved any flag — there is no bundle to seed from).
      const Map<String, String> kLabels = <String, String>{
        'text_only': 'Text-only',
        'reduced_motion': 'Reduced motion',
        'high_contrast': 'High contrast',
        'pseudo_locale': 'Pseudo-locale',
      };
      for (final MapEntry<String, String> e in kLabels.entries) {
        expect(
          find.byKey(ValueKey<String>('a11y_toggle:${e.key}')),
          findsOneWidget,
          reason: 'the production "${e.key}" toggle must be surfaced exactly '
              'as today',
        );
        expect(
          find.text('[ ] ${e.value}'),
          findsOneWidget,
          reason: '"${e.key}" must START off (the non-color "[ ]" cue) — '
              'today\'s all-off default, no seeds applied',
        );
      }

      // USER SOVEREIGNTY: the user can still operate each freely — on…
      await tester.tap(find.byKey(const ValueKey<String>('a11y_toggle:text_only')));
      await tester.pumpAndSettle();
      expect(
        find.text('[x] Text-only'),
        findsOneWidget,
        reason: 'tapping the text-only toggle must turn it ON ("[x]" cue)',
      );
      expect(
        find.byKey(const ValueKey<String>('text_only_avatar')),
        findsOneWidget,
        reason: 'the text-only PEER renderer must surface when the user turns '
            'the toggle on (existing behavior preserved)',
      );
      // …and back OFF below any baseline — no clamp, no conflict UX, no
      // reversion (nothing clamps a user even without a seeded baseline).
      await tester.tap(find.byKey(const ValueKey<String>('a11y_toggle:text_only')));
      await tester.pumpAndSettle();
      expect(
        find.text('[ ] Text-only'),
        findsOneWidget,
        reason: 'tapping again must turn the toggle back OFF — user changes '
            'are free both directions (FR-012 posture)',
      );
      expect(
        find.byKey(const ValueKey<String>('text_only_avatar')),
        findsNothing,
        reason: 'the text-only peer must retract when the user turns the '
            'toggle back off',
      );
      // The untouched flags stay exactly where today leaves them.
      for (final String flag in const <String>['reduced_motion', 'high_contrast', 'pseudo_locale']) {
        expect(
          find.text('[ ] ${kLabels[flag]}'),
          findsOneWidget,
          reason: 'an unrelated toggle ("$flag") must be unaffected by the '
              'round-trip',
        );
      }
    },
  );
}
