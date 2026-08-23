# Data Model: Consume Domain Profile Bundles

Phase 1 output. Typed model, error taxonomy, and provider seams. Everything
here is PRESENTATION-scoped: no type in this document may parameterize the
reducer or alter a canonical AVC shape (FR-010).

## 1. Loaded config objects (`packages/avc_contracts/lib/profiles/profile_config.dart`)

All classes: `@immutable`, `const` constructors, deep `==`/`hashCode`
(value semantics — FR-004 replay stability), closed enums mirroring the
pinned schema vocabulary.

### `AvatarProfileConfig` (root)

| Field | Type | Notes |
|---|---|---|
| `profileId` | `String` | from the profile document's id (traceability only) |
| `persona` | `ResolvedPersona?` | resolved catalog entry; null only if the profile declares no `persona_reference` (client must not invent identity, FR-007) |
| `presentation` | `PresentationConfig?` | absent ⇒ neutral emphasis behavior (FR-013 overlay semantics) |
| `handoffRoles` | `HandoffRoleSet?` | absent ⇒ today's fixed set; present-empty ⇒ curated empty (FR-008/FR-013) |
| `accessibilityBaseline` | `AccessibilityBaseline?` | seeded defaults; directional guard enforced at LOAD time (FR-012) |
| `standardControls` | `StandardControlSet?` | absent ⇒ fixed bar; present-empty ⇒ empty bar (FR-009/FR-013) |

### `ResolvedPersona`

`id: String`, `version: int`, `displayName: String` — mirrors the existing
app-layer `SessionPersona` field-for-field so the shell seam is a pure
mapping (the app layer converts; avc_contracts stays SessionPersona-free to
avoid a pure→Flutter-package dependency direction inversion).

### `PresentationConfig`

| Field | Type | Notes |
|---|---|---|
| `surfaceDefault` | `PresentationMode` | validated ∈ declared set AND performable by this client (fatal otherwise, clarify R3/R5); maps via the enum the reducer already owns |
| `supportedModes` | `List<PresentationMode>` | non-empty by construction (empty set is auto-fatal via start∈set check, clarify R5); curation allowlist for the switcher |

### `HandoffRoleSet`

`roles: List<ProfileHandoffRole>` — closed enum of patient-facing role
vocabulary keyed off the vendored schema (+ escalation-only targets excluded
from this surface per spec edge case). Value equality is element-wise and
ORDER-SENSITIVE deep equality (deterministic render order = declared order;
two sets with equal members in different declared orders are NOT equal).

### `AccessibilityBaseline`

`flags: Map<AccessibilityFlag, bool>` over a CLOSED flag enum (only flags the
client actually owns today, e.g. pseudo_locale-class toggles). Load-time
validation: every `(flag, false)` seed where the neutral default is `true`
is FATAL invalid-input (weakening seed, clarify R4). Setting a flag with no
neutral default is allowed (additive).

### `StandardControlSet`

`controls: List<StandardControl>` where `StandardControl` = `{id: String
(client-known vocabulary), intentClass: closed enum, implemented: bool
(derived at LOAD time by membership in the client's implemented-id table —
passed INTO the loader as a parameter, keeping avc_contracts free of app
knowledge), fallbackExplanation: String (required when !implemented — its
absence is the upstream `control-fallback-missing` negative class)}`.

## 2. Error taxonomy (`profile_load_error.dart`)

Sealed class `ProfileLoadError` with EXACTLY these subclasses (one per
SC-003 demonstrated class; adding one = deliberate capability change):

| Class | Trigger | Message MUST name |
|---|---|---|
| `ProfileParseError` | YAML/document unreadable | the failing file name within the bundle |
| `ProfileMissingFieldError` | schema-required consumed key absent/ill-typed | key path + expected type |
| `ProfileUnknownValueError` | unknown enum value (kind, surface_default ∉ modes, mode outside client vocabulary when fatal) | field path + offending value + accepted vocabulary |
| `ProfileDanglingReferenceError` | `catalog_locator` file absent from bundle | locator path |
| `ProfileUnresolvedPersonaError` | persona id/version absent from referenced catalog | expected id+version + catalog path |
| `ProfileInvalidValueError` | weakening accessibility seed; any tighten-law violation | offending field + neutral default |

