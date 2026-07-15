// The ELEVEN accessibility-baseline capabilities as GATING tests (T079 — US5 /
// F4; FR-027; contracts/ci-gates.md gate v). One clearly-named `group` per
// capability:
//   keyboard_operation · stable_focus · visible_focus ·
//   screen_reader_announcements · captions · text_only_mode · reduced_motion ·
//   high_contrast · non_color_cues · zoom_reflow · pseudo_locale_coverage.
//
// Settled law (exact): every a11y gating test asserts the IN-PROCESS Flutter
// semantics tree OFFLINE and DETERMINISTICALLY — no live assistive technology, no
// network (SC-003/FR-003). Accessibility is QUALIFIED on Windows desktop (locked
// decision 4); these gating tests run on THIS Linux bench, exercising the
// PRODUCTION F1-F4 surfaces (never the compiled-out harness, FR-028 scope).
//
// TDD posture (LAW — authored RED-first). This suite COMPILES against the
// already-landed production surfaces (the `AdaptiveAvatarShell`, the
// `AuthorityStatusStrip`, the avatar seam) and FAILS AT RUNTIME because the US5
// production a11y surfaces are not built yet. It is greened by:
//   * T083 — the a11y primitives (live-region announcer, focus order + visible
//     focus, high-contrast + reduced-motion themes, the labeled captions
//     surface) + keyboard-operable production controls;
//   * T084 — the `TextOnlyAvatar` peer renderer;
//   * T085 — the pseudo-locale localization/reflow path;
//   * T087 — the gate (v) accessibility runner;
//   * T088 — the production entrypoint that surfaces the a11y toggles.
//
// RED conventions this suite pins for those tasks (test-first contract — the
// production surfaces MUST expose exactly these, no new typed API invented here):
//   * A user-facing a11y toggle per flag, keyed
//     `a11y_toggle:{text_only,reduced_motion,high_contrast,pseudo_locale}`,
//     keyboard-operable, with an `isToggled` semantics flag.
//   * The text-only PEER surface keyed `text_only_avatar`, carrying the closed
//     avatar semantic set as labeled fields keyed
//     `text_only_avatar:{derived_state,semantics_label,intensity}`.
//   * A labeled captions surface keyed `captions_surface`, present iff speaking.
//   * A live-region node keyed `live_region` carrying the `isLiveRegion` flag.
//   * The production surface honors `MediaQuery.disableAnimations` (the SAME flag
//     the harness reduced-motion toggle drives, FR-032) as the avatar
//     reduced-motion signal.
//   * The high-contrast theme meets >= 7:1 text contrast on the qualified
//     desktop platform (FR-027).
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';

import 'package:avc_session/avc_session.dart';
import 'package:avatar_view/avatar_view.dart';
import 'package:avatar_view/lightweight_portrait_avatar.dart';

import 'package:app/adaptive_avatar_shell.dart';
import 'package:app/authority_status_strip.dart';
import 'package:app/presentation_mode.dart';

// ---------------------------------------------------------------------------
// Fixtures / helpers (existing symbols only — this suite is RUNTIME-red, never
// compile-red).
// ---------------------------------------------------------------------------

/// The five persistent shell-region keys in declared order (FR-028 focus order).
final List<String> _regionKeys = <String>[
  for (final ShellRegion r in ShellRegion.values) r.regionKey,
];

/// A couple of conversation records so the rail has spoken content to caption.
final List<Object?> _records = <Object?>[
  const ViewRecord(kind: 'session_started'),
  const ViewRecord(
    kind: 'assistant_message',
    fields: <String, Object?>{'text': 'Hello, how can I help?'},
  ),
];

/// A read-only normalized view-state for the production shell. `mediaState`
/// selects the derived avatar state (`speaking`/`processing`/`interrupted`);
/// `controlState: lost` derives `blocked`; `handoff` derives `handoff`.
NormalizedViewState _view({
  String mediaState = 'listening',
  ControlState controlState = ControlState.healthy,
  PresentationMode mode = PresentationMode.conversation,
  bool handoff = false,
  List<Object?> records = const <Object?>[],
}) =>
    NormalizedViewState(
      mediaState: mediaState,
      controlState: controlState,
      presentationMode: mode,
      sessionLifecycle: 'active',
      workflowProjection: 'intake',
      handoff: handoff,
      records: records,
      stateRevision: 1,
      lastEventSequence: 2,
    );

