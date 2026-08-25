// The lab-only demo profile bundle: it loads through PRODUCTION's seam, it
// carries the demo's identity as DATA, and it leaves naked mode untouched
// (change harden-patient-intake-demo-release §§ 4.2 / 4.6).
//
// WHAT THIS PROVES
//
//   1. The shipped bundle at `packages/app/demo/profile/` LOADS through the
//      harness boot path, which is production's own `resolveProfileBoot`
//      decision seam over a directory-backed AssetBundle.
//   2. The demo's persona identity, presentation, handoff roles and declared
//      controls come FROM THE BUNDLE FILES: the expected values are read out of
//      the YAML in this test, never restated here — so this suite cannot pass by
//      agreeing with a constant in the client (or in itself).
//   3. The ABSENT-versus-INVALID distinction holds for the disk bundle exactly
//      as it holds for a packaged one: a missing document ⇒ NAKED (a valid
//      configuration), a malformed document or a dangling catalog locator ⇒ the
//      EXACT typed error, fail closed, nothing applied.
//   4. NAKED MODE IS UNCHANGED (§4.6): under the demo bundle the composed
//      initial session state is EQUAL to `m0InitialSessionState()` — the bundle
//      declares the neutral starting emphasis — so folding any deterministic
//      seed from it is identical to the naked fold that `gate-intake-conformance`
//      declares, and the a11y toggle seeds stay empty.
//
// VM-only: reads the bundle from disk (`dart:io`).
@TestOn('vm')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yaml/yaml.dart' show YamlList, YamlMap, loadYaml;

import 'package:avc_contracts/avc_contracts.dart'
    show
        AvatarProfileConfig,
        ProfileDanglingReferenceError,
        ProfileParseError,
        ProfilePresentationMode,
        StandardControl;
import 'package:avc_session/avc_session.dart'
    show PresentationMode, SessionState, m0InitialSessionState;

import 'package:app/avatar_profile.dart'
    show a11yToggleSeedsOf, avatarProfileProvider;
import 'package:app/main.dart'
    show ProfileBootInvalid, ProfileBootLoaded, ProfileBootNaked, ProfileBootOutcome;
import 'package:app/main_lab.dart'
    show resolveLabDemoProfileBootIn, resolveLabDemoProfileDirectory;
import 'package:app/session_notifier.dart' show sessionInitialStateProvider;

/// The shipped bundle root, resolved by the harness's own candidate list.
Directory _bundleRoot() {
  final Directory? root = resolveLabDemoProfileDirectory();
  expect(
    root,
    isNotNull,
    reason: 'the lab demo profile bundle must ship at packages/app/demo/profile',
  );
  return root!;
}

YamlMap _yamlMapOf(File file) => loadYaml(file.readAsStringSync()) as YamlMap;

