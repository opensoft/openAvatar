// Consumed-subset profile config value objects (T004 — Phase 2 Foundational;
// data-model §1; wire names per specs/001-consume-profile-bundles/schema-paths.md,
// which is AUTHORITATIVE wherever it conflicts with earlier design shorthand).
//
// These are the typed results of a SUCCESSFUL profile load: boot-time constant
// configuration (data-model §4 — no session state machine involvement),
// constructed by the pure loader (profile_bundle_loader.dart, T006). Every
// field is part of the CONSUMED SUBSET of the pinned avatar-first-ui profile
// schema, and that subset is deliberately closed-neutral config: adding a field
// or enum member widens what a domain bundle can make this client do, so under
// FR-005's closed-subset law it is a DELIBERATE CAPABILITY CHANGE requiring
// spec review — never a drive-by edit.
//
// Wire-name dispositions where schema-paths overrides data-model shorthand
// (schema-paths §4/§5):
//   * handoff.roles            → List<String>, FREE-FORM — the schema defines
//                                NO role enum, and none is invented here.
//   * action_class             → StandardControl.intentClass, free-form String.
//   * required                 → StandardControl.isDeclaredRequired.
//   * fallback                 → StandardControl.fallbackExplanation.
//   * presentation_modes       → PresentationConfig.supportedModes (Dart keeps
//                                the shorthand name; the LOADER reads the wire
//                                name verbatim).
//
// Value semantics (FR-004 replay stability): const constructors, final fields,
// deep ==/hashCode. Lists compare element-wise and ORDER-SENSITIVELY — the
// declared order is the deterministic render order, so two configs holding
// equal members in different declared orders are NOT equal. Same bundle bytes
// in ⇒ deeply-equal config out.
//
// Purity: pure Dart, no imports. No wall clock, no entropy, no network — safe
// in the pure package (the forbidden-API determinism guard scans it).
library;

/// The client-performable presentation emphasis vocabulary, mirroring the
/// pinned schema's enum for `presentation.surface_default` /
/// `presentation.presentation_modes`: `[conversation, work, review]`
/// (schema-paths §1).
///
/// This is avc_contracts' OWN copy, NOT an import of avc_session's
/// `PresentationMode`: avc_contracts is a pure Dart package and must never
/// depend on a Flutter-side package (data-model §1 dependency direction). The
/// member set and declaration order correspond 1:1 to avc_session's
/// `enum PresentationMode { conversation, work, review }`; the APP layer owns
/// the mapping between them (today a trivial rename, since the vocabularies are
/// identical — any future drift fails loudly at that seam instead of silently
/// coupling the packages).
enum ProfilePresentationMode {
  /// Default conversational emphasis.
  conversation,

  /// Focused-work emphasis.
  work,

  /// Review-and-approve emphasis.
  review,
}

/// The accessibility baseline flags this client consumes, as a CLOSED enum of
/// EXACTLY the eleven named booleans under `accessibility_baseline.<flag>` in
/// the pinned schema (schema-paths §1). This is NOT a generic map: unknown
/// flag names in a bundle are load errors (unknown-value class), never silently
/// ignored settings. Each member carries [wireName] — the exact YAML key
/// string — so the loader can resolve wire names to members fail-closed.
enum AccessibilityFlag {
  /// `keyboard_operation`
  keyboardOperation('keyboard_operation'),

  /// `stable_focus`
  stableFocus('stable_focus'),

  /// `visible_focus`
  visibleFocus('visible_focus'),

  /// `screen_reader_announcements`
  screenReaderAnnouncements('screen_reader_announcements'),

  /// `captions`
  captions('captions'),

  /// `text_only_mode`
  textOnlyMode('text_only_mode'),

  /// `reduced_motion`
  reducedMotion('reduced_motion'),

  /// `high_contrast`
  highContrast('high_contrast'),

  /// `non_color_cues`
  nonColorCues('non_color_cues'),

  /// `zoom_reflow`
  zoomReflow('zoom_reflow'),

  /// `pseudo_locale_coverage`
  pseudoLocaleCoverage('pseudo_locale_coverage');

  const AccessibilityFlag(this.wireName);

  /// The exact YAML key under `accessibility_baseline` naming this flag.
  final String wireName;
}

/// The root of a successfully loaded avatar-first-ui profile bundle
/// (schema-paths §1). Nullable sub-objects preserve the ABSENT vs
/// present-empty distinction (FR-013 overlay semantics): null means the block
/// was ABSENT and the client falls back to today's neutral behavior; a
/// present-but-empty set means the profile explicitly CURATED emptiness.
final class AvatarProfileConfig {
  const AvatarProfileConfig({
    required this.profileId,
    this.persona,
    this.presentation,
    this.handoffRoles,
    this.accessibilityBaseline,
    this.standardControls,
  });

