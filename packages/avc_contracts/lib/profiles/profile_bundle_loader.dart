// The pure avatar-first-ui profile-bundle loader (T006 — Phase 2 Foundational;
// data-model §3; public surface per
// specs/001-consume-profile-bundles/contracts/loader-api.md).
//
// ONE pure function: identical arguments produce a deeply-equal config or an
// EQUAL typed error (FR-004 replay stability). It reads NOTHING beyond its
// arguments — no clock, no entropy, no network, no filesystem, no vendored
// assets. Asset IO lives in the app layer (import-split law): callers decode
// the bundle bytes and pass them in as strings plus a locator→catalog-bytes
// map.
//
// Wire names are consumed VERBATIM per
// specs/001-consume-profile-bundles/schema-paths.md, which is AUTHORITATIVE
// wherever it conflicts with earlier design shorthand: the loader reads
// `presentation.presentation_modes` (Dart keeps supportedModes) and
// `standard_controls[*].action_class` / `.fallback` (mapped onto the Dart-side
// intentClass / fallbackExplanation). Everything OUTSIDE the consumed subset
// is ignored without effect (FR-005 closed subset).
//
// The validation order below IS part of the contract: the FIRST defect in this
// fixed sequence wins, so identical bundle bytes deterministically raise the
// SAME error class at the SAME path (SC-003 demonstrability). Every failure is
// exactly one of the six sealed classes in profile_load_error.dart — never a
// bare exception.
//
// Capability tables are injected parameters (data-model §3 amendment):
// [performableEmphases] (null ⇒ all three emphases performable) makes an
// out-of-client-vocabulary START fatal while non-starting declarations still
// load as disabled-with-explanation switcher entries downstream (clarify R3);
// [neutralA11yDefaults] (null ⇒ every flag's neutral default is `false`, so
// the tightening guard is vacuous-but-correct) rejects seeds strictly BELOW
// that default — profiles may strengthen, never weaken (FR-012/clarify R4).
//
// Purity: imports ONLY package:yaml (+ dart core). Pure Dart, no Flutter
// import ever — safe in the pure package (the forbidden-API determinism guard
// scans it).
library;

import 'package:yaml/yaml.dart';

import 'profile_config.dart';
import 'profile_load_error.dart';

/// The wire value of the document-kind convention this loader enforces
/// fail-closed on every profile document (FR-003; schema-paths §3).
const String _expectedKind = 'xfactory_avatar_first_ui_profile';

/// The profile document's name WITHIN the bundle, used by [ProfileParseError]
/// when the top-level document cannot be parsed or shaped (data-model §6).
const String _profileFileName = 'profile.yaml';

/// Parse and validate an avatar-first-ui profile bundle into its consumed-
/// subset [AvatarProfileConfig].
///
/// [profileYaml] is the decoded `profile.yaml` document bytes. [catalogs]
/// maps each persona-catalog locator key (e.g.
/// `patient-persona-catalog.yaml`) to that catalog's decoded bytes;
/// locators resolve ONLY against this map's keys. [implementedControlIds] is
/// the client capability table injected BY the caller so avc_contracts stays
/// free of app-layer knowledge; control declarations outside it load fine and
/// are marked unimplemented, which requires their fallback explanation.
///
/// [performableEmphases] narrows the client-performable starting-emphasis
/// vocabulary (null ⇒ all three members performable); [neutralA11yDefaults]
/// gives each accessibility flag its neutral default (null ⇒ all `false`).
///
/// Throws ONLY subtypes of [ProfileLoadError] on invalid input — never a bare
/// exception. Pure: identical arguments yield a deeply-equal config or an
/// equal typed error (see the file header for the fixed validation order).
AvatarProfileConfig loadProfileBundle({
  required String profileYaml,
  required Map<String, String> catalogs,
  required Set<String> implementedControlIds,
  Set<ProfilePresentationMode>? performableEmphases,
  Map<AccessibilityFlag, bool>? neutralA11yDefaults,
}) {
  final YamlMap document = _parseYamlMap(profileYaml, _profileFileName);

  _validateKind(document);
  _validateSchemaVersion(document);

  final String profileId = _requireProfileId(document);

  // Validation order IS the contract (file header): persona resolution first,
  // then the optional presentation/handoff/accessibility blocks, then the
  // REQUIRED standard-controls array.
  final ResolvedPersona? persona = _resolvePersonaReference(document, catalogs);
  final PresentationConfig? presentation =
      _loadPresentation(document, performableEmphases);
  final HandoffRoleSet? handoffRoles = _loadHandoffRoles(document);
  final AccessibilityBaseline? accessibilityBaseline =
      _loadAccessibilityBaseline(document, neutralA11yDefaults);
  final StandardControlSet standardControls =
      _loadStandardControls(document, implementedControlIds);

  return AvatarProfileConfig(
    profileId: profileId,
    persona: persona,
    presentation: presentation,
    handoffRoles: handoffRoles,
    accessibilityBaseline: accessibilityBaseline,
    standardControls: standardControls,
  );
}

