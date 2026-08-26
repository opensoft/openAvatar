# Proposal: harden-patient-intake-demo-release

## Why

The patient-intake demo track is behaviorally complete — the five `intake-*`
deterministic seeds are vendored
(`packages/avc_contracts/assets/contract-v1.8/examples/avatar-first-ui/fixtures/deterministic/`),
`gate-intake-conformance` folds them against their declared view-state, and the
curated demo track plus kiosk viewport already live in the `XF_LAB` harness
(`kIntakeDemoTrack` / `kKioskViewport` in `packages/app/lib/main_lab.dart`).
What is missing is everything that makes it *releasable and continuously
verified*:

1. **Nothing in this repo gates anything.** `.github/workflows/ci.yaml` is still
   the codexFactory-nested TEMPLATE it was before the DTN-022 subtree split. It
   declares `defaults.run.working-directory: apps/avatar-client-lab` — a path
   that does not exist here — triggers on `workflow_call` / `workflow_dispatch`
   only (so no push or pull request ever runs it), and provisions the SDK with
   `fvm use 3.44.4 --force` "from the runner's warm cache", which a fresh GitHub
   runner does not have. Every gate this repo owns is currently unenforced in CI.
2. **No fail-closed toolchain check.** `.fvmrc` names Flutter `3.44.4` and the
   root `pubspec.yaml` says `sdk: ^3.12.0`, but nothing rejects drift between
   `.fvmrc`, the installed framework, its bundled Dart, and the Dart SDK actually
   executing the gates. A silently different SDK invalidates the frame-exact
   golden claim.
3. **No packaged build is possible.** `packages/app` ships no `linux/` desktop
   runner, so `flutter build linux` fails with *"No Linux desktop project
   configured"*. `docs/quickstart-validation.md` (recorded 2026-07-15) still
   carries both honest limitations verbatim: limitation 1, no windowed device was
   driven; limitation 2, the packaged compile-out of `main_lab.dart` was never
   exercised through a real desktop build.
4. **The shared golden bootstrap cannot compile off the VM.** Both
   `packages/app/test/flutter_test_config.dart` and
   `packages/avatar_view/test/flutter_test_config.dart` import
   `../../../test_config/golden_config.dart` — a relative import escaping the
   consuming package's root. Under `flutter test --platform chrome` the compiler
   roots the package at `org-dartlang-app:///`, the import does not resolve, and
   BOTH Flutter packages fail to compile before a single test runs. The bootstrap
   additionally imports `dart:io` unconditionally (`File`, `Platform`) to read the
   pinned font, which is not available on the web target at all.
5. **Tag exclusion does not stop web compilation.** The intended web smoke
   (`flutter test -x golden --platform chrome`) filters by TAG, which is evaluated
   after a suite is compiled. Ten of the thirty-six Flutter-package test libraries
   import `dart:io`, and only four of those are the tagged goldens — the other six
   (`consent_withdraw_mid_speech_test.dart`, `control_loss_pause_test.dart`,
   `fail_closed_boot/*`, `intake_shell_render_test.dart`,
   `p8_takeover_recovery_replay_test.dart`) are untagged and would still be
   compiled, and still fail, on the web leg.

This work was authored and bench-proven in codexFactory PR #24 (branch
`opensoft/codexFactory@change/harden-avatar-patient-intake-demo-release`, draft,
last touched 2026-07-17) and never merged, so the 2026-08-03 DTN-022 subtree
split carried none of it into this repo. Its last CI run had Linux green with web
and Windows red — the web failure is cause 4 above; the Windows failure is
`verify_toolchain.dart` calling `Process.runSync('flutter', …)`, where `flutter`
on Windows is the batch shim `flutter.bat` and a non-shell spawn throws
`ProcessException: The system cannot find the file specified`. This proposal ports
the substance and fixes both, rather than transplanting a red branch.

## What Changes

- **Pin and verify one exact toolchain.** Add `toolchain.lock.json` (Flutter
  version, bundled Dart version, official framework revision) beside the existing
  `.fvmrc`, plus a fail-closed `verify_toolchain` tool that independently checks
  `.fvmrc`, the lock, `flutter --version --machine`, and the executing Dart SDK.
  Toolchain-executable spawning is Windows-safe (`flutter.bat` / shell spawn), so
  the verifier is a real gate on all three matrix platforms.
- **Add the checked-in Linux desktop runner** under `packages/app/linux/` with the
  locked Opensoft application id, serving BOTH entrypoints — production
  `lib/main.dart` and the `XF_LAB` `lib/main_lab.dart` — from one runner and one
  Dart codebase. No harness import enters the production entrypoint.
- **Add reproducible release builds and an additive release-surface gate.** A
  release script builds both Linux bundles (production without `XF_LAB`, lab with
  `--dart-define=XF_LAB=true`) and bundles the deterministic fixtures plus the
  lab demo profile bundle beside the lab binary. A new platform-agnostic static
  gate (`gate-demo-release-surface`) proves the runner files, both targets, the
  locked app id, the bundled-fixture wiring, and the production compile-out
  assertion are all still present — it reads files, so it gates on every platform.
- **Source the demo's domain identity through the landed profile seam, not a
  hardcoded constant.** The demo persona and presentation come from a lab-only
  demo profile bundle (`packages/app/demo/profile/`) loaded by `main_lab.dart`
  through the `avatarProfileProvider` seam that `consume-domain-profile-bundles`
  landed. The neutral client's production surface stays bundle-free (naked) and
  the neutral repo hardcodes no domain persona, title, or wordmark.
