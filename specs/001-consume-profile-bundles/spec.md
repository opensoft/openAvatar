# Feature Specification: Consume Domain Profile Bundles

**Feature Branch**: `001-consume-profile-bundles`

**Created**: 2026-08-23

**Status**: Draft

**Input**: User description: "implement consume-domain-profile-bundles"

## User Scenarios & Testing *(mandatory)*

### User Story 1 - A domain distribution boots with its own identity (Priority: P1)

A domain team building a distribution of the avatar client (for example, the
medical patient-intake distribution) ships its validated profile bundle inside
its application package. When a person launches that distribution, the client
opens showing the domain's chosen assistant identity (name and declared
persona), starts in the domain's preferred presentation emphasis, offers the
domain's intended handoff roles in the handoff/settings area, and shows the
action buttons the profile declares. The distribution team changes zero client
code to achieve this — shipping the bundle is the entire integration.

**Why this priority**: This is the core value: "pin and profile, never fork"
becomes mechanical. Without it, every domain must fork the neutral client to
express its identity — the exact outcome the product doctrine forbids.

**Independent Test**: Build a client package containing one valid sample
bundle; launch it; observe persona name, initial emphasis, handoff roles, and
action buttons all match the bundle. Delivers the full domain-identity value
on its own.

**Acceptance Scenarios**:

1. **Given** a package carrying a valid profile bundle and its referenced
   persona catalog, **When** the app is launched, **Then** the assistant
   identity shown equals the catalog entry the profile references (declared
   identifier and display name), before any user interaction.
2. **Given** a profile declaring an initial emphasis within its supported set,
   **When** the first screen renders, **Then** that emphasis is active and all
   standard screen regions remain present.
3. **Given** a profile declaring a set of handoff roles, **When** the
   handoff/settings area opens, **Then** exactly those roles are offered.
4. **Given** a profile declaring standard controls including ones the client
   cannot yet perform, **When** the action bar renders, **Then** implemented
   controls work normally and unimplemented ones appear visibly disabled with
   an explanation — never silently missing, never falsely enabled.
5. **Given** a loaded profile declaring a subset of supported emphases,
   **When** the user opens the emphasis switcher mid-session, **Then**
   exactly the declared emphases are offered — no neutral emphasis outside
   the declaration appears.
6. **Given** a loaded profile declaring accessibility flags stronger than
   the neutral defaults, **When** the session starts, **Then** those settings
   hold the declared values and the user can still adjust them freely
   afterward.

---

### User Story 2 - The neutral client runs unchanged without any bundle (Priority: P2)

A deployment ships no profile bundle at all (the common case for the neutral
reference client). Launch behaves exactly as before this feature existed:
same default emphasis, same fixed handoff roles, same action bar, no persona
identity invented, and no new warnings or errors in normal startup logs.

**Why this priority**: Zero-regression is the safety contract that makes the
change adoptable at all; every existing deployment and visual expectation
depends on it.

**Independent Test**: Launch a package with no bundle present and compare
against the pre-change build: every screen frame identical, logs free of new
warnings or errors related to profile absence.

**Acceptance Scenarios**:

1. **Given** no bundle in the package, **When** the app launches, **Then**
   boot completes normally with the neutral defaults and no error surface.
2. **Given** no bundle in the package, **When** any existing screen or
   recorded visual baseline is compared against the pre-change build,
   **Then** rendering is identical.

---

### User Story 3 - A broken bundle fails loudly, never half-applied (Priority: P3)

A packaging mistake (malformed document, missing required section, reference
to a persona that does not exist in the shipped catalog) produces an immediate,
clear failure at launch that names what is wrong. The app never boots into a
half-personalized state, and it never silently ignores a broken bundle by
falling back to neutral appearance as if nothing happened.

**Why this priority**: Protects distributions from shipping a silent lie.
Less urgent than stories 1–2 because it only triggers on packaging mistakes,
but non-negotiable once triggered.

**Independent Test**: Ship each kind of broken bundle in turn; confirm each
produces its own distinct startup failure on a single static screen (plain
headline + visible technical detail, no retry), with none of the broken
configuration applied.

**Acceptance Scenarios**:

1. **Given** a bundle whose document cannot be read as valid structured text,
   **When** the app launches, **Then** startup fails immediately with an error
   identifying the unreadable document; nothing from the bundle is applied.
2. **Given** a bundle referencing a persona absent from its shipped catalog
   (or pointing at a catalog file not in the package), **When** the app
   launches, **Then** the failure names the unresolved reference and expected
   persona; the shell never mounts.
3. **Given** a bundle declaring an initial emphasis outside its own supported
   set (or a wrong document type), **When** the app launches, **Then** the
   corresponding distinct failure appears and zero partial configuration is
   applied.

