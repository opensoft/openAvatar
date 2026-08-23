// T009 — pure profile-bundle loader suite (feature 001-consume-profile-bundles).
//
// Exercises the ONE pure entry point `loadProfileBundle()` against the
// TEST-LOCAL fixture bundle under `test/fixtures/profiles/` (T008; expected
// outcome per fixture documented in its README):
//
//   * happy path — the medx-shaped bundle loads into its consumed subset;
//     asserted DEEPLY (persona identity, presentation allowlist in declared
//     order, patient-facing handoff roles exactly, closed-flag accessibility
//     baseline, the five-entry control bar with its implemented/fallback
//     capability split) plus a whole-config deep-equality replay anchor;
//   * EVERY structural negative fixture fires EXACTLY its typed subclass from
//     the sealed six-class taxonomy, asserted through STRUCTURED identity
//     fields (path / offending value / locator path / persona id+version),
//     never message string matching (SC-003);
//   * present-but-empty declarations LOAD as curated emptiness (FR-013)
//     while an empty supported-modes set stays fatal (analyze H1);
//   * the capability-table-dependent fatalities fire ONLY when the caller
//     injects the narrowing tables (data-model §3 amendment);
//   * determinism replay — identical bytes ⇒ deeply-equal configs and EQUAL
//     typed errors (SC-004, FR-004);
//   * the ABSENT vs present-empty distinction for the optional handoff block.
//
// Fixture bytes are read via dart:io File. Precedent: fixture_loader_test.dart
// et al. — tests MAY use dart:io because the import-split guard forbids only
// package:flutter directives and the determinism guard forbids only clock/
// entropy/network APIs (file reads are explicitly allowed); the loader itself
// receives decoded strings and stays filesystem-free.

import 'dart:io';

import 'package:avc_contracts/avc_contracts.dart';
import 'package:test/test.dart';

/// The client capability table shared by this suite (fixture README +
/// happy/profile.yaml header): start/pause/captions IMPLEMENTED;
/// switch_persona / switch_language deliberately UNIMPLEMENTED so their
/// required fallback explanations are exercised.
final Set<String> _implementedControlIds = <String>{
  'start_session',
  'pause_or_stop_session',
  'captions',
};

/// Read one file of the test-local profile bundle relative to the fixtures
/// root. Mirrors fixture_loader_test.dart's dual invocation-root resolution:
/// `dart test` in-package (CWD = packages/avc_contracts) and repo-root runs.
String _bundleYaml(String relPath) {
  final List<String> candidates = <String>[
    'test/fixtures/profiles/$relPath',
    'packages/avc_contracts/test/fixtures/profiles/$relPath',
  ];
  for (final String candidate in candidates) {
    if (FileSystemEntity.typeSync(candidate) !=
        FileSystemEntityType.notFound) {
      return File(candidate).readAsStringSync();
    }
  }
  fail('profile fixture "$relPath" not found; tried:\n'
      '  ${candidates.join('\n  ')}');
}

/// The SHIPPED catalog set of the test-local bundle: the single
/// `happy/persona-catalog.yaml`, keyed by its bundle-relative locator. Every
/// fixture that RETAINS a resolvable `persona_reference` must be loaded with
/// this map — persona resolution precedes the later blocks in the loader's
/// fixed validation order, so an omitted catalog would fire the dangling-
/// reference class instead of the defect under test.
Map<String, String> _shippedCatalogs() => <String, String>{
      'happy/persona-catalog.yaml': _bundleYaml('happy/persona-catalog.yaml'),
    };

/// Load the happy-path bundle with the suite's capability tables.
AvatarProfileConfig _loadHappy() => loadProfileBundle(
      profileYaml: _bundleYaml('happy/profile.yaml'),
      catalogs: _shippedCatalogs(),
      implementedControlIds: _implementedControlIds,
    );

/// Run [load], expecting EXACTLY the sealed subclass [E]; returns the caught
/// error for structured-field assertions. A bare (non-taxonomy) exception is
/// never swallowed here — it propagates and fails the test, which is the point
/// (the loader contract allows ONLY ProfileLoadError subtypes).
E catchLoadError<E extends ProfileLoadError>(
    AvatarProfileConfig Function() load) {
  try {
    load();
  } on ProfileLoadError catch (error) {
    expect(error, isA<E>(),
        reason: 'loader fired ${error.runtimeType} instead of $E — '
            '${error.message}');
    return error as E;
  }
  fail('expected loadProfileBundle to throw $E; it returned a config instead');
}