- **Add a real-window walkthrough on the Linux desktop device.** An
  `integration_test` launches the actual `main_lab.dart` application, then asserts
  the curated five-seed intake order, non-zero happy-path frame count, the
  completed outcome without entering the blocked state, Advanced-seed
  reachability, the exact 1440x900 kiosk surface with harness chrome hidden, and
  persona continuity across all of it — capturing named checkpoints from released
  synthetic fixtures only.
- **Make the CI matrix real and cross-platform-correct.** Repoint
  `.github/workflows/ci.yaml` at this repo's root, give it `push` / `pull_request`
  triggers, provision the exact SDK with a digest-pinned action instead of a
  nonexistent warm FVM cache, run `verify_toolchain` before the gate phase, and
  keep the three-platform split (Linux `ci` + goldens + release builds +
  walkthrough; Windows `ci` with goldens self-skipping and accessibility
  qualified; web `ci-agnostic` + a Chrome smoke). Scope the offline law honestly
  to the gate phase: provisioning may populate pinned caches, the gates make zero
  network calls.
- **Fix the web leg for real.** Promote the shared golden/test bootstrap into a
  dev-only workspace package consumed as `package:golden_config/…` with the pinned
  font as a package asset (no path escape, no `dart:io`), and mark every VM-only
  test library `@TestOn('vm')` so the web leg never compiles a library it cannot
  run. Linux frame-exactness is unchanged: the same pinned font, the same default
  exact comparator.
- **Record honest, dated evidence.** Add a `Status: record` release-hardening
  report with the exact toolchain, commands, results, checkpoint hashes, and the
  virtual-display limitation stated plainly; leave `docs/quickstart-validation.md`
  immutable as the 2026-07-15 record it is; add the missing `docs/README.md` index
  and link it from the root README.
- **Stay fixture-replay only.** This change adds no live transport, audio capture,
  microphone permission, VAD, WebRTC, provider adapter or credential, session
  broker, live Hermes channel, clinical write, or second workflow session, and
  edits no vendored contract, registry, or shared fixture path.

## Capabilities

### New Capabilities

- `demo-release-packaging`: one exact verified toolchain, a checked-in Linux
  desktop runner serving both entrypoints, reproducible release bundles carrying
  the deterministic fixtures, and an additive static gate that keeps the whole
  release surface and the production compile-out boundary honest.
- `demo-walkthrough-evidence`: driving the patient-intake demo in a real platform
  window on the Linux desktop device, and the dated, non-sensitive,
  limitation-stating record that walkthrough produces.
- `cross-platform-ci-gating`: this repo's own CI matrix actually gating pushes and
  pull requests post-split — exact SDK provisioning, the Linux/Windows/web split,
  a shared test bootstrap that compiles on every one of them, and toolchain tools
  that spawn executables safely on Windows.

### Modified Capabilities

- `profile-driven-presentation`: extended to the `XF_LAB` harness surface. The
  demo's domain identity must flow through the same profile seam production uses,
  and the neutral client must not hardcode a domain persona or title anywhere —
  including in harness code.

## Impact

- **`.github/workflows/ci.yaml`** — retargeted from the codexFactory-nested
  template to this repo's root, given real triggers, exact SDK provisioning, a
  toolchain-verification step, and the Linux release/walkthrough legs with
  checkpoint artifact retention.
- **`toolchain.lock.json`** (new) and **`.fvmrc`** — the machine-checkable pin.
- **`packages/avc_contracts/tool/`** — new `verify_toolchain.dart` and
  `demo_release_surface_gate.dart` (pure-Dart tools, alongside the existing
  `boundary_check.dart` / `sync_contracts.dart` precedent for process spawning),
  each with a unit suite under `packages/avc_contracts/test/`.
- **`packages/app/linux/`** (new) — the conventional Flutter Linux runner, no
  product logic in C++.
- **`packages/app/lib/main_lab.dart`** — the lab app class becomes launchable by
  the integration walkthrough, gains a capture boundary, resolves fixtures beside
  the packaged executable, and seeds its persona/presentation from the lab demo
  bundle through `avatarProfileProvider`.
- **`packages/app/demo/profile/`** (new) — the lab-only demo profile bundle
  (synthetic values mirroring the published Medx patient-intake example pack),
  never referenced by `lib/main.dart`.
- **`packages/app/integration_test/`** (new) and **`packages/app/pubspec.yaml`**
  — the real-window walkthrough and its `integration_test` dev dependency.
- **`test_config/` → a dev-only `golden_config` workspace package** — consumed as
  `package:golden_config/…` by both Flutter test bootstraps; root `pubspec.yaml`
  `workspace:` gains the member.
- **VM-only test libraries** in `packages/app/test/` and
  `packages/avatar_view/test/` — `@TestOn('vm')` annotations only; no assertion
  changes, no golden regeneration.
- **`melos.yaml` + the root `pubspec.yaml` `melos:` block** — three new scripts
  (`gate-demo-release-surface`, `build-linux-releases`,
  `window-walkthrough-linux`) and the release-surface gate wired additively into
  `ci` and `ci-agnostic` after the existing gates; both files kept byte-consistent
  as the repo requires.
- **`tool/`** (new) — the two release shell scripts.
- **`docs/`** — a new dated `Status: record` hardening report plus the missing
  `docs/README.md` index; `docs/quickstart-validation.md` is not edited.
- **Upstream (openxFactory)** — none. No contract, registry, shared fixture, or
  interface-lock change; the pin in `contract_pin.yaml` is untouched.
- **Developer/CI prerequisites** — Linux desktop build dependencies (clang, cmake,
  ninja, pkg-config, libgtk-3-dev) and Xvfb on the Linux leg only.
