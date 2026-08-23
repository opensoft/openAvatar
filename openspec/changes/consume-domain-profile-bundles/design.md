# Design: consume-domain-profile-bundles

## Context

The client boots neutral-only today: `SessionState.initial()` hardcodes
`PresentationMode.conversation`; `m0InitialSessionState()` supplies the interim
`workflow_projection: 'intake'`; the shell's `SessionPersona` parameter exists
but nothing populates it; handoff-panel roles and action-bar controls are fixed
in widget code. Upstream, the released avatar-first-ui-profile schema
(contract-v1.8 set, pinned at v1.12) already defines every field a domain needs
— `persona_reference`, `presentation`, `handoff`, `accessibility_baseline`,
`standard_controls`, `tool_boundaries`, `consent_purpose_mappings` — and
MedxFactory ships a validator-passing instance pack that this client cannot
read. Constraints: offline law (no network reads ever), determinism guards on
pure packages, boundary law (never edit vendored paths from the app),
fail-closed posture everywhere, goldens must stay frame-exact.

## Goals / Non-Goals

**Goals:**

- A distribution can ship its profile bundle as bundled assets and have
  openAvatar consume it at boot — pin + bundle + overlay becomes mechanical.
- Naked deployments render byte-identically to today (zero regression surface).
- Fail-closed loading: ABSENT bundle → naked defaults; PRESENT-but-invalid →
  loud boot failure; never partial application.
- Presentation-only enforcement: profile data flows to rendering seams only,
  never into the reducer or any authority decision.

**Non-Goals:**

- No schema authoring or upstream contract changes (loader consumes the pinned
  schema read-only; upstream changes go through openxFactory OpenSpec).
- No live transport/model/broker work (RBG-001 stands).
- No dynamic/remote profile fetch — bundles are build-time assets only.
- No branding/theming/deployment-overlay system in this change (successor
  candidate); only the profile document itself is consumed.
- No intake *behavior* changes — slot/confirmation flow is already reducer-
  owned and conformance-gated.

## Decisions

1. **Loader lives in `avc_contracts/lib/profiles/`** (pure Dart).
   Rationale: the profile schema is a pinned contract artifact; the loader is
   therefore contract machinery, belongs beside the envelope/registry models,
   and inherits the import-split + determinism guards for free. Alternative
   (new workspace package) rejected: workspace bloat for one concern.

