---
description: "Task list for feature implementation"
---

# Tasks: Consume Domain Profile Bundles

**Input**: Design documents from `/specs/001-consume-profile-bundles/`

**Prerequisites**: plan.md (required), spec.md (required for user stories),
research.md (R1–R9 binding decisions), data-model.md, contracts/
(loader-api.md, bundle-layout.md), quickstart.md

**Tests**: INCLUDED — mandated by spec SCs (SC-003 demonstrated classes,
SC-004 replay stability, SC-002 byte-identity) and governance tasks.md
groups 1.3/2.1/4.4. Test-first ordering applies within each story phase.

**Organization**: By user story. The shared pure machinery (loader module,
fixtures, seed seam) sits in Foundational because ALL THREE stories consume
it; story phases then deliver independently-testable increments.
Governance traceability: Foundational ≙ governance groups 1.x + 3.1;
US3 ≙ group 2.x; US1/US2 ≙ group 4.x; Polish ≙ groups 5.x + 6.x.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies)
- **[Story]**: Which user story this task belongs to (US1/US2/US3)
- Every description carries exact file paths

## Path Conventions

Monorepo (pub workspace): pure packages under `packages/avc_contracts`,
`packages/avc_session`; Flutter app under `packages/app`. Feature docs under
`specs/001-consume-profile-bundles/`.

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Dependency + convention groundwork

- [ ] T001 [P] Promote `yaml: 3.1.3` from dev_dependencies to dependencies in `packages/avc_contracts/pubspec.yaml` (research R1); evidence: `dart pub get --offline` exit 0 AND `git diff pubspec.lock` shows NO hash/version movement (bench law: promotion must not move the lock)
- [ ] T002 [P] Add the `assets/profile/` distribution-overlay convention as a doc-comment block in `packages/app/pubspec.yaml` (NO functional asset declaration — the neutral client ships no bundle directory; contracts/bundle-layout.md is the normative text)

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Pure loader machinery + seed seam consumed by ALL stories

**⚠️ CRITICAL**: No user-story work begins until this phase is complete

- [ ] T003 Resolve the consumed-subset field pointers VERBATIM from the vendored schema `packages/avc_contracts/assets/contract-v1.8/contracts/schemas/avatar-first-ui-profile.schema.yaml`, cross-checked against the real Medx pack `~/projects/xFactory/xFactories/MedxFactory/examples/patient-workflows/avatar-first-ui/patient-intake-avatar-profile.yaml` (+ `patient-persona-catalog.yaml`); record the pointer map (incl. handoff-roles actual location and url_carries_no_secret location) in `specs/001-consume-profile-bundles/schema-paths.md` — research R2 caveat; NO coding past this point guesses field names
- [ ] T004 [P] Create typed immutable config objects in `packages/avc_contracts/lib/profiles/profile_config.dart` per data-model §1 (`AvatarProfileConfig`, `ResolvedPersona`, `PresentationConfig`, `HandoffRoleSet`, `AccessibilityBaseline`, `StandardControlSet`; closed enums; const constructors; deep ==/hashCode; value semantics)
- [ ] T005 [P] Create sealed error taxonomy in `packages/avc_contracts/lib/profiles/profile_load_error.dart` per data-model §2 (EXACTLY six subclasses; messages name locator/key/value + accepted vocabulary)
- [ ] T006 Implement pure `loadProfileBundle({profileYaml, catalogs, implementedControlIds})` in `packages/avc_contracts/lib/profiles/profile_bundle_loader.dart` per contracts/loader-api.md: parse → required-field checks → enum/kind validation (start ∈ declared set AND performable-by-client vocabulary ⇒ else `ProfileUnknownValueError`; empty supported-modes ⇒ same fatal class per clarify R5) → catalog resolution (dangling locator, unresolved id/version) → tightening-law guard (weakening accessibility seed ⇒ `ProfileInvalidValueError`) → derive `implemented` flags by membership in injected capability set with REQUIRED fallback explanations (depends on T003, T004, T005)
- [ ] T007 Export the three profiles/ libraries from `packages/avc_contracts/lib/avc_contracts.dart`; no existing export removed or reshaped (depends on T004–T006)
- [ ] T008 [P] Create TEST-LOCAL fixtures under `packages/avc_contracts/test/fixtures/profiles/`: one happy-path medx-shaped bundle (+ persona catalog) with values copied from the published example pack, plus one fixture per negative class — malformed YAML, missing required block, unknown surface_default, wrong kind, dangling catalog_locator, unresolved persona id, unperformable STARTING emphasis, weakening accessibility seed — PLUS present-but-empty declaration variants: empty handoff roles, empty standard controls, empty supported_modes with a declared starting emphasis (analyze H1; research R8; depends on T003)
- [ ] T009 Pure unit suite `packages/avc_contracts/test/profiles/profile_bundle_loader_test.dart`: happy path yields DEEP-EQUAL expected config; EVERY negative fixture fires EXACTLY its typed subclass (SC-003 classes enumerated); present-but-empty variants load successfully with curated-exact-empty semantics (empty roles ⇒ zero roles; empty controls ⇒ zero controls) while empty supported_modes with a declared start fires the fatal unknown-value class (FR-013, analyze H1); load-twice determinism spot-check (SC-004); evidence also includes `dart run packages/avc_contracts/tool/import_split_check.dart` and `tool/determinism_guard.dart` exit 0 with profiles/ in scope (depends on T004–T008)
- [ ] T010 Add OPTIONAL parameter `PresentationMode? seedMode = null` to `SessionState.initial()` in `packages/avc_session/lib/session_state.dart` — default preserves byte-exact `conversation`; ZERO reducer/view-state logic changes; `m0InitialSessionState()` untouched; evidence: existing avc_session + intake-view-state suites pass UNCHANGED (governance G3.1)