---

### Edge Cases

- What happens when the bundle carries extra sections the client does not yet
  understand? → Loading succeeds; those sections have zero effect on behavior.
- What happens when the same bundle is loaded twice? → Both loads yield
  identical results; loading depends on nothing but the bundle's own content.
- What happens on a machine with no network access? → Behavior identical to
  an online machine; bundles are entirely self-contained in the package.
- What happens when the profile requests relaxation of a safety restriction?
  → Impossible: profile-derived settings may only tighten restrictions, never
  loosen them; any attempt to loosen is treated as invalid input. This
  includes accessibility seeds that weaken relative to the neutral defaults
  (FR-012); it does NOT restrict the end user, who may always adjust their
  own session settings freely after seeding.
- What happens when a declared emphasis names something this client cannot
  perform? → Non-starting entries render visibly disabled with an
  explanation; an unperformable starting emphasis is fatal (unknown-initial-
  emphasis class) because there is no post-boot surface in which to degrade.
- What happens when a collection field is omitted versus declared empty?
  → Omitted: that aspect stays at the client's current defaults (the bundle
  names what it changes). Declared empty: rendered exactly empty as curated
  intent — except supported emphases, which cannot be empty because the
  starting emphasis must lie within the declared set.
- What happens when a handoff role set includes escalation-only targets?
  → Escalation-only targets are excluded from the patient-facing handoff
  panel regardless of configuration.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The client MUST look for a domain profile bundle at the
  conventional location inside its application package during startup.
- **FR-002**: An ABSENT bundle MUST be treated as a valid choice of the
  neutral defaults ("naked mode") without errors or warnings in production
  startup logs.
- **FR-003**: A PRESENT-but-invalid bundle MUST fail startup closed: no part
  of it may be applied, and the failure MUST state the specific reason
  (unreadable content, missing/ill-typed required information, unknown
  initial emphasis — including one this client cannot perform, wrong document
  type, dangling catalog pointer, or unresolved persona). The failure MUST be
  presented as one static screen:
  a plain-language headline for whoever is present at launch, with the full
  typed technical detail (defect class and locator information) visible
  beneath it without any interaction. No retry affordance: loading depends
  only on bundle content, so retrying identical content deterministically
  reproduces the identical failure. Wording MUST NOT imply online channels
  and MUST frame the defect as a packaging error, never as a safety or
  permission denial.
- **FR-004**: Bundle loading MUST be a pure function of the bundle's content:
  same content in, same result out; no dependence on time, chance, network,
  or anything outside the package.
- **FR-005**: The consumed portion of a profile MUST be a closed, enumerated
  subset: persona identity (with resolution against the shipped catalog),
  initial emphasis and supported emphases, handoff roles, accessibility
  baseline flags, and standard action controls (limited to what the client can
  perform). Everything else in the profile MUST be ignored without effect.
  Expanding this subset MUST be a deliberate, reviewed change.
- **FR-006**: When a bundle loads, the starting presentation emphasis MUST
  come from the profile; otherwise it MUST remain exactly today's default.
  The starting emphasis MUST be one this client can actually perform; if it
  is not, load fails under the unknown-initial-emphasis failure class (a
  start value has no post-boot surface in which to degrade, and rendering a
  different emphasis instead would boot a half-applied profile). When a
  bundle is loaded, the emphasis switcher MUST offer exactly the profile's
  declared supported emphases — declaration is a curation allowlist, and
  neutral emphases outside it are not offered. A declared emphasis this
  client cannot perform appears in the switcher visibly disabled with a
  plain-language explanation, performs no switch, and does not disturb the
  focus order of working entries. With no bundle, today's full neutral
  emphasis set remains offered. Presentation emphasis is client-local
  emphasis only and MUST NEVER become or alter any authority signal.
- **FR-007**: When the profile resolves to a catalog entry, the client MUST
  show that identity with today's continuity guarantees (stable identity
  keying; survives emphasis switches). Absent a resolved entry, the client
  MUST NOT invent any persona identity.
- **FR-008**: The handoff/settings panel MUST offer exactly the profile's
  declared roles when a bundle loads and declares them; when no bundle is
  loaded OR the bundle omits the roles declaration, exactly today's fixed
  set applies. A declared-empty role set renders exactly zero roles as
  curated intent. Handoff surfaces MUST NEVER carry a secret-bearing link,
  whatever the profile says.
- **FR-009**: The action bar MUST be derived from the profile's declared
  standard controls when a bundle loads and declares them; when the bundle
  omits the declaration, today's fixed action-bar set applies, and a
  declared-empty control list renders an empty action bar as curated intent.
  Controls the client cannot yet perform MUST render disabled-with-
  explanation and MUST NOT disturb the focus order of working controls.