/// The DEEP expected result of loading happy/profile.yaml (consumed subset
/// only — every non-consumed block is ignored without effect). Const so the
/// determinism replay compares against one fixed anchor.
const AvatarProfileConfig _expectedHappyConfig = AvatarProfileConfig(
  profileId: 'medx_patient_intake_avatar_first',
  persona: ResolvedPersona(
      id: 'medx.patient_guide', version: 1, displayName: 'Patient Guide'),
  presentation: PresentationConfig(
    surfaceDefault: ProfilePresentationMode.work,
    supportedModes: <ProfilePresentationMode>[
      ProfilePresentationMode.conversation,
      ProfilePresentationMode.work,
    ],
  ),
  handoffRoles: HandoffRoleSet(roles: <String>[
    'clinician',
    'care_team_nurse',
    'accountable_human',
  ]),
  accessibilityBaseline: AccessibilityBaseline(flags: <AccessibilityFlag, bool>{
    AccessibilityFlag.reducedMotion: true,
    AccessibilityFlag.highContrast: true,
    AccessibilityFlag.captions: true,
  }),
  standardControls: StandardControlSet(controls: <StandardControl>[
    StandardControl(
        id: 'start_session',
        intentClass: 'session',
        isDeclaredRequired: true,
        implemented: true,
        fallbackExplanation: ''),
    StandardControl(
        id: 'pause_or_stop_session',
        intentClass: 'media',
        isDeclaredRequired: true,
        implemented: true,
        fallbackExplanation: ''),
    StandardControl(
        id: 'captions',
        intentClass: 'accessibility',
        isDeclaredRequired: true,
        implemented: true,
        fallbackExplanation: ''),
    StandardControl(
        id: 'switch_persona',
        intentClass: 'preference',
        isDeclaredRequired: true,
        implemented: false,
        fallbackExplanation:
            'expose disabled state with explanation when only one persona is '
            'approved'),
    StandardControl(
        id: 'switch_language',
        intentClass: 'communication',
        isDeclaredRequired: true,
        implemented: false,
        fallbackExplanation: 'expose handoff or unsupported-language state'),
  ]),
);