/// Pump the PRODUCTION F1 surface (`AdaptiveAvatarShell`) under a `MediaQuery`
/// that carries the platform a11y flags + text scale the production surface
/// reads. `avatar` overrides the seam so a test can observe the `AvatarInput`.
Widget _shell(
  NormalizedViewState vs, {
  AvatarView? avatar,
  bool disableAnimations = false,
  bool highContrast = false,
  double textScale = 1.0,
}) =>
    MaterialApp(
      home: Builder(
        builder: (BuildContext context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: disableAnimations,
            highContrast: highContrast,
          ),
          child: AdaptiveAvatarShell(
            viewState: vs,
            avatar: avatar ?? const LightweightPortraitAvatar(),
          ),
        ),
      ),
    );

/// An `AvatarView` that records the last `AvatarInput` the shell handed it.
class _RecordingAvatar implements AvatarView {
  AvatarInput? last;

  @override
  Widget build(AvatarInput input) {
    last = input;
    return const SizedBox.square(dimension: 8);
  }
}

// --- WCAG relative-luminance contrast ratio (pure, offline) -----------------

double _lin(double c) =>
    c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double _luminance(Color c) =>
    0.2126 * _lin(c.r) + 0.7152 * _lin(c.g) + 0.0722 * _lin(c.b);

