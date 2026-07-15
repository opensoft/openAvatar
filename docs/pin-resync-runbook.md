# Contract-pin re-sync runbook (realization-time)

**Feature**: `002-avatar-client-lab` · **Task**: T104 · **Change task**: 9.3
(realization) · **Recorded**: 2026-07-15

The realization-time checklist for re-synchronizing
[`contract_pin.yaml`](../contract_pin.yaml) against the **then-current** published
`contracts/manifest.yaml`. Run this whenever an upstream prerequisite lands (a
P-row seed, the P1 derivation table, or the P10 machine-readable capability
register), before cutting the client release. `sync_contracts.dart` is the **only**
tool permitted to read a local openxFactory checkout and the **sole** computer/baker
of the per-file digests; every CI gate stays offline and never reads openxFactory.

## Preconditions

- A local openxFactory checkout at the release commit (its 40-hex commit is baked
  into the pin at sync time; **never** hard-coded by hand).
- The upstream artifact you are realizing has **landed** in that checkout (e.g. a
  P7/P8/P11/P12/P13 fixture, the P1 table, or the P10 register).
- You are on a branch in the shared checkout — stage explicit paths, never
  `git add -A` (shared-tree discipline).

## Checklist

### 1. Re-run `sync_contracts.dart` (the sole openxFactory reader + digest baker)
```
dart run packages/avc_contracts/tool/sync_contracts.dart --openx <path-to-openxFactory>
```
(Resolution order: `--openx <path>`, then `$OPENXFACTORY_ROOT`, then the default
sibling candidates.) This, in one pass:
- resolves the **exact 40-hex commit** of the checkout at this run and bakes it
  into both `bundles[].commit`;
- re-vendors the **contract-v1.7 kernel** (23 manifest members + 3 non-manifest
  kernel files) and the **contract-v1.8 UI-profile** set into `assets/`, without
  rewriting either on-disk format;
- re-vendors the two **standalone `vendored_evidence_inputs`** — the P2 client
  acceptance map and the P10 interim capability checklist;
- **cross-checks every `manifest_cross_checked: true` member's digest against the
  currently-published `contracts/manifest.yaml`** (the sync-time obligation, rule
  3) and resolves the current published **aggregate minor** into
  `verified_against_version`;
- enforces the **P10 verbatim `#### Scenario:` title-match faithfulness guard** on
  the 22-entry checklist against the transcription source (the transient
  `openspec/changes/implement-avatar-client-lab/specs/avatar-client-lab/spec.md`
  pre-archive; the promoted `openspec/specs/avatar-client-lab/spec.md`
  post-archive) — a mismatch **fails the sync** and the checklist must be corrected
  **before** pinning;
- **bakes** the manifest-verified per-file SHA-256 for every pinned file and the
  two evidence inputs into the pin in place.

### 2. The aggregate-minor drift rule (never hard-code the minor)
The published aggregate manifest minor **drifts between sessions** (it was
`contract-v1.11` at the 2026-07-14 check). `verified_against_version` is **resolved
and baked by `sync_contracts.dart` at sync time** — never hand-edited, never
hard-coded. If the minor moved since the last sync, that is expected: the sync
re-resolves it and re-verifies every manifest-listed digest against the new
manifest. A **digest** change on a manifest member means the neutral artifact
actually changed upstream — review the delta before accepting the re-baked pin.
`bundles[]` stays **exactly two**; the evidence inputs stay **standalone**
(non-bundle, non-manifest) — neither is ever promoted into a bundle.

### 3. Re-verify the pin offline (gate ii)
```
dart run packages/avc_contracts/tool/verify_pin.dart
```
Expected: `OK` — rejects a tag-only/commit-less pin (rule 1), recomputes every
vendored file's SHA-256 and fails on drift before any test (rule 2), requires the
v1.8 set enumerated (rule 4), enforces the P10 exactly-22 count (rule 5b). It reads
**no** manifest / upstream tree / network (offline law — the live manifest
cross-check is the sync-time obligation from step 1, not a CI read).

