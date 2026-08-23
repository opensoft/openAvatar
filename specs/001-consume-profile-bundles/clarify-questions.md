# Clarify Questions — 001-consume-profile-bundles

Mirror of every clarify-round question and verbatim architect answer, with
disposition. Source of truth for what changed in spec.md and why.

## Round 1 — Boot-failure surface audience & affordances (2026-08-23)

**Spec section affected**: FR-003, User Story 3 (Independent Test)

**Question**: User Story 3 requires a PRESENT-but-invalid bundle to fail
startup closed and state the specific reason, but does not fix the audience
of that failure surface nor its recovery affordances. In a patient-facing
distribution (clinic tablet), who is the primary audience of the boot-failure
screen and what should it carry?

- A) Operator/developer-first: typed defect verbatim (class + locator paths),
  no retry; support photographs the screen.
- B) End-user-first: plain-language message, technical detail demoted to
  expandable secondary, plus a clear way to close the app.
- C) Both-tiered: plain-language headline up top + full technical detail
  visible below on a single static screen; no retry.
- D) Minimal: reuse today's generic startup-crash surface, appending the
  typed reason.

**Verbatim architect answer** (`opencode` native agent `architect`,
model ox-alpha):

> ANSWER: C | Single static screen, plain-language headline on top and full
> typed technical detail visible beneath, no retry — because the person
> present at boot on a patient-facing tablet is unknowable (patient, desk
> staff, or support) and one untiered-interaction screen serves all three. |
> RATIONALE: FR-004's purity guarantee makes any retry a deterministic
> reproduction of the same failure, so its omission is correctness, not
> austerity; B's collapsed detail risks the photograph-the-screen recovery
> path losing evidence, and A/D show developer-shaped surfaces to people who
> cannot act on them.

**Recorded refusals (findings, not failures)**:

- No retry affordance, ever — loading is a pure function of bundle content;
  retry would deterministically reproduce the identical failure (noise).
- No dedicated close-app affordance — OS/kiosk shell already provides exit;
  adding one is belt-and-braces scope creep.
- Wording guard — headline must not imply online channels ("contact your
  application provider", no URLs); frame as packaging error, never as a
  safety/permission denial (no authority semantics on a presentation
  surface).

**Disposition**: Encoded into FR-003 (single static two-tier screen, no
retry, wording guards) and User Story 3 Independent Test. Typed defect
taxonomy unchanged (FR-003 enumeration stands). Engineering detail only;
architect-only per escalation guardrail — nothing parked for Brett Heap.

## Round 2 — Emphasis-switcher semantics under a loaded profile (2026-08-23)

**Spec section affected**: FR-006, User Story 1 (new acceptance scenario 5)

**Question**: The consumed subset includes the profile's declared supported
emphases alongside its starting emphasis. When a bundle IS loaded and the
user switches emphasis mid-session, which set of emphases is offered?

- A) Profile-restrictive: exactly the declared emphases; undeclared neutral
  emphases disappear from the switcher.
- B) Seeding-only: profile picks only the start; full neutral set stays
  switchable.
- C) Floor-minus-restrictions: neutral set minus explicitly restricted
  entries; mere declaration of fewer modes is not a restriction.
- D) Declared-set authoritative + new invalid class when it names an
  emphasis the client lacks.

**Verbatim architect answer** (native agent `architect`, model ox-alpha):

> ANSWER: A | When a bundle is loaded, the switcher offers exactly the
> profile's declared supported emphases (declaration is a curation allowlist);
> absent a bundle, today's full neutral set is untouched. | RATIONALE: The
> spec already load-time-validates against the declared set, so treating it
> as boot-only decoration (B) makes required data meaningless, while C
> invents a restriction mechanism absent from FR-005's closed subset; D's
> extra invalid class couples bundle validity to client version against the
> self-containment doctrine, and the profile-declares-what-client-lacks case
> is better served by the existing disabled-with-explanation pattern from
> US1 s4.

**Recorded refusals (findings, not failures)**:

- C refused: requires inventing a "restriction" mechanism that does not exist
  in FR-005's closed enumerated subset — manufactured complexity.
- D's new invalid class refused: version-coupled fatality (same bytes valid
  on one build, fatal on another) strains self-containment doctrine and
  expands SC-003's negative-test matrix for no precedent gap.

**Disposition**: FR-006 now fixes switcher = declared allowlist when loaded;
US1 scenario 5 added. **Open flag carried to round 3**: what happens when a
declared emphasis names something this client build cannot perform —
architect recommends reusing disabled-with-explanation (US1 s4 precedent)
but wants it as an explicit encoded ruling. Engineering detail only; no
escalation.

## Round 3 — Declared emphasis unperformable by this client build (2026-08-23)

**Spec section affected**: FR-003, FR-006, Edge Cases

**Question**: Per round 2, a loaded profile's declared supported emphases
form the switcher allowlist. What MUST happen when a DECLARED emphasis names
something THIS client build cannot perform?

- A) Disabled-with-explanation in the switcher (extend US1 s4's principle).
- B) New fatal invalid class "declared emphasis unimplemented by client".
- C) Silently dropped from the offered set.
- D) Excluded from the switcher with a production-log warning.

**Verbatim architect answer** (native agent `architect`, model ox-alpha):

