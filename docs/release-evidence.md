# Client release evidence — Avatar Client Lab

**Feature**: `002-avatar-client-lab` · **Change task**: 9.2 (codexFactory side) ·
**Task**: T102 · **Recorded**: 2026-07-15

This records the **client-behavioral** evidence the offline lab produces for the
scenarios its governing change (`implement-avatar-client-lab`) is the named owner
of — the **FR-040 owned set**. Per FR-040 the lab's evidence is **reducer + widget
behavior**, *not* a re-proof of the schema layer (the kernel already evidences the
schema by replaying `fixtures/index.yaml` through the real draft-2020-12 validator
— gate i Lane 1). Every claim below cites a concrete suite, gate, or golden that
was executed offline on this bench; P-blocked scenarios are recorded honestly as
tracked gaps, never as resolved.

## FR-040 owned set

**13 requirements / 42 scenarios**, inherited verbatim from the two released
acceptance maps and wired by the vendored, content-addressed client acceptance map
(`assets/evidence-inputs/client-acceptance-map.yaml`, plan P2). Each scenario
resolves to a **fixture**, a **golden**, or a **named successor** (FR-040/SC-010).
The gate (ix)(b) scenario-resolution check
(`packages/avc_contracts/tool/scenario_resolution_gate.dart`, T098) is the machine
oracle for this section; its verdict on this bench:

- **24 / 42 resolved** — 11 by landed fixture, 7 by golden, 6 by named successor.
- **18 / 42 tracked gaps** — fixture-class scenarios whose upstream seed has not
  landed (these ix(b) scenario gaps are the P7 intake remainder + the one P8
  event-gap/takeover row; the P11/P12/P13 rows are the *distinct* ix(a)
  state-reachability gaps, reported separately below); reported explicitly,
  never silently green.
- Inherited count = **42**; capability-scenario count = **22** (both enforced).

Run: `dart run packages/avc_contracts/tool/evidence_completeness_gate.dart` →
`GREEN-WITH-TRACKED-GAPS` (gate ix union: ix(a) state-reachability + ix(b)
scenario-resolution, neither subsuming the other).

## Reducer behavior evidence (the pure session core)

The pure, synchronous reducer (`packages/avc_session/lib/reduce.dart`) and the
`deriveAvatarState` selector are the source of the client's runtime behavior.
Suites executed (all green, offline) — the pure `avc_session` reducer/selector
suites via `dart test`; the three `app/`-prefixed integration suites via
`flutter test`:

| Suite | Proves | Anchoring gate |
|---|---|---|
| `avc_session/test/reduce_invariants_test.dart` | monotonic `sequence`, recovery cursor, epoch/revision fencing, `command_id` idempotency, media-authorized-observed-once, producer-authority guard, revocation bound, snapshot barrier | iii replay_determinism |
| `avc_session/test/reduce_fail_closed_test.dart` | unknown enum/producer/forbidden key ⇒ safe view-state; control/policy loss ⇒ governed actions paused, authority never assumed | vi authority_derivation |
| `avc_session/test/m0_replay_test.dart` | folding `offline-acceptance.yaml` twice ⇒ byte-identical normalized view-state (`listening` baseline) | iii / SC-001 |
| `avc_session/test/six_state_selector_test.dart` | `six-state-transition-arc.yaml` derives listening→thinking→speaking; `control-lost-failure.yaml` ⇒ `blocked` never `speaking` | vi |
| `avc_session/test/derive_avatar_state_test.dart` | `control_lost`/`control_degraded` ⇒ `blocked`; unknown ⇒ fail-closed; `handoff` ⇒ `handoff` | vi |
| `app/test/consent_withdraw_mid_speech_test.dart` (T105 integration replay, `flutter test`) | P6 landed seed: media leg terminates within the revocation bound; avatar leaves `speaking` to a non-`blocked` state | iii/vi |
| `app/test/control_loss_pause_test.dart` | control/policy loss pauses governed actions immediately | vi |
| `app/test/p8_takeover_recovery_replay_test.dart` | event-gap→AVC-12 recovery (landed half via P5); lease/epoch takeover fencing (**BLOCKED on P8**, honestly asserted) | viii |