- **FR-010**: Profile-derived configuration MUST reach presentation surfaces
  only. It MUST NOT influence session decision logic, alter canonical
  command/event/snapshot shapes, or relax any fail-closed invariant. Domain
  overlays may tighten restrictions only — never loosen.
- **FR-011**: Bundle loading MUST make zero network calls, MUST NOT depend on
  upstream contract sources, and MUST NOT modify any vendored content.
  Bundles are build-time assets owned by the distribution overlay.
- **FR-012**: A declared accessibility baseline seeds the STARTING values of
  the client's existing user-configurable accessibility settings; the user
  MAY change them freely afterward, including below the seeded values. A
  seed may only strengthen accessibility relative to the neutral defaults;
  a weakening seed is treated as invalid input and fails startup closed.
  Cross-session persistence of user changes follows the client's existing
  settings behavior; multi-user reset policy is deployment-overlay
  territory, not this feature.
- **FR-013**: A collection field OMITTED from a loaded profile leaves that
  aspect at the client's current defaults — the bundle overrides only what
  it names, so unnamed aspects stay live across pin bumps. A collection
  declared PRESENT-but-empty renders exactly empty as curated intent,
  except supported emphases: an empty supported set cannot contain a valid
  starting emphasis and therefore fails load under the existing internal-
  consistency check. Individual-key requiredness defers to the released
  upstream schema; where a key is schema-required, its absence already
  fails under missing-required-information.

### Key Entities *(include if feature involves data)*

- **Profile Bundle**: The distribution-shipped package contents: one profile
  document plus any persona catalogs it references. Self-contained; no
  external dependencies.
- **Persona Catalog Entry**: The declared assistant identity the profile
  points at: stable identifier, version, display name. Resolution against the
  shipped catalog is required before use.
- **Presentation Configuration**: Starting emphasis plus the set of supported
  emphases. Client-local only; never authority-bearing.
- **Handoff Role Set**: Exactly the roles offered in the handoff/settings
  region when a bundle loads.
- **Standard Control Declaration**: One declared action-bar control with its
  intent class and fallback explanation for unimplemented controls.

## Clarifications

### Session 2026-08-23

- Q: Who is the primary audience of the fail-closed boot-failure surface, and
  what affordances should it carry? (A operator-first verbatim defect /
  B end-user-first with expandable detail + close affordance / C both-tiered
  single static screen / D reuse generic crash surface) → A: **C** — single
  static screen, plain-language headline on top and full typed technical
  detail visible beneath, no retry. RATIONALE: The person present at boot on
  a patient-facing tablet is unknowable (patient, desk staff, or support), so
  one untiered-interaction screen serves all three; loading purity makes any
  retry a deterministic reproduction of the same failure, and collapsed
  detail risks the photograph-the-screen recovery path losing evidence.
  Disposition: encoded in FR-003 and User Story 3 independent test. No retry,
  no online-channel wording, packaging-error framing (never permission/safety
  denial). Engineering detail; architect-only, no escalation.
- Q: When a bundle is loaded and the user switches emphasis mid-session,
  which emphases are offered? (A profile-declared allowlist / B seeding-only,
  full neutral set stays / C neutral floor minus explicit restrictions /
  D declared-set authoritative + new invalid class for client-unknown
  entries) → A: **A** — the switcher offers exactly the profile's declared
  supported emphases (declaration is a curation allowlist); absent a bundle,
  today's full neutral set is untouched. RATIONALE: The spec already
  load-time-validates against the declared set, so boot-only decoration (B)
  makes required data meaningless, while C invents a restriction mechanism
  absent from FR-005's closed subset; D's extra invalid class couples bundle
  validity to client version against the self-containment doctrine, and the
  profile-declares-what-client-lacks case is better served by the existing
  disabled-with-explanation pattern from US1 scenario 4. Disposition:
  encoded in FR-006 (switcher allowlist semantics) and new US1 scenario 5.
  OPEN FLAG carried to round 3: handling of a declared emphasis unknown to
  this client build. Engineering detail; architect-only, no escalation.
