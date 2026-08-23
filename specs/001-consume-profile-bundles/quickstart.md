# Quickstart: Validating consume-domain-profile-bundles

Runnable proof scenarios. Prereqs: Flutter + melos toolchain on the bench,
offline (no network needed for any step).

## 0. Full offline suite (the standing gate)

```bash
melos run ci
```

Expected: exit 0 — nine existing gates untouched, PLUS the new
`gate-profile-loader` step immediately after `gate-schema-conformance`
(present in both `ci` and `ci-agnostic`). Any drift in vendored assets,
goldens, or guards fails before this feature's gate runs.

## 1. Loader conformance gate alone

```bash
dart run packages/avc_contracts/tool/profile_loader_gate.dart
```

Expected: exit 0; replays every negative fixture to its EXACT typed error
class and the happy-path bundle to a deep-equal config, plus a load-twice
determinism spot-check.

## 2. Naked mode is byte-identical (SC-002)

```bash
flutter test -t golden   # from packages/app (Linux bench)
```

Expected: ALL existing goldens pass UNCHANGED (no golden file added,
removed, or re-baselined by this feature). Also:

```bash
flutter test   # packages/app + avatar_view + ui_kit
```

Expected: every pre-existing suite passes untouched; new suites cover
profile-mode rendering AND naked-mode regression assertions.

## 3. Sample Medx-shaped bundle boots the shell (SC-006)

Manual smoke, recorded per governance tasks.md group 6:

1. Copy the test-local sample bundle into a scratch app-flavor
   `assets/profile/` (`profile.yaml` + persona catalog — values copied from
   the published Medx example pack, never read from it at runtime).
2. Launch the app.
3. Expected: persona surface keys `persona:medx.patient_guide`, shows the
   catalog display name; initial emphasis = the pack's `surface_default`;
   handoff panel offers exactly the declared roles; action bar reflects the
   declared controls with any unperformable entry disabled-with-explanation.
4. Record the run in the OpenSpec change folder.

## 4. Fail-closed boot (SC-003, spot check)

1. In the same scratch flavor, corrupt one bundle file (e.g. break YAML or
   point `catalog_locator` at a missing file).
2. Relaunch.
3. Expected: immediate single-screen failure naming the defect class and
   locator; no shell mount; no partial personalization. Restore the file →
   boot returns to normal (no lingering state).

## 5. Purity spot check

```bash
dart run packages/avc_contracts/tool/import_split_check.dart
dart run packages/avc_contracts/tool/determinism_guard.dart
```

Expected: both exit 0 with the new profiles/ module in scope (no flutter
imports, no forbidden APIs in pure-package runtime surfaces).
