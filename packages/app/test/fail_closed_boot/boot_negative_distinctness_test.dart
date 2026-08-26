// Negative-distinctness boot tests (T025 — US3; SC-003; FR-003; US3 scenarios
// 1–3).
//
// EACH structural negative fixture drives the production BOOT DECISION SEAM
// (`resolveProfileBoot` — the extracted main() probe, byte-identical
// behavior) to ITS OWN typed subclass from the sealed six-class taxonomy:
//
//   * asserted at the OUTCOME level: the result is [ProfileBootInvalid]
//     wrapping EXACTLY the fixture's typed class — never [ProfileBootLoaded]
//     (no configuration object escapes an invalid bundle) and never
//     [ProfileBootNaked] (present-but-invalid is not absence);
//   * structured identity fields (path / offending value / locator /
//     persona id+version) are spot-checked per class, never message string
//     matching (SC-003 discipline, mirroring the T009 loader suite);
//   * across ALL cases the human-readable failure messages are pairwise
//     DISTINCT (SC-003: every negative class names its own defect);
//   * the two capability-table-dependent fatalities fire ONLY under their
//     injected tables passed THROUGH THE SAME SEAM (production passes null;
//     see resolveProfileBoot's optional parameters).
//
// Fixture bytes live test-locally under
// packages/avc_contracts/test/fixtures/profiles/ (T008; expected outcome per
// fixture documented in its README) and are read via dart:io dual-root
// resolution mirroring the T009 suite.

// VM-ONLY (change harden-patient-intake-demo-release, design D5): this library
// imports `dart:io`, which does not exist on the browser platforms.
// `@TestOn('vm')` is evaluated BEFORE a suite is compiled — unlike a tag filter
// such as `-x golden`, which is applied only AFTER — so the web leg SKIPS this
// library instead of failing to compile it. Inert on the Linux and Windows VM
// legs, which run it exactly as they did before.
@TestOn('vm')
library;

import 'package:flutter_test/flutter_test.dart';

import 'package:avc_contracts/avc_contracts.dart'
    show
        AccessibilityFlag,
        ProfileDanglingReferenceError,
        ProfileInvalidValueError,
        ProfileLoadError,
        ProfileMissingFieldError,
        ProfilePresentationMode,
        ProfileUnknownValueError,
        ProfileUnresolvedPersonaError;

import 'package:app/main.dart';

import 'boot_test_support.dart';

/// One structural negative driven through the boot seam.
class _NegativeCase {
  const _NegativeCase(
    this.fixtureName,
    this.defectSummary, {
    this.performableEmphases,
    this.neutralA11yDefaults,
    required this.expectedClassName,
    required this.verifyTypedFields,
  });

  /// Fixture file under the fixtures bundle root.
  final String fixtureName;

  /// The demonstrated defect, for the test name.
  final String defectSummary;

  /// Injected client-performable emphasis vocabulary (production passes null).
  final Set<ProfilePresentationMode>? performableEmphases;

  /// Injected neutral a11y-default table (production passes null).
  final Map<AccessibilityFlag, bool>? neutralA11yDefaults;

  /// The EXACT sealed subclass the seam must produce.
  final String expectedClassName;

  /// Structured identity spot-checks (never message string matching).
  final void Function(ProfileLoadError error) verifyTypedFields;

  Future<ProfileBootOutcome> resolve() => resolveProfileBoot(
        profileBundleAsset(profileFixtureYaml(fixtureName)),
        performableEmphases: performableEmphases,
        neutralA11yDefaults: neutralA11yDefaults,
      );
}

