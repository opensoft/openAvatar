# Tasks: consume-domain-profile-bundles

Governance-granular work breakdown (the handing-off Speckit feature elaborates
these into its implementation task list; no duplication of that detail here).

## 1. Pure profile model + loader (avc_contracts)

- [ ] 1.1 Typed immutable config objects for the v1 consumed subset (`lib/profiles/`): persona reference + catalog entry, presentation, handoff, accessibility baseline, standard controls — with closed enums matching the pinned schema vocabulary
- [ ] 1.2 Bundle loader: parse profile document + referenced persona catalog(s) from bundle bytes; typed error classes (parse, required-field, unknown-value, dangling-catalog, unresolved-persona); ABSENT-vs-INVALID distinction; deep-equality value semantics
- [ ] 1.3 Pure unit suites for loader happy paths + every negative class, using test-local fixtures under `packages/avc_contracts/test/fixtures/` (never vendored paths); guards stay green (import-split, determinism)

## 2. Additive CI gate

- [ ] 2.1 `packages/avc_contracts/tool/profile_loader_gate.dart`: replays negative classes → exact typed errors, happy path → expected typed config
- [ ] 2.2 Wire `gate-profile-loader` into `melos.yaml` + root pubspec `melos:` block after `gate-schema-conformance` (both files byte-consistent), in `ci` AND `ci-agnostic`

## 3. Session seeding seam (avc_session)

- [ ] 3.1 Optional `seedMode` parameter on `SessionState.initial()` defaulting to today's `conversation`; zero reducer/view-state logic changes; existing session suites pass unchanged

## 4. App consumption path

- [ ] 4.1 Boot-time optional asset probe + load in `main.dart` (ABSENT → naked null config; INVALID → fail-closed boot error surface); expose loaded config via `avatarProfileProvider`
- [ ] 4.2 Compose seeded initial state: override `sessionInitialStateProvider` from profile `surface_default`; verify naked mode renders byte-identical frames (all goldens unchanged)
- [ ] 4.3 Shell consumption: resolved persona → `SessionPersona` (stable keying + continuity tests); handoff roles → handoff/settings region; standard controls → action bar with disabled-with-explanation fallbacks
- [ ] 4.4 Widget/a11y suites for profile-mode rendering (persona continuity across mode switch, role-set exactness, disabled control focus order) + naked-mode regression assertions

## 5. Honest bookkeeping

- [ ] 5.1 Resolve stale `TODO(P7)` in `service_intake.dart` to landed-at-v1.12 reality (no behavior change)
- [ ] 5.2 Docs touch-up: README doctrine section gains a pointer describing the now-real consumption path (bundle convention + naked fallback)

## 6. End-to-end verification

- [ ] 6.1 `melos run ci` green end-to-end offline (existing nine gates untouched + new gate-profile-loader)
- [ ] 6.2 Smoke a sample Medx-shaped bundle (copied test-local from the MedxFactory pack's public example values) boots the shell with medx persona/roles/mode — manual record appended to this change