**Checkpoint**: Loader + fixtures + seed seam green; user-story work may begin

---

## Phase 3: User Story 1 — A domain distribution boots with its own identity (Priority: P1) 🎯 MVP

**Goal**: Valid bundled bundle ⇒ client boots with resolved persona identity,
declared starting emphasis, declared handoff roles, declared action controls,
emphasis-switcher allowlist, seeded a11y baseline — zero neutral overrides.

**Independent Test**: Override `avatarProfileProvider` with the happy-path
config (or ship the scratch flavor bundle): persona surface keys
`persona:<id>` with catalog display name; starting emphasis active;
handoff panel offers exactly the declared roles; action bar reflects declared
controls with unperformable ones disabled-with-explanation.

### Tests for User Story 1 ⚠️ (write FIRST; verify FAIL before implementing)

- [ ] T011 [P] [US1] Persona continuity widget tests in `packages/app/test/profile_mode/persona_continuity_test.dart`: resolved persona keys `persona:<id>`, catalog display name rendered, identity survives presentation-mode switches unchanged (FR-007; US1 scenario 1)
- [ ] T012 [P] [US1] Handoff/controls widget tests in `packages/app/test/profile_mode/handoff_and_controls_test.dart`: exactly the declared roles (escalation-only targets excluded regardless of configuration), NO secret-bearing link rendered or configurable on any handoff surface regardless of declared config (`url_carries_no_secret` asserted-not-configurable invariant), declared controls rendered in canonical intent classes, unperformable entries disabled-with-explanation performing no action and NOT disturbing working controls' focus order (US1 scenarios 3–4; FR-008/FR-009, analyze M1)
- [ ] T013 [P] [US1] Emphasis allowlist widget tests in `packages/app/test/profile_mode/emphasis_allowlist_test.dart`: switcher offers EXACTLY the declared supported emphases (no undeclared neutral emphasis), starting emphasis applied on first frame, unperformable DECLARED entry renders disabled-with-explanation while an unperformable starting emphasis can NEVER reach this seam (fatal upstream) (US1 scenarios 2+5; clarify R2/R3)