/// Parse [source] as a single YAML mapping document, failing closed as a
/// [ProfileParseError] naming [file] on malformed YAML OR a non-mapping
/// top-level shape (loader-api.md parse class).
YamlMap _parseYamlMap(String source, String file) {
  final dynamic parsed;
  try {
    parsed = loadYaml(source);
  } on Object {
    // Conversion, not suppression: any parser failure becomes the typed
    // parse class; the original cause carries no identity the taxonomy keeps.
    throw ProfileParseError(file: file);
  }
  if (parsed is! YamlMap) {
    throw ProfileParseError(file: file);
  }
  return parsed;
}

/// Enforce the `kind` document-kind convention: present and exactly
/// [_expectedKind], else the wrong-document fatal unknown-value class
/// (schema-paths §3).
void _validateKind(YamlMap document) {
  final String rendered = _renderScalar(document['kind']);
  if (rendered != _expectedKind) {
    throw ProfileUnknownValueError(
      path: 'kind',
      value: rendered,
      acceptedValues: <String>[_expectedKind],
    );
  }
}

/// Enforce the `schema_version` metadata convention: absent tolerated, but
/// present-and-not-1 is the unknown-value fatal (schema-paths §1/§3). Any
/// scalar whose string form is `1` (int or quoted string) is accepted.
void _validateSchemaVersion(YamlMap document) {
  final Object? version = document['schema_version'];
  if (version == null) {
    return;
  }
  final String rendered = version.toString();
  if (rendered != '1') {
    throw ProfileUnknownValueError(
      path: 'schema_version',
      value: rendered,
      acceptedValues: <String>['1'],
    );
  }
}

/// Require the `profile.id` traceability key: the `profile` block itself and
/// its `id` are both REQUIRED with exact types (schema-paths §1).
String _requireProfileId(YamlMap document) {
  final Object? profileBlock = document['profile'];
  if (profileBlock is! YamlMap) {
    throw const ProfileMissingFieldError(path: 'profile', expectedType: 'Map');
  }
  final Object? id = profileBlock['id'];
  if (id is! String) {
    throw const ProfileMissingFieldError(
        path: 'profile.id', expectedType: 'String');
  }
  return id;
}

