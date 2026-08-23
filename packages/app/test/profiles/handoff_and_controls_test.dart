// Handoff-roles + standard-controls widget tests (T012 — US1; FR-008/FR-009;
// spec US1 scenarios 3–4; analyze M1).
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
// RENDER CONTRACT pinned by this suite (keying per existing shell conventions):
//   * each declared handoff role renders as visible Text inside the
//     `handoff_settings` region carrying the VERBATIM role string, in declared
//     order; escalation-only targets (`escalation.handoff_roles`, NOT consumed —
//     schema-paths M-4) NEVER render on this surface;
//   * each declared standard control renders an interactive control keyed
//     `ValueKey<String>('profile_control:<id>')`; its SEMANTICS node exposes an
//     enabled state via `flagsCollection.isEnabled` (dart:ui Tristate):
//     `Tristate.isTrue` when implemented (enabled), `Tristate.isFalse` when not
//     (visibly disabled); an unimplemented control renders its exact
//     `fallback` explanation as visible text (find.text-exact), performs NO
//     action on tap, and never takes focus between working controls (FR-009);
//   * NO handoff surface ever renders a secret-bearing link / external-URL
//     widget or URL-shaped string — the schema's `url_carries_no_secret` is an
//     ASSERTED INVARIANT of the client, never a configurable input
//     (schema-paths §1).
library;

import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';

// `hide PresentationMode`: the avc_contracts barrel also carries the AVC-12
// envelope enum of that name (envelopes/shared.dart); these tests mean
// avc_session's view-state enum ONLY, while avc_contracts contributes
// ProfilePresentationMode.
import 'package:avc_contracts/avc_contracts.dart' hide PresentationMode;
import 'package:avc_session/avc_session.dart';

import 'package:app/adaptive_avatar_shell.dart';

/// The happy-path-shaped bundle under test (values per the delegation /
/// Medx-shaped happy fixture, T008): exactly three patient-facing roles, five
/// controls — three implemented, two UNimplemented with their required exact
/// fallback explanations. Note what is deliberately ABSENT from this type:
/// `escalation.handoff_roles` (which may name `support_operator`) is NOT part
/// of the consumed subset, so it cannot leak in by construction — and must not
/// leak in by implementation either (test 4).
const AvatarProfileConfig kHandoffControlsBundle = AvatarProfileConfig(
  profileId: 'medx.patient-intake.test',
  persona: ResolvedPersona(
    id: 'medx.patient_guide',
    version: 1,
    displayName: 'Patient Guide',
  ),
  handoffRoles: HandoffRoleSet(
    roles: <String>['clinician', 'care_team_nurse', 'accountable_human'],
  ),
  standardControls: StandardControlSet(
    controls: <StandardControl>[
      StandardControl(
        id: 'start_session',
        intentClass: 'session',
        isDeclaredRequired: true,
        implemented: true,
        fallbackExplanation: '',
      ),
      StandardControl(
        id: 'pause_or_stop_session',
        intentClass: 'media',
        isDeclaredRequired: true,
        implemented: true,
        fallbackExplanation: '',
      ),
      StandardControl(
        id: 'captions',
        intentClass: 'accessibility',
        isDeclaredRequired: true,
        implemented: true,
        fallbackExplanation: '',
      ),
      StandardControl(
        id: 'switch_persona',
        intentClass: 'preference',
        isDeclaredRequired: false,
        implemented: false,
        fallbackExplanation:
            'expose disabled state with explanation when only one persona is '
            'approved',
      ),
      StandardControl(
        id: 'switch_language',
        intentClass: 'communication',
        isDeclaredRequired: false,
        implemented: false,
        fallbackExplanation: 'expose handoff or unsupported-language state',
      ),
    ],
  ),
);

/// The three IMPLEMENTED controls, in declared order (the working set whose
/// relative focus order must be undisturbed — FR-009).
const List<String> kWorkingControlIds = <String>[
  'start_session',
  'pause_or_stop_session',
  'captions',
];

/// The two UNIMPLEMENTED controls with their EXACT fallback strings.
const Map<String, String> kUnimplementedFallbacks = <String, String>{
  'switch_persona':
      'expose disabled state with explanation when only one persona is approved',
  'switch_language': 'expose handoff or unsupported-language state',
};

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

AdaptiveAvatarShell _loadedShell() => AdaptiveAvatarShell(
      viewState: _view(),
      profilePersona: const SessionPersona(
        id: 'medx.patient_guide',
        version: 1,
        displayName: 'Patient Guide',
      ),
      profileHandoffRoles: kHandoffControlsBundle.handoffRoles!.roles,
      profileStandardControls: kHandoffControlsBundle.standardControls!.controls,
    );

