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

## Release evidence

`release_evidence.yaml` stands beside `contract_pin.yaml` because it answers
the same kind of question: what exactly was released, and against what. It is
the record `repo-boundary-governance` "Avatar-client release evidence" obliges
every openAvatar release to carry — source revision, Flutter and platform
versions, the pinned bundle and its digests, fixture conformance, dependency
lock, secret scan, test evidence, client integrity, and rollback target.

It is GENERATED, never hand-edited:

```sh
dart run packages/avc_contracts/tool/gen_release_evidence.dart \
    --generated-at=<ISO-8601>
```

Every element is a **run**, a **read**, or a **probe**, and its shape says
which. A run records the command, its exit code, its own verdict line verbatim,
and a digest of its captured output. A read records the file consulted and that
file's SHA-256. A probe records what was searched for and what was found. So
the file reports evidence rather than claims — and the claim itself is
enforced: `gate-release-evidence-freshness` fails if any element carries none
of the three, or if any recorded run is missing one of its four fields.

`melos run ci` re-checks the artifact two ways:
`gate-secret-scan` re-runs the scan over the whole working tree, and
`gate-release-evidence-freshness` fails if the committed record has stopped
describing this tree or if any dependency resolves from a git or path source.

**Read `verdict:` first.** Today it reads `BLOCKED`: eight of the nine
elements are satisfied by a real run, and the ninth — client integrity —
is not satisfiable in this repository yet, because no code-signing
certificate and no web deployment exist. The requirement's own scenario
(RBG-002-S02) makes that a release blocker rather than a note, and the file
names the owner of each half rather than rounding the gap up to green.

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

## License

Opensoft's openAvatar source is released under the
[Apache License, Version 2.0](LICENSE). Bundled third-party material
retains its original terms. See [NOTICE](NOTICE) for the Roboto attribution.
