# Proposal: consume-domain-profile-bundles

## Why

The repo's own doctrine ("pin and profile, never fork") declares that domain
distributions (`MedxAvatar`, `LedgerxAvatar`, kin) pin an openAvatar version and
carry their branding, their avatar-first-ui profile bundle, and a deployment
overlay — with zero divergent client code. That consumption path is currently
doctrine, not machinery: the first real profile pack (MedxFactory's validated
patient-intake pack) has nothing in this client to consume it. The running app
hardcodes every neutral default — initial presentation mode `conversation`
(`SessionState.initial`), the M0 interim `workflow_projection: 'intake'`
(`m0InitialSessionState`), no persona identity (the shell renders
`SessionPersona` but nothing populates it), fixed handoff panel roles, and no
domain wording. A distribution that pins openAvatar today cannot actually
express its domain without forking.

## What Changes

- Add a **pure-Dart profile-bundle model + loader** (`avc_contracts`): parse a
  released-schema-conformant `xfactory_avatar_first_ui_profile` document into
  typed, closed-neutral config objects (persona reference, presentation,
  handoff, accessibility baseline, tool boundaries, consent mappings). No new
  schema authoring — the loader consumes the pinned contract-v1.8/v1.12 profile
  schema surface read-only.
- Seed **presentation from the loaded profile**: `presentation.surface_default`
  replaces the hardcoded initial `PresentationMode`; resolved
  `persona_reference` becomes the shell's `SessionPersona`;
  `handoff.roles` configures the handoff/settings region;
  `standard_controls` drives the action-bar button set.
- Add a **profile-bundle input path** with a neutral fallback: a distribution
  supplies its profile bundle as a bundled Flutter asset / build-time input;
  absent a bundle the client runs NAKED on exactly today's neutral defaults.
  Fail-closed on malformed bundles at load time (never partially applied).
- Preserve every governing law: profiles are **presentation-only** (they may
  only tighten — restricted tool classes, stricter consent purposes — never
  loosen), the reducer/view-state remains the sole authority source, no
  canonical AVC shape changes, no app-side edits to vendored paths
  (gate vii boundary intact).
- Resolve the stale `TODO(P7)` in `service_intake.dart`: the P7 intake-set
  remainder landed and was vendored at contract-v1.12; mark those paths
  implemented-by-conformance rather than blocked.
- Extend CI additively: a profile-loader conformance check replays a sample
  conformant profile through the loader inside the offline gate suite.

## Capabilities

### New Capabilities

- `profile-bundle-loading`: Loading and validating a domain avatar-first-ui
  profile bundle into typed neutral configuration — schema-conformant parse,
  fail-closed error classes, neutral fallback when absent, determinism (pure
  function of the bundle bytes).
- `profile-driven-presentation`: How a loaded profile seeds client-local
  presentation — initial presentation mode, session persona identity display,
  handoff-panel role set, action-bar standard controls — while never authoring
  an authority axis or changing canonical AVC shapes.

### Modified Capabilities

<!-- openspec/specs/ is empty (fresh governance home); no prior capability
     specs exist to modify. -->

None.

## Impact

- **`packages/avc_contracts`** — new `lib/profiles/` model + loader (pure Dart,
  import-split/determinism guards apply); possibly a small tool
  (`profile_loader_gate.dart`) for the additive CI check.
- **`packages/avc_session`** — `SessionState.initial()` gains an optional
  seeded presentation mode (default unchanged = conversation); no reducer
  logic change.
- **`packages/app`** — `main.dart` bootstrap loads the optional bundled
  profile asset before mounting the shell; `AdaptiveAvatarShell` consumes
  resolved persona/handoff/controls config; `session_notifier.dart` wires the
  seeded initial state provider.
- **`packages/avatar_view` / `ui_kit`** — consume persona display fields via
  existing parameters (no structural change expected).
- **Melos suite** — one additive offline gate step; existing nine gates and
  both static guards untouched.
- **Upstream (openxFactory)** — none required for v1: the profile schema and
  validator already exist in the pinned bundle. Contract-side additions (if
  any emerge) go through upstream OpenSpec per the contracts law.