/// Resolve the OPTIONAL `persona_reference` block against [catalogs]
/// (FR-007: never invent identity). Absent block ⇒ null persona. Present
/// block requires `persona_id`, a normalized `version` (int or numeric
/// string) and a `catalog_locator` that names a SHIPPED catalog whose wrapped
/// `catalog.personas[*]` list contains EXACTLY one id+version match carrying
/// a `display_name`.
ResolvedPersona? _resolvePersonaReference(
    YamlMap document, Map<String, String> catalogs) {
  final Object? referenceBlock = document['persona_reference'];
  if (referenceBlock == null) {
    return null;
  }
  if (referenceBlock is! YamlMap) {
    throw const ProfileMissingFieldError(
        path: 'persona_reference', expectedType: 'Map');
  }

  final Object? personaIdNode = referenceBlock['persona_id'];
  if (personaIdNode is! String) {
    throw const ProfileMissingFieldError(
        path: 'persona_reference.persona_id', expectedType: 'String');
  }
  final int personaVersion = _requirePersonaVersion(referenceBlock['version']);

  final Object? locatorNode = referenceBlock['catalog_locator'];
  if (locatorNode is! String) {
    // Consumption rule: a declared persona MUST resolve through a shipped
    // catalog — an unresolvable reference is fatal even though the locator is
    // optional in the schema (FR-007).
    throw const ProfileMissingFieldError(
        path: 'persona_reference.catalog_locator', expectedType: 'String');
  }
  final String? catalogSource = catalogs[locatorNode];
  if (catalogSource == null) {
    throw ProfileDanglingReferenceError(locatorPath: locatorNode);
  }

  final YamlMap catalog = _parseYamlMap(catalogSource, locatorNode);
  final Object? wrapper = catalog['catalog'];
  final Object? entryList = wrapper is YamlMap ? wrapper['personas'] : null;
  if (entryList is YamlList) {
    for (var i = 0; i < entryList.length; i++) {
      final Object? entry = entryList[i];
      if (entry is! YamlMap) {
        continue;
      }
      final Object? entryId = entry['id'];
      if (entryId != personaIdNode) {
        continue;
      }
      // Catalog entry versions are strictly ints (schema-paths §2); only the
      // REFERENCE side accepts numeric strings.
      final Object? entryVersion = entry['version'];
      if (entryVersion is! int || entryVersion != personaVersion) {
        continue;
      }
      final Object? displayName = entry['display_name'];
      if (displayName is! String) {
        throw ProfileMissingFieldError(
          path: 'catalog.personas[$i].display_name',
          expectedType: 'String',
        );
      }
      return ResolvedPersona(
        id: personaIdNode,
        version: personaVersion,
        displayName: displayName,
      );
    }
  }
  throw ProfileUnresolvedPersonaError(
    personaId: personaIdNode,
    personaVersion: personaVersion,
    catalogPath: locatorNode,
  );
}

/// Require `persona_reference.version` as an int or a numeric string,
/// normalized to int; anything else is ill-typed (missing-field class).
int _requirePersonaVersion(Object? node) {
  if (node is int) {
    return node;
  }
  if (node is String) {
    final int? normalized = int.tryParse(node);
    if (normalized != null) {
      return normalized;
    }
  }
  throw const ProfileMissingFieldError(
      path: 'persona_reference.version', expectedType: 'int');
}

/// Load the OPTIONAL `presentation` block (FR-013 overlay semantics): both
/// `surface_default` and `presentation_modes` are REQUIRED-if-present, every
/// emphasis must be inside the closed `[conversation, work, review]`
/// vocabulary, the START must lie inside the DECLARED set (an empty declared
/// set therefore auto-fatals via this check, clarify R5) and, when supplied,
/// inside [performableEmphases]. Non-starting declarations outside the
/// performable vocabulary still LOAD — they become disabled-with-explanation
/// switcher entries downstream.
PresentationConfig? _loadPresentation(
    YamlMap document, Set<ProfilePresentationMode>? performableEmphases) {
  final Object? block = document['presentation'];
  if (block == null) {
    return null;
  }
  if (block is! YamlMap) {
    throw const ProfileMissingFieldError(
        path: 'presentation', expectedType: 'Map');
  }

  final Object? startNode = block['surface_default'];
  if (startNode is! String) {
    throw const ProfileMissingFieldError(
        path: 'presentation.surface_default', expectedType: 'String');
  }
  final ProfilePresentationMode? startMode = _presentationModeFor(startNode);
  if (startMode == null) {
    throw ProfileUnknownValueError(
      path: 'presentation.surface_default',
      value: startNode,
      acceptedValues: _emphasisVocabulary,
    );
  }

  final Object? modesNode = block['presentation_modes'];
  if (modesNode is! YamlList) {
    throw const ProfileMissingFieldError(
        path: 'presentation.presentation_modes', expectedType: 'List<String>');
  }
  final List<ProfilePresentationMode> modes = <ProfilePresentationMode>[];
  for (var i = 0; i < modesNode.length; i++) {
    final Object? item = modesNode[i];
    if (item is! String) {
      throw ProfileMissingFieldError(
          path: 'presentation.presentation_modes[$i]', expectedType: 'String');
    }
    final ProfilePresentationMode? mode = _presentationModeFor(item);
    if (mode == null) {
      throw ProfileUnknownValueError(
        path: 'presentation.presentation_modes[$i]',
        value: item,
        acceptedValues: _emphasisVocabulary,
      );
    }
    modes.add(mode);
  }

  if (!modes.contains(startMode)) {
    // Accepted vocabulary is the profile's OWN declared set, rendered in
    // declared order — empty renders honestly as `(none)` via the error
    // class (clarify R5).
    throw ProfileUnknownValueError(
      path: 'presentation.surface_default',
      value: startNode,
      acceptedValues:
          modes.map((ProfilePresentationMode mode) => mode.name).toList(),
    );
  }
  if (performableEmphases != null && !performableEmphases.contains(startMode)) {
    // Fatal START-only rule (clarify R3): accepted vocabulary is the
    // client-performable set, emitted in canonical enum order regardless of
    // the caller's set iteration order.
    throw ProfileUnknownValueError(
      path: 'presentation.surface_default',
      value: startNode,
      acceptedValues: ProfilePresentationMode.values
          .where(performableEmphases.contains)
          .map((ProfilePresentationMode mode) => mode.name)
          .toList(),
    );
  }
  return PresentationConfig(surfaceDefault: startMode, supportedModes: modes);
}