- Q: What MUST happen when a declared supported emphasis names something
  this client build cannot perform? (A disabled-with-explanation in switcher /
  B new fatal invalid class / C silently dropped / D hidden with log warning)
  → A: **A** — declared-but-unimplementable emphases appear in the switcher
  visibly disabled with explanation (US1 scenario 4's principle extended),
  EXCEPT the starting emphasis, whose unimplementability falls under the
  existing fatal "unknown initial emphasis" class because a start value has
  no post-boot surface in which to degrade. RATIONALE: Capability mismatches
  after boot are presentation-only and degrade visibly per the
  unimplemented-control precedent, keeping one rule for declared-but-
  unperformable; manufacturing a new fatal class (B) inflates SC-003's
  conformance matrix and version-couples bundle validity, while dropping or
  log-hiding entries (C/D) breaches never-silently-missing. Disposition:
  encoded in FR-006 (start-must-be-performable + disabled-entry semantics),
  FR-003 (unknown-initial-emphasis reading made explicit), and a new edge
  case. Taxonomy boundary recorded: internal-consistency defects and
  unresolvable-at-boot references are fatal; post-boot capability gaps
  degrade visibly. Engineering detail; architect-only, no escalation.
- Q: What is the semantics of a declared accessibility baseline relative to
  user settings and neutral defaults? (A forced floor / B seeded defaults /
  C advisory-only / D drop from v1 subset) → A: **B** — declared flags become
  the STARTING values of the client's existing user-configurable
  accessibility settings, freely changeable by the user afterward, with the
  guard that a seed may only strengthen relative to neutral defaults (a
  weakening seed is invalid input per the existing loosen-attempt edge case).
  RATIONALE: "Baseline" denotes a starting posture and accessibility is the
  domain where individual user sovereignty is the point — the domain stages
  the typical patient's posture while the actual patient overrides for their
  own needs, with zero new interaction mechanics. A's forced floor invents
  preference-clamping machinery and conflict UX nowhere specified, C
  advertises effects it never delivers, and D discards real pack intent
  despite the pass-through plumbing already existing. Disposition: encoded as
  FR-012, US1 scenario 6, and an extended relaxation edge case.
  Multi-user/kiosk reset persistence explicitly out of scope (deployment-
  overlay territory). Engineering detail; architect-only, no escalation.
- Q: What happens when a collection field is omitted from the profile versus
  declared present-but-empty? (A absent→neutral fallback, empty→renders empty /
  B both fall back to neutral / C absent→neutral, present-empty→fatal /
  D split by field) → A: **A** — omitted collection fields leave that aspect
  at the client's current defaults (the bundle overrides only what it names,
  keeping unnamed aspects live across pin bumps), while present-but-empty
  renders exactly empty as curated intent — with empty supported emphases
  already fatally rejected for free by the existing start-emphasis-within-
  set check. RATIONALE: Requiring total declaration would freeze neutral
  inventory inside bundles and break pin-bump upgrades, and an explicit
  empty is a legitimate tightening posture that B would contradict and C
  would brick via a manufactured class; D's protective split has no
  doctrinal basis since mispackaging is the validation gate's job, not a
  reason to override declarations at runtime. Disposition: encoded as FR-013,
  FR-008/FR-009 absent-vs-declared clarifications, and a new edge case.
  LOOP CLOSE: no further load-bearing gaps found; duplicate-key handling in
  bundle documents noted as format/parser-layer territory outside this spec.
  Engineering detail; architect-only, no escalation.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A distribution adds its bundle to its package and observes its
  persona identity, starting emphasis, handoff roles, and action controls at
  first launch with zero changes to neutral client code.
- **SC-002**: With no bundle present, every recorded visual baseline matches
  the pre-change build exactly (100% of existing baselines pass unchanged)
  and startup logs contain no new warnings.
- **SC-003**: Every negative bundle class produces its own distinct,
  human-readable startup failure naming the defect, demonstrated across
  100% of replayed negative cases with zero partial application observed.
- **SC-004**: Repeatedly loading identical bundle bytes yields identical
  outcomes every time, demonstrated by an automated repeat check.
- **SC-005**: The full offline verification suite passes end-to-end with no
  network, now including one new automated conformance check covering bundle
  loading happy path and all negative classes.
- **SC-006**: A sample medical-domain-shaped bundle (copied values from the
  real published example pack) demonstrably boots the shell showing the medx
  persona, its handoff roles, and its starting emphasis; the demonstration is
  recorded alongside the change.

## Assumptions

- Distributions supply bundles as build-time assets inside their own package;
  remote/dynamic profile fetching stays out of scope (locked non-goal).
- Branding and theming (colors, fonts, wordmark, dark mode) are out of scope
  and deferred to a successor change (owner ruling, locked decision).
- The v1 consumed-field subset stands on its structural derivation from the
  released neutral schema template; it will be revisited only if a second
  real domain pack lands with a structural need the loader cannot express
  (second-domain check performed honestly 2026-08-23: no such pack exists
  yet).
- Unimplemented declared controls render disabled-with-explanation (owner
  ruling via poll).
- The upstream-released profile schema is authoritative; this feature only
  consumes it read-only — no schema authoring, no upstream contract change.
