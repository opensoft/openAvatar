# profile-bundle-loading Specification

## Purpose
TBD - created by archiving change consume-domain-profile-bundles. Update Purpose after archive.
## Requirements
### Requirement: Optional bundle with naked fallback
The client MUST attempt to load a domain avatar-first-ui profile bundle from
the conventional bundled asset location (`assets/profile/`) at boot, and MUST
treat an ABSENT bundle as a valid configuration selecting the neutral defaults
(naked mode) without error, warning-free in production logs.

#### Scenario: No bundle shipped
- **WHEN** the app boots and no `assets/profile/` bundle exists
- **THEN** the loaded profile config is null, every presentation seam uses
  exactly today's neutral default, and boot completes normally

#### Scenario: Valid bundle shipped
- **WHEN** the app boots and a schema-conformant profile document plus its
  referenced persona catalog exist under the bundle location
- **THEN** the client resolves a fully-typed immutable profile config before
  mounting the shell, and no neutral default overrides a profile-provided value

### Requirement: Fail-closed on invalid bundles
The loader MUST distinguish ABSENT (valid naked mode) from PRESENT-but-invalid,
and MUST fail closed on any invalid bundle: parse failure, schema-required
field missing or ill-typed, unknown `surface_default`, wrong `kind`, dangling
`catalog_locator`, or persona id unresolved in the referenced catalog. A failed
load MUST apply NOTHING to the running app and MUST surface the typed error
reason rather than silently falling back to naked mode.

#### Scenario: Dangling persona reference
- **WHEN** the profile declares a `persona_reference` whose `catalog_locator`
  file is absent from the bundle or lacks the declared persona id/version
- **THEN** boot fails with the typed dangling-reference error, no shell mounts,
  and the error names the unresolved locator and expected persona id

#### Scenario: Malformed profile document
- **WHEN** the profile YAML fails to parse or violates a required-field rule of
  the pinned profile schema subset the loader consumes
- **THEN** boot fails with the corresponding typed load-error class and applies
  zero partial configuration

### Requirement: Deterministic pure loading
Profile loading MUST be a pure function of the bundle bytes: same bytes in,
same typed config out. The loader MUST NOT read the clock, ambient randomness,
the network, the openxFactory checkout, or any vendored contract path beyond
schema-shape knowledge embedded in code.

#### Scenario: Replay stability
- **WHEN** the same bundle bytes are loaded twice in any order
- **THEN** both loads yield deeply-equal typed configs and identical outcomes

### Requirement: Consumed-field subset is closed and enumerated
The loader MUST consume exactly the v1 enumerated subset — `persona_reference`
(with catalog resolution), `presentation` (`surface_default`,
`presentation_modes`), `handoff` (`roles`, `url_carries_no_secret`),
`accessibility_baseline`, `standard_controls` — and MAY ignore all other
blocks. Adding a consumed field MUST be a deliberate change to this capability.

#### Scenario: Profile carrying only unconsumed extras
- **WHEN** a conformant profile carries additional blocks outside the consumed
  subset (e.g. `retention_overlay`, `timing`)
- **THEN** loading succeeds and those blocks have zero effect on client behavior

### Requirement: Offline boundary
Bundle loading MUST perform zero network calls and MUST NOT read the
openxFactory checkout, the aggregate manifest, or modify any vendored path.
Bundles are build-time assets owned by the distribution overlay.

#### Scenario: Offline environment
- **WHEN** the client boots with a valid bundle on a machine with no network
- **THEN** loading succeeds identically to an online environment

