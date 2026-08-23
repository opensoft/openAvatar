# Implementation Plan: Consume Domain Profile Bundles

**Branch**: `001-consume-profile-bundles` | **Date**: 2026-08-23 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/001-consume-profile-bundles/spec.md`

## Summary

Add the machinery behind the repo's "pin and profile, never fork" doctrine: a
pure-Dart profile-bundle model + loader in `avc_contracts/lib/profiles/`
consuming a released-schema-conformant `xfactory_avatar_first_ui_profile`
document (read-only, offline, deterministic), an optional bundled-asset input
path (`assets/profile/`) probed once pre-run in production `main.dart`, and
presentation-seam seeding — initial `PresentationMode`, resolved
`SessionPersona`, handoff role set, action-bar control set, accessibility
baseline seeds — through new Riverpod provider seams. ABSENT bundle ⇒ naked
mode byte-identical to today; PRESENT-but-invalid ⇒ fail-closed boot error
(single static two-tier screen, no retry). One additive offline CI gate
(`gate-profile-loader`) wired after `gate-schema-conformance`.

## Technical Context

**Language/Version**: Dart SDK ^3.12.0 (pub workspace), Flutter (app/ui_kit/avatar_view packages), melos 8 thin runner.

**Primary Dependencies**: `flutter_riverpod` (provider-override seam pattern, locked decision 2), `go_router` (production router), `yaml: 3.1.3` (exact-pinned bench law; currently dev-dep of avc_contracts — promoted to regular dependency for the lib/ loader; lockfile does not move: already the resolved version in the shared root lockfile). NO new third-party deps. Runtime schema validation stays OUT of lib/ (`json_schema` remains dev/tool-only; the loader embeds schema-shape knowledge in code per design decision 2).

**Storage**: N/A — bundles are build-time Flutter assets read via `rootBundle` (offline law; no network, no settings store in this change).

**Testing**: `dart test` (pure packages), `flutter test` (widget/golden/a11y), all offline; goldens Linux-gated (`skip: !Platform.isLinux`), `ci-agnostic` lane excludes platform-split gates.

**Target Platform**: Linux bench + Linux/Windows/web CI matrix (existing); Android/iOS/desktop via the same Flutter app package.

**Project Type**: Monorepo library+app (three pure packages, three Flutter packages).

**Performance Goals**: Bundle load completes before first frame (boot-time, one-shot, synchronous parse of small YAML — no perceptible boot cost target beyond existing cold-start).

**Constraints**: Offline law (zero network ever); determinism guards on pure packages (no clock/random/socket in runtime surface); import-split guard (pure packages never import Flutter — hence the loader lives in avc_contracts and the ASSET READER lives in the app layer); boundary law (never edit vendored paths from app code); fail-closed everywhere; naked-mode byte-identity (all existing goldens unchanged).

**Scale/Scope**: One new pure module (~5 files), one tool gate, app seam edits in 3–4 files, test-local fixtures; existing nine gates untouched.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

> **Source note**: `.specify/memory/constitution.md` is still the UNRATIFIED
> speckit template (bootstrap gap — follow-up: run `/speckit-constitution`
> someday). The operative governing laws below are sourced from the repo
> README ("Domain descendants: pin and profile, never fork"), the OpenSpec
> change `openspec/changes/consume-domain-profile-bundles/design.md`
> (decisions 1–6, Resolved Questions), and the session handoff. This table IS
> the constitution check until the template is ratified.

| Law | Plan compliance |
|---|---|
| Contracts read-only at digest pin (contract_pin.yaml, v1.12) | Loader consumes the pinned profile-schema SHAPE embedded in code; never reads openxFactory checkout, network, or modifies vendored paths (FR-003/FR-011). Gate (ii) verify_pin untouched and still runs FIRST. |
| Offline CI, zero network | New gate is a pure-Dart replay over test-local fixtures; whole suite stays offline. |
| Determinism (injected clock/id; no ambient entropy in pure packages) | Loader is a pure function of bundle bytes (FR-004); determinism guard keeps covering the new module automatically. |
| Fail-closed everywhere | ABSENT-vs-INVALID distinction; invalid ⇒ typed error + nothing applied (FR-003); unperformable start emphasis + weakening a11y seeds are fatal. |
| Presentation-only overlays (tighten, never loosen) | Profile config reaches rendering seams only; reducer signature unchanged; a11y directional guard (FR-012); switcher allowlist can only shrink the cosmetic option set (FR-006). |
| Import-split (pure ≠ Flutter) | Loader lives in `avc_contracts/lib/profiles/` (pure); `rootBundle` asset reading lives in `packages/app` bootstrap; the BYTES cross the boundary as a value. |
| Boundary law (vendored trees sync-tool-owned) | All new fixtures are TEST-LOCAL under `packages/avc_contracts/test/fixtures/` (design decision 5); vendored assets untouched. |
| Naked mode byte-identical | All new shell/provider parameters optional, defaulting to today's behavior; existing goldens must pass UNCHANGED (SC-002 proves it). |
| Provider-overrides-are-the-seam (locked decision 2) | New providers follow the existing pattern INCLUDING explicit `dependencies:` declarations so nested-scope re-creation stays correct (the documented "Step 0/0" failure mode). |

**Gate verdict: PASS** (no violations; Complexity Tracking stays empty). Post-Phase-1 re-check: PASS — contracts/ adds no external interface outside the app package, data model introduces no authority-bearing type.

## Project Structure

### Documentation (this feature)

```text
specs/001-consume-profile-bundles/
├── plan.md              # This file
├── research.md          # Phase 0 output
├── data-model.md        # Phase 1 output
├── quickstart.md        # Phase 1 output
├── contracts/           # Phase 1 output
│   ├── bundle-layout.md       # assets/profile/ convention + ABSENT-vs-INVALID
│   └── loader-api.md          # Pure Dart loader surface + typed error taxonomy
└── tasks.md             # Phase 2 output (/speckit-tasks — NOT created here)
```

### Source Code (repository root)

```text
packages/
├── avc_contracts/                 # PURE Dart (import-split guarded)
│   ├── lib/
│   │   ├── profiles/              # NEW — the whole loader module
│   │   │   ├── profile_config.dart      # typed immutable config objects
│   │   │   ├── profile_bundle_loader.dart  # bytes → config; ABSENT vs INVALID
│   │   │   └── profile_load_error.dart  # sealed typed error classes
│   │   └── avc_contracts.dart           # + export of profiles/
│   ├── pubspec.yaml                    # yaml: dev→regular dep promotion
│   ├── test/
│   │   └── fixtures/profiles/          # NEW — TEST-LOCAL happy/negative bundles
│   └── tool/
│       └── profile_loader_gate.dart    # NEW — additive CI gate runner
├── avc_session/
│   └── lib/session_state.dart          # SessionState.initial(+seedMode) ONLY
└── app/
    ├── pubspec.yaml                    # + assets/profile/ declared (commented convention)
    └── lib/
        ├── main.dart                   # async bootstrap: probe → override providers
        ├── avatar_profile.dart         # NEW — avatarProfileProvider + fail-closed boot screen
        ├── session_notifier.dart       # sessionInitialStateProvider composes seedMode
        └── adaptive_avatar_shell.dart  # optional persona/handoff/controls params
```

**Structure Decision**: Loader belongs beside the contract envelope models in
the PURE package (design decision 1 — the profile schema is a pinned contract
artifact; inherits import-split + determinism guards for free). Asset IO and
widget consumption stay in the app package. No new workspace package.

## Complexity Tracking

> Empty — Constitution Check passed with no violations requiring justification.
