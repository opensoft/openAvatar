# Tasks: harden-patient-intake-demo-release

Governance-granular work breakdown (a handing-off Speckit feature elaborates these
into an implementation task list; that detail is not duplicated here).

## Port sources

The substance being ported is codexFactory PR #24, branch
`opensoft/codexFactory@change/harden-avatar-patient-intake-demo-release` (draft,
never merged, last touched 2026-07-17) — that branch is the DURABLE source and
must be fetched when implementation starts. A convenience copy of its diff,
restricted to `apps/avatar-client-lab/` (strip that prefix to map onto this
repo's root, since this repo was subtree-split from exactly that path), was saved
at
`/tmp/claude-1000/-home-brett-projects-xFactory-xFactories-MedxFactory/965300ac-51e8-41df-acac-d30822840268/scratchpad/port/pr24-lab.diff`
alongside `pr24-workflow.diff` (the old repo-root workflow) and `old-openspec/`
(the original change docs). That scratchpad is session-local and will not
survive; treat the branch as authoritative and this proposal as the re-authored
intent.

The port is deliberately NOT mechanical. Section 4 below replaces the ported
hardcoded-persona approach, section 6 fixes the two defects that left the ported
branch red on web and Windows, and section 7 retargets a workflow that no longer
lives where the diff assumed.

## 1. Toolchain pin and verification

- [x] 1.1 Add `toolchain.lock.json` (Flutter version, bundled Dart version, official framework revision) beside the existing `.fvmrc`; confirm from the official distribution that the pinned Flutter really does bundle the recorded Dart version and revision before committing either
- [x] 1.2 Port `packages/avc_contracts/tool/verify_toolchain.dart` from the source branch: fail-closed comparison of `.fvmrc`, the lock, `flutter --version --machine`, and the executing Dart SDK, one error line per drifted surface
- [x] 1.3 Add the Windows-safe toolchain-executable seam (platform-correct launcher name plus shell invocation where the launcher is a batch shim) and route the verifier's spawn through it — this is CI bug 2, root-caused as a non-shell spawn of `flutter.bat`
- [x] 1.4 Port and extend `packages/avc_contracts/test/verify_toolchain_test.dart`: the accept case, one drift case per surface, and an assertion covering the platform-correct executable resolution so the Windows path is verified from this Linux bench
- [x] 1.5 Confirm the new tool passes the existing pure-package guards (`guard-import-split`, `guard-determinism`) — process spawning in a pure package's `tool/` tree has precedent in `boundary_check.dart` and `sync_contracts.dart`

## 2. Cross-platform test bootstrap (CI bug 1)

- [x] 2.1 Promote `test_config/` into a dev-only workspace package (`publish_to: none`) exposing the golden/test bootstrap as `package:golden_config/…`; add the member to the root `pubspec.yaml` `workspace:` list
- [x] 2.2 Move the pinned `Roboto-Regular.ttf` inside that package and load it as a package asset through `rootBundle` instead of `dart:io` `File`; replace the `Platform.isLinux` authority check with a web-safe `package:flutter/foundation` equivalent
- [x] 2.3 Repoint `packages/app/test/flutter_test_config.dart` and `packages/avatar_view/test/flutter_test_config.dart` at the package import, deleting the `../../../test_config/golden_config.dart` path escape that breaks under browser-platform `org-dartlang-app:///` rooting
- [x] 2.4 Add a library-level `@TestOn('vm')` to every VM-only test library (the ten current `dart:io` importers across `packages/app/test/` and `packages/avatar_view/test/`, four tagged golden plus six untagged), since tag filtering is evaluated only after a suite compiles
- [x] 2.5 Resolve the new-workspace-member wrinkle so `melos exec --flutter …` does not attempt `flutter test` in a package with no tests, keeping `melos.yaml` and the root `pubspec.yaml` `melos:` block byte-consistent
- [x] 2.6 Prove the fix both ways: the Linux pixel goldens pass against the existing committed baselines with ZERO baselines regenerated and no comparator tolerance added, and a local `flutter test -x golden --platform chrome` run compiles and passes for both Flutter packages; record the before/after suite counts

## 3. Linux release surface

- [x] 3.1 Generate the conventional Linux desktop runner into a scratch project, then copy only the runner file set into `packages/app/linux/` with the locked Opensoft application id and no product logic in native code; verify no existing Dart or package file was rewritten
- [x] 3.2 Add the `integration_test` dev dependency to `packages/app/pubspec.yaml` (the only pubspec change this section needs)
- [x] 3.3 Port `tool/build_linux_releases.sh`: verify the toolchain, run the release-surface gate, build the production target without the `XF_LAB` define and the lab target with it, retain both bundles separately, and copy the deterministic fixtures plus the lab demo profile bundle beside the lab binary — failing non-zero on an empty fixture payload
- [x] 3.4 Port `packages/avc_contracts/tool/demo_release_surface_gate.dart` and its unit suite, extending the checked conditions to include the lab demo bundle wiring and the production entrypoint's non-reference of it
- [x] 3.5 Port the lab entrypoint's executable-relative fixture resolution (`Platform.resolvedExecutable`) ahead of the existing development working-directory candidates, so a packaged bundle launched from anywhere finds its seeds
- [x] 3.6 Wire `gate-demo-release-surface` additively into BOTH `ci` and `ci-agnostic` after the existing gates (it reads files, so it is platform-agnostic); add `build-linux-releases` and `window-walkthrough-linux` as scripts OUTSIDE the aggregates; keep both script sources byte-consistent
- [x] 3.7 Port the `melos exec` → `dart run melos exec` hygiene fixes from the source branch so nested invocations do not require melos on `PATH` in CI

## 4. Profile-driven demo identity (departure from the ported diff)

- [x] 4.1 Add the lab-only demo profile bundle at `packages/app/demo/profile/` — a profile document plus the persona catalog it references, synthetic values mirroring the published Medx patient-intake example pack; do NOT reuse `packages/avc_contracts/test/fixtures/profiles/happy/`, which is a test surface
- [x] 4.2 Seed the harness through the landed `avatarProfileProvider` seam (the same seam `packages/app/lib/main.dart` uses), honoring the same ABSENT-versus-INVALID fail-closed distinction; DROP the ported `kMedxPatientGuidePersona` constant and the ported `'Medx Patient Guide Demo'` MaterialApp title rather than porting them
- [x] 4.3 Keep the harness window/app-bar title on its existing neutral string; take no dependency on the active, unlanded `add-branding-overlay` change
- [x] 4.4 Port the harness seams the walkthrough needs: the launchable lab app class and the keyed capture `RepaintBoundary` mounted by `MaterialApp.builder`, plus the keyed kiosk viewport
- [x] 4.5 Add assertions that no domain persona id, display name, or domain title is hardcoded anywhere in this repository's source, and that the production entrypoint neither references nor bundles the demo bundle
- [x] 4.6 Confirm naked mode is unchanged: the existing goldens and the intake conformance gate stay green, and the reducer fold under the demo bundle matches naked mode

## 5. Real-window walkthrough and evidence

- [ ] 5.1 Port `packages/app/integration_test/patient_intake_demo_walkthrough_test.dart`, re-pointing its identity assertions at the bundle-resolved persona and its title assertions at the neutral harness string; keep the checks on curated five-seed order, non-zero happy-path frame count, completed outcome without the blocked state, Advanced-seed reachability, and the exact kiosk size with harness chrome hidden
- [ ] 5.2 Port `tool/run_linux_window_walkthrough.sh` (toolchain verification, then the integration test on the Linux device under a virtual display) and retain the named checkpoints
- [ ] 5.3 Run the walkthrough from a clean build state; capture the real command outputs, the distinct production and lab payload digests, and the checkpoint hashes
- [ ] 5.4 Author the dated `Status: record` hardening report FROM those outputs — never in advance of them — including the virtual-display limitation, the in-process capture mechanism and what the images therefore exclude, and the explicit statement of which two `docs/quickstart-validation.md` limitations it supersedes and for what purpose
- [ ] 5.5 Scan the retained checkpoints and the record for credential, provider-secret, tenant, and patient identifiers; state the scan outcome in the record
- [ ] 5.6 Leave `docs/quickstart-validation.md` byte-unchanged

## 6. CI matrix remapping

- [ ] 6.1 Retarget `.github/workflows/ci.yaml` to this repository's root: drop the `apps/avatar-client-lab` working directory and every other inherited path assumption, and drop the codexFactory repo-root-caller framing
- [ ] 6.2 Add real triggers (`push` on the default branch, `pull_request`, `workflow_dispatch`) so the gates actually gate; keep read-only permissions and a cancel-in-progress concurrency group
- [ ] 6.3 Replace `fvm use --force` "from the runner's warm cache" with digest-pinned exact-version SDK provisioning, and add the toolchain-verification step before the gate phase
- [ ] 6.4 Rewrite the workflow's offline claim to its true scope — the gate phase makes zero network calls; provisioning may populate pinned caches — and keep the per-job offline assertion as the gate-phase marker
- [ ] 6.5 Keep the three legs and their division of labour: Linux runs `ci` (authoritative pixel goldens) then the release builds and the walkthrough with checkpoint artifact upload; Windows runs `ci` (goldens self-skip, accessibility qualified); web runs `ci-agnostic` plus the browser smoke with no accessibility conformance claim
- [ ] 6.6 Install the Linux desktop prerequisites and the virtual display on the Linux leg only, guarding every release and walkthrough step so Windows and web cost nothing
- [ ] 6.7 Verify each of the three legs green on the branch BEFORE the evidence record is written; a red leg is a defect to fix in this change, not a follow-on

## 7. Documentation index

- [ ] 7.1 Add the missing `docs/README.md` index covering the release, validation, pin, and accessibility records, with the new hardening record linked
- [ ] 7.2 Link the docs index from the root `README.md` so the new record is reachable
- [ ] 7.3 Note, without acting on it, the separate post-split documentation debt this change deliberately leaves alone: the stale `Repository context: codexFactory` headers and the codexFactory-era task-id prose in comments

## 8. End-to-end verification and landing

- [ ] 8.1 Bootstrap under the pinned toolchain and run `melos run ci` end-to-end green: every pre-existing guard, gate, intake conformance check, golden, accessibility suite, and package test unchanged in semantics and order, plus the new release-surface gate
- [ ] 8.2 Run both Linux release builds and the windowed walkthrough from a clean build state; confirm the two payload digests differ and the lab bundle carries its fixtures and demo bundle
- [ ] 8.3 Scan the diff and the built application for any live-surface addition — transport, audio capture, microphone permission, VAD, media plane, provider adapter or credential, session broker, live control channel, clinical write, second workflow session — and confirm none is present
- [ ] 8.4 Confirm no vendored contract, registry, or shared-fixture path was edited and `contract_pin.yaml` is untouched (the boundary gate is the oracle)
- [ ] 8.5 Validate the change strictly (`openspec validate harden-patient-intake-demo-release --strict` and `--all --strict`) and confirm it composes with `profile-bundle-loading`, `profile-driven-presentation`, and the active `add-branding-overlay` change without contradiction
