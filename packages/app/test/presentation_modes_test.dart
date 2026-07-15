// Presentation-mode tests (T047 — US2 / F1; FR-024; contracts/shell-and-ui.md
// § Presentation modes).
//
// Settled law (shell-and-ui.md): the three presentation modes
// `conversation | work | review` are CLIENT-LOCAL view emphasis over the SAME
// regions —
//   * they change ONLY view emphasis over the same five regions;
//   * NEVER a route change;
//   * NEVER hide authoritative status;
//   * they preserve session / workflow / persona / focus / pending decision /
//     state revision / trace across a mode switch (FR-024).
// Presentation mode is client-local and is NEVER an authority axis.
//
// M0 SEAM (no parallel state path): the shell renders a view-state folded through
// the SessionNotifier provider-override seam over a vendored AVC-12-bearing seed;
// a mode switch is client-local and must NOT re-fold or mutate that authoritative
// view-state.
//
// TDD posture (LAW — authored RED-first): the emphasis model + the mode-switch
// build-out are T051 (`package:app/presentation_mode.dart`) and the status strip
// is T050 (`package:app/authority_status_strip.dart`) — NEITHER library exists
// yet, so THIS SUITE FAILS TO COMPILE (unresolved imports + undefined names
// `emphasisFor`, `ModeEmphasis`, `ShellRegion`, `RegionEmphasis`,
// `AuthorityStatusStrip`, `kBoundAuthorityAxes`, and the intended
// `AdaptiveAvatarShell.persona`). Compile-failure against the intended API is the
// by-design red for "the modes/strip do not exist yet"; T050+T051+T052 make it
// green.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:avc_contracts/fixtures/fixtures.dart' show SeedPayload;
import 'package:avc_session/avc_session.dart';
import 'package:avc_adapters_fixture/avc_adapters_fixture.dart';

import 'package:app/session_notifier.dart';
import 'package:app/adaptive_avatar_shell.dart';
// INTENDED (T051 / T050) — do not exist yet: the compile-red anchors.
import 'package:app/presentation_mode.dart';
import 'package:app/authority_status_strip.dart';

const SessionPersona _persona = SessionPersona(
  id: 'neutral.guide',
  version: 1,
  displayName: 'Neutral Guide',
);

SeedPayload _seed() => SeedPayload(
      inputs: const <String, Object?>{},
      canonical: <String, Object?>{
        'events': <Object?>[
          <String, Object?>{
            'event_type': 'session_started',
            'authority': 'authoritative',
          },
          <String, Object?>{
            'event_type': 'media_authorized',
            'authority': 'authoritative',
          },
        ],
        'snapshot': <String, Object?>{
          'state_revision': 1,
          'presentation_mode': 'conversation',
        },
      },
    );

NormalizedViewState _foldViaM0Seam(SeedPayload seed) {
  final ProviderContainer container = ProviderContainer(
    overrides: <Override>[
      sessionScenarioProvider.overrideWithValue(m0FramesFromSeed(seed)),
      clockProvider.overrideWithValue(VirtualClock()),
      idSourceProvider.overrideWithValue(DeterministicIdSource()),
    ],
  );
  addTearDown(container.dispose);
  container.read(sessionRunProvider.notifier).stepAll();
  return container.read(sessionRunProvider).viewState;
}

/// A NavigatorObserver that counts route pushes after the initial route.
class _PushCounter extends NavigatorObserver {
  int pushes = 0;
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushes += 1;
  }
}

/// Snapshot the rendered text of the four authoritative axis tiles so a mode
/// switch can be proven to leave authoritative status untouched.
List<String> _axisTexts(WidgetTester tester) => <String>[
      for (final String axis in kBoundAuthorityAxes)
        tester
            .widgetList<Text>(find.descendant(
              of: find.byKey(ValueKey<String>('status_axis:$axis')),
              matching: find.byType(Text),
            ))
            .map((Text t) => t.data ?? '')
            .join('|'),
    ];