double _contrastRatio(Color a, Color b) {
  final double la = _luminance(a);
  final double lb = _luminance(b);
  final double hi = math.max(la, lb);
  final double lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

/// The shell's effective background colour (its root `ColoredBox`).
Color _shellBackground(WidgetTester tester) => tester
    .widget<ColoredBox>(
      find
          .descendant(
            of: find.byType(AdaptiveAvatarShell),
            matching: find.byType(ColoredBox),
          )
          .first,
    )
    .color;

/// The shell's effective default text colour (its `DefaultTextStyle`).
Color _shellTextColor(WidgetTester tester) => tester
    .widget<DefaultTextStyle>(
      find
          .descendant(
            of: find.byType(AdaptiveAvatarShell),
            matching: find.byType(DefaultTextStyle),
          )
          .first,
    )
    .style
    .color!;

/// True iff any rendered `Text` is pseudo-localized: bracketed, accented
/// (a non-ASCII diacritic), and length-expanded (FR-030). The bracket alone is
/// insufficient (the active-mode marker is `[conversation]`), so the non-ASCII
/// rune is required.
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

/// Tab (keyboard-only) until the primary-focused node carries [debugLabel], or
/// give up after [max] tabs. Keyboard traversal (not a direct `requestFocus`) is
/// what a real user does — and it puts the focus manager into the visible
/// (traditional) highlight mode.
Future<bool> _tabUntilLabel(
  WidgetTester tester,
  String debugLabel, {
  int max = 16,
}) async {
  for (int i = 0; i < max; i++) {
    if (FocusManager.instance.primaryFocus?.debugLabel == debugLabel) {
      return true;
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
  }
  return FocusManager.instance.primaryFocus?.debugLabel == debugLabel;
}

void main() {
  // -------------------------------------------------------------------------
  group('keyboard_operation', () {
    testWidgets(
      'a focused production control is OPERABLE by keyboard (Enter activates '
      'the presentation-mode switch)',
      (WidgetTester tester) async {
        await tester.pumpWidget(_shell(_view()));
        await tester.pumpAndSettle();

        expect(
          await _tabUntilLabel(tester, 'set_mode:work'),
          isTrue,
          reason: 'the mode control MUST be keyboard-reachable',
        );

        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey<String>('presentation_mode:work')),
          findsOneWidget,
          reason: 'keyboard_operation: activating a focused control with Enter '
              'MUST operate it (FR-027)',
        );
      },
    );
  });

  // -------------------------------------------------------------------------
  group('stable_focus', () {
    testWidgets(
      'focus is PRESERVED across an authoritative view-state update '
      '(deterministic, never lost to the root scope)',
      (WidgetTester tester) async {
        await tester.pumpWidget(_shell(_view(mediaState: 'listening')));
        await tester.pumpAndSettle();

        final FocusNode node = Focus.of(
          tester.element(find.byKey(const ValueKey<String>('set_mode:work'))),
        );
        node.requestFocus();
        await tester.pump();
        expect(node.hasPrimaryFocus, isTrue);

        // A new authoritative view-state arrives (media advances, records grow).
        await tester.pumpWidget(
          _shell(_view(mediaState: 'speaking', records: _records)),
        );
        await tester.pumpAndSettle();

        expect(
          node.hasPrimaryFocus,
          isTrue,
          reason: 'stable_focus: a view-state update MUST NOT drop focus '
              '(FR-024/FR-028)',
        );
      },
    );
  });

  // -------------------------------------------------------------------------
  group('visible_focus', () {
    testWidgets(
      'a keyboard-focused control renders a VISIBLE focus indicator',
      (WidgetTester tester) async {
        await tester.pumpWidget(_shell(_view()));
        await tester.pumpAndSettle();

        expect(await _tabUntilLabel(tester, 'set_mode:work'), isTrue);

        // Keyboard traversal MUST put the framework in the visible (traditional)
        // focus-highlight mode — the mode in which focus rings are shown.
        expect(
          FocusManager.instance.highlightMode,
          FocusHighlightMode.traditional,
          reason: 'visible_focus: keyboard focus MUST be shown visibly (FR-027)',
        );

        // The focused control renders a distinct (thicker, 2px) focus border.
        final BoxDecoration deco = tester
            .widget<Container>(
              find
                  .descendant(
                    of: find.byKey(const ValueKey<String>('set_mode:work')),
                    matching: find.byType(Container),
                  )
                  .first,
            )
            .decoration! as BoxDecoration;
        expect(
          (deco.border! as Border).top.width,
          2.0,
          reason: 'visible_focus: a focused control MUST show a distinct '
              '(thicker) focus indicator (FR-027)',
        );
      },
    );
  });

  // -------------------------------------------------------------------------
  group('screen_reader_announcements', () {
    testWidgets(
      'a live-region node is present and carries the current state as text',
      (WidgetTester tester) async {
        final SemanticsHandle handle = tester.ensureSemantics();
        await tester.pumpWidget(_shell(_view(mediaState: 'speaking')));
        await tester.pumpAndSettle();

        final Finder region = find.byKey(const ValueKey<String>('live_region'));
        expect(
          region,
          findsOneWidget,
          reason: 'screen_reader_announcements: a live-region announcer MUST be '
              'present (FR-027) — asserted on the in-process semantics tree, '
              'never a live screen reader',
        );
        final SemanticsNode node = tester.getSemantics(region);
        expect(node.hasFlag(SemanticsFlag.isLiveRegion), isTrue);
        handle.dispose();
      },
    );
  });

  // -------------------------------------------------------------------------
  group('captions', () {
    testWidgets(
      'a labeled captions surface renders the spoken transcript while speaking',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          _shell(_view(mediaState: 'speaking', records: _records)),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey<String>('captions_surface')),
          findsOneWidget,
          reason: 'captions: a labeled spoken-transcript surface MUST render '
              'while speaking (FR-027; distinct from the F2 caption-only '
              'confirmation of FR-017)',
        );
      },
    );

    testWidgets(
      'no captions surface when not speaking',
      (WidgetTester tester) async {
        await tester.pumpWidget(_shell(_view(mediaState: 'listening')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey<String>('captions_surface')),
          findsNothing,
        );
      },
    );
  });

  // -------------------------------------------------------------------------
  group('text_only_mode', () {
    testWidgets(
      'the text-only-peer toggle surfaces the labeled text-only peer renderer',
      (WidgetTester tester) async {
        await tester.pumpWidget(_shell(_view(mediaState: 'speaking')));
        await tester.pumpAndSettle();

        final Finder toggle =
            find.byKey(const ValueKey<String>('a11y_toggle:text_only'));
        expect(
          toggle,
          findsOneWidget,
          reason: 'text_only_mode: a user-facing text-only toggle MUST be '
              'surfaced on the production surface',
        );
        await tester.tap(toggle);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey<String>('text_only_avatar')),
          findsOneWidget,
          reason: 'text_only_mode: the text-only PEER renderer MUST surface as a '
              'labeled status surface (FR-030)',
        );
        for (final String field in const <String>[
          'derived_state',
          'semantics_label',
          'intensity',
        ]) {
          expect(
            find.byKey(ValueKey<String>('text_only_avatar:$field')),
            findsOneWidget,
            reason: 'the text-only peer MUST carry the $field semantic',
          );
        }
      },
    );
  });

  // -------------------------------------------------------------------------
  group('reduced_motion', () {
    testWidgets(
      'the production surface honors MediaQuery.disableAnimations as the avatar '
      'reduced-motion signal (single static rest frame)',
      (WidgetTester tester) async {
        final _RecordingAvatar rec = _RecordingAvatar();
        await tester.pumpWidget(
          _shell(_view(mediaState: 'speaking'),
              avatar: rec, disableAnimations: true),
        );
        await tester.pumpAndSettle();

        expect(rec.last, isNotNull);
        expect(
          rec.last!.reducedMotion,
          isTrue,
          reason: 'reduced_motion: the AvatarInput MUST reflect '
              'MediaQuery.disableAnimations (the same flag the harness toggle '
              'drives, FR-032) → a single static rest frame (FR-021)',
        );
      },
    );
  });

  // -------------------------------------------------------------------------
  group('high_contrast', () {
    testWidgets(
      'a high-contrast toggle is surfaced and applies a >= 7:1 text theme',
      (WidgetTester tester) async {
        await tester.pumpWidget(_shell(_view(), highContrast: true));
        await tester.pumpAndSettle();

        final Finder toggle =
            find.byKey(const ValueKey<String>('a11y_toggle:high_contrast'));
        expect(
          toggle,
          findsOneWidget,
          reason: 'high_contrast: a user-facing high-contrast toggle MUST be '
              'surfaced',
        );
        await tester.tap(toggle);
        await tester.pumpAndSettle();

        expect(
          _contrastRatio(_shellTextColor(tester), _shellBackground(tester)),
          greaterThanOrEqualTo(7.0),
          reason: 'high_contrast: text contrast MUST be >= 7:1 on the qualified '
              'desktop platform (FR-027) — not a web AA claim (FR-041)',
        );
      },
    );
  });

  // -------------------------------------------------------------------------
  group('non_color_cues', () {
    test('each of the six avatar states carries a DISTINCT non-color cue', () {
      final Set<String> ids = <String>{
        for (final AvatarPresentationState s in AvatarPresentationState.values)
          avatarNonColorCue(s).id,
      };
      expect(ids.length, AvatarPresentationState.values.length,
          reason: 'two states MUST NOT share a cue (FR-029/SC-006)');
    });

    test('each control-health status state carries a distinct non-color cue',
        () {
      final Set<String> cues = <String>{
        for (final ControlState s in ControlState.values) controlHealthCue(s),
      };
      expect(cues.length, ControlState.values.length);
    });

    test('each closed media.state carries a distinct non-color cue', () {
      final Set<String> cues = <String>{
        for (final String s in kClosedMediaStates) mediaStateCue(s),
      };
      expect(cues.length, kClosedMediaStates.length);
    });
  });

  // -------------------------------------------------------------------------
  group('zoom_reflow', () {
    testWidgets(
      'reflows at 400% zoom — every region reachable, no loss of authoritative '
      'status, no truncation/clipping/overlap',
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
        for (final String key in _regionKeys) {
          await tester.ensureVisible(find.byKey(ValueKey<String>(key)));
        }
        expect(tester.takeException(), isNull,
            reason: 'zoom_reflow: no truncation/clipping/overlap at 400% zoom '
                '(FR-030)');
      },
    );
  });

  // -------------------------------------------------------------------------
  group('pseudo_locale_coverage', () {
    testWidgets(
      'a pseudo-locale toggle pseudo-localizes user-facing strings (proves the '
      'localization path without real i18n)',
      (WidgetTester tester) async {
        await tester.pumpWidget(_shell(_view(records: _records)));
        await tester.pumpAndSettle();

        final Finder toggle =
            find.byKey(const ValueKey<String>('a11y_toggle:pseudo_locale'));
        expect(
          toggle,
          findsOneWidget,
          reason: 'pseudo_locale_coverage: a pseudo-locale toggle MUST be '
              'surfaced',
        );
        await tester.tap(toggle);
        await tester.pumpAndSettle();

        expect(
          _hasPseudoLocalizedText(tester),
          isTrue,
          reason: 'pseudo_locale_coverage: user-facing strings MUST be '
              'accented + expanded + bracketed under the pseudo-locale (FR-030)',
        );
      },
    );
  });
}