Gates vi (`authority_derivation_gate.dart`) and iii
(`replay_determinism.dart`, 5 seeds each replayed twice → byte-identical) are green
on all platforms.

## Widget behavior evidence (the rendered surface)

Widget suites (`flutter test -x golden`) + frame-exact goldens (`flutter test -t
golden`, **Linux only**). All green on this Linux bench.

| Suite / golden | Proves | FR |
|---|---|---|
| `app/test/adaptive_shell_test.dart` | five persistent regions present + reachable | FR-023 |
| `app/test/authority_status_strip_test.dart` | always-on strip binds exactly the four axes read-only; non-color cue per state | FR-023/029 |
| `app/test/presentation_modes_test.dart` | conversation/work/review change emphasis only, never a route, never hide status | FR-024 |
| `app/test/shell_reflow_test.dart` | compact→kiosk + 400% zoom reflow; persona continuity | FR-023/026 |
| `ui_kit/test/governed_action_card_test.dart` | cards render canonical intent/approval/outcome only; execute no model call | FR-015/018 |
| `ui_kit/test/outcome_rendering_test.dart` | `denied` ≠ `failed` ≠ `cancelled`; handoff shows scope, carries no token | FR-018 |
| `ui_kit/test/effect_bound_confirmation_test.dart` | caption-only consequential value demands an effect-bound confirmation; modal a11y MUSTs | FR-017 |
| `ui_kit/test/sanitizer_test.dart` | model markup / dangerous links / command-like text sanitized before render | AFU-007/FR-025 |
| `avatar_view/test/renderer_swap_test.dart` | reduced motion ⇒ single static rest frame; renderer swap preserves selector + cue + static frame | FR-021/022 |
| `avatar_view/test/non_color_cue_test.dart` | each of the six states carries a distinct non-color cue | FR-029 |
| goldens `vp01` · `f1_shell` · `f2_governed` · `f3_avatar` | frame-exact VP-01 shell, F1 five-region compact/kiosk + mode switch, F2 denial-vs-failure-vs-cancellation + pending confirmation, F3 six avatar states + reduced-motion static frame | gate iv |

## Per-requirement resolution (FR-040 owned scenarios)

| Requirement | Scenarios | Resolved by | Status |
|---|---|---|---|
| ACR-003 (media-gate slice) | S03, S04 | fixture `offline-acceptance.yaml` (fail_closed_seam) | resolved |
| ACR-004 | S01 (fixture `six-state-transition-arc`), S04 (fixture `control-lost-failure`) | fixture | resolved |
| ACR-004 | S02, S03, S05, S06 | fixture-class, **no landed seed** | tracked gap (P7/P8) |
| ACR-005 | S01 (`control-lost-failure`), S02 (`index.yaml`) | fixture | resolved |
| ACR-005 | S03, S04, S05 | fixture-class, no landed seed | tracked gap (P7) |
| ACR-006 | S01 | golden | resolved |
| ACR-006 | S02, S03, S04 | fixture-class, no landed seed | tracked gap (P7) |
| ACR-009 | S01, S02, S03 | fixture-class, no landed seed | tracked gap (P7) |
| ACR-010 | S02 (`index.yaml`) | fixture | resolved |
| ACR-010 | S01, S03 | fixture-class, no landed seed | tracked gap (P7) |
| SCO-001 | S03, S04 (`index.yaml`) | fixture | resolved |
| SCO-001 | S01, S02 | fixture-class, no landed seed | tracked gap |
| SCO-001 | **S05** | **named successor** (P9 register discharge) | resolved (see below) |
| SCO-002 | S01 (`qualify-avatar-live-voice`), S02 (`avatar-pilot-hardening`) | named successor | resolved |
| RBG-001 | S01, S02 (`implement-avatar-client-lab`) | named successor | resolved |
| AFU-003 | S01 (golden), S02 (`workflow-visualization`) | golden / named successor | resolved |
| AFU-005 | S01, S02 (golden), S03 (`six-state-transition-arc`) | golden / fixture | resolved |
| AFU-007 | S01, S02 | golden | resolved |
| AFU-008 | S01 (`offline-acceptance`), S02 (golden) | fixture / golden | resolved |
| AFU-008 | S03 | fixture-class, no landed seed | tracked gap |

