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

### Requirement: The neutral client hardcodes no domain identity
This repository MUST NOT hardcode a domain persona id, persona display name,
wordmark, or domain-specific application title on any surface — production
entrypoint, harness entrypoint, shell, widget, or demo scaffolding. Domain
identity MUST reach any rendered surface only as data resolved from a profile
bundle (or, once branding lands, a branding overlay), so the "pin and profile,
never fork" doctrine holds in code and not only in prose.

#### Scenario: Demo identity comes from a bundle
- **WHEN** the demo renders a domain persona and display name
- **THEN** those values are resolved from a profile bundle's persona catalog
  through the existing profile provider seam, not from a constant declared in this
  repository's source

#### Scenario: Neutral defaults with no bundle
- **WHEN** any entrypoint runs with no profile bundle present
- **THEN** it renders exactly today's neutral defaults, inventing no persona and
  no domain title

#### Scenario: Domain wording removed rather than relocated
- **WHEN** a domain name, persona label, or product title would otherwise be
  written into this repository's code
- **THEN** it is expressed as bundle data instead, and the code carries only the
  neutral seam that reads it

### Requirement: The harness demo uses the production profile seam
The `XF_LAB` harness MUST seed its persona and presentation through the same
profile provider seam the production entrypoint uses, rather than a parallel path,
so a walkthrough of the harness is real evidence for the profile-consumption path.
The harness demo bundle MUST remain lab-only: the production entrypoint MUST NOT
reference it, and the production build MUST stay bundle-free (naked) by default.

#### Scenario: Harness seeds through the provider seam
- **WHEN** the harness launches with its lab demo bundle present
- **THEN** the shell receives the resolved persona, presentation emphasis, handoff
  roles, and standard controls through the same provider override production uses
- **AND** the loaded configuration is subject to the same fail-closed
  ABSENT-versus-INVALID distinction

#### Scenario: Production stays naked
- **WHEN** the production entrypoint is built and inspected
- **THEN** it neither references nor bundles the lab demo bundle, and its default
  boot is naked mode

#### Scenario: Presentation-only law holds under the demo bundle
- **WHEN** the demo bundle is loaded
- **THEN** folding the deterministic intake seeds through the reducer yields the
  view-state the intake conformance gate declares, identical to naked mode

