# demo-release-packaging Specification

## Purpose
TBD - created by archiving change harden-patient-intake-demo-release. Update Purpose after archive.
## Requirements
### Requirement: One exact, machine-verified toolchain
The client MUST pin exactly one Flutter version together with its bundled Dart
version and the official framework revision, and MUST provide a fail-closed
verifier that rejects drift on any of the four independent surfaces: the `.fvmrc`
pin, the installed Flutter framework version, that framework's bundled Dart
version and revision, and the Dart SDK executing the verifier. The Flutter
distribution is the sole Dart provider; a separately installed Dart SDK is a
rejected configuration, not a supported one.

#### Scenario: Pinned toolchain passes verification
- **WHEN** the verifier runs under the pinned Flutter version whose bundled and
  executing Dart both match the recorded lock
- **THEN** it exits zero and reports the exact accepted Flutter version,
  framework revision, and Dart version

#### Scenario: Each version surface fails independently
- **WHEN** any one of the `.fvmrc` pin, the framework version, the bundled Dart
  version, the framework revision, or the executing Dart version differs from the
  recorded lock
- **THEN** the verifier exits non-zero naming that specific surface, before any
  gate, test, or release build runs
- **AND** a drift on several surfaces at once reports one error line per drifted
  surface rather than collapsing them

#### Scenario: The lock is machine-readable, not prose
- **WHEN** the pinned versions are read
- **THEN** they come from committed machine-readable pin files, and no gate,
  script, or workflow re-states a version that is not compared against them

### Requirement: A checked-in Linux runner packages both entrypoints
The application package MUST contain a conventional Linux desktop runner that
builds both the production entrypoint and the `XF_LAB` fixture-replay entrypoint
from one runner and one Dart codebase, carrying the locked Opensoft application
id and no product logic in native code.

#### Scenario: Production Linux release builds with the harness compiled out
- **WHEN** the production Linux release is built from the checked-in runner
  without the `XF_LAB` define
- **THEN** the build succeeds
- **AND** the existing production-boundary gate still proves no harness surface,
  provider credential, live model call, media plane, or session-broker client is
  in the production import closure

#### Scenario: Demo Linux release builds with the harness compiled in
- **WHEN** the demo Linux release targets the lab entrypoint with the exact
  `XF_LAB` define
- **THEN** the build succeeds through the same checked-in runner
- **AND** the resulting application contains only the existing deterministic
  fixture-replay harness

#### Scenario: Packaged build is evidence, never the authority
- **WHEN** a release build succeeds
- **THEN** the pure-Dart production-boundary gate remains the authority for
  compile-out, and the successful build is recorded as additional evidence rather
  than as a substitute for it

### Requirement: The packaged demo resolves its own inputs
The release build MUST place the deterministic fixture seeds and the lab demo
profile bundle beside the packaged lab binary, and the lab entrypoint MUST resolve
them relative to the running executable in addition to the existing development
working-directory candidates.

#### Scenario: Packaged lab app launched from an arbitrary directory
- **WHEN** the packaged lab bundle is launched from a working directory unrelated
  to the source tree
- **THEN** it loads the deterministic seeds and its demo profile bundle from
  beside the executable, and the curated intake track is populated

#### Scenario: Empty fixture payload fails the build
- **WHEN** a release build produces a lab bundle whose fixture directory contains
  no seed
- **THEN** the release command exits non-zero rather than shipping a demo that
  silently has nothing to replay

### Requirement: An additive static gate holds the release surface
The gate suite MUST include a platform-agnostic static gate proving the release
surface is intact — the required runner file set, the locked application id, both
build targets, the exact `XF_LAB` opt-in, the bundled fixture and demo-bundle
wiring, the lab entrypoint's executable-relative resolution, the absence of any
harness or demo-bundle reference in the production entrypoint, and the presence of
production's harness compile-out assertion — and every pre-existing guard, gate,
and package test MUST retain its current semantics and order.

#### Scenario: Release surface drift fails the gate
- **WHEN** a runner file, the application id, a build target, the `XF_LAB` define,
  or the production compile-out assertion is removed or altered
- **THEN** the gate exits non-zero naming each violated condition

#### Scenario: Production entrypoint reaching for the demo
- **WHEN** the production entrypoint imports a harness surface or references the
  lab demo bundle path
- **THEN** the gate exits non-zero, independently of whether the production build
  still compiles

#### Scenario: Gate runs on every matrix platform
- **WHEN** the gate suite runs on a platform that cannot execute a Linux release
  build
- **THEN** the release-surface gate still runs and still gates, because it reads
  files rather than building

#### Scenario: Heavy release steps stay outside the gate aggregates
- **WHEN** the release build and walkthrough commands are invoked
- **THEN** they run as their own steps after the existing gate aggregate has
  passed, and a failure in them fails the overall run without reordering or
  reinterpreting any pre-existing gate