Plus the ABSENT-vs-INVALID distinction itself lives OUTSIDE the error type:
bundle absence is not an error (FR-002); it is represented as a null config.

## 3. Loader API (`profile_bundle_loader.dart`) — pure core

```dart
AvatarProfileConfig loadProfileBundle({
  required String profileYaml,          // profile document bytes (decoded)
  required Map<String, String> catalogs, // locator → catalog bytes (decoded)
  required Set<String> implementedControlIds, // client capability table
});
```

Pure function of arguments (FR-004): same bytes in ⇒ deeply-equal config or
identical typed error out; no clock/random/network/vendored reads. Asset IO
is NOT here (import-split law) — see §5.

**Capability tables — effective full signature (amendment for clarify R3/R4
demonstrability):**

```dart
AvatarProfileConfig loadProfileBundle({
  required String profileYaml,
  required Map<String, String> catalogs, // locator → catalog bytes (decoded)
  required Set<String> implementedControlIds, // implemented control ids
  Set<ProfilePresentationMode>? performableEmphases, // null ⇒ all three
  Map<AccessibilityFlag, bool>? neutralA11yDefaults, // null ⇒ all false
});
```

- `performableEmphases` (null ⇒ ALL three enum members performable — today's
  client implements the full vocabulary): a declared STARTING emphasis outside
  this set is fatal under the unknown-initial-emphasis class; non-starting
  declarations outside it become disabled-with-explanation switcher entries.
- `neutralA11yDefaults` (null ⇒ every flag's neutral default is `false`, the
  schema defaults — the tightening guard is then vacuous-but-correct): a seed
  strictly below the given neutral default is fatal invalid-input (FR-012).
- Both parameters exist so the failure classes are DEMONSTRABLE today (SC-003
  via T008's `neg-unperformable-start-emphasis` / `neg-weakening-a11y-seed`
  fixtures) without waiting for real vocabulary drift.

## 4. State transitions

None. This feature introduces NO session state machine changes: the reducer,
view-state, and control leases are untouched. The ONLY avc_session change is
an optional constructor parameter on `SessionState.initial(seedMode)`.
"State" introduced by this feature is boot-time constant configuration.

## 5. Provider seams (`packages/app/lib/avatar_profile.dart` — new)

| Provider | Type | Body |
|---|---|---|
| `avatarProfileProvider` | `Provider<AvatarProfileConfig?>` | default body returns `null` (naked); production main overrides `.overrideWithValue(config)` after the pre-run probe |
| `sessionInitialStateProvider` (EDITED) | `Provider<SessionState>` | watches `avatarProfileProvider`; composes seeded M0 initial state when surfaceDefault present, else exactly today's value; declares `dependencies: [avatarProfileProvider]` (nested-scope re-creation law) |
| shell consumption | params on `AdaptiveAvatarShell` | `_AvatarHomeScreen` passes `ref.watch(avatarProfileProvider)`-derived values; null ⇒ byte-identical rendering |

Fail-closed boot screen: a dedicated widget rendered INSTEAD of the router
when the probe produced a `ProfileLoadError` (main.dart branches before
runApp; debug builds additionally assert-throw). Screen shape per clarify R1:
single static view, plain-language headline top, full typed detail beneath,
no retry, packaging-error framing.

## 6. Bundle layout convention (`contracts/bundle-layout.md` normative)

```text
assets/profile/
├── profile.yaml              # the xfactory_avatar_first_ui_profile document
└── <any catalog files referenced by persona_reference.catalog_locator>
```

Convention owned by THIS repo (distribution overlays declare it in their
pubspec `assets:`); absence of the whole directory ⇒ naked mode (warning-
free, FR-002).