  /// From the profile document's `profile.id` (traceability only).
  final String profileId;

  /// The resolved persona catalog entry; null only when the profile declares
  /// no `persona_reference` — the client must not invent identity (FR-007).
  final ResolvedPersona? persona;

  /// Emphasis configuration; absent ⇒ neutral emphasis behavior (FR-013).
  final PresentationConfig? presentation;

  /// Patient-facing handoff targets from `handoff.roles`; absent ⇒ today's
  /// fixed set, present-empty ⇒ curated empty (FR-008/FR-013).
  final HandoffRoleSet? handoffRoles;

  /// Seeded accessibility defaults from `accessibility_baseline.<flag>`;
  /// weakening seeds are rejected at LOAD time (tightening law, FR-012), so a
  /// constructed instance is already guarded.
  final AccessibilityBaseline? accessibilityBaseline;

  /// Curated standard control bar from `standard_controls`; absent ⇒ fixed
  /// bar, present-empty ⇒ empty bar (FR-009/FR-013).
  final StandardControlSet? standardControls;

  @override
  bool operator ==(Object other) =>
      other is AvatarProfileConfig &&
      other.profileId == profileId &&
      other.persona == persona &&
      other.presentation == presentation &&
      other.handoffRoles == handoffRoles &&
      other.accessibilityBaseline == accessibilityBaseline &&
      other.standardControls == standardControls;

  @override
  int get hashCode => Object.hash(
      profileId,
      persona,
      presentation,
      handoffRoles,
      accessibilityBaseline,
      standardControls);

  @override
  String toString() =>
      'AvatarProfileConfig(profileId: $profileId, persona: $persona, '
      'presentation: $presentation, handoffRoles: $handoffRoles, '
      'accessibilityBaseline: $accessibilityBaseline, '
      'standardControls: $standardControls)';
}

/// A resolved persona catalog entry: the `persona_reference` in the profile
/// matched EXACTLY one entry in the referenced catalog (id + version, both
/// required; else the loader raised the unresolved-persona error).
///
/// Mirrors the app-layer `SessionPersona` field-for-field so the shell seam is
/// a pure mapping — the app layer converts; avc_contracts stays SessionPersona-
/// free to keep the pure→Flutter dependency direction intact (data-model §1).
final class ResolvedPersona {
  const ResolvedPersona({
    required this.id,
    required this.version,
    required this.displayName,
  });

  /// Catalog entry identity: `catalog.personas[*].id`.
  final String id;

  /// Catalog entry identity: `catalog.personas[*].version`.
  final int version;

  /// Catalog entry display name: `catalog.personas[*].display_name`.
  final String displayName;

  @override
  bool operator ==(Object other) =>
      other is ResolvedPersona &&
      other.id == id &&
      other.version == version &&
      other.displayName == displayName;

  @override
  int get hashCode => Object.hash(id, version, displayName);

  @override
  String toString() =>
      'ResolvedPersona(id: $id, version: $version, displayName: $displayName)';
}

/// Emphasis configuration from the optional `presentation` block.
final class PresentationConfig {
  const PresentationConfig({
    required this.surfaceDefault,
    required this.supportedModes,
  });

  /// From `presentation.surface_default` — the starting emphasis. Validated at
  /// LOAD time to lie inside [supportedModes] AND inside the client's
  /// performable vocabulary (fatal unknown-value otherwise, clarify R3/R5);
  /// maps 1:1 onto avc_session's `PresentationMode` at the app seam.
  final ProfilePresentationMode surfaceDefault;

  /// From `presentation.presentation_modes` — the curation allowlist for the
  /// mode switcher. NON-EMPTY BY CONSTRUCTION: the loader rejects an empty
  /// declared set (auto-fatal via the start-in-set check, clarify R5), so every
  /// constructed instance carries at least one mode.
  final List<ProfilePresentationMode> supportedModes;

  @override
  bool operator ==(Object other) =>
      other is PresentationConfig &&
      other.surfaceDefault == surfaceDefault &&
      _listEquals(other.supportedModes, supportedModes);

  @override
  int get hashCode =>
      Object.hash(surfaceDefault, Object.hashAll(supportedModes));

  @override
  String toString() =>
      'PresentationConfig(surfaceDefault: $surfaceDefault, '
      'supportedModes: $supportedModes)';
}

/// The patient-facing handoff target set from the optional `handoff.roles`
/// (NOT the broader REQUIRED `escalation.handoff_roles`, which is not consumed
/// — schema-paths §3; escalation-only targets never reach the patient panel).
final class HandoffRoleSet {
  const HandoffRoleSet({required this.roles});

  /// Free-form role strings — the schema defines NO role enum, so none exists
  /// here either (schema-paths §5). Element-wise ORDER-SENSITIVE equality:
  /// declared order is the deterministic render order, so two sets with equal
  /// members in different declared orders are NOT equal.
  final List<String> roles;

