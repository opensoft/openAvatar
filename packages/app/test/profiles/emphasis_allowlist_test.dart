// Emphasis-switcher allowlist widget tests (T013 — US1; FR-006; spec US1
// scenarios 2+5; clarify R2/R3).
//
// TESTS-FIRST (LAW): this suite is authored RED before its implementation seams
// land (T014–T017). Compile-stage red against the not-yet-existing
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
// SCOPE NOTE (delegation ruling): PERFORMABILITY is a LOADER concern — a
// declared-but-client-unperformable emphasis degrades to disabled-with-
// explanation at the loader/switcher level (covered by T009's negative
// fixtures); an unperformable STARTING emphasis can never reach this seam
// (fatal unknown-initial-emphasis upstream). At THIS seam the contract is:
// every DECLARED entry renders, and the switcher lists EXACTLY the declared
// set in DECLARED order (curation allowlist — FR-006).
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// `hide PresentationMode`: the avc_contracts barrel also carries the AVC-12
// envelope enum of that name (envelopes/shared.dart); these tests mean
// avc_session's view-state enum ONLY, while avc_contracts contributes
// ProfilePresentationMode.
import 'package:avc_contracts/avc_contracts.dart' hide PresentationMode;
import 'package:avc_session/avc_session.dart';

import 'package:app/adaptive_avatar_shell.dart';
import 'package:app/avatar_profile.dart';
import 'package:app/session_notifier.dart';

/// The allowlist bundle under test: supportedModes `[conversation, work]`
/// (declared order) with surfaceDefault `work` (inside its own declared set).
const AvatarProfileConfig kAllowlistBundle = AvatarProfileConfig(
  profileId: 'medx.emphasis-allowlist.test',
  presentation: PresentationConfig(
    surfaceDefault: ProfilePresentationMode.work,
    supportedModes: <ProfilePresentationMode>[
      ProfilePresentationMode.conversation,
      ProfilePresentationMode.work,
    ],
  ),
);

/// The declared allowlist, as handed to the shell seam (same list object the
/// config carries — declared order preserved end-to-end).
final List<ProfilePresentationMode> _declaredModes =
    kAllowlistBundle.presentation!.supportedModes;

/// A minimal listening view-state (mirrors the a11y-suite helper shape);
/// [mode] lets a test pump the shell from the SEEDED initial state.
NormalizedViewState _view({PresentationMode mode = PresentationMode.conversation}) =>
    NormalizedViewState(
      mediaState: 'listening',
      controlState: ControlState.healthy,
      presentationMode: mode,
      sessionLifecycle: 'active',
      workflowProjection: 'intake',
      stateRevision: 1,
      lastEventSequence: 2,
    );

void main() {
  testWidgets(
    'first frame renders in the profile’s surface_default emphasis (work) '
    '(FR-006 start; US1 scenario 2)',
    (WidgetTester tester) async {
      // THE seed seam (data-model §5): sessionInitialStateProvider composes
      // seedMode from avatarProfileProvider.
      final ProviderContainer container = ProviderContainer(
        overrides: <Override>[
          avatarProfileProvider.overrideWithValue(kAllowlistBundle),
        ],
      );
      addTearDown(container.dispose);

      final SessionState initial = container.read(sessionInitialStateProvider);
      expect(
        initial.viewState.presentationMode,
        PresentationMode.work,
        reason: 'sessionInitialStateProvider MUST compose seedMode from '
            'avatarProfileProvider (surfaceDefault=work)',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: AdaptiveAvatarShell(
            viewState: initial.viewState,
            profileSupportedEmphases: _declaredModes,
          ),
        ),
      );
      await tester.pump(); // FIRST frame only — no user interaction.

      expect(
        find.byKey(const ValueKey<String>('presentation_mode:work')),
        findsOneWidget,
        reason: 'the FIRST screen must render in the declared starting '
            'emphasis work',
      );
    },
  );

  testWidgets(
    'the switcher offers EXACTLY the declared emphases [conversation, work] — '
    'review NEVER appears while loaded (FR-006 allowlist; US1 scenario 5)',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: AdaptiveAvatarShell(
            viewState: _view(mode: PresentationMode.work),
            profileSupportedEmphases: _declaredModes,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('set_mode:conversation')),
        findsOneWidget,
        reason: 'declared entry conversation MUST be offered',
      );
      expect(
        find.byKey(const ValueKey<String>('set_mode:work')),
        findsOneWidget,
        reason: 'declared entry work MUST be offered',
      );
      expect(
        find.byKey(const ValueKey<String>('set_mode:review')),
        findsNothing,
        reason: 'neutral emphasis review lies OUTSIDE the declaration — a '
            'loaded allowlist must not offer it (never appears while loaded)',
      );
    },
  );

  testWidgets(
    'the switcher lists exactly the declared set in DECLARED order '
    '(any declared entry renders; performability filtering is loader-level)',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: AdaptiveAvatarShell(
            viewState: _view(mode: PresentationMode.work),
            profileSupportedEmphases: _declaredModes,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Both declared entries render…
      expect(find.byKey(const ValueKey<String>('set_mode:conversation')),
          findsOneWidget);
      expect(find.byKey(const ValueKey<String>('set_mode:work')), findsOneWidget);

      // …in DECLARED order (the chips wrap left-to-right in the LTR shell, so
      // the x-axis encodes declaration order on this two-entry set).
      final Offset conversationPos = tester.getTopLeft(
        find.byKey(const ValueKey<String>('set_mode:conversation')),
      );
      final Offset workPos = tester.getTopLeft(
        find.byKey(const ValueKey<String>('set_mode:work')),
      );
      expect(
        conversationPos.dx,
        lessThan(workPos.dx),
        reason: 'the switcher must preserve the DECLARED order '
            '[conversation, work]',
      );
    },
  );

  testWidgets(
    'naked mode (null config): the switcher offers the FULL neutral set '
    '[conversation, work, review] and today’s conversation default holds '
    '(FR-006 null branch)',
    (WidgetTester tester) async {
      // Default provider body: null = naked mode.
      final ProviderContainer container = ProviderContainer();
      addTearDown(container.dispose);
      expect(container.read(avatarProfileProvider), isNull);
      expect(
        container.read(sessionInitialStateProvider).viewState.presentationMode,
        PresentationMode.conversation,
        reason: 'with no bundle, sessionInitialStateProvider MUST be exactly '
            'today’s value (conversation)',
      );

      await tester.pumpWidget(MaterialApp(home: AdaptiveAvatarShell(viewState: _view())));
      await tester.pumpAndSettle();

      for (final String mode in const <String>['conversation', 'work', 'review']) {
        expect(
          find.byKey(ValueKey<String>('set_mode:$mode')),
          findsOneWidget,
          reason: 'naked mode keeps today’s FULL neutral emphasis set — '
              '"$mode" must be offered',
        );
      }
    },
  );
}