2. **v1 consumed-field subset (closed, enumerated):** `persona_reference`
   (+ referenced persona-catalog entry resolution), `presentation`
   (`surface_default`, `presentation_modes`), `handoff` (`roles`,
   `url_carries_no_secret`), `accessibility_baseline` (pass-through flags for
   existing ui_kit a11y primitives), `standard_controls` (action-bar button
   set, filtered to implemented ids). All other blocks (`tool_boundaries`,
   `consent_purpose_mappings`, `retention_overlay`, `escalation`, `timing`,
   …) are parsed-and-preserved but NOT consumed in v1 — they govern upstream
   planes or future surfaces. Rationale: smallest correct seam; extension is
   additive. Dangling `catalog_locator` / unknown persona id → load error
   (mirrors the upstream validator's resolution rule).

3. **Input path = optional bundled Flutter assets.** Convention: a
   distribution declares `assets/profile/` (profile document + persona
   catalog(s)) in its overlaid pubspec; production `main.dart` probes the
   bundle BEFORE mounting the shell. ABSENT → null config (naked);
   PRESENT-invalid → typed error surfaced on a fail-closed boot screen
   (debug-thrown assertion in lab/test builds). Alternatives considered:
   `--dart-define` paths (rejected: stringly-typed, splits config across two
   places) and runtime fetch (rejected: violates offline/determinism law).

4. **Seeding without touching the reducer.**
   - `SessionState.initial()` gains an OPTIONAL `PresentationMode? seedMode`
     (default `null` ⇒ exactly today's `conversation`) — all existing tests
     byte-stable; `m0InitialSessionState()` unchanged.
   - App composition: new `avatarProfileProvider` (sync, loaded once pre-run)
     → `sessionInitialStateProvider` override composes the seeded mode;
     shell receives resolved `SessionPersona` (id/version/displayName from
     the catalog entry; disclosure text from AVC-08 semantics — persona
     disclosure only in v1).
   - Handoff roles + standard controls flow as plain config lists into
     `AdaptiveAvatarShell`/action bar; unimplemented control ids render as
     disabled-with-explanation (the schema's own `fallback:` pattern), never
     silently dropped.

5. **Additive CI gate: `gate-profile-loader`.** Replays (a) the negative
   classes (malformed YAML, missing required block, dangling persona ref,
   unknown surface_default value, wrong kind) each firing their exact typed
   error, and (b) a happy path yielding the expected typed config — using
   TEST-LOCAL fixtures under `packages/avc_contracts/test/fixtures/`
   (NOT vendored-neutral paths; boundary law keeps vendored trees
   sync-tool-owned). Wired into `ci` + `ci-agnostic` after
   `gate-schema-conformance`.

6. **Resolve `TODO(P7)` honestly.** Replace the stale BLOCKED-on-P7 comment in
   `service_intake.dart` with the landed reality (five intake seeds vendored +
   `gate-intake-conformance` folding them since contract-v1.12). No behavior
   change — the surface already re-derives authority from view-state.

## Risks / Trade-offs

- [Upstream profile-schema evolution drifts the loader] → Loader keys off the
  pinned bundle version; the gate replays error classes so drift fails CI, and
  fail-closed parsing means drift never half-applies at runtime.
- [A distribution ships an invalid bundle] → Boot fails loudly with the typed
  reason (better than silent naked fallback masking a packaging mistake;
  ABSENT-vs-INVALID is the deliberate distinction).
- [Profile config leaks toward authority] → Config types are immutable,
  presentation-scoped value objects; the reducer signature never grows a
  profile parameter; gate vii + review enforce.
- [Goldens drift] → Naked mode is byte-identical by construction (default
  parameters); profile-mode goldens are explicitly OUT of this change.

## Migration Plan

Purely additive. Land loader + provider wiring behind the absent-by-default
bundle; `melos run ci` green end-to-end proves naked equivalence (all existing
gates/tests unchanged plus one new gate). Rollback = revert; no data, no
pin change, no upstream coordination. Distributions adopt later by adding
`assets/profile/` in their own overlay repos — zero openAvatar code change.

## Resolved Questions

- **Unimplemented standard controls** → RESOLVED (Brett, mouse-poll):
  render **disabled-with-explanation**. Locked into
  `specs/profile-driven-presentation/spec.md`.
- **Second-domain validation of the v1 consumed-field subset** → RESOLVED by
  inspection 2026-08-23: LedgerxFactory has NO avatar-first-ui profile pack
  (no LedgerxAvatar repo exists either). Its only avatar-first references are
  ideation-stage — the LedgerLinc mobile/desktop dashboard app (openxFactory
  `mobile-dashboard-surface` topic, a distinct surface) and the `@ledgerlinc`
  operator-intake service alias. Nothing to diff against today. The subset
  stands on its actual derivation: every consumed field is a STRUCTURAL block
  of the released neutral schema template that any DomainxFactory profile
  mirrors unchanged — zero Medx-specific selection. Revisit only if a second
  real pack lands with a structural need the loader cannot express; that is an
  additive change to the `profile-bundle-loading` capability.
- **Branding/theme overlay** → RESOLVED (Brett, mouse-poll): **successor
  change**. This change consumes the profile document only; theming
  (colors/fonts/wordmark/dark-mode) gets its own OpenSpec proposal. The
  Non-Goal above is now a locked decision, not a deferral-by-omission.
