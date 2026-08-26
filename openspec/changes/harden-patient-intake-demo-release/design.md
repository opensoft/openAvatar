# Design: harden-patient-intake-demo-release

## Context

This repo is the post-DTN-022 neutral home of the avatar client (subtree-split
from `codexFactory/apps/avatar-client-lab/` on 2026-08-03). Since the split,
`consume-domain-profile-bundles` landed the profile-bundle loader plus the boot
consumption path (`avatarProfileProvider`, `ProfileBootErrorScreen`,
`gate-profile-loader`), and `add-branding-overlay` is an ACTIVE, unlanded change
adding a `branding.yaml` reader.

The release-hardening work being ported was authored in codexFactory PR #24 and
never merged. It predates both of those changes, and it predates the split — so
three of its assumptions no longer hold:

1. It hardcoded `kMedxPatientGuidePersona` and a `'Medx Patient Guide Demo'`
   MaterialApp title directly into `main_lab.dart`. In a domain-carrying
   application repo that was merely blunt; in the NEUTRAL client it now
   contradicts the repo's own doctrine ("pin and profile, never fork"), the
   `profile-driven-presentation` law that the client MUST NOT invent persona
   identity, and the `branding-overlay` capability that owns `app_title`.
2. It patched a CI workflow that lived at `apps/avatar-client-lab/.github/`,
   under a codexFactory repo-root caller. Here that same file IS the repo's only
   workflow, and it is still shaped like the nested template: a
   `working-directory` that does not exist, no push/PR trigger, and `fvm use`
   against a warm cache no runner has.
3. Its last CI run was Linux-green, web-red, Windows-red. Both red legs are real
   defects in the ported code, not environment noise, and both are load-bearing
   for the claim "this demo is continuously verified".

Standing constraints that bind every decision below: the offline law (gates make
zero network calls), determinism guards over the three pure packages' `lib`,
`test`, and `tool` trees, the boundary law (never edit vendored contract paths
from the app), the fail-closed posture, and frame-exact goldens whose flakes are
determinism bugs to fix rather than tolerances to widen.

## Goals / Non-Goals

**Goals:**

- One exact, machine-verified Flutter/Dart toolchain across bench and all three
  CI platforms, failing closed on any drift.
- A packaged Linux desktop build for both entrypoints from one checked-in runner,
  closing quickstart limitation 2.
- A real platform-window walkthrough of the patient-intake demo with honest,
  dated, non-sensitive evidence, closing quickstart limitation 1.
- A CI matrix that actually runs on pushes and pull requests, and is green on all
  three legs — which requires fixing the web compile path and Windows process
  spawning, not just adding steps.
- The demo's domain identity expressed through the landed profile seam, keeping
  the neutral client neutral.
- Every pre-existing guard, gate, test, and golden preserved in semantics and
  order; the production harness compile-out boundary untouched.

**Non-Goals:**

- Live voice, audio capture, microphone permission, VAD, WebRTC, provider
  adapters or credentials, session brokers, live Hermes control, clinical writes,
  or a second workflow session.
- Windows, macOS, web, or mobile *packaging*. Windows and web remain TEST legs of
  the gate matrix; Linux is the only release target here.
- Any upstream contract, registry, shared-fixture, or interface-lock change; the
  `contract_pin.yaml` digest pin is not resynced by this change.
- Branding/theme composition. `add-branding-overlay` is unlanded, so nothing here
  may depend on it (see D4).
- Golden regeneration or any change to golden assertions.
- MedxFactory-side pack/persona lifecycle work, and the xFactory aggregation
  submodule pointer bump (see "Deliberately out of scope").

## Decisions

### D1 — Pin the Flutter distribution; verify four surfaces independently

Keep `.fvmrc` as the human/FVM-facing pin and add `toolchain.lock.json`
(`flutter`, `dart`, `flutter_revision`). `verify_toolchain.dart` compares, as four
independent equality checks: `.fvmrc`'s Flutter version, the lock's Flutter
version against `flutter --version --machine`'s `frameworkVersion`, the machine
output's `dartSdkVersion` and `frameworkRevision`, and `Platform.version` (the
Dart SDK actually executing the gates). A drift in any one surface fails on its
own line, and the unit suite proves each surface fails independently.

Flutter 3.44.4 bundles Dart 3.12.2, so Dart is never installed separately — a
mixed SDK is a rejected configuration, not a supported one. The SDK itself is
never vendored: only portable version metadata and the comparison logic are
committed.

Rejected alternatives: a floating `stable` channel (not reproducible), pubspec
SDK ranges alone (`^3.12.0` is a compatibility constraint, not a machine pin),
and a repo-vendored SDK (size, platform specificity).

