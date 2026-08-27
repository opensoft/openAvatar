# openAvatar

The neutral avatar client of the xFactory family: the reference
implementation of openxFactory's `avatar-first-ui` standard and the
avatar-client (AVC) contract kernel. A Flutter/melos monorepo — the
packages under `packages/` cover the app shell, avatar view, AVC
contracts, session runtime, fixture adapters, the live transport adapter,
and UI kit.

## Provenance

Extracted 2026-08-03 from `opensoft/codexFactory` `apps/avatar-client-lab/`
(subtree split at codexFactory main@25e46fd1, full history preserved),
under openxFactory change `adopt-neutral-tooling-home`'s follow-up ruling
DTN-022: the lab is neutral in purpose — it renders DOMAIN PROFILES
(including the MedxFactory patient-intake profile it ships) through one
neutral client — and openxFactory's `avatar-reference-runtime` capability
forbids deployable surfaces in the contracts repo, so the client lives in
its own repo.

## Contracts

openxFactory owns the normative surface: `contracts/avatar-client/`,
`contracts/avatar-client-lab/`, the `avatar-first-ui` profile schema, and
their validators. This repo consumes them read-only at the digest pin in
`contract_pin.yaml` (see `docs/pin-resync-runbook.md`). Contract changes
happen upstream via OpenSpec; this client follows. The full documentation
index — release, validation, pin, and accessibility records — lives at
`docs/README.md`.

## Domain descendants: pin and profile, never fork

`MedxAvatar`, `LedgerxAvatar`, and kin are DISTRIBUTIONS of this repo,
mirroring how DomainxFactories consume openxFactory: a descendant pins an
openAvatar version and carries its branding, its avatar-first-ui profile
bundle, and its deployment overlay — no divergent client code. A domain
need a profile cannot express is an upstream change to openAvatar (or to
the standard), not a fork. Upgrades are a pin bump.

The profile-bundle consumption path is real today: a distribution declares
`assets/profile/` (profile document plus every persona catalog it references)
in ITS overlaid pubspec, and the loader consumes it read-only at boot.
ABSENT means naked mode — today's defaults, warning-free. PRESENT-but-invalid
means a fail-closed loud startup failure — nothing applied, no silent
fallback. Normative layout:
`specs/001-consume-profile-bundles/contracts/bundle-layout.md`.