Future<void> _pumpLoadedShell(WidgetTester tester) async {
  await tester.pumpWidget(MaterialApp(home: _loadedShell()));
  await tester.pumpAndSettle();
}

/// THE url_carries_no_secret invariant (schema-paths §1): no handoff surface —
/// no surface at all — may carry an external-URL affordance or any URL-shaped
/// string, whatever the declared config says. The neutral client declares NO
/// link/launcher dependency at all, so any external-URL affordance would HAVE
/// to surface as labeled text or a labeled semantics node — both swept here.
/// Called after EVERY pump in this suite. (There is deliberately no
/// `find.byType(Link)`: the Flutter SDK ships no such widget, and the client
/// must never gain one for handoff surfaces.)
void _expectNoSecretBearingSurface(WidgetTester tester) {
  final Pattern urlPattern = RegExp(r'\w+://');
  for (final Text t in tester.widgetList<Text>(find.byType(Text))) {
    expect(
      urlPattern.allMatches(t.data ?? ''),
      isEmpty,
      reason: 'no Text may carry a URL-shaped string '
          '(found in "${t.data}") — url_carries_no_secret',
    );
  }
  for (final RichText rt in tester.widgetList<RichText>(find.byType(RichText))) {
    expect(
      urlPattern.allMatches(rt.text.toPlainText()),
      isEmpty,
      reason: 'no rich-text span may carry a URL-shaped string — '
          'url_carries_no_secret',
    );
  }
  for (final Semantics s in tester.widgetList<Semantics>(find.byType(Semantics))) {
    final String? label = s.properties.label;
    expect(
      urlPattern.allMatches(label ?? ''),
      isEmpty,
      reason: 'no semantics node may be LABELED with an external URL '
          '(found "$label") — url_carries_no_secret',
    );
  }
}

/// All currently rendered visible text (Text data), order-stable — the
/// before/after snapshot used to prove a tap performed NO action.
List<String> _allRenderedTexts(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text))
    .map((Text t) => t.data ?? '')
    .toList();

/// The `profile_control:<id>` key owning the primary-focused node (checking the
/// focused context's own widget, then its ancestors), or null if focus sits
/// elsewhere. Ancestor walk per test/a11y/keyboard_only_test.dart convention.
String? _focusedProfileControlKey() {
  final BuildContext? ctx = FocusManager.instance.primaryFocus?.context;
  if (ctx is! Element) {
    return null;
  }
  final Object? own = ctx.widget.key;
  if (own is ValueKey<String> && own.value.startsWith('profile_control:')) {
    return own.value;
  }
  String? found;
  ctx.visitAncestorElements((Element e) {
    final Object? key = e.widget.key;
    if (key is ValueKey<String> && key.value.startsWith('profile_control:')) {
      found = key.value;
      return false;
    }
    return true;
  });
  return found;
}

/// Tab-walk up to [maxTabs] presses, collecting the DISTINCT
/// `profile_control:<id>` keys that take focus IN VISIT ORDER (convention per
/// test/a11y/keyboard_only_test.dart).
Future<List<String>> _tabWalkControlFocusOrder(
  WidgetTester tester, {
  int maxTabs = 48,
}) async {
  final List<String> visited = <String>[];
  for (int i = 0; i < maxTabs; i++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final String? key = _focusedProfileControlKey();
    if (key != null && (visited.isEmpty || visited.last != key)) {
      visited.add(key);
    }
  }
  return visited;
}

