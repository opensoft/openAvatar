# cross-platform-ci-gating Specification

## Purpose
TBD - created by archiving change harden-patient-intake-demo-release. Update Purpose after archive.
## Requirements
### Requirement: This repository's CI actually gates its own changes
The repository's workflow MUST run on pushes to the default branch and on pull
requests against it, and MUST execute from this repository's root. It MUST NOT
retain path assumptions, callers, or working directories inherited from the
repository it was split out of.

#### Scenario: Pull request runs the gates
- **WHEN** a pull request is opened against the default branch
- **THEN** the gate matrix runs without manual dispatch and its result gates the
  pull request

#### Scenario: No inherited path assumptions
- **WHEN** the workflow is inspected
- **THEN** no step, default, or artifact path refers to a directory that does not
  exist in this repository

#### Scenario: Exact SDK provisioned on a fresh runner
- **WHEN** a job starts on a runner with no pre-existing SDK cache
- **THEN** it provisions the exact pinned Flutter version through a
  digest-pinned action, and then runs the toolchain verifier before any gate

### Requirement: The offline law is stated at its true scope
The workflow MUST assert that the gate phase makes zero network calls, and MUST
NOT claim that SDK or package provisioning is itself offline when it is not.
Provisioning may populate pinned caches; no gate, test, or guard may make a
network call.

#### Scenario: Provisioning distinguished from gating
- **WHEN** the workflow's offline claim is read
- **THEN** it scopes the zero-network guarantee to the gate phase and describes
  provisioning honestly

#### Scenario: A gate reaching the network fails
- **WHEN** any gate, guard, or test attempts a network call
- **THEN** that is a defect in the gate, not a reason to relax the offline law

### Requirement: The three-platform split is preserved and each leg is green
The matrix MUST keep its Linux, Windows, and web legs with their existing division
of labour — authoritative pixel goldens on Linux only, accessibility qualified on
Windows desktop, the platform-neutral subset plus a headless-browser smoke on web
with no web accessibility conformance claim — and every leg MUST be green.
Platform-specific release and walkthrough steps MUST be guarded so they cost the
other legs nothing.

#### Scenario: Goldens stay Linux-authoritative
- **WHEN** the gate aggregate runs on Windows
- **THEN** the pixel goldens self-skip as they do today and no golden baseline is
  compared off Linux

#### Scenario: Web leg claims no accessibility conformance
- **WHEN** the web leg runs its accessibility-bearing suites
- **THEN** they run as a smoke under the existing exception register, and no
  conformance claim is added for the browser target

#### Scenario: Release legs are guarded
- **WHEN** the Windows or web leg runs
- **THEN** it executes no Linux release build and no walkthrough step

### Requirement: The shared test bootstrap compiles on every matrix platform
The shared golden/test bootstrap MUST be consumable by every package that uses it
on every platform the matrix compiles for. It MUST NOT be reached by a relative
import that escapes the consuming package's root, and it MUST NOT force a
platform-unavailable dependency into a package's compiled test bootstrap. Its
pinned-font guarantee and its exact golden comparator MUST be preserved
unchanged.

#### Scenario: Browser leg compiles both Flutter packages
- **WHEN** the Flutter packages' tests are compiled for the browser platform
- **THEN** the shared bootstrap resolves and compiles, and neither package fails
  before its tests run

#### Scenario: Frame-exactness unchanged on Linux
- **WHEN** the pixel goldens run on Linux after the bootstrap is relocated
- **THEN** they pass against the existing committed baselines with zero baselines
  regenerated and no comparator tolerance introduced

#### Scenario: Font remains pinned and shared
- **WHEN** either Flutter package loads the pinned font
- **THEN** both load the identical font bytes under the identical family from one
  shared source, so their baselines remain mutually comparable

### Requirement: Platform-incompatible test libraries are excluded before compilation
A test library that cannot run on a matrix platform MUST be excluded from that
platform by a platform selector the runner evaluates before loading the suite. Tag
filtering MUST NOT be relied on for this, because tags are evaluated after a suite
is compiled. Excluding a library from one platform MUST NOT reduce what any other
platform runs.

#### Scenario: VM-only library skipped on the browser leg
- **WHEN** the browser leg runs and a test library depends on a VM-only platform
  library
- **THEN** that library is skipped without being compiled

#### Scenario: Untagged VM-only libraries are covered too
- **WHEN** a VM-only test library carries no golden or other tag
- **THEN** it is still excluded from the browser leg by its platform selector

#### Scenario: No coverage lost on the VM legs
- **WHEN** the Linux and Windows legs run after the selectors are added
- **THEN** they execute the same suites and assertions they executed before, and
  the suite counts are recorded to prove it

### Requirement: Toolchain tools spawn executables safely on every platform
A tool that spawns a toolchain executable MUST resolve the platform-correct
executable and invoke it in a way that succeeds where that executable is a shell
or batch shim rather than a native binary. This MUST be covered by an assertion so
the defect cannot silently return from a single-platform bench.

#### Scenario: Verifier runs on Windows
- **WHEN** the toolchain verifier runs on Windows, where the SDK launcher is a
  batch shim
- **THEN** the spawn succeeds and the verifier reports a real version comparison
  rather than failing to find the executable

#### Scenario: Non-Windows invocation unchanged
- **WHEN** the verifier runs on Linux or macOS
- **THEN** it spawns the executable exactly as it does today, with no shell
  quoting change

#### Scenario: Resolution is asserted, not assumed
- **WHEN** the tool suite runs on any platform
- **THEN** an assertion covers the platform-correct executable resolution, so the
  Windows path is verified from a non-Windows bench

