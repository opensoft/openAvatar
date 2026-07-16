# Quickstart validation record — Avatar Client Lab

**Feature**: `002-avatar-client-lab` · **Task**: T103 · **Executed offline**:
2026-07-15 · **Bench**: Linux (Dart 3.12.2, Flutter 3.44.4)

This records the end-to-end offline walkthrough of
[`specs/002-avatar-client-lab/quickstart.md`](../../specs/002-avatar-client-lab/quickstart.md)
Steps 0–6. Every headless-executable step was **run for real**; steps requiring a
windowed device/desktop toolchain were attempted with the closest real substitute
and the honest outcome (plus limitation) is recorded. The quickstart uses
illustrative command shapes (`dart run avc_contracts:verify_pin`); the executed
form is the concrete tool/suite path in this monorepo.

## Result summary

| Step | What | Executed form | Outcome |
|---|---|---|---|
| 0 | Gate ii verify_pin | `dart run packages/avc_contracts/tool/verify_pin.dart` | **PASS** (exit 0) |
| 1 | Gate i Lane 1 + Lane 2 | `dart test` spike + AFUV suites | **PASS** (exit 0) |
| 2 | M0 tracer | `dart test avc_session/test/m0_replay_test.dart` | **PASS** (exit 0) |
| 3 | Gate iv VP-01 golden | `flutter test -t golden test/goldens/vp01_test.dart` | **PASS** (exit 0, Linux) |
| 4 | Drive the harness (F1–F4) | *windowed device* → substitute: F1–F4 widget + a11y suites | **PASS via substitute** |
| 5 | Production-boundary (gate vii) | pure-dart gates + `flutter build linux` | **PASS** (gates); build **N/A** (recorded) |
| 6 | Full offline gate suite (all nine gates, incl. goldens on Linux) | `dart run melos run ci` | **PASS** (exit 0) |

All steps offline — zero network calls.

## Step-by-step

### Step 0 — Verify the pin first (gate ii)
`dart run packages/avc_contracts/tool/verify_pin.dart` → exit 0:
> `verify_pin: OK — gate (ii) content-addressed pin verified offline (69 vendored
> files recomputed; exact commit + per-file SHA-256; v1.8 set enumerated).`

Content-addressed (exact commit + per-file SHA-256 for both bundles), v1.8 set
enumerated. Fully offline (no manifest / upstream / network read at CI — the
manifest cross-check is a sync-time obligation). The interim rule-5b P10
exactly-22 count check this banner used to report was **RETIRED at
contract-v1.12** (see `contract-pin.md` rule 5): the machine-readable
capability-scenario register (9 requirements / 22 scenarios) has landed upstream
and is now pinned as a standalone content-addressed input, with gate (ix)(b)
per-scenario-resolving the 9/22 directly — so `verify_pin` no longer emits a P10
count clause.

### Step 1 — Gate (i) conformance, both lanes
- **Lane 1** (AVC draft-2020-12): `dart test test/schema_conformance_spike_test.dart`
  (in `packages/avc_contracts`) → **All tests passed** (exit 0). The eight
  fixture classes + `release_pin_cases` each fire exactly as declared through the
  real Workiva `json_schema` draft-2020-12 validator.
- **Lane 2** (bounded AFUV port): `dart test test/afuv_semantic_conformance_test.dart`
  → **All tests passed** (exit 0). The twelve negatives each fire their declared
  `AFUV-*` class exactly (ten rule codes).

### Step 2 — M0 tracer (one fixture end-to-end)
`dart test test/m0_replay_test.dart` (in `packages/avc_session`) → **All tests
passed** (exit 0). Folding `offline-acceptance.yaml` twice through the pure core
with an injected clock + id source yields a **byte-identical** normalized
view-state (gate iii / SC-001); proves the `listening` baseline.

### Step 3 — One golden (gate iv, Linux job)
`flutter test -t golden test/goldens/vp01_test.dart` (in `packages/app`) → exit 0:
> `VP-01 golden — avatar_stage + conversation_rail rendered from the M0 listening
> view-state (gate iv) … All tests passed!`

Frame-exact on this Linux bench. On Windows/web this suite is skipped
(`skip: !Platform.isLinux` + the `golden` tag excluded by the CI matrix).

### Step 4 — Drive the harness (F1–F4 exercised)
**Substitute (honest limitation).** `flutter run -t lib/main_lab.dart
--dart-define=XF_LAB=true` requires a **windowed device/desktop target**, which is
not available on this headless bench. Closest real substitute: the F1–F4 widget +
accessibility suites that assert the same behavior in-process via `flutter test`.
Executed `flutter test -x golden` (in `packages/app`) → **77 tests passed, 0
skipped**, exit 0. The lease/epoch-takeover assertions in
`p8_takeover_recovery_replay_test.dart` are **un-skipped since contract-v1.12**
(the P8 lease/epoch-takeover + snapshot-barrier fixtures have landed upstream and
are vendored), so they now run green rather than carrying the former
`skip: BLOCKED-on-P8` marker; the golden tests are *deselected* by `-x golden`,
not counted as skipped. Covered:
- **F1**: `adaptive_shell_test.dart`, `authority_status_strip_test.dart`,
  `presentation_modes_test.dart`, `shell_reflow_test.dart`.