## SCO-001-S05 — successor-register discharge (locked decision 7 / P9)

SCO-001-S05 ("Provider event is added") is a released **deferred** scenario whose
`owner_change` is `implement-avatar-client-lab`. It is discharged **only** via the
successor register `contracts/avatar-client/evidence-register.implement-avatar-client-lab.yaml`
(a `discharges_deferred: true` entry), **never** by an in-place flip of the released
terminal `deferred` entry. Gate ix(b) resolves it as a **named-successor
discharge**, corroborated offline from the vendored base
`evidence-register.yaml` (which carries the terminal `deferred` entry owned by this
change). The successor register itself is **factory-side**: landed upstream (P9,
validator extension `check_successor_discharge`) but not a bundle member and not
vendored into the app — its manifest registration is deferred to release
realization (research R8), and its discharge entry is `status: planned` until the
lab lands the `TEST-SCO-001-S05` client evidence node. Gate ix never reads the
sibling openxFactory checkout at CI (offline law).

## P-blocked scenarios (honest tracked gaps)

The 18 fixture-class scenarios above have **no landed seed**. Their evidencing
fixtures are factory-delivered upstream prerequisites (plan.md blocked-task
ledger) and are **drafted-for-handoff**, never self-served into the app:

- **P7** intake-set remainder → the ACR-004/005/006/009/010 intake-breadth
  scenarios (drafted in T065).
- **P8** lease/epoch-takeover + event-gap AVC-12 recovery → ACR-004-S05 takeover
  half (drafted in T066; replay test `p8_takeover_recovery_replay_test.dart`
  asserts the landed half and the blocked half honestly).
- **P11** `interrupted`/`handoff` fixtures, **P12** kernel-`media.state` fixtures,
  **P13** `control_degraded` fixture → the state-reachability gaps in gate ix(a).

Each gap auto-closes when its upstream seed lands and the pin is re-synced
(realization change task 9.3; see `pin-resync-runbook.md`, T104).

## Verification provenance (this record)

All commands run offline on this Linux bench, 2026-07-15:

- `dart run packages/avc_contracts/tool/evidence_completeness_gate.dart` → gate ix GREEN-WITH-TRACKED-GAPS (exit 0).
- `dart run melos run ci` → full offline **nine-gate** suite green END-TO-END (exit 0): analyze + 3 static guards + gates ii, i (both lanes), iii, **iv golden, v accessibility**, vi, vii, viii, ix + ALL package tests (pure `test` + `test-flutter`). This bench is Linux, so gate (iv) executed the pixel goldens for real and gate (v) ran the eleven a11y capabilities — both inside the aggregate.
- `dart run melos run gate-golden` → gate iv frame-exact (VP-01, f1_shell, f2_governed, f3_avatar), exit 0 (corroborates the gate-iv member that `melos run ci` also runs on Linux).
- `flutter test -x golden` (app) → 75 widget/a11y tests green + 2 skipped (the
  P8-blocked lease/epoch-takeover assertions, `skip: BLOCKED-on-P8`), exit 0 (the
  same suites `melos run ci` runs via `test-flutter`).

Reducer + widget behavior for the FR-040 owned scenarios is evidenced; the
remaining scenarios are explicit, tracked, upstream-blocked gaps.