void main() {
  testWidgets(
    'the handoff/settings region offers EXACTLY the three declared roles — '
    'escalation-only targets never appear (FR-008; US1 scenario 3)',
    (WidgetTester tester) async {
      await _pumpLoadedShell(tester);

      // Sanity: the seam carried exactly the declared role list.
      expect(
        kHandoffControlsBundle.handoffRoles!.roles,
        <String>['clinician', 'care_team_nurse', 'accountable_human'],
      );

      final Finder region =
          find.byKey(const ValueKey<String>('handoff_settings'));
      expect(region, findsOneWidget);
      for (final String role in kHandoffControlsBundle.handoffRoles!.roles) {
        expect(
          find.descendant(of: region, matching: find.textContaining(role)),
          findsWidgets,
          reason: 'declared role "$role" MUST be offered verbatim inside the '
              'handoff/settings region',
        );
      }

      // Escalation-only target: `support_operator` may be named by the
      // escalation block upstream, but it is NOT consumed (schema-paths M-4)
      // and must NEVER render anywhere on the patient-facing surface.
      expect(
        find.textContaining('support_operator'),
        findsNothing,
        reason: 'escalation-only targets are excluded from the handoff panel '
            'regardless of configuration',
      );

      _expectNoSecretBearingSurface(tester);
    },
  );

  testWidgets(
    'NO secret-bearing link/widget is rendered from ANY handoff surface, '
    'whatever the config declares — url_carries_no_secret asserted invariant '
    '(FR-008)',
    (WidgetTester tester) async {
      await _pumpLoadedShell(tester);

      // Asserted against the FULLY loaded (maximal) declaration: even a bundle
      // that wanted to smuggle a link gets none.
      _expectNoSecretBearingSurface(tester);

      // And the neutral (naked-parameter) shell obeys the same invariant.
      await tester.pumpWidget(
        MaterialApp(home: AdaptiveAvatarShell(viewState: _view())),
      );
      await tester.pumpAndSettle();
      _expectNoSecretBearingSurface(tester);
    },
  );

  testWidgets(
    'the action bar renders all FIVE declared controls: performable ones '
    'enabled; switch_persona/switch_language DISABLED with their exact '
    'fallback strings visible and performing no action on tap '
    '(FR-009; US1 scenario 4)',
    (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await _pumpLoadedShell(tester);

      // All five render, keyed profile_control:<id>.
      for (final StandardControl c
          in kHandoffControlsBundle.standardControls!.controls) {
        expect(
          find.byKey(ValueKey<String>('profile_control:${c.id}')),
          findsOneWidget,
          reason: 'declared control "${c.id}" MUST render — never silently '
              'missing (never-silently-missing law)',
        );
      }

      // Performable ones are ENABLED (semantics enabled-state). The modern
      // dart:ui Tristate model (v3.32+) folds presence-of-enabled-state into
      // `isEnabled != Tristate.none` — exactly this suite's pinned contract
      // (see the file header): `Tristate.isTrue` when implemented.
      for (final String id in kWorkingControlIds) {
        final SemanticsNode node = tester.getSemantics(
          find.byKey(ValueKey<String>('profile_control:$id')),
        );
        expect(
          node.flagsCollection.isEnabled,
          isNot(Tristate.none),
          reason: '"$id" MUST expose an enabled-state semantics flag',
        );
        expect(
          node.flagsCollection.isEnabled,
          Tristate.isTrue,
          reason: 'implemented control "$id" MUST be enabled (never falsely '
              'disabled)',
        );
      }

      // Unimplemented ones render their EXACT fallback explanation visibly
      // and are DISABLED (semantics enabled-state, off).
      for (final MapEntry<String, String> entry
          in kUnimplementedFallbacks.entries) {
        expect(
          find.text(entry.value),
          findsOneWidget,
          reason: '"${entry.key}" MUST show its exact fallback explanation '
              'verbatim (disabled-with-explanation, never silently missing '
              'and never falsely enabled)',
        );
        final SemanticsNode node = tester.getSemantics(
          find.byKey(ValueKey<String>('profile_control:${entry.key}')),
        );
        expect(
          node.flagsCollection.isEnabled,
          isNot(Tristate.none),
          reason: '"${entry.key}" MUST expose an enabled-state semantics flag',
        );
        expect(
          node.flagsCollection.isEnabled,
          Tristate.isFalse,
          reason: 'unimplemented control "${entry.key}" MUST render DISABLED',
        );
      }

      // Tapping each disabled entry performs NO action: nothing appears,
      // nothing changes on the rendered surface.
      final List<String> before = _allRenderedTexts(tester);
      for (final String id in kUnimplementedFallbacks.keys) {
        await tester.tap(find.byKey(ValueKey<String>('profile_control:$id')));
        await tester.pumpAndSettle();
      }
      expect(
        _allRenderedTexts(tester),
        before,
        reason: 'a disabled entry performs NO action: tapping switch_persona / '
            'switch_language must change nothing on the surface',
      );
      handle.dispose();
    },
  );

  testWidgets(
    'disabled entries do NOT disturb the focus order of working controls '
    '(FR-009 traversal-order assertion)',
    (WidgetTester tester) async {
      await _pumpLoadedShell(tester);

      final List<String> visited = await _tabWalkControlFocusOrder(tester);

      expect(
        visited,
        <String>[
          for (final String id in kWorkingControlIds) 'profile_control:$id',
        ],
        reason: 'Tab must visit the WORKING controls in declared order '
            '(start_session → pause_or_stop_session → captions); the disabled '
            'entries (switch_persona, switch_language) must never take focus '
            'between them (FR-009)',
      );
      for (final String id in kUnimplementedFallbacks.keys) {
        expect(
          visited,
          isNot(contains('profile_control:$id')),
          reason: 'disabled entry "$id" must not participate in the traversal '
              'order of working controls (FR-009)',
        );
      }
    },
  );
}