/// The nine structural negatives of SC-003's conformance matrix, each with its
/// expected typed subclass and structured identity assertions.
final List<_NegativeCase> _kNegativeCases = <_NegativeCase>[
  _NegativeCase(
    'neg-missing-required-block.yaml',
    'required top-level standard_controls block absent entirely',
    expectedClassName: 'ProfileMissingFieldError',
    verifyTypedFields: (ProfileLoadError e) =>
        expect((e as ProfileMissingFieldError).path, 'standard_controls'),
  ),
  _NegativeCase(
    'neg-missing-profile-id.yaml',
    'profile block present, required id key absent',
    expectedClassName: 'ProfileMissingFieldError',
    verifyTypedFields: (ProfileLoadError e) =>
        expect((e as ProfileMissingFieldError).path, 'profile.id'),
  ),
  _NegativeCase(
    'neg-unknown-surface-default.yaml',
    'surface_default outside the schema emphasis enum',
    expectedClassName: 'ProfileUnknownValueError',
    verifyTypedFields: (ProfileLoadError e) {
      final ProfileUnknownValueError unknown = e as ProfileUnknownValueError;
      expect(unknown.path, 'presentation.surface_default');
      expect(unknown.value, 'focus');
      expect(unknown.acceptedValues,
          <String>['conversation', 'work', 'review']);
    },
  ),
  _NegativeCase(
    'neg-wrong-kind.yaml',
    'wrong document kind (fail-closed kind convention)',
    expectedClassName: 'ProfileUnknownValueError',
    verifyTypedFields: (ProfileLoadError e) {
      final ProfileUnknownValueError unknown = e as ProfileUnknownValueError;
      expect(unknown.path, 'kind');
      expect(unknown.value, 'some_other_kind');
    },
  ),
  _NegativeCase(
    'neg-dangling-catalog.yaml',
    'catalog_locator names a file not shipped in the bundle',
    expectedClassName: 'ProfileDanglingReferenceError',
    verifyTypedFields: (ProfileLoadError e) => expect(
        (e as ProfileDanglingReferenceError).locatorPath,
        'missing/persona-catalog.yaml'),
  ),
  _NegativeCase(
    'neg-unresolved-persona.yaml',
    'catalog resolves but carries no medx.nobody v9',
    expectedClassName: 'ProfileUnresolvedPersonaError',
    verifyTypedFields: (ProfileLoadError e) {
      final ProfileUnresolvedPersonaError unresolved =
          e as ProfileUnresolvedPersonaError;
      expect(unresolved.personaId, 'medx.nobody');
      expect(unresolved.personaVersion, 9);
    },
  ),
  _NegativeCase(
    'neg-empty-supported-modes.yaml',
    'starting emphasis outside an EMPTY declared set (auto-fatal)',
    expectedClassName: 'ProfileUnknownValueError',
    verifyTypedFields: (ProfileLoadError e) {
      final ProfileUnknownValueError unknown = e as ProfileUnknownValueError;
      expect(unknown.path, 'presentation.surface_default');
      expect(unknown.acceptedValues, isEmpty,
          reason: 'the declared set is empty and renders honestly as such');
    },
  ),
  _NegativeCase(
    'neg-weakening-a11y-seed.yaml',
    'reduced_motion seeded false below its TRUE neutral default '
    '(tightening law; injected neutral table)',
    neutralA11yDefaults: <AccessibilityFlag, bool>{
      AccessibilityFlag.reducedMotion: true,
    },
    expectedClassName: 'ProfileInvalidValueError',
    verifyTypedFields: (ProfileLoadError e) {
      final ProfileInvalidValueError invalid = e as ProfileInvalidValueError;
      expect(invalid.path, 'accessibility_baseline.reduced_motion');
      expect(invalid.neutralDefault, 'true');
    },
  ),
  _NegativeCase(
    'neg-unperformable-start-emphasis.yaml',
    'STARTING emphasis review outside the injected performable vocabulary '
    '(fatal start-only rule)',
    performableEmphases: <ProfilePresentationMode>{
      ProfilePresentationMode.conversation,
      ProfilePresentationMode.work,
    },
    expectedClassName: 'ProfileUnknownValueError',
    verifyTypedFields: (ProfileLoadError e) {
      final ProfileUnknownValueError unknown = e as ProfileUnknownValueError;
      expect(unknown.path, 'presentation.surface_default');
      expect(unknown.value, 'review');
      expect(unknown.acceptedValues, <String>['conversation', 'work']);
    },
  ),
];

void main() {
  for (final _NegativeCase negative in _kNegativeCases) {
    test(
      '${negative.fixtureName} drives the boot seam to '
      '${negative.expectedClassName}: ${negative.defectSummary}',
      () async {
        final ProfileBootOutcome outcome = await negative.resolve();

        // NOTHING APPLIED: the outcome is INVALID-typed — never LOADED (no
        // configuration object escapes an invalid bundle) and never NAKED (the
        // bundle was present); the shell therefore never mounts (FR-003).
        expect(outcome, isA<ProfileBootInvalid>(),
            reason: 'fail closed: no partial configuration may be applied');
        final ProfileBootInvalid invalid = outcome as ProfileBootInvalid;

        // ITS typed subclass — exact class match at the outcome level.
        expect(invalid.error.runtimeType.toString(), negative.expectedClassName,
            reason: '${invalid.error.runtimeType} fired instead of '
                '${negative.expectedClassName}');
        negative.verifyTypedFields(invalid.error);

        // Human-readable startup detail exists (SC-003 rendering half).
        expect(invalid.error.message, isNotEmpty);
      },
    );
  }

  test(
    'every negative class produces a pairwise-DISTINCT human-readable '
    'startup failure (SC-003)',
    () async {
      final Set<String> messages = <String>{};
      for (final _NegativeCase negative in _kNegativeCases) {
        final ProfileBootOutcome outcome = await negative.resolve();
        messages.add((outcome as ProfileBootInvalid).error.message);
      }
      expect(messages.length, _kNegativeCases.length,
          reason: 'each negative class must name its own distinct defect');
    },
  );
}