### Implementation for User Story 1

- [ ] T014 [US1] Create `packages/app/lib/avatar_profile.dart`: `avatarProfileProvider` (`Provider<AvatarProfileConfig?>`, default body returns null = naked) per data-model §5 (depends on T007)
- [ ] T015 [US1] Compose seeded initial state in `packages/app/lib/session_notifier.dart`: `sessionInitialStateProvider` watches `avatarProfileProvider`; present config ⇒ M0-equivalent construction carrying `seedMode: surfaceDefault`; absent ⇒ exactly today's value; DECLARE `dependencies: [avatarProfileProvider]` on the provider (nested-scope re-creation law, research R4). Deliver `packages/app/test/profile_mode/reducer_isolation_test.dart` proving PRESENTATION-ONLY LAW (analyze H2): folding the deterministic intake seeds from the seeded vs the naked initial state yields IDENTICAL normalized authority projection — every field except presentation emphasis equal (FR-010; depends on T010, T014)
- [ ] T016 [US1] Extend `AdaptiveAvatarShell` in `packages/app/lib/adaptive_avatar_shell.dart` with optional naked-null parameters: resolved persona, declared handoff role list, declared standard-control descriptors; null ⇒ byte-identical rendering (all 12 existing callers source-compatible); non-null ⇒ persona/handoff/action-bar regions consume them per FR-007/FR-008/FR-009 (depends on T014)
- [ ] T017 [US1] Emphasis-switcher allowlist + disabled-with-explanation entry rendering in the shell's mode-chip/switcher region (`packages/app/lib/adaptive_avatar_shell.dart`): offer-set filtered to declared modes when loaded; declared-but-unperformable entries visibly disabled with plain-language explanation, no switch performed, focus order undisturbed (depends on T016)
- [ ] T018 [US1] Async production bootstrap in `packages/app/lib/main.dart`: await the `assets/profile/profile.yaml` probe via `rootBundle.loadString` BEFORE mounting; ABSENT (not-found failure class only) ⇒ null config; VALID ⇒ `avatarProfileProvider.overrideWithValue(...)`; INVALID ⇒ runApp renders the dedicated fail-closed boot screen (single static view: plain-language headline top, full typed detail beneath, NO retry, packaging-error framing, no online-channel wording per clarify R1); debug/lab builds additionally assert-throw on invalid (depends on T014)
- [ ] T019 [US1] Accessibility baseline seeding behind the EXISTING a11y toggle flags (ONE-source law — never a parallel channel) at the initial-composition seam (`packages/app/lib/avatar_profile.dart` exposing derived seeds consumed by the shell's toggle state); weakening-vs-neutral seeds cannot reach here (fatal at load, clarify R4/R6). Verification includes POST-SEED USER SOVEREIGNTY (analyze M2): after a loaded profile seeds stronger values, the user can still toggle each flag freely — including below the seeded baseline — with no clamp, conflict UX, or reversion (FR-012) (depends on T015)
- [ ] T020 [US1] Turn T011–T013 GREEN; evidence: `flutter test -x golden` in `packages/app` passes INCLUDING all pre-existing suites (no golden added/removed/re-baselined)

**Checkpoint**: US1 fully demonstrable independently (valid bundle ⇒ personalized boot)

---

## Phase 4: User Story 2 — The neutral client runs unchanged without any bundle (Priority: P2)

**Goal**: Zero-regression proof: absent bundle ⇒ byte-identical behavior,
warning-free startup.

**Independent Test**: Launch with NO provider override and NO bundle: every
existing golden passes unchanged; boot completes with neutral defaults and
no new warnings/errors tied to profile absence.

### Tests for User Story 2 ⚠️

- [ ] T021 [P] [US2] Naked-mode regression widget tests in `packages/app/test/naked_mode/regression_test.dart`: no override ⇒ conversation start, fixed handoff role set, today's action-bar set, full neutral emphasis switcher, NO persona identity invented (US2 scenario 1; FR-006/007/008/009 null branches)
- [ ] T022 [P] [US2] Boot-hygiene test in `packages/app/test/naked_mode/boot_hygiene_test.dart`: absent-bundle production path emits NO new warnings/errors referencing the profile (capture diagnostics through the app-layer probe seam; FR-002 log clause)

### Implementation for User Story 2

- [ ] T023 [US2] Golden byte-identity proof (SC-002): run `flutter test --tags golden` in `packages/app` on the Linux bench; evidence lists every baseline passing UNCHANGED (zero re-baseline commits); attach output to the feature folder (depends on T018–T020 being merged into the working tree state under test)

**Checkpoint**: US1 AND US2 hold simultaneously — personalization exists, nakedness untouched

---

## Phase 5: User Story 3 — A broken bundle fails loudly, never half-applied (Priority: P3)

**Goal**: Every negative class produces its own distinct, human-readable,
fail-closed startup failure; CI replays prove it forever.

**Independent Test**: Ship each broken fixture in turn through the gate tool
(offline, deterministic) and through one boot-level test: distinct typed
reason surfaced, nothing applied, shell never mounts.

### Tests for User Story 3 ⚠️

- [ ] T024 [P] [US3] Fail-closed screen conformance tests in `packages/app/test/fail_closed_boot/boot_screen_test.dart`: single static screen; plain-language headline visible; full typed technical detail visible WITHOUT interaction; no retry affordance exists; wording frames a PACKAGING error (never permission/safety denial, never online channels) (clarify R1; FR-003)
- [ ] T025 [P] [US3] Negative-distinctness boot tests extending `packages/app/test/fail_closed_boot/`: each negative fixture class drives the boot decision seam to ITS typed reason with ZERO partial configuration applied and no shell mount (SC-003; US3 scenarios 1–3)

### Implementation for User Story 3

- [ ] T026 [US3] Implement the additive gate runner `packages/avc_contracts/tool/profile_loader_gate.dart` (research R7): replay every negative fixture ⇒ assert EXACT typed subclass; happy fixture ⇒ deep-equal expected config; load-twice determinism check; ANY mismatch ⇒ non-zero exit naming the case (governance G2.1; depends on T006, T008)
- [ ] T027 [US3] Wire `gate-profile-loader` into BOTH `melos.yaml` AND the workspace-root `pubspec.yaml` `melos:` block (byte-consistent twin edit), positioned immediately AFTER `gate-schema-conformance` in BOTH the `ci` and `ci-agnostic` sequences (design decision 5; depends on T026)
- [ ] T028 [US3] Debug-assert parity: lab/test builds assert-throw the typed error on invalid bundles while production renders the boot screen — asserted in `packages/app/test/fail_closed_boot/` (design decision 3; depends on T024, T025)

**Checkpoint**: All three stories independently functional; failure taxonomy proven in CI

---

## Phase 6: Polish & Cross-Cutting Concerns

**Purpose**: Honest bookkeeping + end-to-end proof (governance groups 5–6)

- [ ] T029 [P] Resolve the stale `TODO(P7)` comment in `packages/app/lib/workflows/service_intake.dart` to landed-at-contract-v1.12 reality (five intake seeds vendored + gate-intake-conformance folding them; surface re-derives authority from view-state); NO behavior change; existing suites pass (governance G5.1)
- [ ] T030 [P] README doctrine pointer: extend the "Domain descendants" section in `README.md` with the now-real consumption path (assets/profile/ convention + naked fallback + fail-closed posture), linking specs/001-consume-profile-bundles/contracts/bundle-layout.md (governance G5.2)
- [ ] T031 Full offline end-to-end proof (SC-005, governance G6.1): `melos run ci` exit 0 — nine existing gates untouched PLUS `gate-profile-loader` present after gate-schema-conformance in the executed sequence; capture the step list as evidence
- [ ] T032 SC-006 recorded smoke: launch the app against the sample medx-shaped bundle (scratch flavor, values copied test-local from the published pack per quickstart §3); observe `persona:medx.patient_guide` keying, catalog display name, declared starting emphasis, handoff roles, action controls; append the dated record to `openspec/changes/consume-domain-profile-bundles/` (worktree copy) per quickstart §4 also covering one corrupt-bundle relaunch round-trip

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: none — T001/T002 immediate, parallel
- **Foundational (Phase 2)**: T003 gates ALL coding (schema-pointer truth);
  T004/T005/T008 parallelize after T003; T006 needs T003–T005; T007 needs
  T004–T006; T009 needs T004–T008; T010 independent of loader work
- **US1 (Phase 3)**: depends on FULL Foundational; internal order
  tests(T011–T013, parallel) → seams(T014→T015/T016→T017/T018/T019) →
  green(T020)
- **US2 (Phase 4)**: depends on US1's landed probe/shell seams (the null
  branches ARE those seams); T021/T022 parallel, then T023
