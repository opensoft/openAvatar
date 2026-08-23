// T026 — profile-bundle loader CI gate (feature 001-consume-profile-bundles;
// research R7; governance G2.1).
//
// Replays EVERY fixture of the TEST-LOCAL bundle under
// test/fixtures/profiles/ (T008; expected outcome per fixture documented in
// its README) through the ONE pure loader entry point loadProfileBundle()
// and asserts each declared outcome EXACTLY:
//
//   * happy path — deep-equal against the expected consumed-subset config
//     (the same anchor as the T009 suite);
//   * every structural negative fires EXACTLY its typed subclass from the
//     sealed six-class taxonomy, asserted through STRUCTURED identity fields
//     (path / offending value / locator path / persona id+version), never
//     message string matching (SC-003);
//   * present-but-empty declarations LOAD as curated emptiness (FR-013);
//   * the capability-table-dependent fatalities fire ONLY under their
//     injected tables AND both fixtures LOAD under default tables
//     (data-model §3 amendment);
//   * determinism replay — identical bytes ⇒ deeply-equal configs and EQUAL
//     typed errors (SC-004, FR-004).
//
// This gate drives ONLY the public loader surface (loader-api.md lists this
// tool among its consumers). The loader itself stays filesystem-free: THIS
// file reads the committed fixture bytes (dart:io is tool/test-side only —
// the import-split guard forbids package:flutter, not dart:io file reads)
// and hands them to the pure function.
//
// FAIL-CLOSED: exits non-zero if ANY case's outcome disagrees with its
// declaration, or if the fixture bundle cannot be read at all. Exit codes:
//   0 — every case agrees;  1 — at least one case disagrees;  2 — setup
// failure (missing/unreadable fixture). Same convention as the sibling gates.
//
// OFFLINE + deterministic: reads only committed test-local fixtures,
// evaluates in-process, opens no network resource, reads no clock/entropy.
// Wired into `melos run ci` as `gate-profile-loader` (T027), positioned
// immediately after gate-schema-conformance in BOTH the `ci` and
// `ci-agnostic` sequences.
//
// Usage:
//   dart run packages/avc_contracts/tool/profile_loader_gate.dart

import 'dart:io';

import 'package:avc_contracts/avc_contracts.dart';

/// Bundle-relative locator of the happy-path profile document.
const String _kHappyProfile = 'happy/profile.yaml';

/// Bundle-relative locator of the shipped persona catalog.
const String _kHappyCatalog = 'happy/persona-catalog.yaml';

/// Every fixture the gate replays, relative to the bundle root. Read ONCE up
/// front so a missing fixture is a hard setup failure (exit 2) rather than a
/// per-case verdict, and so the determinism replay compares loads of
/// IDENTICAL bytes (FR-004).
const List<String> _fixturePaths = <String>[
  _kHappyProfile,
  _kHappyCatalog,
  'neg-malformed.yaml',
  'neg-missing-required-block.yaml',
  'neg-missing-profile-id.yaml',
  'neg-unknown-surface-default.yaml',
  'neg-wrong-kind.yaml',
  'neg-dangling-catalog.yaml',
  'neg-unresolved-persona.yaml',
  'neg-empty-supported-modes.yaml',
  'neg-empty-handoff-roles.yaml',
  'neg-empty-standard-controls.yaml',
  'neg-weakening-a11y-seed.yaml',
  'neg-unperformable-start-emphasis.yaml',
];

/// The client capability table shared across the gate (mirrors the T009 suite
/// + the happy fixture header): start_session / pause_or_stop_session /
/// captions IMPLEMENTED; switch_persona / switch_language deliberately
/// UNIMPLEMENTED so their loader-required fallback explanations are exercised.
final Set<String> _implementedControlIds = <String>{
  'start_session',
  'pause_or_stop_session',
  'captions',
};

/// The DEEP expected result of loading `happy/profile.yaml` (consumed subset
/// only — every non-consumed block is ignored without effect). Byte-for-byte
/// the T009 suite's expected-config anchor; const so the determinism replay
/// compares against one fixed value.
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

