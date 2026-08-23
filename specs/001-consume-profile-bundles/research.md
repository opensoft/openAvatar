# Research: Consume Domain Profile Bundles

Phase 0 output — every technical unknown resolved. Decisions below are
binding for `/speckit-tasks` elaboration unless a clarify-round answer
supersedes them.

## R1 — YAML parsing dependency (loader in lib/)

**Decision**: Promote `yaml: 3.1.3` from `dev_dependencies` to `dependencies`
in `packages/avc_contracts/pubspec.yaml`. Exact pin stays.

**Rationale**: The loader parses bundle YAML in the RUNTIME surface (lib/),
so a dev-dep no longer suffices. Bench law already exact-pins this version;
the pubspec comment records it was "already the resolved transitive version
in the shared root lockfile, so promoting it to a direct dep does not move
the lock." Zero lock churn, zero new supply chain.

**Alternatives considered**: hand-rolled parser (rejected: absurd risk for a
solved problem); json/yaml conversion via map literals only (rejected: same
thing worse). Determinism guard compliance: yaml is pure Dart, no forbidden
APIs — same verdict the T009/T024 tools already recorded.

## R2 — Schema-shape knowledge: embedded code vs runtime validation

**Decision**: NO runtime JSON-Schema evaluation in lib/. The loader embeds
the consumed subset's shape (field names, types, enums) as Dart code; the
vendored schema file remains the AUTHORITATIVE REFERENCE the implementer
reads while coding and the negative fixtures pin.