/// Load the OPTIONAL `handoff` block: `handoff.roles` is a free-form
/// list-of-strings (no schema role enum is invented, schema-paths §5; roles
/// not declared ⇒ no curation, FR-013) and `url_carries_no_secret` is
/// ASSERTED, never configurable — explicitly `false` is the invalid-value
/// fatal regardless of any neutral-default table.
HandoffRoleSet? _loadHandoffRoles(YamlMap document) {
  final Object? block = document['handoff'];
  if (block == null) {
    return null;
  }
  if (block is! YamlMap) {
    throw const ProfileMissingFieldError(path: 'handoff', expectedType: 'Map');
  }

  HandoffRoleSet? roles;
  final Object? rolesNode = block['roles'];
  if (rolesNode != null) {
    if (rolesNode is! YamlList) {
      throw const ProfileMissingFieldError(
          path: 'handoff.roles', expectedType: 'List<String>');
    }
    final List<String> parsed = <String>[];
    for (var i = 0; i < rolesNode.length; i++) {
      final Object? item = rolesNode[i];
      if (item is! String) {
        throw ProfileMissingFieldError(
            path: 'handoff.roles[$i]', expectedType: 'String');
      }
      parsed.add(item);
    }
    roles = HandoffRoleSet(roles: parsed);
  }

  final Object? secretNode = block['url_carries_no_secret'];
  if (secretNode != null) {
    if (secretNode is! bool) {
      throw const ProfileMissingFieldError(
          path: 'handoff.url_carries_no_secret', expectedType: 'bool');
    }
    if (!secretNode) {
      throw const ProfileInvalidValueError(
          path: 'handoff.url_carries_no_secret', neutralDefault: 'true');
    }
  }
  return roles;
}

/// Load the OPTIONAL `accessibility_baseline` block: keys must be members of
/// the closed eleven-flag [AccessibilityFlag] vocabulary (unknown names are
/// the unknown-value fatal, never silently ignored settings), values must be
/// booleans, and no seed may sit strictly BELOW the injected neutral default
/// ([neutralA11yDefaults]; null table ⇒ every default `false` ⇒ nothing can
/// weaken — vacuous-but-correct, FR-012/clarify R4).
AccessibilityBaseline? _loadAccessibilityBaseline(YamlMap document,
    Map<AccessibilityFlag, bool>? neutralA11yDefaults) {
  final Object? block = document['accessibility_baseline'];
  if (block == null) {
    return null;
  }
  if (block is! YamlMap) {
    throw const ProfileMissingFieldError(
        path: 'accessibility_baseline', expectedType: 'Map');
  }

  final Map<AccessibilityFlag, bool> flags = <AccessibilityFlag, bool>{};
  for (final MapEntry<Object?, Object?> entry in block.entries) {
    final AccessibilityFlag? flag = _accessibilityFlagFor(entry.key);
    if (flag == null) {
      throw ProfileUnknownValueError(
        path: 'accessibility_baseline.${_renderScalar(entry.key)}',
        value: _renderScalar(entry.key),
        acceptedValues: _a11yFlagVocabulary,
      );
    }
    final Object? seeded = entry.value;
    if (seeded is! bool) {
      throw ProfileMissingFieldError(
          path: 'accessibility_baseline.${flag.wireName}',
          expectedType: 'bool');
    }
    final bool neutralDefault = neutralA11yDefaults?[flag] ?? false;
    if (!seeded && neutralDefault) {
      throw ProfileInvalidValueError(
        path: 'accessibility_baseline.${flag.wireName}',
        neutralDefault: '$neutralDefault',
      );
    }
    flags[flag] = seeded;
  }
  return AccessibilityBaseline(flags: flags);
}