/// One replayed case's outcome. [detail] is null when the case's verdict
/// agrees with its declaration, else a description naming what was expected
/// and what fired instead (SC-003 human-readability, gate edition).
class GateCaseResult {
  const GateCaseResult({required this.name, this.detail});

  /// Stable, human-readable case identifier (printed one-per-line).
  final String name;

  /// null ⇒ PASS; non-null ⇒ the mismatch description.
  final String? detail;

  bool get ok => detail == null;
}

/// A single case body: null ⇒ PASS, non-null ⇒ FAIL detail.
typedef GateCheck = String? Function();

void main() {
  final Map<String, String> fixtures;
  try {
    fixtures = _readFixtures();
  } on Object catch (error) {
    stderr.writeln('gate-profile-loader: FAILED to run — $error');
    exitCode = 2;
    return;
  }

  final List<GateCaseResult> results = _replay(fixtures);

  // One line per case, in deterministic declaration order.
  for (final GateCaseResult result in results) {
    stdout.writeln(result.ok
        ? '  [PASS] ${result.name}'
        : '  [FAIL] ${result.name} — ${result.detail}');
  }

  final List<GateCaseResult> failures =
      results.where((GateCaseResult result) => !result.ok).toList();
  if (failures.isEmpty) {
    stdout.writeln(
      'gate-profile-loader: OK — all ${results.length} cases agree with their '
      'declared loader outcome (T008 fixture replay; SC-003/SC-004).',
    );
    return;
  }
  stderr.writeln(
    'gate-profile-loader: FAILED — ${failures.length}/${results.length} '
    'case(s) disagree:',
  );
  for (final GateCaseResult failure in failures) {
    stderr.writeln('  - ${failure.name}: ${failure.detail}');
  }
  exitCode = 1;
}

/// Read every [_fixturePaths] member across BOTH invocation roots:
/// repo-root runs (`dart run packages/avc_contracts/tool/…`, CWD = workspace
/// root — how melos invokes it) and in-package runs (CWD =
/// packages/avc_contracts). Throws StateError naming every tried path when a
/// fixture is absent — that is fail-closed setup, exit 2.
Map<String, String> _readFixtures() {
  const List<String> roots = <String>[
    'packages/avc_contracts/test/fixtures/profiles/',
    'test/fixtures/profiles/',
  ];
  final Map<String, String> fixtures = <String, String>{};
  for (final String relPath in _fixturePaths) {
    String? source;
    for (final String root in roots) {
      final File candidate = File('$root$relPath');
      if (candidate.existsSync()) {
        source = candidate.readAsStringSync();
        break;
      }
    }
    if (source == null) {
      throw StateError(
        'profile fixture "$relPath" not found; tried:\n'
        '  ${roots.map((String root) => '$root$relPath').join('\n  ')}',
      );
    }
    fixtures[relPath] = source;
  }
  return fixtures;
}

/// The SHIPPED catalog set of the test-local bundle keyed by its
/// bundle-relative locator. Every fixture that RETAINS a resolvable
/// `persona_reference` must be loaded with this map — persona resolution
/// precedes the later blocks in the loader's fixed validation order, so an
/// omitted catalog would fire the dangling-reference class instead of the
/// defect under test (mirrors the T009 suite).
Map<String, String> _shippedCatalogs(Map<String, String> fx) =>
    <String, String>{_kHappyCatalog: fx[_kHappyCatalog]!};

/// Load the happy-path bundle with the gate's capability tables.
AvatarProfileConfig _loadHappy(Map<String, String> fx) => loadProfileBundle(
      profileYaml: fx[_kHappyProfile]!,
      catalogs: _shippedCatalogs(fx),
      implementedControlIds: _implementedControlIds,
    );

/// Run [load], requiring EXACTLY the sealed subclass [E] whose structured
/// identity fields satisfy [identity]. Returns null on agreement, else the
/// FAIL detail. A bare (non-taxonomy) exception propagates — the loader
/// contract allows ONLY ProfileLoadError subtypes, so one escaping here fails
/// loudly through the case runner below.
String? _expectExactError<E extends ProfileLoadError>(
  AvatarProfileConfig Function() load,
  bool Function(E error) identity,
  String identityDescription,
) {
  try {
    load();
  } on E catch (error) {
    if (!identity(error)) {
      return 'fired $E but identity drifted ($identityDescription): $error';
    }
    return null;
  } on ProfileLoadError catch (error) {
    return 'fired ${error.runtimeType} instead of $E — ${error.message}';
  }
  return 'loaded a config instead of throwing $E';
}

