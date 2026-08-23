# Profile loader fixtures (T008 — feature 001-consume-profile-bundles)

TEST-LOCAL, DATA-ONLY YAML fixtures for the pure profile-bundle loader suite
(T009) and the offline CI gate (`profile_loader_gate`, T026). No Dart lives
here. Boundary law: these fixtures must NEVER move under
`packages/avc_contracts/assets/` — vendored trees are sync-tool-owned
(`contracts/bundle-layout.md`, ownership rule 2).

Wire names/shapes follow `specs/001-consume-profile-bundles/schema-paths.md`
(AUTHORITATIVE). Bundle root = this `fixtures/profiles/` directory; every
`catalog_locator` is bundle-relative and self-contained within it.
Typed failure classes come from the sealed taxonomy in
`specs/001-consume-profile-bundles/contracts/loader-api.md`.

## Happy path

| Fixture | Expected outcome |
| --- | --- |
| `happy/profile.yaml` | LOADS — deep-equal expected config; persona resolves; start `work` ∈ declared `[conversation, work]` subset allowlist |
| `happy/persona-catalog.yaml` | LOADS — resolves `persona_reference` (`medx.patient_guide` v1) via `catalog_locator: happy/persona-catalog.yaml` |

## Negatives

| Fixture | Expected outcome |
| --- | --- |
| `neg-malformed.yaml` | FAILS — `ProfileParseError` (unclosed flow-sequence bracket) |
| `neg-missing-required-block.yaml` | FAILS — `ProfileMissingFieldError` (schema-REQUIRED top-level `standard_controls` absent entirely) |
| `neg-missing-profile-id.yaml` | FAILS — `ProfileMissingFieldError` (`profile` block present, required `id` key absent) |
| `neg-unknown-surface-default.yaml` | FAILS — `ProfileUnknownValueError` (`surface_default: focus` outside schema enum `[conversation, work, review]`) |
| `neg-wrong-kind.yaml` | FAILS — wrong-document fatal, fail-closed kind check (FR-003; unknown-kind class) |
| `neg-dangling-catalog.yaml` | FAILS — `ProfileDanglingReferenceError` (`missing/persona-catalog.yaml` not shipped in the bundle) |
| `neg-unresolved-persona.yaml` | FAILS — `ProfileUnresolvedPersonaError` (catalog resolves; `medx.nobody` v9 absent from it) |
| `neg-empty-supported-modes.yaml` | FAILS — fatal internal-consistency, unknown-value class (start ∉ empty declared set; FR-013 / analyze H1) |
| `neg-empty-handoff-roles.yaml` | LOADS — VALID curated emptiness (FR-013): zero patient-facing handoff roles |
| `neg-empty-standard-controls.yaml` | LOADS — VALID curated emptiness (FR-013): zero declared controls (kiosk posture) |
| `neg-weakening-a11y-seed.yaml` | see NOTE below |
| `neg-unperformable-start-emphasis.yaml` | see NOTE below |

## NOTE — capability-table-dependent fatalities

The last two fixtures are schema-valid and load successfully against the bare
loader. Their fatality fires ONLY when the test/gate caller injects the
capability tables:

- `neg-weakening-a11y-seed.yaml` — `accessibility_baseline.reduced_motion:
  false`. Fatal `ProfileInvalidValueError` only under an injected
  neutral-default table where `reduced_motion` neutral = `true`: seeding
  strictly weaker than the neutral default violates the tightening law
  (clarify R4; research R6).
- `neg-unperformable-start-emphasis.yaml` — `surface_default: review` within
  `presentation_modes: [review]`. Enum-valid and internally consistent; fatal
  unknown-value class only under an injected client performable-emphasis
  vocabulary that excludes `review` — a STARTING emphasis has no post-boot
  surface in which to degrade to disabled-with-explanation (clarify R3;
  research R8).

Provenance: structural shapes copied from the published Medx example pack
(`xFactories/MedxFactory/…/patient-intake-avatar-profile.yaml`); all values
authored test-local — the Medx repo is reference material, never a runtime
input (research R8).
