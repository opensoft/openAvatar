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
- re-vendors the three **standalone `vendored_evidence_inputs`** byte-identically
  from their openxFactory `source:` — the P2 client acceptance map, the P10
  machine-readable capability-scenario register, and the P1 avatar-state
  derivation table (no transcription/generation; the interim P10 checklist + its
  sync-time title-match guard are RETIRED);
- **cross-checks every `manifest_cross_checked: true` member's digest against the
  currently-published `contracts/manifest.yaml`** (the sync-time obligation, rule
  3) and resolves the current published **aggregate minor** into
  `verified_against_version`;
- **bakes** the manifest-verified per-file SHA-256 for every pinned file and the
  three evidence inputs into the pin in place.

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
v1.8 set enumerated (rule 4). (Rule 5 — the interim P10 checklist count — is
retired; the register is digest-checked by rule 2 like any other member.) It reads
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

## The P10 checklist retirement path — DONE (contract-v1.12)

The interim 22-entry capability checklist + its **sync-time verbatim title-match
faithfulness guard** was a temporary bridge while the machine-readable
capability-scenario register had no owning upstream task. That register has now
LANDED (`adopt-avatar-client-lab-candidates`) and the retirement is **complete**:

1. The upstream **machine-readable capability-scenario register**
   (`contracts/avatar-client-lab/capability-scenario-register.yaml` — 9
   requirements / 22 scenarios, stable `ACL-*` ids, verbatim titles) landed and is
   pinned as a standalone `vendored_evidence_inputs` entry
   (`assets/evidence-inputs/capability-scenario-register.yaml`).
2. `sync_contracts.dart` vendors it byte-identically from its `source:` (the P2
   map is the pattern); the interim checklist asset, its pin entry, and the
   sync-time title-match faithfulness guard are **removed**.
3. Gate `ix(b)` (`scenario_resolution_gate.dart`) now **per-scenario-resolves** the
   9/22 register (stable `ACL-*` id + recognized anchoring gate) alongside the
   inherited 42, retiring the interim digest+exactly-22-count posture and the
   "per-scenario resolution is the outstanding P10 register" tracked-gap note.
4. `verify_pin`'s rule 5b (CI-time count) is **removed**; the register is
   digest-checked by rule 2 like any other vendored member. The register's title
   fidelity + counts are machine-checked upstream by
   `validate-avatar-client.py::check_capability_scenario_register`.

## Reading a vendored file's own prose (it is upstream's, not ours)

Everything under `packages/avc_contracts/assets/` is a **byte-exact copy of an
openxFactory file**, reproduced by `sync_contracts.dart` and content-addressed by
the pin. Two consequences that look like defects in review and are not:

1. **Paths and scripts a vendored file names are openxFactory paths.** For
   example the vendored `interface-lock.yaml` header cites
   `scripts/validate-avatar-client.py` as what machine-checks its
   `frozen.contracts` / `frozen.reserved_identifiers` pair. That validator lives
   upstream and runs upstream; it is *correctly* absent here. Never "fix" such a
   reference by editing vendored bytes — that is precisely the drift
   `boundary_check.dart` (gate vii) rejects, and it would break the pin digest.
   Upstream prose is corrected upstream and arrives here only via a re-sync.

2. **`kernel-handoff.yaml` is a FROZEN contract-v1.7 record, not a live index.**
   It self-declares `contract_bundle_version: contract-v1.7`,
   `annotated_tag: contract-v1.7`, and `change_id:
   define-avatar-client-contract-kernel`, and it has exactly one commit in its
   upstream history — its contract-v1.7 realization. Its `per_file_digests`
   block and its `compatibility_instructions` ("recompute sha256 over each file
   … a mismatch means the copy is stale or tampered and MUST be rejected") are
   scoped to **that tag**, whose commit is `ddff475f`. Verified 2026-08-27: all
   23 recorded digests match `ddff475f` exactly. Against a later pinned commit
   four of them differ (`interface-lock.yaml`, `acceptance-map.yaml`,
   `fixtures/index.yaml`, `evidence-register.yaml`) — that is the record
   describing contract-v1.7, not drift. Do **not** replay its instructions
   against the currently pinned tree, and do not expect a re-sync to move it.
   The live per-file check is `verify_pin` (gate ii) against
   `contract_pin.yaml`; the live upstream index is openxFactory's
   `contracts/manifest.yaml`, cross-checked at sync time.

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