/// Run one case body, converting an unexpected exception into that case's
/// FAIL detail — conversion, not suppression: it is reported by name and
/// counted toward the non-zero exit.
GateCaseResult _runCase(String name, GateCheck check) {
  try {
    return GateCaseResult(name: name, detail: check());
  } on Object catch (error) {
    return GateCaseResult(name: name, detail: 'unexpected exception — $error');
  }
}

/// Replay the full declared outcome matrix over the preloaded [fx] fixture
/// bytes. Case order mirrors the fixture README: happy path, structural
/// negatives, curated empties, capability-table fatalities, determinism.
List<GateCaseResult> _replay(Map<String, String> fx) {
  final List<GateCaseResult> results = <GateCaseResult>[];

  void add(String name, GateCheck check) => results.add(_runCase(name, check));

  // --- Happy path ----------------------------------------------------------
  add('happy path deep-equals the expected consumed-subset config', () {
    final AvatarProfileConfig actual = _loadHappy(fx);
    if (actual != _expectedHappyConfig) {
      return 'config drift against the T009 anchor — actual: $actual';
    }
    return null;
  });

  // --- Structural negatives: EXACT typed subclasses (SC-003) ---------------
  add('neg-malformed fires EXACTLY ProfileParseError', () {
    return _expectExactError<ProfileParseError>(
      () => loadProfileBundle(
        profileYaml: fx['neg-malformed.yaml']!,
        catalogs: const <String, String>{},
        implementedControlIds: _implementedControlIds,
      ),
      (ProfileParseError error) => error.file == 'profile.yaml',
      'file == profile.yaml',
    );
  });

  add('neg-missing-required-block fires EXACTLY ProfileMissingFieldError '
      '(standard_controls)', () {
    return _expectExactError<ProfileMissingFieldError>(
      () => loadProfileBundle(
        profileYaml: fx['neg-missing-required-block.yaml']!,
        catalogs: _shippedCatalogs(fx),
        implementedControlIds: _implementedControlIds,
      ),
      (ProfileMissingFieldError error) =>
          error.path.contains('standard_controls') &&
          error.expectedType.contains('List'),
      "path ~ standard_controls, expectedType ~ List",
    );
  });

  add('neg-missing-profile-id fires EXACTLY ProfileMissingFieldError '
      '(profile.id)', () {
    return _expectExactError<ProfileMissingFieldError>(
      () => loadProfileBundle(
        profileYaml: fx['neg-missing-profile-id.yaml']!,
        catalogs: const <String, String>{},
        implementedControlIds: _implementedControlIds,
      ),
      (ProfileMissingFieldError error) =>
          error.path == 'profile.id' && error.expectedType == 'String',
      "path == profile.id, expectedType == String",
    );
  });

  add('neg-unknown-surface-default fires EXACTLY ProfileUnknownValueError '
      '(surface_default=focus)', () {
    return _expectExactError<ProfileUnknownValueError>(
      () => loadProfileBundle(
        profileYaml: fx['neg-unknown-surface-default.yaml']!,
        catalogs: _shippedCatalogs(fx),
        implementedControlIds: _implementedControlIds,
      ),
      (ProfileUnknownValueError error) =>
          error.path.contains('surface_default') &&
          error.value == 'focus' &&
          _listEquals(error.acceptedValues, <String>[
            'conversation',
            'work',
            'review',
          ]),
      'path ~ surface_default, value == focus, accepted == full vocabulary',
    );
  });

  add('neg-wrong-kind fires EXACTLY ProfileUnknownValueError (kind)', () {
    return _expectExactError<ProfileUnknownValueError>(
      () => loadProfileBundle(
        profileYaml: fx['neg-wrong-kind.yaml']!,
        catalogs: const <String, String>{},
        implementedControlIds: _implementedControlIds,
      ),
      (ProfileUnknownValueError error) =>
          error.path == 'kind' &&
          error.value == 'some_other_kind' &&
          _listEquals(error.acceptedValues, <String>[
            'xfactory_avatar_first_ui_profile',
          ]),
      "path == kind, accepted == [xfactory_avatar_first_ui_profile]",
    );
  });

  add('neg-dangling-catalog fires EXACTLY ProfileDanglingReferenceError', () {
    return _expectExactError<ProfileDanglingReferenceError>(
      () => loadProfileBundle(
        profileYaml: fx['neg-dangling-catalog.yaml']!,
        catalogs: _shippedCatalogs(fx),
        implementedControlIds: _implementedControlIds,
      ),
      (ProfileDanglingReferenceError error) =>
          error.locatorPath == 'missing/persona-catalog.yaml',
      "locatorPath == missing/persona-catalog.yaml",
    );
  });

  add('neg-unresolved-persona fires EXACTLY ProfileUnresolvedPersonaError '
      '(medx.nobody v9)', () {
    return _expectExactError<ProfileUnresolvedPersonaError>(
      () => loadProfileBundle(
        profileYaml: fx['neg-unresolved-persona.yaml']!,
        catalogs: _shippedCatalogs(fx),
        implementedControlIds: _implementedControlIds,
      ),
      (ProfileUnresolvedPersonaError error) =>
          error.personaId == 'medx.nobody' &&
          error.personaVersion == 9 &&
          error.catalogPath == _kHappyCatalog,
      'id == medx.nobody, version == 9, catalog == happy/persona-catalog.yaml',
    );
  });

  add('neg-empty-supported-modes fires FATAL ProfileUnknownValueError '
      '(start outside the empty declared set)', () {
    return _expectExactError<ProfileUnknownValueError>(
      () => loadProfileBundle(
        profileYaml: fx['neg-empty-supported-modes.yaml']!,
        catalogs: _shippedCatalogs(fx),
        implementedControlIds: _implementedControlIds,
      ),
      (ProfileUnknownValueError error) =>
          error.path.contains('surface_default') &&
          error.value == 'work' &&
          error.acceptedValues.isEmpty,
      "path ~ surface_default, value == work, accepted == [] (empty set)",
    );
  });

  // --- Capability-table-dependent fatalities (data-model §3 amendment) -----
  add('neg-unperformable-start-emphasis LOADS under default capability '
      'tables', () {
    final AvatarProfileConfig config = loadProfileBundle(
      profileYaml: fx['neg-unperformable-start-emphasis.yaml']!,
      catalogs: _shippedCatalogs(fx),
      implementedControlIds: _implementedControlIds,
    );
    final PresentationConfig? presentation = config.presentation;
    if (presentation == null ||
        presentation.surfaceDefault != ProfilePresentationMode.review ||
        !_listEquals(
          presentation.supportedModes.map(
              (ProfilePresentationMode mode) => mode.name).toList(),
          <String>['review'],
        )) {
      return 'expected review start within declared [review] under default '
          'tables — got $presentation';
    }
    return null;
  });

  add('neg-unperformable-start-emphasis fires EXACTLY ProfileUnknownValueError '
      'under performableEmphases={conversation, work}', () {
    return _expectExactError<ProfileUnknownValueError>(
      () => loadProfileBundle(
        profileYaml: fx['neg-unperformable-start-emphasis.yaml']!,
        catalogs: _shippedCatalogs(fx),
        implementedControlIds: _implementedControlIds,
        performableEmphases: <ProfilePresentationMode>{
          ProfilePresentationMode.conversation,
          ProfilePresentationMode.work,
        },
      ),
      (ProfileUnknownValueError error) =>
          error.path.contains('surface_default') &&
          error.value == 'review' &&
          _listEquals(error.acceptedValues, <String>['conversation', 'work']),
      "path ~ surface_default, value == review, accepted == [conversation, "
      "work]",
    );
  });

  add('neg-weakening-a11y-seed LOADS under default capability tables', () {
    final AvatarProfileConfig config = loadProfileBundle(
      profileYaml: fx['neg-weakening-a11y-seed.yaml']!,
      catalogs: _shippedCatalogs(fx),
      implementedControlIds: _implementedControlIds,
    );
    final AccessibilityBaseline? baseline = config.accessibilityBaseline;
    if (baseline == null ||
        baseline.flags[AccessibilityFlag.reducedMotion] != false) {
      return 'expected reduced_motion seeded false under default tables '
          '(no neutral table injected) — got $baseline';
    }
    return null;
  });

  add('neg-weakening-a11y-seed fires EXACTLY ProfileInvalidValueError under '
      'neutralA11yDefaults={reduced_motion: true}', () {
    return _expectExactError<ProfileInvalidValueError>(
      () => loadProfileBundle(
        profileYaml: fx['neg-weakening-a11y-seed.yaml']!,
        catalogs: _shippedCatalogs(fx),
        implementedControlIds: _implementedControlIds,
        neutralA11yDefaults: <AccessibilityFlag, bool>{
          AccessibilityFlag.reducedMotion: true,
        },
      ),
      (ProfileInvalidValueError error) =>
          error.path.contains('reduced_motion') &&
          error.neutralDefault == 'true',
      "path ~ reduced_motion, neutralDefault == true",
    );
  });

  // --- Curated emptiness (present-but-empty semantics, FR-013) -------------
  add('neg-empty-handoff-roles LOADS as curated emptiness (zero roles)', () {
    final AvatarProfileConfig config = loadProfileBundle(
      profileYaml: fx['neg-empty-handoff-roles.yaml']!,
      catalogs: _shippedCatalogs(fx),
      implementedControlIds: _implementedControlIds,
    );
    final HandoffRoleSet? handoffRoles = config.handoffRoles;
    if (handoffRoles == null) {
      return 'handoffRoles came back NULL — present-but-empty distinction '
          'lost (FR-013)';
    }
    if (handoffRoles.roles.isNotEmpty) {
      return 'expected zero curated roles — got ${handoffRoles.roles}';
    }
    return null;
  });

  add('neg-empty-standard-controls LOADS as curated emptiness (zero '
      'controls)', () {
    final AvatarProfileConfig config = loadProfileBundle(
      profileYaml: fx['neg-empty-standard-controls.yaml']!,
      catalogs: _shippedCatalogs(fx),
      implementedControlIds: _implementedControlIds,
    );
    final StandardControlSet? standardControls = config.standardControls;
    if (standardControls == null) {
      return 'standardControls came back NULL — present-but-empty distinction '
          'lost (FR-013)';
    }
    if (standardControls.controls.isNotEmpty) {
      return 'expected zero curated controls — '
          'got ${standardControls.controls}';
    }
    return null;
  });

  // --- Determinism replay (SC-004 / FR-004) --------------------------------
  add('determinism: happy loaded TWICE yields deeply-equal configs', () {
    final AvatarProfileConfig first = _loadHappy(fx);
    final AvatarProfileConfig second = _loadHappy(fx);
    if (first != second) {
      return 'two identical-byte loads diverged — first: $first / second: '
          '$second';
    }
    if (second != _expectedHappyConfig) {
      return 'replay drifted from the expected anchor — second: $second';
    }
    return null;
  });

  add('determinism: negative loaded TWICE yields EQUAL typed errors', () {
    ProfileLoadError catchOnce() {
      try {
        loadProfileBundle(
          profileYaml: fx['neg-dangling-catalog.yaml']!,
          catalogs: _shippedCatalogs(fx),
          implementedControlIds: _implementedControlIds,
        );
      } on ProfileDanglingReferenceError catch (error) {
        return error;
      }
      throw StateError(
          'expected ProfileDanglingReferenceError; loader returned a config');
    }

    final ProfileLoadError first = catchOnce();
    final ProfileLoadError second = catchOnce();
    if (first != second || first.hashCode != second.hashCode) {
      return 'identical failing loads produced unequal typed errors — '
          'first: $first / second: $second';
    }
    return null;
  });

  return results;
}

/// Element-wise, ORDER-SENSITIVE string-list equality — the same semantics
/// the typed error classes apply to their accepted-vocabulary lists (FR-004).
bool _listEquals(List<String> a, List<String> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (int i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