### D2 — Windows-safe toolchain spawning, as a named seam

The ported verifier's `Process.runSync('flutter', …)` is the Windows failure:
`flutter` on Windows is the batch shim `flutter.bat`, and a non-shell spawn of a
`.bat` throws `ProcessException: The system cannot find the file specified`. The
fix is a small shared resolver — the platform executable name
(`flutter.bat` on Windows, `flutter` elsewhere) spawned with `runInShell` on
Windows — used by `verify_toolchain.dart` and by any future tool that spawns an
SDK executable. It gets its own unit assertion so the regression cannot return
silently on a Linux-only bench.

Note the precedent this does NOT need to change: `boundary_check.dart` and
`sync_contracts.dart` already spawn `git`, which resolves on Windows because
`git.exe` is a real executable. The defect class is specific to `.bat` / `.cmd`
shims, and the SDK's launchers are exactly that.

Rejected alternative: always `runInShell: true`. It works but changes quoting
semantics on POSIX for no benefit; the explicit resolver keeps the Linux path
byte-identical to today.

### D3 — Check the standard Linux runner into the existing app package

Generate the conventional Flutter Linux runner at `packages/app/linux/` with the
locked application id `com.opensoft.xfactory_avatar_client` and zero product
logic in C++. Both entrypoints share that one runner and one Dart codebase:
production builds target `lib/main.dart`; demo builds target `lib/main_lab.dart`
with `--dart-define=XF_LAB=true`. No harness import is added to the production
entrypoint, and the existing `gate-production-boundary` remains the authority for
compile-out — a successful package build is *additional* evidence, never a
replacement for it.

Rejected alternative: a second demo application package. It would duplicate the
shell and weaken the one-UI / swappable-transport boundary.

Generation risk is real (the generator can overwrite Dart/package files), so the
implementation generates against a scratch project and copies in only the Linux
runner file set plus the one deliberate `pubspec.yaml` change.

### D4 — The demo's domain identity comes from a lab-only profile bundle

This is the central reconciliation with drift. Instead of the ported
`kMedxPatientGuidePersona` constant and the renamed MaterialApp title, the lab
harness loads a lab-only bundle at `packages/app/demo/profile/` (a profile
document plus the persona catalog it references, synthetic values mirroring the
published Medx patient-intake example pack) and seeds the shell by overriding
`avatarProfileProvider` — the exact seam production `main.dart` uses. Concretely:

- The neutral repo hardcodes no domain persona, display name, wordmark, or title.
- `lib/main.dart` never references `demo/profile/`; production stays naked by
  default, and `gate-demo-release-surface` asserts that non-reference statically.
- The bundle is copied beside the lab binary by the release script (the same way
  the deterministic fixtures are), so the packaged lab app resolves it from
  `Platform.resolvedExecutable`'s directory.
- The walkthrough therefore also becomes real end-to-end evidence for
  `profile-bundle-loading` and `profile-driven-presentation`, which previously had
  only widget-pipeline evidence (see the archived change's `smoke-record.md`,
  which states plainly that no display server was available).

The lab harness's own app-bar/window title stays the existing neutral harness
string. It does NOT become "Medx Patient Guide Demo" and does NOT read
`branding.yaml`: `add-branding-overlay` is unlanded, and this change must not
depend on an unlanded change. Composing the two (a lab demo `branding.yaml`
retitling the window) is a trivial, purely additive follow-on once branding lands.

Rejected alternative: reuse the loader's test fixtures at
`packages/avc_contracts/test/fixtures/profiles/happy/` as the demo bundle. They
carry the right values, but a `test/` tree is not a shipping surface, and the
release script would then copy test fixtures into a release bundle.

### D5 — Fix the web leg by construction, not by filtering

Two distinct defects, two fixes:

1. **The shared bootstrap must be importable and compilable everywhere.**
   `test_config/golden_config.dart` becomes a dev-only workspace package
   (`publish_to: none`) consumed as `package:golden_config/golden_config.dart` by
   both `flutter_test_config.dart` files. That removes the
   `../../../` path escape, which is what breaks under
   `org-dartlang-app:///` rooting. The pinned `Roboto-Regular.ttf` moves inside
   that package and is loaded as a package asset through `rootBundle` rather than
   `dart:io` `File`, which removes the second, independent web blocker; the
   `Platform.isLinux` authority check is replaced with a web-safe
   `package:flutter/foundation` equivalent. Linux frame-exactness is unchanged:
   same font bytes, same family, same DEFAULT exact comparator — no tolerance is
   introduced anywhere.
