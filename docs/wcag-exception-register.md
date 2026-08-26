# Canvas-Web WCAG 2.2 Exception Register

Status: draft
Kind: reference
Repository context: openAvatar (the neutral avatar client)
Purpose: enumerate the WCAG 2.2 success criteria excepted (non-gating) on the canvas (CanvasKit) web build of the Avatar Client Lab, with the per-criterion CanvasKit rationale, and record that no F1–F4 web AA claim is made
Realizes: spec `002-avatar-client-lab` FR-041 / SC-012; task T089; locked decision 4; research R7 (pre-split codexFactory feature — see "Pre-split traceability" in `docs/README.md`)
Neutral owner: the full web WCAG 2.2 AA audit and its exception register are owned upstream by `implement-avatar-client-lab` and the successor `avatar-pilot-hardening` (openxFactory `docs/avatar-first-ui-standard.md` §22, §24); formal accessibility qualification is deferred to `avatar-pilot-hardening`

## 1. Why this register exists

Accessibility for the Avatar Client Lab v1 is **qualified on the Windows-desktop
platform only** (locked decision 4; spec FR-041). The eleven avatar-first
accessibility-baseline capabilities (`keyboard_operation`, `stable_focus`,
`visible_focus`, `screen_reader_announcements`, `captions`, `text_only_mode`,
`reduced_motion`, `high_contrast`, `non_color_cues`, `zoom_reflow`,
`pseudo_locale_coverage` — FR-027) run as **gating** tests on Windows desktop,
asserting the in-process Flutter semantics tree offline and deterministically
(no live assistive technology, no network — SC-003/FR-003).

The **canvas (CanvasKit) web** target cannot equivalently satisfy full WCAG 2.2
Level AA today. Flutter's CanvasKit renderer paints the entire UI into a single
WebGL/WASM `<canvas>` surface via Skia; it exposes accessibility only through a
**partial semantics layer** — a parallel, on-demand semantics DOM projected from
Flutter's `SemanticsNode` tree — rather than through native, interactive HTML
elements. That layer is a **non-equivalent AT surface**: its role vocabulary is a
subset of ARIA, several states/relationships are approximated or omitted, focus
is mediated by synthesized DOM proxies rather than native focusable elements, and
live-region announcement behavior varies across browser + AT combinations. An AA
conformance claim on that surface would be unprovable and misleading (research
R7). This register therefore names the specific success criteria that are
**excepted (non-gating) on web** and the per-criterion reason.

This document is the artifact SC-012 requires; its absence — or, conversely, the
appearance of any web AA claim — **fails the accessibility gate** (gate (v)).

## 2. Claim posture (normative)

- **No web AA claim.** No F1–F4 surface asserts, in any form, that the lab
  conforms to WCAG 2.2 Level AA on web. Per FR-041's definition, an "AA claim" is
  any assertion — in documentation, in-app UI or labels, CI gate output or status
  badges, release evidence, or external/marketing copy — that F1–F4 conform to
  WCAG 2.2 Level AA on web; such an assertion MUST NOT appear on any web-scoped
  surface. This register itself makes no such claim.
- **Web is not the qualified platform.** The gating qualification of
  FR-027/SC-005 is satisfied on **Windows desktop**, not web. The qualified
  assistive-technology target is **Windows Narrator** (NVDA documented as a
  secondary desktop target).
- **Web tests still run — as smoke.** On web the eleven accessibility-baseline
  tests execute as a **headless-Chrome smoke** (every test except the authoritative
  pixel goldens, which are Linux-CI-only — locked decision 5). For the AA-bearing
  criteria **enumerated in this register**, that smoke is **non-gating** on web; a
  web failure of an enumerated criterion is not a build failure. The gating
  guarantee lives on Windows desktop (gate (v); ci-gates.md).
- **This posture is deliberate and time-boxed.** It is a documented platform-scope
  limitation of v1, not a defect to widen tolerances around. The full web WCAG 2.2
  AA audit and formal platform qualification are deferred to the named successor
  `avatar-pilot-hardening` (standard §22/§24).

## 3. Root causes (the two CanvasKit limitations cited per criterion)

Every exception below traces to one or both of these:

- **Partial semantics layer** — CanvasKit content is painted pixels, not DOM.
  Accessibility is carried only by Flutter's parallel semantics DOM, which is
  generated on demand, exposes a subset of the ARIA role/state vocabulary, and
  does not map one-to-one onto native platform semantics. Anything Flutter does
  not emit into that layer is invisible to assistive technology on web.
- **Non-equivalent AT surface** — the browser + screen-reader path over the
  synthesized semantics DOM is not equivalent to a native accessibility tree:
  focus is proxied through injected focusable elements (so order and the native
  focus ring do not apply as they would to real HTML controls), and live-region /
  status-announcement delivery is inconsistent across browser + AT pairings.
  Behavior that is deterministically assertable against the in-process semantics
  tree on desktop cannot be guaranteed end-to-end through a live web AT stack.