- **US3 (Phase 5)**: T024/T025 need US1's boot-screen + probe seams;
  T026 needs Foundational loader+fixtures; T027 needs T026; T028 last
- **Polish (Phase 6)**: T031 requires everything; T032 requires US1+US3

### Cross-Story Notes (honest independence statement)

The three stories share the Foundational spine BY DESIGN (this feature IS
mostly shared machinery); after Phase 2 each story phase is an independently
verifiable increment over it. US2/US3 consume US1's probe/screen seams —
their independence is BEHAVIORAL (each proves a disjoint property: identity /
zero-regression / loud-failure), not artifact-disjoint.

### Parallel Opportunities

- Phase 1: T001 ∥ T002
- Phase 2: T004 ∥ T005 ∥ (T008 after T003) ∥ T010
- Phase 3: T011 ∥ T012 ∥ T013 (all before their implementations)
- Phase 4: T021 ∥ T022; Phase 5: T024 ∥ T025
- Phase 6: T029 ∥ T030

---

## Parallel Example: Foundational burst (after T003)

```bash
Task T004: "Config objects in packages/avc_contracts/lib/profiles/profile_config.dart"
Task T005: "Error taxonomy in packages/avc_contracts/lib/profiles/profile_load_error.dart"
Task T008: "Fixtures under packages/avc_contracts/test/fixtures/profiles/"
Task T010: "seedMode param in packages/avc_session/lib/session_state.dart"
```