void main() {
  test('the shipped demo bundle loads through the production boot seam', () async {
    final ProfileBootOutcome outcome =
        await resolveLabDemoProfileBootIn(_bundleRoot());
    expect(
      outcome,
      isA<ProfileBootLoaded>(),
      reason: 'the shipped demo bundle must be VALID; a defect here would fail '
          'the harness closed at launch',
    );
  });

  test('persona identity comes from the bundle catalog, not from code', () async {
    final Directory root = _bundleRoot();
    final YamlMap profile = _yamlMapOf(File('${root.path}/profile.yaml'));
    final YamlMap reference = profile['persona_reference'] as YamlMap;
    final YamlMap catalog = _yamlMapOf(
      File('${root.path}/${reference['catalog_locator'] as String}'),
    );
    final YamlList personas =
        (catalog['catalog'] as YamlMap)['personas'] as YamlList;
    final YamlMap entry = personas.single as YamlMap;

    final ProfileBootOutcome outcome = await resolveLabDemoProfileBootIn(root);
    final AvatarProfileConfig config =
        (outcome as ProfileBootLoaded).config;

    expect(config.persona, isNotNull);
    expect(config.persona!.id, reference['persona_id']);
    expect(config.persona!.id, entry['id']);
    expect(config.persona!.version, entry['version']);
    expect(config.persona!.displayName, entry['display_name']);
  });

  test('presentation, handoff and controls come from the bundle', () async {
    final Directory root = _bundleRoot();
    final YamlMap profile = _yamlMapOf(File('${root.path}/profile.yaml'));
    final YamlMap presentation = profile['presentation'] as YamlMap;
    final YamlList declaredRoles =
        (profile['handoff'] as YamlMap)['roles'] as YamlList;
    final YamlList declaredControls = profile['standard_controls'] as YamlList;

    final AvatarProfileConfig config =
        ((await resolveLabDemoProfileBootIn(root)) as ProfileBootLoaded).config;

    expect(
      config.presentation!.surfaceDefault.name,
      presentation['surface_default'],
    );
    expect(
      config.presentation!.supportedModes
          .map((ProfilePresentationMode m) => m.name)
          .toList(),
      (presentation['presentation_modes'] as YamlList).toList(),
    );
    expect(config.handoffRoles!.roles, declaredRoles.toList());
    expect(
      config.standardControls!.controls
          .map((StandardControl c) => c.id)
          .toList(),
      declaredControls
          .map((dynamic c) => (c as YamlMap)['id'] as String)
          .toList(),
      reason: 'declared controls are rendered in DECLARED order',
    );

    // The capability split is honest: the client's three implemented controls
    // are enabled; every other declared control carries the explanation the
    // action bar renders it disabled with (never silently absent).
    for (final StandardControl control in config.standardControls!.controls) {
      if (!control.implemented) {
        expect(
          control.fallbackExplanation,
          isNotEmpty,
          reason: 'unimplemented control ${control.id} must declare a fallback',
        );
      }
    }
    expect(
      config.standardControls!.controls
          .where((StandardControl c) => c.implemented),
      isNotEmpty,
    );
  });

  test('ABSENT bundle document ⇒ NAKED (a valid configuration)', () async {
    final Directory empty = Directory.systemTemp.createTempSync('lab-demo-absent');
    addTearDown(() => empty.deleteSync(recursive: true));

    expect(
      await resolveLabDemoProfileBootIn(empty),
      isA<ProfileBootNaked>(),
      reason: 'an absent document selects the neutral defaults, never an error',
    );
  });

  test('INVALID bundle ⇒ fail closed with the EXACT typed error', () async {
    final Directory malformed =
        Directory.systemTemp.createTempSync('lab-demo-malformed');
    addTearDown(() => malformed.deleteSync(recursive: true));
    File('${malformed.path}/profile.yaml')
        .writeAsStringSync('kind: [unclosed\n');

    final ProfileBootOutcome parseOutcome =
        await resolveLabDemoProfileBootIn(malformed);
    expect(parseOutcome, isA<ProfileBootInvalid>());
    expect(
      (parseOutcome as ProfileBootInvalid).error,
      isA<ProfileParseError>(),
    );

    // A PRESENT document whose declared catalog is not shipped in the bundle is
    // the dangling-reference class — distinct from ABSENT, distinct from parse.
    final Directory dangling =
        Directory.systemTemp.createTempSync('lab-demo-dangling');
    addTearDown(() => dangling.deleteSync(recursive: true));
    final Directory shipped = _bundleRoot();
    File('${dangling.path}/profile.yaml').writeAsStringSync(
      File('${shipped.path}/profile.yaml').readAsStringSync(),
    );

    final ProfileBootOutcome danglingOutcome =
        await resolveLabDemoProfileBootIn(dangling);
    expect(danglingOutcome, isA<ProfileBootInvalid>());
    expect(
      (danglingOutcome as ProfileBootInvalid).error,
      isA<ProfileDanglingReferenceError>(),
    );
  });

  test(
    '§4.6 naked mode unchanged: the demo bundle composes the SAME initial '
    'session state, so every fold matches naked mode',
    () async {
      final AvatarProfileConfig config =
          ((await resolveLabDemoProfileBootIn(_bundleRoot())) as ProfileBootLoaded)
              .config;

      final ProviderContainer container = ProviderContainer(
        overrides: <Override>[
          avatarProfileProvider.overrideWithValue(config),
        ],
      );
      addTearDown(container.dispose);

      final SessionState seeded = container.read(sessionInitialStateProvider);
      expect(
        seeded.viewState.presentationMode,
        PresentationMode.conversation,
        reason: 'the demo bundle declares the NEUTRAL starting emphasis',
      );
      expect(
        seeded,
        m0InitialSessionState(),
        reason: 'the composed initial state is byte-equivalent to naked mode, '
            'so folding any deterministic seed from it reproduces exactly the '
            'view-state gate-intake-conformance declares',
      );

      // The a11y baseline seeds NO user-facing toggle away from its neutral
      // default (the four toggle flags are deliberately not declared), so the
      // demo's first frame is comparable with the existing goldens.
      expect(a11yToggleSeedsOf(config), isEmpty);
    },
  );
}