## 4. Excepted success criteria (mandated set — non-gating on web)

Each row is **excepted on canvas web** for the stated CanvasKit reason and is
**qualified on Windows desktop** by the named baseline capability.

| WCAG 2.2 SC | Level | CanvasKit root cause | Per-criterion rationale | Desktop qualification |
|---|---|---|---|---|
| **1.1.1 Non-text Content** | A | Partial semantics layer | The six-state avatar is a `CustomPainter` presentation surface with no intrinsic alternative text; its meaning reaches AT only if Flutter emits a `semanticsLabel` into the semantics DOM and mirrors it in the text-only peer. On canvas, non-text content (avatar state, status glyphs, non-color cues) has no native `alt`/`img` element, so text alternatives are carried solely by the partial semantics layer and cannot be verified equivalent to native web content. | `text_only_mode` (FR-030), `non_color_cues` (FR-029), `captions` (FR-027); avatar animation is never the sole carrier (standard §22) |
| **1.3.1 Info and Relationships** | A | Partial semantics layer | Structure and programmatic relationships (regions/landmarks for the five shell regions and the status strip, grouping of governed-action card intent/approval/outcome, field↔label associations in the effect-bound confirmation) are flattened into the semantics tree with a subset role vocabulary; canvas emits no native heading/list/landmark/table DOM, so relationships are not programmatically determinable to the equivalent standard of native HTML. | `screen_reader_announcements` over the in-process semantics tree (FR-027) |
| **2.4.3 Focus Order** | A | Non-equivalent AT surface | Keyboard focus for canvas-painted controls is mediated by synthesized focusable DOM proxies whose traversal order is derived from the render/semantics tree and can diverge from the deterministic visual reading order the shell guarantees (status strip → `avatar_stage` → `conversation_rail` → `context_panel` → `action_bar` → side-sheets; FR-028). The desktop platform asserts that order against the in-process semantics tree; the web proxy order is not equivalently guaranteed. | `stable_focus`, `keyboard_operation` (FR-028; deterministic focus-order rule, shell-and-ui.md) |
| **2.4.7 Focus Visible** | AA | Non-equivalent AT surface | Painted-canvas widgets receive no native browser focus outline; Flutter must paint its own focus indicator, and the OS/browser high-contrast and forced-colors focus affordances do not reliably apply to canvas content. A visible-focus guarantee equivalent to native web controls cannot be asserted on canvas. | `visible_focus` (FR-028), qualified on Windows desktop via gate (v)'s in-process semantics-tree assertion |
| **4.1.2 Name, Role, Value** | A | Partial semantics layer | Custom-painted controls (mode switcher, governed-action approve/decline/withdraw, confirmation fields, a11y toggles) expose name/role/value only through Flutter's semantics vocabulary, which is a subset of ARIA and does not fully map roles or expose value changes with the fidelity of native HTML form controls. Programmatic name/role/value is therefore not equivalently determinable on canvas. | `screen_reader_announcements`, semantics labels (FR-027) |
| **4.1.3 Status Messages** | AA | Non-equivalent AT surface | Status announcements (every change to the four authoritative status-strip axes, every avatar-state change, every governed-action outcome and the pending-confirmation prompt — FR-027) are delivered via `aria-live` regions in the semantics DOM. Live-region announcement on CanvasKit web is inconsistent across browser + AT pairings and cannot be guaranteed to fire for every status change with the determinism the in-process semantics-tree assertion gives on Windows desktop. | live-region announcer under `screen_reader_announcements` (FR-027; ui_kit a11y primitives) |

## 5. Additional criteria implicated by the same limitation (also non-gating on web)

These share the identical root cause as the mandated set and are likewise
**excepted (non-gating) on web**, qualified on Windows desktop. They are recorded
so the register is complete rather than minimal; a factory session may promote or
prune them upstream without reopening §4.

| WCAG 2.2 SC | Level | CanvasKit root cause | Per-criterion rationale |
|---|---|---|---|
| **2.1.1 Keyboard** | A | Non-equivalent AT surface | Keyboard operability of canvas-painted controls is mediated by synthesized focusable DOM proxies rather than native interactive elements, so full keyboard operability is not equivalently guaranteed on web; it is gating on Windows desktop (`keyboard_operation`, FR-028). |
| **1.3.2 Meaningful Sequence** | A | Partial semantics layer | The reading sequence conveyed to AT is the semantics-tree order projected onto the canvas, not a native DOM source order, so a correct programmatic reading sequence is not equivalently determinable on web. |
| **2.4.6 Headings and Labels** | AA | Partial semantics layer | Section headings and control labels are not native DOM headings/labels on canvas; they exist only as semantics annotations, so heading/label descriptiveness is not exposed equivalently to native web content. |
| **3.3.2 Labels or Instructions** | A | Partial semantics layer | Form-field labels and instructions in the effect-bound confirmation reach AT only through the semantics layer's field↔label association, which is a subset of the native HTML `label`/`aria-describedby` surface. |

