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

## Pre-split traceability

This repo was subtree-split out of `opensoft/codexFactory`
`apps/avatar-client-lab/` on 2026-08-03 (see the root README's provenance
note). Comments in `packages/` and the dated records under `docs/` cite the
spec artifacts they were built against, and for code that predates the split
those citations point at the **codexFactory feature
`specs/002-avatar-client-lab/`** — its task ids (`T026`, `T068`–`T097`, …),
requirement ids (`FR-0xx`), user stories (`US1`–`US6`), success criteria
(`SC-0xx`), and `contracts/` files (`ci-gates.md`, `ports.md`). None of those
artifacts are carried in this repo; they remain in `opensoft/codexFactory`
(main). In-repo `specs/` starts at `001-consume-profile-bundles`, whose task
ids resolve locally.

These citations are kept deliberately: they are the traceability record of
what each seam was authored against, and rewriting them would erase it.
Read any `T0xx`/`FR-0xx`/`US-x`/`SC-0xx` reference not scoped to an in-repo
feature as a pre-split codexFactory citation.

The post-split documentation debt noted here previously was resolved by the
2026-08-26 hygiene pass: the one stale `Repository context: codexFactory`
header (`docs/wcag-exception-register.md`) is fixed, and the task-id prose is
dispositioned as documented historical citation per the convention above.
Dated records are immutable and keep their original citations verbatim.