void main() {
  group('happy path — medx-shaped bundle loads into the consumed subset', () {
    final AvatarProfileConfig config = _loadHappy();

    test('root identity + resolved persona catalog entry', () {
      expect(config.profileId, 'medx_patient_intake_avatar_first');
      expect(
        config.persona,
        const ResolvedPersona(
            id: 'medx.patient_guide', version: 1, displayName: 'Patient Guide'),
      );
      expect(config.persona?.displayName, 'Patient Guide');
    });

    test('presentation: seeded work start inside the declared '
        '[conversation, work] allowlist, in declared order', () {
      expect(config.presentation, isNotNull);
      expect(config.presentation!.surfaceDefault,
          ProfilePresentationMode.work);
      expect(
        config.presentation!.supportedModes,
        equals(<ProfilePresentationMode>[
          ProfilePresentationMode.conversation,
          ProfilePresentationMode.work,
        ]),
      );
    });

    test('handoff roles are EXACTLY the patient-facing trio — '
        'the escalation-only support_operator target is ABSENT', () {
      expect(config.handoffRoles, isNotNull);
      expect(
        config.handoffRoles!.roles,
        equals(<String>['clinician', 'care_team_nurse', 'accountable_human']),
      );
      expect(config.handoffRoles!.roles, isNot(contains('support_operator')));
    });

    test('accessibility baseline seeds reduced_motion/high_contrast/captions '
        'true and NO other keys', () {
      expect(config.accessibilityBaseline, isNotNull);
      final Map<AccessibilityFlag, bool> flags =
          config.accessibilityBaseline!.flags;
      expect(
        flags,
        equals(<AccessibilityFlag, bool>{
          AccessibilityFlag.reducedMotion: true,
          AccessibilityFlag.highContrast: true,
          AccessibilityFlag.captions: true,
        }),
      );
      expect(flags.length, 3,
          reason: 'omitted flags must stay absent, not default-seeded');
    });

    test('standard controls: 5 entries; switch_persona/switch_language '
        'unimplemented WITH fallbacks; the rest implemented', () {
      expect(config.standardControls, isNotNull);
      final List<StandardControl> controls =
          config.standardControls!.controls;
      expect(controls.length, 5);

      final Map<String, StandardControl> byId = <String, StandardControl>{
        for (final StandardControl control in controls) control.id: control,
      };
      final Set<String> implementedIds = <String>{
        for (final StandardControl control in controls)
          if (control.implemented) control.id,
      };
      expect(implementedIds, equals(_implementedControlIds));

      for (final StandardControl control in controls) {
        expect(control.isDeclaredRequired, isTrue,
            reason: '${control.id}: every fixture entry declares required');
      }
      expect(byId['switch_persona']!.implemented, isFalse);
      expect(byId['switch_persona']!.fallbackExplanation,
          'expose disabled state with explanation when only one persona is '
          'approved');
      expect(byId['switch_language']!.implemented, isFalse);
      expect(byId['switch_language']!.fallbackExplanation,
          'expose handoff or unsupported-language state');
      for (final String id in _implementedControlIds) {
        expect(byId[id]!.implemented, isTrue, reason: id);
        expect(byId[id]!.fallbackExplanation, '',
            reason: '$id: implemented ⇒ no fallback carried');
      }
    });

    test('whole-config DEEP-EQUAL against the expected consumed subset', () {
      // Covers every field at once — including ORDER-SENSITIVE list equality
      // for supportedModes/roles/controls (FR-004 render-order stability).
      expect(config, equals(_expectedHappyConfig));
    });
  });

  group('negative fixtures fire EXACTLY their typed subclass (SC-003)', () {
    test('neg-malformed → ProfileParseError naming profile.yaml', () {
      final ProfileParseError error = catchLoadError<ProfileParseError>(
        () => loadProfileBundle(
          profileYaml: _bundleYaml('neg-malformed.yaml'),
          catalogs: const <String, String>{},
          implementedControlIds: _implementedControlIds,
        ),
      );
      expect(error.file, 'profile.yaml');
    });

    test('neg-missing-required-block → ProfileMissingFieldError at '
        'standard_controls', () {
      final ProfileMissingFieldError error =
          catchLoadError<ProfileMissingFieldError>(() => loadProfileBundle(
                profileYaml: _bundleYaml('neg-missing-required-block.yaml'),
                catalogs: _shippedCatalogs(),
                implementedControlIds: _implementedControlIds,
              ));
      expect(error.path, contains('standard_controls'));
      expect(error.expectedType, contains('List'));
    });

    test('neg-missing-profile-id → ProfileMissingFieldError at profile.id',
        () {
      final ProfileMissingFieldError error =
          catchLoadError<ProfileMissingFieldError>(() => loadProfileBundle(
                profileYaml: _bundleYaml('neg-missing-profile-id.yaml'),
                catalogs: const <String, String>{},
                implementedControlIds: _implementedControlIds,
              ));
      expect(error.path, contains('profile.id'));
      expect(error.expectedType, 'String');
    });

    test('neg-unknown-surface-default → ProfileUnknownValueError with the '
        'full emphasis vocabulary as accepted set', () {
      final ProfileUnknownValueError error =
          catchLoadError<ProfileUnknownValueError>(() => loadProfileBundle(
                profileYaml: _bundleYaml('neg-unknown-surface-default.yaml'),
                catalogs: _shippedCatalogs(),
                implementedControlIds: _implementedControlIds,
              ));
      expect(error.path, contains('surface_default'));
      expect(error.value, 'focus');
      expect(
        error.acceptedValues,
        equals(<String>['conversation', 'work', 'review']),
      );
    });

    test('neg-wrong-kind → wrong-document fatal ProfileUnknownValueError at '
        'kind', () {
      final ProfileUnknownValueError error =
          catchLoadError<ProfileUnknownValueError>(() => loadProfileBundle(
                profileYaml: _bundleYaml('neg-wrong-kind.yaml'),
                catalogs: const <String, String>{},
                implementedControlIds: _implementedControlIds,
              ));
      expect(error.path, 'kind');
      expect(error.value, 'some_other_kind');
      expect(error.acceptedValues,
          equals(<String>['xfactory_avatar_first_ui_profile']));
    });

    test('neg-dangling-catalog → ProfileDanglingReferenceError for the '
        'unshipped locator', () {
      final ProfileDanglingReferenceError error =
          catchLoadError<ProfileDanglingReferenceError>(() =>
              loadProfileBundle(
                profileYaml: _bundleYaml('neg-dangling-catalog.yaml'),
                catalogs: _shippedCatalogs(),
                implementedControlIds: _implementedControlIds,
              ));
      expect(error.locatorPath, 'missing/persona-catalog.yaml');
    });

    test('neg-unresolved-persona → ProfileUnresolvedPersonaError for '
        'medx.nobody v9', () {
      final ProfileUnresolvedPersonaError error =
          catchLoadError<ProfileUnresolvedPersonaError>(() =>
              loadProfileBundle(
                profileYaml: _bundleYaml('neg-unresolved-persona.yaml'),
                catalogs: _shippedCatalogs(),
                implementedControlIds: _implementedControlIds,
              ));
      expect(error.personaId, 'medx.nobody');
      expect(error.personaVersion, 9);
      expect(error.catalogPath, 'happy/persona-catalog.yaml');
    });

    test('neg-empty-supported-modes → FATAL ProfileUnknownValueError '
        '(start ∉ ∅, analyze H1) with the EMPTY declared set', () {
      final ProfileUnknownValueError error =
          catchLoadError<ProfileUnknownValueError>(() => loadProfileBundle(
                profileYaml: _bundleYaml('neg-empty-supported-modes.yaml'),
                catalogs: _shippedCatalogs(),
                implementedControlIds: _implementedControlIds,
              ));
      expect(error.path, contains('surface_default'));
      expect(error.value, 'work');
      expect(error.acceptedValues, isEmpty,
          reason: 'the accepted vocabulary IS the empty declared set');
    });
  });

  group('present-but-empty declarations load as curated emptiness (FR-013)',
      () {
    test('neg-empty-handoff-roles → LOADS; handoffRoles NON-NULL, zero roles',
        () {
      final AvatarProfileConfig config = loadProfileBundle(
        profileYaml: _bundleYaml('neg-empty-handoff-roles.yaml'),
        catalogs: _shippedCatalogs(),
        implementedControlIds: _implementedControlIds,
      );
      expect(config.handoffRoles, isNotNull);
      expect(config.handoffRoles!.roles, isEmpty);
    });

    test('neg-empty-standard-controls → LOADS; standardControls NON-NULL, '
        'zero controls', () {
      final AvatarProfileConfig config = loadProfileBundle(
        profileYaml: _bundleYaml('neg-empty-standard-controls.yaml'),
        catalogs: _shippedCatalogs(),
        implementedControlIds: _implementedControlIds,
      );
      expect(config.standardControls, isNotNull);
      expect(config.standardControls!.controls, isEmpty);
    });
  });

  group('capability-table-dependent fatalities (data-model §3 amendment)', () {
    test('neg-weakening-a11y-seed loads under DEFAULT params; fires '
        'ProfileInvalidValueError when the neutral table says '
        'reduced_motion=true', () {
      final AvatarProfileConfig lenient = loadProfileBundle(
        profileYaml: _bundleYaml('neg-weakening-a11y-seed.yaml'),
        catalogs: _shippedCatalogs(),
        implementedControlIds: _implementedControlIds,
      );
      expect(lenient.accessibilityBaseline!.flags, isNotNull);

      final ProfileInvalidValueError error =
          catchLoadError<ProfileInvalidValueError>(() => loadProfileBundle(
                profileYaml: _bundleYaml('neg-weakening-a11y-seed.yaml'),
                catalogs: _shippedCatalogs(),
                implementedControlIds: _implementedControlIds,
                neutralA11yDefaults: <AccessibilityFlag, bool>{
                  AccessibilityFlag.reducedMotion: true,
                },
              ));
      expect(error.path, contains('reduced_motion'));
      expect(error.neutralDefault, 'true');
    });

    test('neg-unperformable-start-emphasis loads under DEFAULT params; fires '
        'ProfileUnknownValueError when performableEmphases excludes review',
        () {
      final AvatarProfileConfig lenient = loadProfileBundle(
        profileYaml: _bundleYaml('neg-unperformable-start-emphasis.yaml'),
        catalogs: _shippedCatalogs(),
        implementedControlIds: _implementedControlIds,
      );
      expect(lenient.presentation!.surfaceDefault,
          ProfilePresentationMode.review);

      final ProfileUnknownValueError error =
          catchLoadError<ProfileUnknownValueError>(() => loadProfileBundle(
                profileYaml: _bundleYaml('neg-unperformable-start-emphasis.yaml'),
                catalogs: _shippedCatalogs(),
                implementedControlIds: _implementedControlIds,
                performableEmphases: <ProfilePresentationMode>{
                  ProfilePresentationMode.conversation,
                  ProfilePresentationMode.work,
                },
              ));
      expect(error.path, contains('surface_default'));
      expect(error.value, 'review');
      expect(error.acceptedValues, equals(<String>['conversation', 'work']),
          reason: 'accepted vocabulary = the client-performable set, in '
              'canonical enum order');
    });
  });

  group('determinism replay (SC-004 / FR-004)', () {
    test('loading the happy bundle TWICE yields deeply-equal configs', () {
      final AvatarProfileConfig first = _loadHappy();
      final AvatarProfileConfig second = _loadHappy();
      expect(first, equals(second));
      expect(second, equals(_expectedHappyConfig));
    });

    test('two identical failing loads yield EQUAL typed errors', () {
      ProfileLoadError catchOnce() => catchLoadError<ProfileDanglingReferenceError>(
          () => loadProfileBundle(
                profileYaml: _bundleYaml('neg-dangling-catalog.yaml'),
                catalogs: _shippedCatalogs(),
                implementedControlIds: _implementedControlIds,
              ));
      final ProfileLoadError first = catchOnce();
      final ProfileLoadError second = catchOnce();
      expect(first, equals(second));
      expect(first.hashCode, second.hashCode);
    });
  });

  group('ABSENT vs present-empty handoff distinction (FR-002/FR-013)', () {
    test('removing the WHOLE handoff block from the happy document yields '
        'handoffRoles NULL — distinct from the loaded-but-empty variant', () {
      final String happyYaml = _bundleYaml('happy/profile.yaml');
      final int cut = happyYaml.indexOf('\nhandoff:');
      expect(cut, greaterThan(0), reason: 'precondition: the happy fixture '
          'carries a top-level handoff block');
      final String stripped = happyYaml.substring(0, cut);
      expect(stripped.contains('url_carries_no_secret'), isFalse,
          reason: 'sanity: the mutation really removed the block');

      final AvatarProfileConfig config = loadProfileBundle(
        profileYaml: stripped,
        catalogs: _shippedCatalogs(),
        implementedControlIds: _implementedControlIds,
      );
      expect(config.handoffRoles, isNull);
      expect(_loadHappy().handoffRoles, isNotNull,
          reason: 'contrast: the untouched happy path curates a role set');
    });
  });

  group('capability defaults — null tables mean the FULL vocabulary today',
      () {
    test('a review-declared STARTING emphasis loads WITHOUT injected tables '
        '(reuse of neg-unperformable-start-emphasis)', () {
      final AvatarProfileConfig config = loadProfileBundle(
        profileYaml: _bundleYaml('neg-unperformable-start-emphasis.yaml'),
        catalogs: _shippedCatalogs(),
        implementedControlIds: _implementedControlIds,
      );
      expect(config.presentation, isNotNull);
      expect(config.presentation!.surfaceDefault,
          ProfilePresentationMode.review);
      expect(config.presentation!.supportedModes,
          equals(<ProfilePresentationMode>[ProfilePresentationMode.review]));
    });

    test('explicitly injecting the full three-member performable set also '
        'loads it — the fatality comes from exclusion, not injection', () {
      final AvatarProfileConfig config = loadProfileBundle(
        profileYaml: _bundleYaml('neg-unperformable-start-emphasis.yaml'),
        catalogs: _shippedCatalogs(),
        implementedControlIds: _implementedControlIds,
        performableEmphases: ProfilePresentationMode.values.toSet(),
      );
      expect(config.presentation!.surfaceDefault,
          ProfilePresentationMode.review);
    });
  });
}