## 6. What is NOT excepted (renderer-agnostic; qualification is desktop-gated, not a web AA claim)

Renderer-agnostic pixel- and layout-level criteria are **not** excepted here,
because the per-criterion CanvasKit root causes in §3 (partial semantics layer,
non-equivalent AT surface) do not apply to them — CanvasKit paints the same
pixels, and lays out the same geometry, regardless of the AT surface. Two
distinct classes fall here; both are **desktop-gated** and neither is an AA
claim:

- **Contrast** — text and non-text **contrast** (WCAG 1.4.3 / 1.4.11) is a
  **paint-path (pixel) property**: met by the high-contrast theme (text ≥ 7:1,
  non-text UI/graphics ≥ 4.5:1 — FR-027) on the qualified Windows-desktop
  platform, and **locked by the gate (iv) golden** — a frame-exact pixel
  assertion that runs on the **Linux CI job only** (FR-039; locked decision 5).
  (FR-029 likewise locks the per-state non-color cues to that gate (iv)
  golden.)
- **Zoom / reflow at 400%** — resize-text and reflow (WCAG 1.4.4 / 1.4.10)
  without loss of authoritative status is a **layout property**, not a
  contrast-theme property: it is qualified against **FR-023** (the shell is
  responsive from compact to kiosk, `textScaler`-aware, and reflows at 400%
  zoom) and **FR-030** (the measurable pass — at 400% zoom every string renders
  with no truncation, clipping, or overlap and every region stays reachable
  with no loss of authoritative status). It is desktop-gated as a layout/reflow
  assertion; it is **not** "met by the high-contrast theme" and is **not** a
  golden-locked pixel ratio.

Neither class is exercised by **gate (v)'s in-process semantics-tree
assertion** — that assertion carries labels, roles, and states and cannot
itself measure a contrast ratio or a reflowed layout's pixel geometry.
**Reduced motion** (`reduced_motion` collapse to a single static rest frame —
FR-021) is likewise desktop-gated (its static rest frame is the gate (iv)
renderer-swap golden). Excluding these four criteria (1.4.3 / 1.4.11 / 1.4.4 /
1.4.10) from the exception set is a statement about *why* (the §3 CanvasKit
root causes don't apply to a paint-path or layout property) — it is **not an
AA conformance claim (FR-041)** that they hold or pass on web, and no such
claim is made here or anywhere else in this register. They also run as part of
the non-gating web smoke (§2), but that smoke result carries no gating or
conformance weight on web; they are excluded from this register's excepted set
deliberately, so the register neither under- nor over-claims.

## 7. CI enforcement (both directions of SC-012)

Gate (v) `accessibility` enforces this register as a bidirectional check
(ci-gates.md; SC-012):

- **Presence** — this register MUST be present for the canvas-web build,
  enumerating the excepted success criteria and their per-criterion CanvasKit
  rationale (T089). A missing register fails the gate.
- **No web AA claim** — no web-scoped surface (docs, in-app UI/labels, CI output
  or status badges, release evidence, or marketing copy) may assert F1–F4 WCAG 2.2
  Level AA conformance on web (FR-041's definition). A present web AA claim fails
  the gate.
- **Web smoke is non-gating for the enumerated criteria** — on web the eleven
  baseline tests run as a headless-Chrome smoke; failures of the §4/§5 enumerated
  criteria are non-gating there. The gating qualification is satisfied on Windows
  desktop only.

## 8. Successor and reconciliation

The full web WCAG 2.2 AA audit, widget-semantics hardening, and formal platform
qualification are owned upstream by the successor **`avatar-pilot-hardening`**
(standard §22/§24). When that work lands, this register is reconciled upstream —
criteria that CanvasKit can then satisfy equivalently are removed from the
excepted set, and any that remain non-equivalent keep a per-criterion rationale
here. Until then, this v1 posture (desktop-qualified, web-excepted, no web AA
claim) is the standing record.

## 9. References

- `specs/002-avatar-client-lab/spec.md` — FR-027, FR-028, FR-029, FR-030, FR-041, SC-005, SC-012
- `specs/002-avatar-client-lab/research.md` — R7 (accessibility & golden platform split; CanvasKit partial semantics layer / non-equivalent AT surface)
- `specs/002-avatar-client-lab/plan.md` — locked decision 4; test-strategy gate (v); golden/a11y platform split
- `specs/002-avatar-client-lab/contracts/ci-gates.md` — gate (v) `accessibility` web execution/exemption rule
- `specs/002-avatar-client-lab/contracts/shell-and-ui.md` — five shell regions, four authoritative status-strip axes, deterministic focus-order rule
- openxFactory `docs/avatar-first-ui-standard.md` — §22 Accessibility and Localization Evidence Boundary; §24 Requirement-to-Owner Map
- WCAG 2.2 (W3C Recommendation) — the success criteria referenced by their standard identifiers above