void main() {
  test(
    'emphasis is over the SAME five regions for every mode — a mode is emphasis '
    'only, never a route/region change (FR-024)',
    () {
      final Set<ShellRegion> all = ShellRegion.values.toSet();
      for (final PresentationMode mode in PresentationMode.values) {
        expect(
          emphasisFor(mode).byRegion.keys.toSet(),
          all,
          reason: '$mode MUST cover exactly the same five regions',
        );
      }
    },
  );

  test(
    'a mode can never HIDE a region — the emphasis vocabulary has no hidden '
    'state (FR-024: never hide authoritative status)',
    () {
      expect(
        RegionEmphasis.values.toSet(),
        <RegionEmphasis>{
          RegionEmphasis.muted,
          RegionEmphasis.normal,
          RegionEmphasis.emphasized,
        },
        reason: 'RegionEmphasis MUST NOT include a "hidden" state',
      );
      for (final PresentationMode mode in PresentationMode.values) {
        for (final RegionEmphasis e in emphasisFor(mode).byRegion.values) {
          expect(RegionEmphasis.values, contains(e));
        }
      }
    },
  );

  test(
    'the modes genuinely differ in emphasis (they change emphasis, not nothing)',
    () {
      expect(
        emphasisFor(PresentationMode.conversation)
            .byRegion[ShellRegion.conversationRail],
        RegionEmphasis.emphasized,
      );
      expect(
        emphasisFor(PresentationMode.work).byRegion[ShellRegion.contextPanel],
        RegionEmphasis.emphasized,
      );
      expect(
        emphasisFor(PresentationMode.review).byRegion[ShellRegion.actionBar],
        RegionEmphasis.emphasized,
      );
    },
  );

  testWidgets(
    'switching modes NEVER changes the route (FR-024)',
    (WidgetTester tester) async {
      final NormalizedViewState vs = _foldViaM0Seam(_seed());
      final _PushCounter counter = _PushCounter();
      await tester.pumpWidget(
        MaterialApp(
          navigatorObservers: <NavigatorObserver>[counter],
          home: AdaptiveAvatarShell(viewState: vs, persona: _persona),
        ),
      );
      await tester.pumpAndSettle();
      counter.pushes = 0; // ignore the initial route

      await tester.tap(find.byKey(const ValueKey<String>('set_mode:work')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('set_mode:review')));
      await tester.pumpAndSettle();

      expect(counter.pushes, 0, reason: 'a mode switch MUST NOT push a route');
      // The same shell instance persists (no navigation away).
      expect(find.byType(AdaptiveAvatarShell), findsOneWidget);
    },
  );

  testWidgets(
    'switching modes never hides authoritative status and preserves '
    'session/workflow/persona/revision/trace (FR-024)',
    (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();

      final NormalizedViewState vs = _foldViaM0Seam(_seed());
      await tester.pumpWidget(
        MaterialApp(home: AdaptiveAvatarShell(viewState: vs, persona: _persona)),
      );
      await tester.pumpAndSettle();

      // Baseline: strip present, four axes, persona + revision + trace surfaced.
      expect(find.byType(AuthorityStatusStrip), findsOneWidget);
      final List<String> axesBefore = _axisTexts(tester);
      expect(
        find.byKey(const ValueKey<String>('persona:neutral.guide')),
        findsOneWidget,
      );
      expect(find.byKey(ValueKey<String>('revision:${vs.stateRevision}')),
          findsOneWidget);
      expect(find.byKey(ValueKey<String>('trace:${vs.lastEventSequence}')),
          findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('set_mode:work')));
      await tester.pumpAndSettle();

      // Authoritative status still present + unchanged (never hidden by a mode).
      expect(find.byType(AuthorityStatusStrip), findsOneWidget);
      for (final String axis in kBoundAuthorityAxes) {
        expect(find.byKey(ValueKey<String>('status_axis:$axis')), findsOneWidget);
      }
      expect(_axisTexts(tester), axesBefore,
          reason: 'authoritative axis values MUST be preserved across a mode '
              'switch');

      // Persona / revision / trace preserved (client-local switch never re-folds).
      expect(
        find.byKey(const ValueKey<String>('persona:neutral.guide')),
        findsOneWidget,
      );
      expect(find.byKey(ValueKey<String>('revision:${vs.stateRevision}')),
          findsOneWidget);
      expect(find.byKey(ValueKey<String>('trace:${vs.lastEventSequence}')),
          findsOneWidget);
      // Emphasis actually changed (the mode is now work).
      expect(find.byKey(const ValueKey<String>('presentation_mode:work')),
          findsOneWidget);
      handle.dispose();
    },
  );

  testWidgets(
    'a mode switch preserves keyboard focus (FR-024)',
    (WidgetTester tester) async {
      final NormalizedViewState vs = _foldViaM0Seam(_seed());
      await tester.pumpWidget(
        MaterialApp(home: AdaptiveAvatarShell(viewState: vs, persona: _persona)),
      );
      await tester.pumpAndSettle();

      // Move focus onto a shell control, then switch modes.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      final FocusNode? before = tester.binding.focusManager.primaryFocus;
      expect(before, isNotNull);

      await tester.tap(find.byKey(const ValueKey<String>('set_mode:review')));
      await tester.pumpAndSettle();

      expect(
        tester.binding.focusManager.primaryFocus,
        same(before),
        reason: 'a mode switch MUST preserve the focused control (FR-024)',
      );
    },
  );
}
