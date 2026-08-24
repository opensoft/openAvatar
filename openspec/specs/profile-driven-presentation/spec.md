# profile-driven-presentation Specification

## Purpose
TBD - created by archiving change consume-domain-profile-bundles. Update Purpose after archive.
## Requirements
### Requirement: Profile seeds the initial presentation mode
The initial client-local presentation emphasis MUST come from the profile when
one is loaded: `presentation.surface_default` seeds it (validated against
`presentation_modes`); with no bundle, it MUST remain exactly today's
hardcoded `conversation`. The presentation mode remains client-local emphasis and MUST
NOT become or alter any authority axis.

#### Scenario: Domain defaults to work mode
- **WHEN** a profile declares `surface_default: work` within a
  `presentation_modes` set including `work`
- **THEN** the first rendered frame emphasizes per the work-mode emphasis map,
  all five regions remain present, and authoritative status is never hidden

#### Scenario: Naked default unchanged
- **WHEN** no bundle is present
- **THEN** the initial mode is `conversation` — byte-identical to current
  behavior, including every existing golden

### Requirement: Session persona identity from the resolved profile
The shell MUST render the resolved catalog entry's identity as the session
persona (`persona_id`, `persona_version`, display name) when the profile
resolves its `persona_reference`, with the same continuity guarantees as
today (stable `persona:<id>` keying; continuity across mode switches). With no
bundle, the shell renders exactly what it renders today. The client MUST NOT
invent persona identity absent a resolved entry.

#### Scenario: Persona surfaced from bundle
- **WHEN** a valid bundle resolves `medx.patient_guide` v1 to a catalog entry
- **THEN** the persona surface keys `persona:medx.patient_guide`, shows the
  catalog display name, and survives presentation-mode switches unchanged

### Requirement: Handoff panel roles from the profile
The handoff/settings region MUST offer exactly the profile's `handoff.roles`
set when a bundle is loaded (the patient-facing subset, distinct from
escalation targets), and today's fixed role set when no bundle is loaded.
Handoff surfaces MUST carry no secret-bearing URL regardless of configuration
(`url_carries_no_secret` is asserted, not configurable).

#### Scenario: Clinician handoff roles configured
- **WHEN** a profile declares handoff roles `[clinician, care_team_nurse,
  accountable_human]`
- **THEN** the handoff panel exposes exactly those roles and never an
  escalation-only target such as `support_operator`

### Requirement: Action bar reflects standard controls with honest fallbacks
The action bar MUST derive its button set from the profile's
`standard_controls`, rendering each control in its canonical intent class.
A profile-declared control the client cannot yet perform MUST render as
disabled-with-explanation (the schema's own fallback pattern) — never silently
absent and never falsely enabled.

#### Scenario: Unimplemented control declared
- **WHEN** a profile declares a standard control outside the implemented set
- **THEN** that control appears disabled with its declared/explanatory reason,
  performs no action, and does not disturb focus order of enabled controls

### Requirement: Presentation-only law
Profile-derived configuration MUST reach only rendering seams (shell regions,
action bar, persona surface, a11y primitives). It MUST NOT parameterize the
session reducer, MUST NOT alter canonical AVC command/event/snapshot shapes,
MUST NOT relax any fail-closed invariant, and domain overlays may only tighten
restrictions (e.g. restricted tool classes), never loosen them.

#### Scenario: Reducer isolation
- **WHEN** any profile is loaded (valid, maximal, or minimal)
- **THEN** folding any deterministic seed through the reducer yields the exact
  view-state the intake conformance gate declares, identical to naked mode

