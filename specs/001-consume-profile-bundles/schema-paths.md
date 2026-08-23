# Schema Pointer Map — consumed-subset wire names (AUTHORITATIVE)

**Source**: T003 verbatim resolution against the vendored normative schema
(`packages/avc_contracts/assets/contract-v1.8/contracts/schemas/avatar-first-ui-profile.schema.yaml`)
cross-checked with the real Medx instance pack + external persona catalog.
**Rule**: where ANY doc shorthand conflicts with this file, THIS FILE WINS.

## 1. Wire-name ↔ Dart-name mapping (loader MUST use wire names verbatim)

| Wire path (YAML, verbatim) | Dart field (data-model) | Notes |
|---|---|---|
| `kind` | — (metadata) | expected `xfactory_avatar_first_ui_profile`; NOT in schema properties/required — loader-enforced convention |
| `schema_version` | — (metadata) | integer `1`; NOT in schema required — loader-enforced convention |
| `profile.id` | `AvatarProfileConfig.profileId` | REQUIRED within REQUIRED `profile` block |
| `persona_reference` | `persona` (resolved) | OPTIONAL block; sub-fields `persona_id` (required-if-present, string), `version` (required-if-present, int-or-string), `catalog_locator` (OPTIONAL, non-secret relative POSIX path, no scheme, no embedded id) |
| `presentation.surface_default` | `PresentationConfig.surfaceDefault` | OPTIONAL; **schema enum `[conversation, work, review]`** — maps 1:1 onto the existing `PresentationMode` enum |
| `presentation.presentation_modes` | `PresentationConfig.supportedModes` | OPTIONAL; array of the SAME enum. **Wire name is `presentation_modes`, NOT `supported_modes`** |
| `handoff.roles` | `HandoffRoleSet.roles` | OPTIONAL; patient-facing panel subset. **Free-form strings — the schema defines NO role enum** |
| `handoff.url_carries_no_secret` | asserted invariant | OPTIONAL bool, schema default `true`; client ASSERTS it regardless (never configurable) |
| `accessibility_baseline.<flag>` | `AccessibilityBaseline.flags` | OPTIONAL block; EXACTLY these 11 named boolean flags, each default false: `keyboard_operation`, `stable_focus`, `visible_focus`, `screen_reader_announcements`, `captions`, `text_only_mode`, `reduced_motion`, `high_contrast`, `non_color_cues`, `zoom_reflow`, `pseudo_locale_coverage`. NOT a generic map — unknown flag names are load errors (unknown-value class) |
| `standard_controls` | `StandardControlSet.controls` | **REQUIRED top-level array** (absent ⇒ missing-field fatal; present-empty ⇒ curated empty per FR-013) |
| `standard_controls[*].id` | `StandardControl.id` | REQUIRED, string, NO schema enum (Medx vocabulary: start_session, pause_or_stop_session, mute_microphone, captions, switch_persona, switch_language, slow_down, repeat, explain_simply, show_more_detail, attach_or_share_context, request_handoff, show_privacy_and_disclosure, view_transcript, view_workflow_state) |
| `standard_controls[*].action_class` | `StandardControl.intentClass` (Dart) | REQUIRED, string, NO schema enum (Medx vocabulary: session, media, accessibility, preference, communication, context, escalation, trust, audit, workflow) |
| `standard_controls[*].required` | captured on declaration | REQUIRED bool per entry (per-control capability claim — distinct from structural requiredness) |
| `standard_controls[*].fallback` | `StandardControl.fallbackExplanation` (Dart) | OPTIONAL in schema; **BUT loader REQUIRES it whenever the control is unimplemented by this client** (`ProfileMissingFieldError` otherwise) — mirrors the upstream `control-fallback-missing` negative class |

## 2. Persona catalog (external file) shape

- Catalog document: `kind: medx_avatar_persona_catalog` (domain-namespaced kind; loader accepts any `<domain>_avatar_persona_catalog`-shaped doc — validates structurally, does not hard-code the domain prefix), `schema_version: 1`
- Entry list: **`catalog.personas[*]`** (wrapped under `catalog` — NOT top-level `personas`)
- Entry identity fields: `id` (string), `version` (int), `display_name` (string) — all REQUIRED for resolution
- Resolution rule: `persona_reference.persona_id` + `.version` MUST match exactly one entry; else `ProfileUnresolvedPersonaError`
- Locator format: relative POSIX path within the bundle (e.g. `examples/patient-workflows/avatar-first-ui/patient-persona-catalog.yaml` in-pack ⇒ `patient-persona-catalog.yaml` relative to the bundle root in a distribution overlay)

## 3. Distinct-blocks warnings (do NOT conflate)

1. `handoff.roles` (patient-facing, OPTIONAL, consumed) ≠ `escalation.handoff_roles` (broader escalation-role list, REQUIRED inside REQUIRED `escalation`, NOT consumed). Medx invariant observed: `handoff.roles ⊆ escalation.handoff_roles`.
2. `accessibility_baseline` (consumed v1 baseline) ≠ `interaction_surface.accessibility` (REQUIRED interaction-surface sub-object, NOT consumed).
3. Schema-metadata `kind`/`schema_version` live outside the schema's own property/required lists — they are loader-convention checks (fail-closed on wrong kind per FR-003).

## 4. Dispositions of T003 mismatches vs earlier design shorthands

| # | Shorthand said | Reality | Disposition |
|---|---|---|---|
| M-1 | `supported_modes` | `presentation.presentation_modes` | Loader reads wire name; Dart keeps `supportedModes` |
| M-2 | `intentClass` | `standard_controls[*].action_class` | Loader maps `action_class` → Dart `intentClass` |
| M-3 | `fallbackExplanation` | `standard_controls[*].fallback` | Loader maps `fallback` → Dart `fallbackExplanation`; loader-tightened requirement for unimplemented controls stands |
| M-4 | `handoff.roles` ambiguity | BOTH exist, distinct | Consumed = `handoff.roles` only; escalation-only targets never reach the patient panel |
| M-5 | accessibility block ambiguity | `accessibility_baseline` vs `interaction_surface.accessibility` | Consumed = `accessibility_baseline` only |
| M-6 | catalog entry location | `catalog.personas[*]` (wrapped) | Loader resolves the wrapped path |

## 5. Consequences for in-flight tasks

- **T004 (config objects)**: `HandoffRoleSet.roles` = `List<String>` value type (NOT a closed enum — schema defines none); `AccessibilityFlag` = closed enum of EXACTLY the 11 named flags; `StandardControl.intentClass` = `String` (no schema enum); add `isDeclaredRequired: bool` from `standard_controls[*].required`.
- **T006 (loader)**: enum validation for surface_default/modes against `[conversation, work, review]` (identical to `PresentationMode`); unknown accessibility flag names ⇒ `ProfileUnknownValueError`; unimplemented control without `fallback` ⇒ `ProfileMissingFieldError`; `kind` mismatch ⇒ wrong-document fatal.
- **T008 (fixtures)**: happy-path fixture mirrors Medx shapes (11 flags set true acceptable; roles clinician/care_team_nurse/accountable_human; controls incl. switch_persona with fallback); empty-declaration variants: `handoff: {roles: []}`, `standard_controls: []`, `presentation: {surface_default: work, presentation_modes: []}`.
