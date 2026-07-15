// Text-only peer + pseudo-locale + 400% zoom-reflow (T081 — US5 / F4; FR-030;
// contracts/avatar-view.md § text-only peer; contracts/ci-gates.md gate v).
//
// Settled law (exact):
//   * text_only_mode: `TextOnlyAvatar` is a PEER renderer carrying ALL avatar
//     semantics — the closed set `{derivedState, semanticsLabel, intensity}` —
//     as a LABELED STATUS SURFACE, not a degraded fallback page (FR-030;
//     avatar-view.md). A labeled status surface renders each member of that
//     closed set with a visible text label + a semantics role/label; a degraded
//     fallback page (prohibited) drops any member or shows only a generic
//     "unavailable"/blank surface.
//   * pseudo-locale + 400% zoom prove the localization/reflow path WITHOUT real
//     i18n; the measurable pass = no truncation/clipping/overlap + every region
//     reachable + no loss of authoritative status (FR-030).
//
// TDD posture (LAW — authored RED-first). This suite COMPILES against the landed
// production surfaces and FAILS AT RUNTIME because the text-only peer is reached
// through a production toggle that is not surfaced yet (T083/T088), the peer
// renderer itself is not built (T084), and the pseudo-locale path is not built
// (T085). Greened by T084 (peer) + T085 (pseudo-locale) + T087/T088 (production
// surfacing).
//
// RED conventions (test-first contract — same as the sibling a11y suites):
//   * `a11y_toggle:text_only` / `a11y_toggle:pseudo_locale` toggles surfaced on
//     the production surface;
//   * the text-only peer keyed `text_only_avatar` with labeled fields keyed
//     `text_only_avatar:{derived_state,semantics_label,intensity}` and a
//     semantics label naming the avatar status.
library;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:avc_session/avc_session.dart';

import 'package:app/adaptive_avatar_shell.dart';
import 'package:app/authority_status_strip.dart';
import 'package:app/presentation_mode.dart';

// ---------------------------------------------------------------------------
// Helpers / fixtures.
// ---------------------------------------------------------------------------

final List<String> _regionKeys = <String>[
  for (final ShellRegion r in ShellRegion.values) r.regionKey,
];

final List<Object?> _records = <Object?>[
  const ViewRecord(kind: 'session_started'),
  const ViewRecord(
    kind: 'assistant_message',
    fields: <String, Object?>{'text': 'Hello, how can I help?'},
  ),
];

NormalizedViewState _view({
  String mediaState = 'listening',
  ControlState controlState = ControlState.healthy,
  bool handoff = false,
  List<Object?> records = const <Object?>[],
}) =>
    NormalizedViewState(
      mediaState: mediaState,
      controlState: controlState,
      sessionLifecycle: 'active',
      workflowProjection: 'intake',
      handoff: handoff,
      records: records,
      stateRevision: 1,
      lastEventSequence: 2,
    );

Widget _shell(NormalizedViewState vs, {double textScale = 1.0}) => MaterialApp(
      home: Builder(
        builder: (BuildContext context) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: AdaptiveAvatarShell(viewState: vs),
        ),
      ),
    );

/// The concatenated text under the widget carrying [key].
String _textUnder(WidgetTester tester, String key) {
  final Iterable<Text> texts = tester.widgetList<Text>(
    find.descendant(
      of: find.byKey(ValueKey<String>(key)),
      matching: find.byType(Text),
    ),
  );
  return texts.map((Text t) => t.data ?? '').join(' ');
}

bool _hasPseudoLocalizedText(WidgetTester tester) {
  for (final Text t in tester.widgetList<Text>(find.byType(Text))) {
    final String? d = t.data;
    if (d == null || d.length < 4) continue;
    final bool bracketed = d.startsWith('[') && d.endsWith(']');
    final bool accented = d.runes.any((int r) => r > 0x7F);
    if (bracketed && accented) return true;
  }
  return false;
}

/// The six derived-state cases, each a view-state that `deriveAvatarState`
/// resolves to the named state.
class _StateCase {
  const _StateCase(this.state, this.view);
  final AvatarPresentationState state;
  final NormalizedViewState view;
}

final List<_StateCase> _sixStates = <_StateCase>[
  _StateCase(AvatarPresentationState.listening, _view()),
  _StateCase(AvatarPresentationState.thinking, _view(mediaState: 'processing')),
  _StateCase(AvatarPresentationState.speaking, _view(mediaState: 'speaking')),
  _StateCase(
      AvatarPresentationState.interrupted, _view(mediaState: 'interrupted')),
  _StateCase(
      AvatarPresentationState.blocked, _view(controlState: ControlState.lost)),
  _StateCase(AvatarPresentationState.handoff, _view(handoff: true)),
];