2. **Tag exclusion does not prevent compilation.** `-x golden` is evaluated after
   a suite compiles, so the six untagged `dart:io`-importing Flutter test
   libraries would still break the web leg. Every VM-only test library gets a
   library-level `@TestOn('vm')`, which the runner evaluates *before* loading a
   suite, so the web leg simply never compiles them. Assertions are untouched; the
   Linux and Windows legs continue to run exactly the suites they run today.

Known implementation wrinkle to handle when the workspace gains a member:
`melos exec --flutter …` will begin matching the new `golden_config` package, and
`flutter test` in a package with no `test/` directory errors. Either give the
package a one-line self-test or scope the affected melos scripts explicitly —
whichever keeps `melos run ci` byte-consistent between `melos.yaml` and the root
`pubspec.yaml` `melos:` block.

Rejected alternative: duplicate the ~30-line bootstrap into each package. It
removes the path escape but forfeits the single-source guarantee that both
packages' goldens are generated under the identical font and binding — the exact
property that makes the F3 avatar baselines comparable with VP-01.

### D6 — Make the workflow this repo's real gate, and scope "offline" honestly

`.github/workflows/ci.yaml` is rewritten as a repo-root workflow: drop the
`apps/avatar-client-lab` `working-directory`, add `push` (main) and
`pull_request` triggers plus `workflow_dispatch`, keep `permissions: contents:
read` and a cancel-in-progress concurrency group. SDK provisioning switches from
`fvm use --force` to a digest-pinned `subosito/flutter-action` at the exact
version — an FVM warm cache is a bench fiction on a fresh runner.

That forces one honest wording change: the template currently claims
`PUB_OFFLINE` + a warm cache make the whole job offline. The truthful invariant is
narrower and is the one the law actually cares about — *the gate phase makes zero
network calls*; provisioning may populate pinned caches. The workflow comments say
that instead of the old claim, and the per-job `offline: true` assertion step
stays as the marker for the gate phase.

The matrix keeps its three legs and their existing division of labour: Linux runs
`ci` (authoritative pixel goldens execute here) then the release builds and the
Xvfb walkthrough with checkpoint upload; Windows runs `ci` (goldens self-skip via
their `skip: !Platform.isLinux` guards, accessibility is qualified here); web runs
`ci-agnostic` plus the Chrome smoke. Release and walkthrough steps are Linux-only
`if:` guards, so Windows and web cost nothing.

### D7 — Release compilation and surface checking are additive gates

`gate-demo-release-surface` is a pure-Dart static gate: it asserts the runner file
set, the locked application id, both `--target` invocations, the exact
`--dart-define=XF_LAB=true` opt-in, the bundled-fixture and demo-bundle wiring,
the lab entrypoint's `Platform.resolvedExecutable` fixture resolution, the absence
of any harness import in production `main.dart`, and the presence of production's
`assert(!kHarnessCompiledIn)`. Because it only reads files it is
platform-agnostic, so it joins BOTH `ci` and `ci-agnostic` after the existing
gates. The heavier `build-linux-releases` and `window-walkthrough-linux` scripts
stay OUT of the melos aggregates and are invoked as their own Linux-only CI steps
after `ci` passes — a packaging failure fails the job, but it never reorders or
reinterprets an existing gate.

### D8 — Evidence is a new dated record, never a rewrite of history

`docs/quickstart-validation.md` stays exactly as it is: the immutable 2026-07-15
record of what was and was not exercised on that bench. The new
`Status: record` hardening report supersedes its two limitations *for
demo-release readiness* and says so explicitly, carrying the exact toolchain,
commands and outcomes, the distinct production/lab payload digests, checkpoint
hashes, and the limitation stated plainly: Xvfb proves platform launch, rendering,
and interaction, and is not a physical-monitor ergonomics study or a live
assistive-technology audit. The in-process accessibility gate remains the
automated a11y evidence, and the canvas-web WCAG exception register stands.

The repo has no `docs/README.md`; this change adds one as the doc index and links
it from the root README, so the new record is reachable rather than orphaned.

### D9 — Screenshot capture is honest about its mechanism

Flutter 3.44.4 does not implement the `integration_test` screenshot platform
channel on Linux. The walkthrough therefore captures the rendered Flutter surface
from inside the same GTK integration process through a keyed `RepaintBoundary`
mounted by the lab app's `MaterialApp.builder`. This is recorded as what it is:
the window, the runner, the disk-backed fixtures, the Linux device, and the
interactions are all real; the PNGs exclude window-manager decoration and are not
a compositor-level screen grab.

## Risks / Trade-offs