  @override
  bool operator ==(Object other) =>
      other is HandoffRoleSet && _listEquals(other.roles, roles);

  @override
  int get hashCode => Object.hashAll(roles);

  @override
  String toString() => 'HandoffRoleSet(roles: $roles)';
}

/// The seeded accessibility defaults from the optional
/// `accessibility_baseline` block: a value per closed [AccessibilityFlag].
final class AccessibilityBaseline {
  const AccessibilityBaseline({required this.flags});

  /// Flag → seeded value. Keys come from the closed [AccessibilityFlag]
  /// vocabulary; the loader rejects unknown wire flag names and weakening
  /// seeds (a flag whose neutral default is `true` seeded `false` — tighten
  /// only, FR-012/clarify R4), so a constructed instance is already guarded.
  final Map<AccessibilityFlag, bool> flags;

  @override
  bool operator ==(Object other) =>
      other is AccessibilityBaseline && _mapEquals(other.flags, flags);

  @override
  int get hashCode => Object.hashAll(
      // Hash over the CANONICAL enum order, not map insertion order, so equal
      // maps hash equally regardless of how they were built (FR-004).
      AccessibilityFlag.values.map((AccessibilityFlag flag) => flags[flag]));

  @override
  String toString() {
    final String rendered = AccessibilityFlag.values
        .map((AccessibilityFlag flag) =>
            '${flag.wireName}: ${flags[flag]}')
        .join(', ');
    return 'AccessibilityBaseline(flags: {$rendered})';
  }
}

/// The curated standard control bar from the top-level REQUIRED
/// `standard_controls` array (absent ⇒ missing-field fatal; present-empty ⇒
/// curated empty bar, FR-013).
final class StandardControlSet {
  const StandardControlSet({required this.controls});

  /// One entry per declared control, in declared order. Element-wise
  /// ORDER-SENSITIVE equality: declared order is the deterministic render
  /// order.
  final List<StandardControl> controls;

  @override
  bool operator ==(Object other) =>
      other is StandardControlSet && _listEquals(other.controls, controls);

  @override
  int get hashCode => Object.hashAll(controls);

  @override
  String toString() => 'StandardControlSet(controls: $controls)';
}

/// One curated standard control entry (`standard_controls[*]`,
/// schema-paths §1).
final class StandardControl {
  const StandardControl({
    required this.id,
    required this.intentClass,
    required this.isDeclaredRequired,
    required this.implemented,
    required this.fallbackExplanation,
  });

  /// From `standard_controls[*].id` — REQUIRED, free-form string (no schema
  /// enum; e.g. the Medx vocabulary start_session … view_workflow_state).
  final String id;

  /// From `standard_controls[*].action_class` — REQUIRED, free-form string
  /// (no schema enum; e.g. session, media, accessibility … audit). The Dart
  /// name is the design shorthand; the loader reads the wire name verbatim.
  final String intentClass;

  /// From `standard_controls[*].required` — the per-control capability claim
  /// declared by the profile (distinct from structural requiredness of the key
  /// itself, which is REQUIRED per entry).
  final bool isDeclaredRequired;

  /// Derived at LOAD time by membership of [id] in the client capability table
  /// passed INTO the loader as a parameter — keeping avc_contracts free of app
  /// knowledge (data-model §1).
  final bool implemented;

  /// From `standard_controls[*].fallback` — the degradation explanation.
  /// Empty string when [implemented]; when NOT implemented the loader REQUIRES
  /// it (its absence is the upstream `control-fallback-missing` negative
  /// class, schema-paths M-3).
  final String fallbackExplanation;

  @override
  bool operator ==(Object other) =>
      other is StandardControl &&
      other.id == id &&
      other.intentClass == intentClass &&
      other.isDeclaredRequired == isDeclaredRequired &&
      other.implemented == implemented &&
      other.fallbackExplanation == fallbackExplanation;

  @override
  int get hashCode => Object.hash(
      id, intentClass, isDeclaredRequired, implemented, fallbackExplanation);

  @override
  String toString() =>
      'StandardControl(id: $id, intentClass: $intentClass, '
      'isDeclaredRequired: $isDeclaredRequired, implemented: $implemented, '
      'fallbackExplanation: $fallbackExplanation)';
}

/// Element-wise, ORDER-SENSITIVE list equality (deterministic render order =
/// declared order; FR-004).
bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (int i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Deep equality for a closed-vocabulary flag map: compares presence and value
/// for EVERY enum member, so it is independent of map insertion order while
/// remaining total over the closed key type.
bool _mapEquals(Map<AccessibilityFlag, bool> a, Map<AccessibilityFlag, bool> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (final AccessibilityFlag flag in AccessibilityFlag.values) {
    if (a[flag] != b[flag]) return false;
  }
  return true;
}