> ANSWER: A | Declared-but-unimplementable emphases appear in the switcher
> visibly disabled with explanation (US1 s4's principle extended), EXCEPT the
> starting emphasis, whose unimplementability falls under the existing fatal
> "unknown initial emphasis" class because a start value has no post-boot
> surface in which to degrade. | RATIONALE: Capability mismatches after boot
> are presentation-only and degrade visibly per the unimplemented-control
> precedent, keeping one rule for declared-but-unperformable; manufacturing a
> new fatal class (B) inflates SC-003's conformance matrix and version-
> couples bundle validity, while dropping or log-hiding entries (C/D)
> breaches never-silently-missing.

**Recorded refusals (findings, not failures)**:

- B refused: new invalid class inflates SC-003's demonstrated matrix and
  version-couples bundle validity against self-containment doctrine; treats
  a cosmetic mismatch at identity-grade severity.
- C/D refused: both breach "never silently missing"; D additionally spends a
  production-log taxonomy to inform no actor at the clinic tablet.

**Disposition**: Encoded in FR-006 (starting emphasis must be performable;
disabled-entry semantics for non-starting declarations), FR-003 (unknown-
initial-emphasis reading made explicit: includes unperformable-by-client),
and a new edge case. Taxonomy boundary recorded: internal-consistency defects
and unresolvable-at-boot references are fatal; post-boot capability gaps
degrade visibly. Engineering detail only; no escalation.

## Round 4 — Accessibility baseline semantics (2026-08-23)

**Spec section affected**: FR-012 (new), US1 scenario 6, relaxation edge case

**Question**: FR-005 consumes the profile's accessibility baseline flags but
never fixes their semantics. What is their relationship to (a) the user's own
settings and (b) neutral defaults?

- A) Forced floor: applied, cannot be reduced by user in-session.
- B) Seeded defaults: starting values of existing user-configurable settings;
  user free afterward.
- C) Advisory-only: validated but ignored for behavior.
- D) Drop from v1 consumed subset; parse-and-preserve.

**Verbatim architect answer** (native agent `architect`, model ox-alpha):

> ANSWER: B | Declared accessibility flags become the STARTING values of the
> client's existing user-configurable accessibility settings, freely
> changeable by the user afterward — with the guard that a seed may only
> strengthen relative to neutral defaults (a weakening seed is invalid input
> per the existing loosen-attempt edge case). | RATIONALE: "Baseline" denotes
> a starting posture and accessibility is the domain where individual user
> sovereignty is the point, so the domain stages the typical patient's
> posture while the actual patient overrides for their own needs — achieved
> with zero new interaction mechanics since the settings and their
> persistence already exist. A's forced floor invents preference-clamping
> machinery and conflict UX nowhere specified, C advertises effects it never
> delivers, and D discards real pack intent despite the pass-through plumbing
> already existing.

**Recorded refusals (findings, not failures)**:

- A refused: manufactures preference-clamping machinery, conflict UX, and
  session-persistence rules absent from the spec; inverts the user-sovereignty
  principle of accessibility practice. Permitted by the tightening law but
  belt-and-braces.
- C refused: validate-and-ignore is false advertising to pack authors.
- D refused: pass-through plumbing exists; trimming re-opens a settled
  surface for negligible savings.

**Disposition**: FR-012 added (seeded defaults + directional guard + user
sovereignty + persistence explicitly out of scope); US1 scenario 6 added;
relaxation edge case extended (covers weakening accessibility seeds; does not
restrict end users). Engineering detail only; no escalation.

## Round 5 — Absent vs empty collection declarations (2026-08-23) — LOOP CLOSE

**Spec section affected**: FR-013 (new), FR-008, FR-009, Edge Cases

**Question**: What MUST happen when a collection-valued consumed field
(supported emphases, handoff roles, standard controls) is OMITTED from the
profile, versus declared PRESENT-but-empty?

- A) Absent→per-field neutral fallback; present-empty→renders exactly empty.
- B) Both fall back to neutral defaults.
- C) Absent→neutral; present-empty→fatal invalid input.
- D) Split: roles/emphases follow A, controls follow B.

**Verbatim architect answer** (native agent `architect`, model ox-alpha):

> ANSWER: A | Omitted collection fields leave that aspect at neutral defaults
> (the bundle overrides only what it names, keeping unnamed aspects live
> across pin bumps), while present-but-empty renders exactly empty as curated
> intent — with empty supported_emphases already fatally rejected for free by
> the existing start-emphasis-within-set check. | RATIONALE: Requiring total
> declaration would freeze neutral inventory inside bundles and break pin-
> bump upgrades, and an explicit empty is a legitimate tightening posture
> (kiosk with no roles/actions) that B would contradict and C would brick via
> a manufactured class; D's protective split has no doctrinal basis since
> mispackaging is the validation gate's job, not a reason to override
> declarations at runtime.

**Recorded refusals (findings, not failures)**:

- B refused: contradicts explicit declarations — the client would invent
  configuration the packager declined.
- C refused: manufactures a redundant fatal class (emphases already fatal via
  existing internal-consistency check; roles/controls curated emptiness is
  legitimate).
- D refused: paternalistic split with no doctrinal basis; uniform
  declaration-is-intent matches "exactly the declared set" language used
  throughout.

**Disposition**: FR-013 added (overlay semantics + curated emptiness +
empty-emphases auto-fatality + schema-requiredness deferral); FR-008/FR-009
made explicit on absent-vs-declared; new edge case recorded. **Clarify loop
CLOSED after 5 rounds** — architect surfaced no further load-bearing gaps;
duplicate-key handling in bundle documents noted as format/parser-layer
territory outside this spec's authority. Engineering detail only throughout;
nothing parked for Brett Heap across all five rounds.
