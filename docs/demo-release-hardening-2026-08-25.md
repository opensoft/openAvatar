# Demo release hardening — 2026-08-25

Status: record
Kind: release evidence
Repository context: openAvatar (the neutral avatar client)
Purpose: record the reproducible Linux release builds and the real-window patient-intake walkthrough that were executed on this bench, and state which two limitations of the 2026-07-15 quickstart record they supersede and for what purpose
Realizes: change `harden-patient-intake-demo-release` § 5 (capability `demo-walkthrough-evidence`); the packaging half is `demo-release-packaging` § 3

## Result

**PASS, for the scope stated below.** The offline patient-intake demo now has a
fail-closed toolchain check, a checked-in Linux desktop runner, two distinct
retained release bundles built from that one runner, and an automated walkthrough
that drives the XF_LAB harness as a **real GTK desktop application** on the Linux
platform device. The walkthrough ran three times from this tree — once from a
clean build state, once incrementally, and once through its melos script — and
produced byte-identical checkpoints every time.

Every number, digest, hash and banner below was transcribed from the command
output of a run that actually executed on this bench. None was written in
advance of its command.

### Scope — what this record does and does not claim

| Claim | Status here |
|---|---|
| Pinned toolchain verified fail-closed | claimed (`verify_toolchain`, below) |
| Two distinct Linux release bundles from one checked-in runner | claimed (payload digests, below) |
| The demo driven in a real platform window, with checkpoints | claimed (walkthrough, below) |
| Domain identity resolved from a profile bundle, not from source | claimed (walkthrough + `gate-demo-release-surface`) |
| The three-leg CI matrix green | claimed by the [2026-08-26 addendum](#addendum-2026-08-26-the-three-leg-ci-matrix-on-github-actions) at the end of this record, NOT by the body above — which was written before any leg had run to completion |
| `melos run ci` end-to-end green on this tree | **NOT claimed** — that is the § 8 landing run |
| Any manual usability or assistive-technology audit | **NOT claimed** — see "Limitations" |

## What this supersedes, and for what purpose

The [2026-07-15 quickstart validation record](quickstart-validation.md) is left
**byte-unchanged**. It is the honest record of what that bench could and could not
exercise, and a limitation truthfully recorded is not rewritten later.

For the narrow purpose of **demo-release readiness**, this dated record supersedes
exactly two of its three "Honest limitations (bench-scoped)":

1. **Limitation 1 — "Step 4 harness: no windowed device on this headless bench;
   validated via the F1–F4 widget/a11y suites instead of live interaction."**
   Superseded: the harness is now driven through a real GTK application window on
   the Linux platform device (see "Real-window walkthrough"). The widget/a11y
   suites remain in force; they are no longer the *only* evidence.
2. **Limitation 2 — "Step 5 desktop build: no `linux/` runner scaffold in the app
   package; `flutter build linux` cannot produce a binary here."**
   Superseded: `packages/app/linux/` now carries the conventional runner with the
   locked application id, and both entrypoints package from it (see "Release
   bundles"). The packaged build is *additional* evidence for the production
   compile-out boundary — `gate-production-boundary` remains its authority.

**Limitation 3 (accessibility qualified on Windows desktop) is NOT superseded.**
It stands exactly as written, and nothing in this record touches it.

## Bench and toolchain

- Repository: `opensoft/openAvatar`, branch `change/hp-walkthrough`, on the
  integrated §1–§4 tree at `9ea591e`.
- Host: Ubuntu 24.04.4 LTS, kernel `6.6.87.2-microsoft-standard-WSL2` (WSL2);
  Linux desktop target, executed inside the pinned `flutter-bench` container.
- Flutter `3.44.4`, official framework revision
  `ad70ec4617166f1c38e5d2bfd388af71fda14f06`; bundled and executing Dart `3.12.2`.
- Linux desktop prerequisites present on the bench: Clang 18.1.3, CMake 3.28.3,
  Ninja 1.11.1, pkg-config 1.8.1, GTK 3 (`gtk+-3.0` 3.24.41), and Xvfb.
- Virtual display: `Xvfb -screen 0 1600x1000x24`, driven through `xvfb-run -a`.

`dart run packages/avc_contracts/tool/verify_toolchain.dart`:

```text
verify_toolchain: OK — Flutter 3.44.4 (ad70ec4617166f1c38e5d2bfd388af71fda14f06) + Dart 3.12.2
```

The verifier compares four surfaces independently — `.fvmrc`, `toolchain.lock.json`,
`flutter --version --machine` (framework version, bundled Dart, framework
revision), and the executing `Platform.version` — and fails on its own line per
drifted surface. It runs first inside **both** shell scripts below, so nothing is
built under an unverified SDK.

## Commands and outcomes

Every command was run from the workspace root inside the `flutter-bench`
container, against this tree.

| Command | Outcome |
|---|---|
| `dart pub get` | **PASS** — workspace resolved under the pinned SDK |
| `dart analyze --fatal-infos --fatal-warnings .` | **PASS** — `No issues found!` |
| `(cd packages/app && flutter clean && rm -rf build)` | **PASS** — clean build state before the walkthrough |
| `./tool/run_linux_window_walkthrough.sh` (run 1, from clean) | **PASS** — `00:08 +1: All tests passed!`; three checkpoints retained |
| `./tool/run_linux_window_walkthrough.sh` (run 2) | **PASS** — `00:06 +1: All tests passed!`; checkpoints byte-identical to run 1 |
| `dart run melos run window-walkthrough-linux` (run 3) | **PASS** — `00:06 +1: All tests passed!`; checkpoints byte-identical to runs 1 and 2 |
| `dart run melos run build-linux-releases` | **PASS** — `build_linux_releases: OK`; both bundles retained |
| `dart run melos run gate-demo-release-surface` | **PASS** (exit 0) |
| `dart run melos run gate-production-boundary` | **PASS** (exit 0) |

Gate banners, verbatim:

```text
demo_release_surface_gate: OK — checked-in Linux runner, production/lab targets,
packaged fixtures + lab demo bundle, production harness boundary, and no
hardcoded domain identity in source

production_boundary_gate: OK — owned surface clean across 68 lib file(s) (no
provider credential / live model call / WebRTC media plane / session-broker
network client); production main.dart does not mount the harness.
```

## Release bundles and payload digests

`tool/build_linux_releases.sh` verifies the toolchain, runs the static
release-surface gate, then builds **both** entrypoints from the one checked-in
runner (`packages/app/linux/`, application id
`com.opensoft.xfactory_avatar_client`) and retains them separately:

- production — `--target lib/main.dart`, **without** the XF_LAB define;
- lab — `--target lib/main_lab.dart --dart-define=XF_LAB=true`, with the vendored
  deterministic seeds and the lab-only demo profile bundle copied beside the
  binary.

The two retained AOT payloads are distinct, which is what makes the compile-out
observable in the shipped artifact rather than only in the gate:

| Bundle payload | SHA-256 |
|---|---|
| production `lib/libapp.so` | `967bd5a4a9e30ae5cd31335977ebeeb7a04a24726d3acb3287ccdc510a026329` |
| lab `lib/libapp.so` | `d066c0135eef946eb65aa11bbc888a57b5f6b1a01586f1942933ed0f41161ccd` |

Bundle contents as retained: the production bundle holds `xfactory_avatar_client`,
`data/`, `lib/` and **nothing else** — no fixtures, no demo profile bundle, naked
by default. The lab bundle holds those plus `fixtures/deterministic/` (the 25
vendored seeds) and `demo/profile/` (`profile.yaml`, `persona-catalog.yaml`,
`README.md`). The build fails non-zero on an empty fixture payload or a missing
demo profile document, so a silently empty demo cannot ship.

## Real-window walkthrough

`./tool/run_linux_window_walkthrough.sh` verifies the toolchain, empties the
checkpoint directory, then runs

```text
xvfb-run -a -s "-screen 0 1600x1000x24" \
  flutter test --device-id linux --no-pub --dart-define=XF_LAB=true \
  integration_test/patient_intake_demo_walkthrough_test.dart
```

from `packages/app`. `--device-id linux` is load-bearing: the checked-in GTK
runner is compiled and **launched as a desktop application**, and the suite drives
that window. The runner's own default window geometry is 1440×900, inside the
1600×1000 virtual screen — so the 1440×900 kiosk viewport is presented at its
exact declared size rather than being clipped by the window.

What the run proved, in order:

1. **The curated intake track is what launches.** The five `intake-*` seeds render
   in their fixed presenter order (Happy path, Ask only the gap, Idempotency
   conflict, Supersede correction, Decline / withdraw), asserted both by presence
   and by vertical position, with the first seed selected and a **non-zero** frame
   total — the window read `Step 0 / 7`, not `Step 0 / 0`.
2. **The happy path reaches its completed outcome.** Stepping all seven frames
   rendered the shell's keyed `outcome_slot`
   (`[done] effect_ref: book_appointment · safe_message_key: msg.action_completed`)
   and the session never entered the fail-closed blocked avatar state
   (`avatar: blocked` never appeared; the strip read `avatar: listening`
   throughout).
3. **Advanced seeds stay reachable.** Enabling "Advanced (all seeds)" mounted the
   keyed advanced-seed selector — the run asserts the selector's presence; the
   seeds it exposes are the twenty non-intake members of the twenty-five vendored
   deterministic seeds, behind a toggle rather than deleted.
4. **Kiosk renders at its exact declared size with the harness chrome hidden.**
   Switching the viewport to Kiosk produced a surface measuring exactly
   1440.0 × 900.0 logical pixels, and the neutral harness app-bar title
   disappeared from the tree.
5. **Domain identity survived the whole walkthrough.** The persona surface stayed
   keyed to the id resolved **from the demo bundle** across the step-through, the
   Advanced toggle and the move into kiosk, rendering `Persona: Patient Guide`.

Point 5 is the reason this walkthrough is also the first real end-to-end evidence
for `profile-bundle-loading` and `profile-driven-presentation`: the previous
evidence for those capabilities was widget-pipeline only, and its own smoke record
says plainly that no display server was available. The walkthrough **resolves the
expected identity at run time** through `main_lab.dart`'s boot seam and asserts
against that — it does not hardcode a persona id, a display name or a domain
title, and the harness window keeps its neutral title
(`Avatar Client Lab — XF_LAB harness`). Under the same bundle the deterministic
seed still carries its own neutral `persona_id`; the rendered identity comes from
the bundle, which is exactly the seam being evidenced.

### Checkpoints

All three PNGs are 1440×900 (captured at `pixelRatio: 1`, so pixel size is logical
size) and were **byte-identical across all three runs** — runs 2 and 3 reproduced
all three SHA-256 hashes exactly, so these checkpoints are deterministic on this
bench rather than a single lucky frame.

| Checkpoint | Evidence | SHA-256 |
|---|---|---|
| Curated track ready | [01-intake-track-ready.png](demo-release-hardening-2026-08-25/01-intake-track-ready.png) | `826f2384e68a04fa4ecee5926cc94e18c26b0c1137c75a02f7c499a3c01e9d76` |
| Happy path complete | [02-happy-path-complete.png](demo-release-hardening-2026-08-25/02-happy-path-complete.png) | `daecf21dd7ab0931fb076f87982048c14fbd41b1a4d1c4710485aa140fdde3d6` |
| Kiosk 1440×900 | [03-kiosk-1440x900.png](demo-release-hardening-2026-08-25/03-kiosk-1440x900.png) | `6c0aefeb538521ad7582130cc9c6a9e321e6123d855920cc8d028a6a7cad1ce9` |

The run writes its checkpoints to build output
(`packages/app/build/window-walkthrough/`, gitignored) and fails non-zero if that
directory ends up empty, so an empty checkpoint set can never pass silently; CI
uploads that directory as the leg's artifact. The copies linked above are the
committed evidence for **this** record.

## Capture mechanism, and what the images therefore exclude

Flutter 3.44.4 implements **no `integration_test` screenshot platform channel on
Linux**. The walkthrough therefore captures each checkpoint **in-process**, from
inside the same GTK application, through the keyed `RepaintBoundary` that the lab
app's `MaterialApp.builder` mounts (`lab-window-capture-boundary`).

What is real: the desktop application, the checked-in GTK runner, the Linux
platform device, the disk-backed deterministic seeds and demo profile bundle read
from the filesystem, and every interaction the walkthrough performs.

What the images **exclude**, and must not be read as showing:

- **window-manager decoration** — no title bar, no borders, no window shadow;
- **compositor composition** — this is not a screen grab of the X server, so
  nothing outside the Flutter surface (other windows, cursor, panels) appears;
- **anything the Flutter surface did not itself paint** — no GPU/driver
  composition path, no display colour management.

A checkpoint is therefore evidence that *the application rendered this*, not
evidence of *what a physical monitor displayed*.

## Limitations

1. **Virtual display, not a desktop session.** Xvfb `-screen 0 1600x1000x24`
   proves platform launch, rendering and interaction. It is **not** a
   physical-monitor ergonomics study, not a real-hardware GPU path, and not a live
   assistive-technology session. No manual usability audit was performed and none
   is claimed.
2. **Accessibility claims stay with their gate.** The automated accessibility
   evidence remains the existing in-process accessibility gate (gate v), qualified
   on Windows desktop per the quickstart record's limitation 3, together with the
   canvas-web [WCAG exception register](wcag-exception-register.md). This record
   makes **no** new assistive-technology claim and adds no AA claim.
3. **Fixture-replay only.** This release adds no microphone or audio capture, no
   VAD, no WebRTC or media plane, no provider adapter or credential, no session
   broker, no live Hermes control channel, no clinical write, and no second
   workflow session. Live voice remains a separate governed successor.
4. **One bench.** Every result here is from this Linux bench. The three-leg CI
   matrix is § 6 of the same change and carries its own evidence; nothing here
   substitutes for it.

## Sensitive-content scan

Performed on the retained checkpoints and on this record before commit, per the
change's evidence requirement.

**Method.**

- The three committed PNGs were enumerated chunk-by-chunk and carry **only**
  `IHDR`, `sBIT`, `sRGB`, `IDAT` and `IEND` — no `tEXt`, `iTXt`, `zTXt` or `eXIf`
  chunk, so they carry no embedded text, author, path or timestamp metadata.
- Each PNG was visually reviewed at full size.
- This record's text was grepped, case-insensitively, for credential and
  provider-secret markers (`password`, `secret`, `token`, `api[_-]?key`, `bearer`,
  `authorization`, `credential`, `private[_-]?key`, `BEGIN .* PRIVATE KEY`), for
  tenant/subject markers (`tenant`, `client_ref`, `subject_ref`, `mrn`, `ssn`,
  `dob`, `date of birth`, `patient[_ ]?id`), and for live endpoints
  (`https?://` other than the intra-repository document links above).
- The same marker set was run over each PNG's printable byte runs
  (`strings -n 4 … | grep -Ei …`) as a backstop against text smuggled outside a
  metadata chunk.

**Outcome — clean.**

- **Record text:** every hit is a *negation* rather than an identifier — this
  section's own list of the markers being scanned for, the quoted
  `production_boundary_gate` banner ("no provider credential / live model call
  …"), and the non-goal and limitation prose above. There is no value of any of
  these kinds in the document, and no live endpoint at all.
- **Checkpoints:** zero hits in `01-intake-track-ready.png` and
  `03-kiosk-1440x900.png`. `02-happy-path-complete.png` produced exactly one hit,
  `a7WwRSSn8`, which is a run of compressed `IDAT` bytes that happens to contain
  the letters `ssn` — not text, not rendered, and not an identifier. Inspected and
  dismissed.

No credential, provider secret, tenant identifier, or real patient data appears in
the checkpoints or in this record.

**What the images actually show**, stated so the claim is checkable rather than
asserted: the XF_LAB harness chrome (accessibility toggles, the authority status
strip, the presentation-mode switcher, the seed radio list, the step/scrub and
injection controls, the viewport selector and the emitted-effect inspector); the
production shell rendering the neutral lightweight portrait avatar, an empty
conversation rail, the `Workflow: intake` context line, and the declared action
controls (`start_session`, `pause_or_stop_session`, `captions`, plus the
disabled-with-explanation ones); the strip's synthetic session/control/media/
workflow states; and the bundle-resolved persona line `Persona: Patient Guide`.
The only identifiers visible are the synthetic fixture values from the released
deterministic seeds (e.g. `book_appointment`, `msg.action_completed`, revision and
trace counters) and the synthetic demo persona identity from
`packages/app/demo/profile/`. There is no name, no date of birth, no record
number, no tenant, no endpoint and no key anywhere in the frames.

## Reproducing this record

From the workspace root, under the pinned toolchain:

```bash
dart pub get
dart analyze --fatal-infos --fatal-warnings .
(cd packages/app && flutter clean && rm -rf build)
./tool/run_linux_window_walkthrough.sh     # or: dart run melos run window-walkthrough-linux
dart run melos run build-linux-releases
sha256sum packages/app/build/release-bundles/{production,lab}/lib/libapp.so
```

The walkthrough script prints its display geometry, its checkpoint directory and
each checkpoint's SHA-256, which is where the hash table above came from.

## Addendum 2026-08-26: the three-leg CI matrix on GitHub Actions

Appended the day after the record above, from the output of the run named here.
The body of this record is unchanged; this section exists to close the one scope
row it left open, and nothing else in it is restated or revised.

**Run:** [32928283919](https://github.com/opensoft/openAvatar/actions/runs/32928283919)
— workflow `ci`, event `pull_request` (draft PR #3), branch
`change/harden-patient-intake-demo-release` at `d40fecb`, 2026-08-26 03:55–04:05 UTC.

| Leg | Runner | Command | Result |
|---|---|---|---|
| linux | `ubuntu-24.04` | `melos run ci`, then both release bundles, then the real-window walkthrough with checkpoint upload | **success** (5m03s) |
| windows | `windows-latest` | `melos run ci` — the same aggregate, goldens self-skipping, accessibility qualified | **success** (9m46s) |
| web | `ubuntu-24.04` | `melos run ci-agnostic`, then the headless-Chrome smoke | **success** (3m38s) |

`verify_toolchain: OK — Flutter 3.44.4 (ad70ec4617166f1c38e5d2bfd388af71fda14f06) + Dart 3.12.2`
on all three legs, before any gate ran. On Windows the platform split behaved
exactly as `melos.yaml` describes: the pixel goldens self-skipped (`0 tests
passed, 7 skipped` in avatar_view, `0 tests passed, 8 skipped` in app) while
gate (v) accessibility executed and passed 30, and the package suites matched
this bench file for file — avc_adapters_fixture 27, avc_contracts 131,
avc_session 69, app 138, avatar_view 13, golden_config 4, ui_kit 24.

### Three defects the matrix found, all fixed in this change

Making the workflow a real gate is what surfaced them; none was reachable from
this Linux bench, and none had ever been observed before because no Windows leg
had previously run to completion.

1. **The checkout, not the checker.** With no `.gitattributes`, the Windows
   runner's default `core.autocrlf=true` checked every committed `.dart` file out
   as CRLF while the generator emits LF, so `gen_contracts --check` reported ten
   divergences — one per generated `lib/registries/*.dart` file and nothing else.
   Fixed by pinning text files to LF in the working tree; the gate keeps its raw
   byte comparison.
2. **`flutter.bat` again, in a second spawner.** Gate (v) reached Windows for the
   first time and died on `ProcessException: The system cannot find the file
   specified` — the same `.bat` shim defect the toolchain verifier was written to
   fix. Its spawn now goes through the same shared launcher seam.
3. **Native path separators in two gates' reporting.** `Directory.listSync`
   returns `\`-separated paths on Windows, so `gate-demo-release-surface` reported
   all nine checked-in runner files and both demo-bundle documents as "missing",
   and gate (vii) named its violations `packages\app/lib\live_media.dart`. Both
   now fold separators to `/` before comparing or reporting. Detection, scope and
   exit semantics are untouched in both.

### Checkpoints are bench-scoped, and this run says so

The Linux leg's walkthrough produced `1420fb20…`, `aa681ff4…` and `6c0aefeb…`.
Only the third matches this bench's `6c0aefeb…`; a second GitHub run of the same
commit produced a third value again for `02-happy-path-complete.png`. So the
"byte-identical across all three runs" claim above holds where it was made — on
this bench, on one machine — and must not be read as cross-machine determinism.
The checkpoints are evidence that the application rendered and was driven, not a
digest anyone should pin.

### Offline scope, measured rather than asserted

The gate phase is not literally free of pub network calls, and this run is where
that becomes checkable rather than assumed. On the web leg the `ci-agnostic`
aggregate made **zero**; its two `Downloading packages…` lines are in the
headless-Chrome smoke, which runs after the aggregate. On the Linux and Windows
legs the `ci` aggregate produced seven — two in `gate-golden`, one in
`gate-accessibility`, four in `test-flutter` — because each `flutter test`
without `--no-pub` runs an implicit resolve that queries pub.dev for its
"newer versions available" advisory. No gate opens a socket of its own, the
committed lockfile is enforced at provisioning, and nothing about what the gates
assert depends on it; but the workflow's comment that everything past the
offline marker "runs against those warm caches only" is stronger than what the
logs show.

**Closed the same day, inside this change rather than as a follow-on.** On
2026-08-26, commit
[`a971aa9`](https://github.com/opensoft/openAvatar/commit/a971aa915eeeda3561ebe4b1b8fd2260cb66f749)
added `--no-pub` to every `flutter test` that runs inside the gate phase —
`test-flutter` and `gate-golden` in both script sources, the accessibility gate's
own spawn, and the headless-Chrome smoke (the walkthrough script already passed
it) — which suppresses the implicit resolve. Re-measured on run
[32932528385](https://github.com/opensoft/openAvatar/actions/runs/32932528385)
(all three legs **success**): each leg's log now contains exactly ONE
`Downloading packages…` line, and on all three it belongs to the provisioning
step "Resolve the pinned workspace (the only pub network step)", which runs
BEFORE the offline marker. The gate-phase count is **0 on linux, 0 on windows,
0 on web** — the web smoke's two included — against seven, seven and two on the
run above. The workflow's offline claim is now mechanically true rather than
merely intended.