## Implementation Strategy

### MVP First (US1 only)

1. Phase 1 → Phase 2 (Foundational blocks everything)
2. Phase 3 (US1) → STOP: demo a valid bundle booting personalized
3. Validate: T011–T013 green + existing goldens untouched

### Incremental Delivery

- +US2: zero-regression contract locked (goldens + hygiene proofs)
- +US3: failure taxonomy CI-enforced (gate in ci AND ci-agnostic)
- +Polish: bookkeeping honest, end-to-end offline proof, smoke recorded

### Persona-Squad Execution Map (pipeline prompt)

- coder delegations: one atomic task per call, goal + success criteria +
  paths + patterns + out-of-scope + evidence format
- qa gates EVERY completion claim (runs the named commands, checks exit
  codes); two consecutive QA fails ⇒ stop, consult architect
- reviewer second opinion: T006 (loader purity), T018 (bootstrap), T026–T027
  (CI wiring) — high-stakes diffs
- architect consults: any schema-pointer surprise discovered at T003

## Notes

- 2026-08-23 analyze remediation applied (speckit-analyze run: 0 CRITICAL): H1→T008/T009, H2→T015, M1→T012, M2→T019, L1→data-model.md HandoffRoleSet phrasing, L2→quickstart.md golden flag form.
- Commit discipline follows repo law: NO commits without Brett's explicit
  go-ahead (speckit auto-commit hooks are deliberately disabled)
- Evidence or it didn't happen: commands + exit codes in every completion
- Never suppress types; never delete failing tests; fail closed always