void main() {
  // ================= text-only peer carries all avatar semantics ============
  group('text_only_peer_semantics', () {
    for (final _StateCase c in _sixStates) {
      testWidgets(
        'the text-only peer carries {derivedState, semanticsLabel, intensity} '
        'as a labeled status surface for "${c.state.name}"',
        (WidgetTester tester) async {
          final SemanticsHandle handle = tester.ensureSemantics();

          // Sanity: the production surface derives the expected avatar state.
          expect(deriveAvatarState(c.view), c.state);

          await tester.pumpWidget(_shell(c.view));
          await tester.pumpAndSettle();

          final Finder toggle =
              find.byKey(const ValueKey<String>('a11y_toggle:text_only'));
          expect(toggle, findsOneWidget,
              reason: 'the text-only peer is reached via the production toggle');
          await tester.tap(toggle);
          await tester.pumpAndSettle();

          final Finder peer =
              find.byKey(const ValueKey<String>('text_only_avatar'));
          expect(peer, findsOneWidget,
              reason: 'a labeled status surface renders (not a degraded page)');

          // Labeled status surface: a semantics label naming the avatar status.
          final SemanticsNode node = tester.getSemantics(peer);
          expect(node.label.toLowerCase(), contains('avatar'),
              reason: 'the peer is a LABELED status surface (a11y node)');

          // Carries ALL avatar semantics (the closed set) — each with a field.
          for (final String field in const <String>[
            'derived_state',
            'semantics_label',
            'intensity',
          ]) {
            expect(
              find.byKey(ValueKey<String>('text_only_avatar:$field')),
              findsOneWidget,
              reason: 'the closed set member "$field" MUST be carried (FR-030)',
            );
          }
          expect(
            _textUnder(tester, 'text_only_avatar:derived_state').toLowerCase(),
            contains(c.state.name),
            reason: 'derivedState is conveyed as text',
          );
          expect(_textUnder(tester, 'text_only_avatar:semantics_label'),
              isNotEmpty,
              reason: 'semanticsLabel is conveyed as text');
          expect(_textUnder(tester, 'text_only_avatar:intensity'), isNotEmpty,
              reason: 'intensity is conveyed as text');

          // NOT a degraded fallback page: no generic unavailable/blank surface.
          expect(find.textContaining('unavailable', findRichText: true),
              findsNothing,
              reason: 'a degraded fallback page is prohibited (FR-030)');

          handle.dispose();
        },
      );
    }
  });

  // ================= pseudo-locale + 400% zoom reflow =======================
  group('pseudo_locale_and_zoom_reflow', () {
    testWidgets(
      'pseudo-locale + 400% zoom: no truncation/clipping/overlap, every region '
      'reachable, authoritative status never lost',
      (WidgetTester tester) async {
        final SemanticsHandle handle = tester.ensureSemantics();
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(800, 600);

        await tester.pumpWidget(_shell(_view(records: _records), textScale: 4.0));
        await tester.pumpAndSettle();

        final Finder toggle =
            find.byKey(const ValueKey<String>('a11y_toggle:pseudo_locale'));
        expect(toggle, findsOneWidget,
            reason: 'a pseudo-locale toggle MUST be surfaced');
        await tester.tap(toggle);
        await tester.pumpAndSettle();

        // No truncation/clipping/overlap → no layout-overflow exception.
        expect(tester.takeException(), isNull,
            reason: 'no truncation/clipping/overlap at 400% zoom (FR-030)');

        // Every region reachable.
        for (final String key in _regionKeys) {
          await tester.ensureVisible(find.byKey(ValueKey<String>(key)));
        }

        // Authoritative status never lost.
        expect(find.byType(AuthorityStatusStrip), findsOneWidget);
        for (final String axis in kBoundAuthorityAxes) {
          expect(find.byKey(ValueKey<String>('status_axis:$axis')),
              findsOneWidget,
              reason: 'authoritative axis "$axis" MUST remain visible');
        }

        // The localization path is exercised without real i18n.
        expect(_hasPseudoLocalizedText(tester), isTrue,
            reason: 'user-facing strings are accented + expanded + bracketed '
                'under the pseudo-locale (FR-030)');

        handle.dispose();
      },
    );

    testWidgets(
      'the authoritative status strip survives 400% zoom even before the '
      'pseudo-locale is applied (baseline reflow)',
      (WidgetTester tester) async {
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(800, 600);

        await tester.pumpWidget(_shell(_view(records: _records), textScale: 4.0));
        await tester.pumpAndSettle();

        expect(find.byType(AuthorityStatusStrip), findsOneWidget);
        for (final String axis in kBoundAuthorityAxes) {
          expect(find.byKey(ValueKey<String>('status_axis:$axis')),
              findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      },
    );
  });
}