/// Load the REQUIRED top-level `standard_controls` array (absent ⇒
/// missing-field fatal; present-empty ⇒ curated empty bar, FR-013). Every
/// entry needs `id` (String), `action_class` (String) and `required` (bool)
/// at precise indexed paths; `implemented` derives from membership in
/// [implementedControlIds]; an UNIMPLEMENTED control REQUIRES a non-empty
/// `fallback` explanation (loader-tightened mirror of the upstream
/// control-fallback-missing negative class, schema-paths M-3).
StandardControlSet _loadStandardControls(
    YamlMap document, Set<String> implementedControlIds) {
  final Object? block = document['standard_controls'];
  if (block is! YamlList) {
    throw const ProfileMissingFieldError(
        path: 'standard_controls', expectedType: 'List<Map>');
  }

  final List<StandardControl> controls = <StandardControl>[];
  for (var i = 0; i < block.length; i++) {
    final Object? entry = block[i];
    if (entry is! YamlMap) {
      throw ProfileMissingFieldError(
          path: 'standard_controls[$i]', expectedType: 'Map');
    }
    final Object? id = entry['id'];
    if (id is! String) {
      throw ProfileMissingFieldError(
          path: 'standard_controls[$i].id', expectedType: 'String');
    }
    final Object? actionClass = entry['action_class'];
    if (actionClass is! String) {
      throw ProfileMissingFieldError(
          path: 'standard_controls[$i].action_class', expectedType: 'String');
    }
    final Object? declaredRequired = entry['required'];
    if (declaredRequired is! bool) {
      throw ProfileMissingFieldError(
          path: 'standard_controls[$i].required', expectedType: 'bool');
    }
    final Object? fallbackNode = entry['fallback'];
    if (fallbackNode != null && fallbackNode is! String) {
      throw ProfileMissingFieldError(
          path: 'standard_controls[$i].fallback', expectedType: 'String');
    }
    final String fallbackExplanation =
        fallbackNode is String ? fallbackNode : '';
    final bool implemented = implementedControlIds.contains(id);
    if (!implemented && fallbackExplanation.isEmpty) {
      throw ProfileMissingFieldError(
          path: 'standard_controls[$i].fallback', expectedType: 'String');
    }
    controls.add(StandardControl(
      id: id,
      intentClass: actionClass,
      isDeclaredRequired: declaredRequired,
      implemented: implemented,
      fallbackExplanation: fallbackExplanation,
    ));
  }
  return StandardControlSet(controls: controls);
}

/// Render a raw YAML scalar for a typed error's `value` field: `(missing)`
/// for an absent/null node, else the deterministic string form of the value.
String _renderScalar(Object? value) =>
    value == null ? '(missing)' : value.toString();

/// Resolve a wire emphasis string onto the closed enum, or null when outside
/// the `[conversation, work, review]` vocabulary.
ProfilePresentationMode? _presentationModeFor(String wire) {
  for (final ProfilePresentationMode mode in ProfilePresentationMode.values) {
    if (mode.name == wire) {
      return mode;
    }
  }
  return null;
}

/// Resolve a wire flag name onto the closed enum, or null when outside the
/// eleven-flag vocabulary.
AccessibilityFlag? _accessibilityFlagFor(Object? wire) {
  for (final AccessibilityFlag flag in AccessibilityFlag.values) {
    if (flag.wireName == wire) {
      return flag;
    }
  }
  return null;
}

/// The closed emphasis vocabulary in canonical enum declaration order.
List<String> get _emphasisVocabulary => ProfilePresentationMode.values
    .map((ProfilePresentationMode mode) => mode.name)
    .toList();

/// The eleven accessibility-flag wire names in canonical enum order.
List<String> get _a11yFlagVocabulary => AccessibilityFlag.values
    .map((AccessibilityFlag flag) => flag.wireName)
    .toList();