**Rationale**: design decision 2 ("closed-neutral config objects… schema-
shape knowledge embedded in code"); keeps `json_schema` dev/tool-only
(existing law); fail-closed typed errors are more precise than generic
schema validator output; offline + pure constraints trivially hold.

**Caveat recorded**: exact field paths MUST be keyed verbatim off the
VENDORED schema (`packages/avc_contracts/assets/contract-v1.8/contracts/
schemas/avatar-first-ui-profile.schema.yaml`) and cross-checked against the
real Medx pack (`xFactories/MedxFactory/examples/patient-workflows/
avatar-first-ui/`) BEFORE coding — e.g. handoff roles appear under the
escalation block in the pack header comment while design shorthand says
`handoff.roles`; resolve the actual pointer once, at task start, not by
guessing. The gate's negative fixtures then freeze those paths.

**Alternatives considered**: runtime json_schema evaluation (rejected:
dev-only dep law, heavier boot path, vaguer errors).

## R3 — Boot-time probe seam in production main.dart

**Decision**: `main()` becomes async: probe `assets/profile/profile.yaml`
(+ referenced catalog files) via `rootBundle.loadString`, load → typed config,
then `runApp(ProviderScope(overrides: [avatarProfileProvider.overrideWithValue(config)]))`.
ABSENT asset (the `rootBundle` "unable to load asset" failure class caught
specifically) ⇒ null config override (or no override — default provider body
returns null). INVALID bytes ⇒ run the app into the dedicated fail-closed
boot-error screen seeded with the typed error (single static two-tier screen
per clarify R1); debug/test builds additionally assert-throw.

**Rationale**: design decision 3 (probe BEFORE mounting shell; sync provider
loaded once pre-run); `main.dart` currently does `_assertHarnessCompiledOut();
runApp(...)` — one added await before runApp keeps the production boundary
scan (gate vii) intact since `rootBundle` is Flutter-app-layer, not vendored,
not harness. Provider-override pattern matches locked decision 2 exactly
(the fixture/clock seams work identically).

**Alternatives considered**: `--dart-define` config paths (rejected in
design); lazy FutureProvider inside the widget tree (rejected: partial UI
mount before config known violates apply-nothing-or-everything).

## R4 — Initial-state composition without touching the reducer

**Decision**: `SessionState.initial()` gains ONE optional parameter
`PresentationMode? seedMode = null` (default preserves byte-exact behavior).
`m0InitialSessionState()` stays UNCHANGED. The app-level
`sessionInitialStateProvider` composes: watch `avatarProfileProvider`;
config present with a resolved surface_default ⇒ rebuild the M0 initial
state with the seeded mode (same construction as `m0InitialSessionState()`
plus the seed argument); else today's exact value. The provider gains
`dependencies: [avatarProfileProvider]` per the nested-scope re-creation
law documented on `sessionRunProvider`.

**Rationale**: design decision 4 (seed without touching reducer logic);
existing session suites must pass unchanged (byte-stable default); the
`dependencies:` declaration prevents the documented "notifier rooted in
parent scope" failure when tests override the profile seam alone.

**Alternatives considered**: threading profile through m0InitialSessionState
(rejected: changes avc_session public API more than needed and couples the
pure package to profile concerns beyond the enum seed).

## R5 — Shell consumption surface (persona / handoff / controls)

**Decision**: `AdaptiveAvatarShell` grows optional, naked-default-null
parameters: resolved persona (`SessionPersona?`), declared handoff role set
(`List<...>?`), declared standard-control descriptors (`List<...>?`). Null ⇒
exactly today's rendering (byte-identical goldens). Non-null ⇒ persona
surface keys `persona:<id>` with catalog display name; handoff/settings
region renders exactly the declared roles; action bar renders the declared
control set with unperformable entries disabled-with-explanation. The
emphasis switcher offer-set filters to the declared supported emphases
(clarify R2/R3 semantics live here + presentation_mode chip row).

**Rationale**: existing shell already owns these regions; `_ActionBar`
(private widget) + settings route consume plain lists today; adding optional
params keeps all 12 existing callers source-compatible and every golden
stable. Continuity guarantee rides the existing stable-keying machinery.

**Alternatives considered**: new widget subtree owned by providers directly
(rejected: larger diff against a byte-identity requirement; param seam is
the minimal reviewable surface).

## R6 — Accessibility baseline seeding point

**Decision**: Seeds flow through the EXISTING a11y toggle state the shell
already manages (the `a11y_toggle:*` machinery, e.g. pseudo_locale) — the
profile supplies STARTING values composed at initial-state/provider level;
user toggles keep working unchanged. A weakening seed (strictly weaker than
today's neutral default for that flag) is a LOAD-TIME fatal invalid-input
error (clarify R4). Flags the client has no neutral default for may be set
freely (additive).

**Rationale**: FR-012 + one-source law already recorded in pseudo_locale.dart
("ONE source… never an independent second source") — seeds must enter behind
the SAME flag, never a parallel channel.

## R7 — CI gate wiring

**Decision**: New script `gate-profile-loader` runs
`dart run packages/avc_contracts/tool/profile_loader_gate.dart`; wired into
BOTH `melos.yaml` AND the workspace-root `pubspec.yaml` `melos:` block
(byte-consistent edit of both files — melos executes the root block),
positioned immediately after `gate-schema-conformance` in BOTH the `ci` and
`ci-agnostic` sequences (design decision 5). The tool replays: each negative
fixture → its exact typed error class; happy-path fixture → deep-equal
expected config; determinism spot-check (load twice, compare).

**Rationale**: mirrors how verify_pin/schema_conformance tools are structured
and ordered today; ci-agnostic inclusion keeps the web lane covered (pure
Dart, no platform split).

**Alternatives considered**: folding into gate-schema-conformance (rejected:
conflates upstream-fixture conformance with client consumption; separate
failure signatures).

## R8 — Test fixtures: provenance and location

**Decision**: All fixtures TEST-LOCAL under
`packages/avc_contracts/test/fixtures/profiles/`: one happy-path bundle
(medx-shaped, values copied test-local from the published Medx example pack)
+ one fixture per negative class (malformed YAML, missing required block,
unknown surface_default, wrong kind, dangling catalog_locator, unresolved
persona id, unperformable start emphasis [clarify R3], weakening a11y seed
[clarify R4]). NEVER under vendored assets (boundary law). The SC-006 smoke
bundle likewise copies PUBLIC example values test-local — the MedxFactory
repo is read as reference material, never as a runtime input.

**Rationale**: design decision 5 verbatim; keeps the offline gate hermetic.

## R9 — TODO(P7) resolution text

**Decision**: Replace the stale BLOCKED-on-P7 comment in
`packages/app/lib/workflows/service_intake.dart` with landed-reality wording:
five intake seeds vendored + `gate-intake-conformance` folding them since
contract-v1.12; the surface re-derives authority from view-state. No
behavior change; covered by existing suites.

**Rationale**: governance tasks.md group 5; honesty bookkeeping only.
