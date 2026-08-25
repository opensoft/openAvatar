# Lab-only demo profile bundle

`Status: record`

The patient-intake demo's domain identity, expressed as **bundle data** rather
than as a constant in this repository's source.

| File | Role |
| --- | --- |
| `profile.yaml` | the avatar-first-ui profile document the harness boots |
| `persona-catalog.yaml` | the persona catalog `profile.yaml` references (`catalog_locator`) |

## Why it is here and not elsewhere

- **Not in source.** `profile-driven-presentation` forbids this repository from
  hardcoding a domain persona id, display name, wordmark, or domain title on any
  surface — production entrypoint, harness entrypoint, shell, widget, or demo
  scaffolding. The `XF_LAB` harness therefore loads this bundle through the same
  `avatarProfileProvider` seam production uses, with the same
  ABSENT-versus-INVALID fail-closed distinction.
- **Not `assets/profile/`.** That path is the production overlay convention a
  *distribution* declares in its own pubspec. This bundle is lab-only: the app
  package declares it under no `assets:` key, so the production build neither
  references nor carries it and stays naked by default.
- **Not the loader's test fixtures.** `packages/avc_contracts/test/fixtures/
  profiles/happy/` carries similar values, but a `test/` tree is not a shipping
  surface and a release bundle must never carry test fixtures.

## How it reaches a running demo

`tool/build_linux_releases.sh` copies this directory to `demo/profile` beside the
**lab** binary; `lib/main_lab.dart` resolves it from
`Platform.resolvedExecutable`'s directory first, then from the development
working-directory candidates. `gate-demo-release-surface` asserts the wiring, the
production entrypoint's non-reference, and the absence of any hardcoded domain
identity in source.

Provenance: structural shapes mirror the published MedxFactory patient-intake
example pack; all values are synthetic demo values — no tenant, patient,
credential, or live endpoint.