- **F2**: `control_loss_pause_test.dart`, `consent_withdraw_mid_speech_test.dart`
  (+ `ui_kit` governed-action / outcome / effect-bound-confirmation / sanitizer
  suites).
- **F3**: `avatar_view` `renderer_swap_test.dart`, `non_color_cue_test.dart`.
- **F4**: `a11y/accessibility_baseline_test.dart`, `a11y/keyboard_only_test.dart`,
  `a11y/text_only_and_locale_test.dart`.
Limitation: interactive harness ergonomics (latency/failure injection sliders,
viewport switch UI) were not driven through a live window; their underlying
behavior is asserted by the suites above + `harness_absent_test.dart` (the harness
trips an assertion if mounted in a non-lab build).

### Step 5 — Production-boundary assertion (gate vii)
- Pure-dart boundary gates (the gate-vii members) executed green:
  - `production_boundary_gate.dart` → **OK** (owned surface clean across 62 lib
    files; production `main.dart` does not mount the harness), exit 0.
  - `boundary_check.dart` → **OK** (no app-side edit to a neutral vendored path),
    exit 0.
- **Substitute for `flutter build <target>`**: `flutter build linux --release`
  (in `packages/app`) → exit 1 with *"No Linux desktop project configured"*. This
  test-lab package ships **no** `linux/` desktop runner scaffold (nor is one in
  scope — the lab is validated via widget/golden tests and the pure-dart
  production-boundary gate, not a packaged desktop binary). **Limitation
  recorded:** the packaged-build compile-out of `main_lab.dart` was not exercised
  through a real desktop build on this bench; the production-boundary LAW
  (harness compiled out + asserted absent; no live surfaces in the owned surface)
  is nonetheless proven by the green pure-dart gate vii + `harness_absent_test.dart`
  + the production `main.dart` (`T088`) which wires `go_router` with the harness
  compiled out.

### Step 6 — Full offline gate suite
`dart run melos run ci` → exit 0. The finalized (T100) offline **nine-gate** suite
ran end-to-end, in the mandated canonical order, with zero network calls: `analyze`
+ the three static guards (import-split, determinism, gen_contracts --check) + gate
(ii) verify_pin FIRST + gate (i) both lanes + gate (iii) replay_determinism + gate
(iv) golden + gate (v) accessibility + gate (vi) authority_derivation + gate (vii)
boundary_check + production_boundary_gate + gate (viii) fail_closed_seam + gate (ix)
evidence_completeness UNION + ALL package tests (pure `test` + `test-flutter`). Gate
ix reported **GREEN-WITH-TRACKED-GAPS** (ix(a) state-reachability + ix(b)
scenario-resolution, neither subsuming the other). Because this bench IS Linux, the
two platform-split gates ran for real inside the aggregate: gate (iv) golden
executed frame-exact (VP-01 + f1_shell + f2_governed + f3_avatar) and gate (v)
accessibility passed all eleven capabilities + keyboard-only + non-color cues. The
gates stay safe on every platform via the gate steps themselves — gate (iv)'s
golden tests self-skip off-Linux (`skip: !Platform.isLinux`) and gate (v) is
qualified on Windows; the web CI job runs `melos run ci-agnostic` (the seven
platform-neutral gates) + a headless-Chrome smoke (T101).

## Honest limitations (bench-scoped)

1. **Step 4 harness** — no windowed device on this headless bench; validated via
   the F1–F4 widget/a11y suites instead of live interaction.
2. **Step 5 desktop build** — no `linux/` runner scaffold in the app package;
   `flutter build linux` cannot produce a binary here. The boundary LAW is proven
   by gate vii (pure-dart) + `harness_absent_test.dart`, not by a packaged build.
3. **Gate v accessibility** — qualified/gating on **Windows desktop** (Narrator);
   not the qualifying platform on this Linux bench. The a11y suites still execute
   green here as in-process semantics-tree tests — both standalone (Step 4) and as
   the gate (v) member now inside `melos run ci` (Step 6). On the web CI job the
   AA-bearing capabilities are exempt (no web AA claim); web a11y is the
   headless-Chrome smoke, so `ci-agnostic` omits this gate.

Everything headless-executable ran green offline; the two windowed/desktop steps
were substituted with the closest real evidence and their limitations recorded.