### 4. Re-run the full offline gate suite
```
dart run melos run ci
```
Expected: green — the finalized (T100) nine-gate suite in the mandated order: the
three static guards + gates (ii) verify_pin FIRST, (i) both lanes, (iii) replay
determinism, (iv) golden, (v) accessibility, (vi) authority derivation, (vii)
production boundary, (viii) fail-closed seam, (ix) evidence-completeness UNION, then
ALL package tests (pure `test` + `test-flutter`). On Linux (or the Linux CI job)
gate (iv) executes the pixel goldens; on Windows they self-skip (`skip:
!Platform.isLinux`) and gate (v) accessibility is the qualified/gating platform —
so `melos run ci` is the SAME command on both. The web CI job runs `melos run
ci-agnostic` (the seven platform-neutral gates, no goldens) + a headless-Chrome
smoke (T101). A golden flake is a determinism bug to **fix**, never a tolerance to
widen.

### 5. Confirm the landed prerequisite closed its tracked gap
Re-run the union gate and confirm the newly-landed artifact flipped its row from
tracked-gap to evidenced/resolved, with **no gate-source change**:
```
dart run packages/avc_contracts/tool/evidence_completeness_gate.dart
```
- A **P12/P13** kernel-`media.state` / `control_degraded` fixture → flips a gate
  ix(a) state-reachability row to evidenced.
- A **P7/P8/P11** seed → flips a gate ix(b) fixture-class scenario from tracked-gap
  to resolved (the acceptance-map's `fixture:` path now resolves to a vendored
  seed).
- **SCO-001-S05** becomes effective when the successor register's
  `status: planned → evidenced` flip lands (once `TEST-SCO-001-S05` lands in
  `fixtures/index.yaml`) and the register is content-addressed at the release
  realization step (its manifest membership is added when the next additive bundle
  version is cut — research R8).

## The P10 checklist retirement path

The interim 22-entry capability checklist
(`assets/evidence-inputs/capability-scenarios-checklist.yaml`) + its **sync-time
verbatim title-match faithfulness guard** is a **temporary** bridge (plan P10 —
the machine-readable capability-scenario register has no owning upstream task yet;
escalation). Retire it in this order when the upstream register lands:

1. Confirm the upstream **machine-readable capability-scenario register** (stable
   per-scenario IDs for the 22) has landed and is pinnable (a bundle member or a
   new standalone content-addressed input).
2. `sync_contracts.dart` vendors + content-addresses the register in place of the
   interim checklist (update `vendored_evidence_inputs[]` accordingly); the
   register's machine-checked IDs make the sync-time title-match guard **redundant**
   — drop the interim faithfulness guard from `sync_contracts.dart`.
3. Gate ix(b) then resolves each of the 22 **per-scenario** (fixture/golden/named
   successor) exactly as it does the inherited 42, instead of the interim
   **digest + exactly-22-count** posture; update
   `scenario_resolution_gate.dart` to consume the register's per-scenario
   resolution and remove the "per-scenario resolution is the outstanding P10
   register" tracked-gap note.
4. Re-run steps 3–5. The `verify_pin` rule 5b exactly-22 count remains a cheap
   invariant but is no longer the *only* capability-scenario check.

## Notes

- **Boundary (gate vii)**: never edit a neutral vendored artifact from the app;
  all upstream changes land in openxFactory and arrive here **only** via
  `sync_contracts.dart`. `boundary_check.dart` rejects an app-side edit to a
  neutral path.
- **Offline law**: only `sync_contracts.dart` reads openxFactory, and only at sync
  time. Every gate (`verify_pin`, gate ix, all of `melos run ci`) is offline and
  never reads openxFactory, the manifest, or `openspec/changes/...` at CI.
- After a successful re-sync, commit the affected submodule first, then update the
  aggregation-repo pin per the workspace CLAUDE.md shared-tree discipline.
