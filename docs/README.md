# Documentation index

Status: draft
Kind: reference
Repository context: openAvatar (the neutral avatar client)
Purpose: index every file under `docs/` — the release, validation, pin, and accessibility records — so each is reachable from the root README instead of orphaned

This directory holds openAvatar's dated evidence records and runbooks. Records
are immutable once dated; this index is not — it is expected to grow as new
dated records land.

## Release

| Doc | Status | What it records |
| --- | --- | --- |
| [`demo-release-hardening-2026-08-25.md`](demo-release-hardening-2026-08-25.md) | record | The 2026-08-25 hardening report: reproducible Linux release builds and the real-window patient-intake walkthrough executed on this bench (change `harden-patient-intake-demo-release` § 5, capability `demo-walkthrough-evidence`; packaging half is `demo-release-packaging` § 3). States which two limitations of the 2026-07-15 quickstart record it supersedes, and for what purpose. |
| [`demo-release-hardening-2026-08-25/`](demo-release-hardening-2026-08-25/) | — | The three checkpoint screenshots the record above cites as evidence: `01-intake-track-ready.png`, `02-happy-path-complete.png`, `03-kiosk-1440x900.png`. |
| [`release-evidence.md`](release-evidence.md) | — | 2026-07-15 record of the client-behavioral evidence the offline Avatar Client Lab produces — the FR-040 owned set (13 requirements / 42 scenarios), each resolved to a fixture, golden, or named successor. |

## Validation

| Doc | Status | What it records |
| --- | --- | --- |
| [`quickstart-validation.md`](quickstart-validation.md) | — | 2026-07-15 offline walkthrough of `specs/002-avatar-client-lab/quickstart.md` Steps 0–6. Immutable and unedited by this change; the 2026-08-25 release record above states which of its limitations it supersedes for demo-release readiness, and for what purpose. |

## Pin

| Doc | Status | What it records |
| --- | --- | --- |
| [`pin-resync-runbook.md`](pin-resync-runbook.md) | — | Realization-time checklist for re-synchronizing `contract_pin.yaml` against the then-current published `contracts/manifest.yaml`, run whenever an upstream prerequisite lands, before cutting a client release. |

## Accessibility

| Doc | Status | What it records |
| --- | --- | --- |
| [`wcag-exception-register.md`](wcag-exception-register.md) | draft | Canvas-Web WCAG 2.2 exception register: the success criteria excepted (non-gating) on the canvas (CanvasKit) web build, with per-criterion CanvasKit rationale; records that no F1–F4 web AA claim is made. |

## Known documentation debt

Noted here, not acted on — this is separate post-split debt that
`harden-patient-intake-demo-release` deliberately leaves alone (see that
change's `design.md` and `proposal.md`, "Deliberately out of scope"):

- **Stale `Repository context: codexFactory` headers.**
  `grep -rn "Repository context: codexFactory" docs/ packages/` finds **1**
  occurrence today, in `docs/wcag-exception-register.md` — a leftover from
  before the 2026-08-03 subtree split of this repo out of `opensoft/codexFactory`.
- **codexFactory-era task-id prose in comments** (`T026`, `T095`, `T097`, …)
  throughout `packages/`, predating the same split.

Both want their own documentation-hygiene pass, not a release-hardening change.