- [The generated runner overwrites existing Dart/package files] → generate into a
  scratch project, copy only the Linux file set, and let
  `gate-demo-release-surface` pin the expected file list thereafter.
- [Linux golden rendering shifts after adding desktop dependencies] → run the full
  existing `melos run ci` (including pixel goldens) under the pinned SDK BEFORE
  any release build, and treat any golden movement as a blocking determinism bug,
  never a tolerance change.
- [Moving the pinned font into a package changes golden bytes] → the font file is
  copied byte-for-byte and loaded under the same family; the Linux golden suite is
  the acceptance test for this move, and it must pass with zero regenerated
  baselines. If any baseline moves, the move is wrong.
- [`@TestOn('vm')` silently drops coverage from the Linux/Windows legs] → those
  legs are VM platforms, so the annotation is inert there; the implementation
  records suite counts before and after to prove nothing stopped running.
- [Xvfb proves launch but hides physical desktop ergonomics] → drive the real GTK
  window, record Xvfb explicitly, and claim no manual accessibility audit (D8/D9).
- [Checkpoint PNGs leak fixture content] → only released synthetic deterministic
  fixtures and the synthetic demo bundle are used, and the evidence is scanned for
  credential, tenant, and patient identifiers before it is committed.
- [Adding a workspace member perturbs melos scoping] → D5's wrinkle note; both
  script sources stay byte-consistent, and `melos run ci` end-to-end green is the
  acceptance test.
- [The workflow becoming a real gate turns a latent red into a blocked branch] →
  that is the point, and it is why the two red-leg fixes are requirements of this
  change rather than follow-ons.

## Migration Plan

1. Land the toolchain pin, the Windows-safe spawn seam, and `verify_toolchain`
   with its unit suite — nothing else depends on an unverified SDK.
2. Land the web fixes (the `golden_config` package move and `@TestOn('vm')`) and
   prove `melos run ci` plus a local `--platform chrome` run are green, with zero
   golden baselines regenerated.
3. Land the Linux runner, the lab demo bundle and its provider seeding, the
   release script, and `gate-demo-release-surface`; wire the gate into both
   aggregates.
4. Land the integration walkthrough and the two shell scripts; run them from a
   clean build state.
5. Rewrite the workflow, then verify each leg on the branch before evidence is
   written.
6. Write the dated record and the doc index from the actual command outputs — never
   in advance of them.

Rollback is per-slice and independent: removing the workflow rewrite, the release
scripts, the runner, the walkthrough, or the record each leaves a coherent repo.
The one slice worth calling out is the `golden_config` package move, which touches
two existing bootstraps; reverting it restores the current (VM-only-green) state.

## Resolved Questions

- **Where does the demo's Medx identity live?** RESOLVED — a lab-only profile
  bundle read through the landed `avatarProfileProvider` seam, never a constant in
  neutral code (D4). This is the deliberate departure from the ported diff.
- **Does the walkthrough depend on `add-branding-overlay`?** RESOLVED — no. That
  change is active/unlanded; the lab window keeps its neutral harness title and
  branding composition is a later additive follow-on (D4).
- **Is `-x golden` enough to make the web leg green?** RESOLVED — no. Tag
  filtering happens after compilation, and six untagged `dart:io` test libraries
  would still break it; platform selection must be `@TestOn('vm')` (D5).
- **Is the Windows failure environmental?** RESOLVED — no, it is a code defect:
  non-shell spawning of the `flutter.bat` shim (D2).
- **Which platforms are release targets?** RESOLVED — Linux only. Windows and web
  remain test legs of the gate matrix (Non-Goals).

## Deliberately out of scope

- **MedxFactory pack/persona lifecycle finalization**, which PR #24 carried as its
  section 4. It belongs to MedxFactory, not to the neutral client, and it has
  since landed there independently (`docs: ratify patient guide avatar pack`).
- **The xFactory aggregation submodule pointer bump.** openAvatar is an xFactory
  submodule, but the pointer commit is aggregation-repo bookkeeping performed after
  this change lands — not an artifact this repo authors. The archived
  `consume-domain-profile-bundles` change carried no such task either.
- **PR #24's dated 2026-07-17 record and its three checkpoint PNGs.** Evidence is
  produced by the run that actually happens here; importing another repo's
  screenshots as this repo's evidence would be a fabrication.
- **The stale `Repository context: codexFactory` headers** in `docs/*.md`, and the
  codexFactory-era task-id prose (`T044`, `T101`, …) throughout the comments. Both
  are real post-split debt and neither belongs in a release-hardening change; they
  want their own documentation-hygiene pass.
