# SC-006 Smoke Record — sample Medx-shaped bundle boots the shell

**Task**: T032 (governance G6.2) · **Date**: 2026-08-23 · **SC ref**: SC-006

## What was demonstrated

The happy-path Medx-shaped bundle (`test/fixtures/profiles/happy/profile.yaml`
+ `happy/persona-catalog.yaml`, values copied from the published Medx example
pack) demonstrably boots the shell with its domain identity, emphasis,
handoff roles, action controls, and accessibility baseline — verified through
the real Flutter widget pipeline:

| Requirement | Evidence |
|---|---|
| Persona surfaced & keyed | `persona_continuity_test.dart`: surface keyed `ValueKey('persona:medx.patient_guide')`, display name `'Patient Guide'`, identity survives conversation→work→review switches (US1 s1; FR-007) |
| Starting emphasis | `emphasis_allowlist_test.dart`: first frame renders work emphasis; switcher offers exactly the declared set in declared order (US1 s2/s5; FR-006) |
| Handoff roles | `handoff_and_controls_test.dart`: exactly `[clinician, care_team_nurse, accountable_human]` rendered verbatim in declared order; escalation-only `support_operator` never renders (US1 s3; FR-008) |
| Action controls | same suite: 5 declared controls keyed `profile_control:<id>`; unimplemented `switch_persona`/`switch_language` disabled with exact fallback text, tap-inert, focus-order preserved (US1 s4; FR-009) |
| A11y baseline | seeded behind existing toggle flags as starting state; user sovereignty preserved both directions (FR-012) |
| Presentation-only law | `reducer_isolation_test.dart`: authority projection identical to naked fold modulo emphasis (FR-010) |

## Verification commands (all EXIT 0, flutter-bench container)

```
cd packages/app && flutter test test/profiles/          # +14: All tests passed!
cd packages/app && flutter test test/naked_mode/        # +6: All tests passed! (naked contrast)
cd packages/app && flutter test test/                   # full suite green
melos run ci                                            # END-TO-END EXIT=0 (see T031)
```

## Honest scope note

This bench has no display server, so the demonstration was performed through
Flutter's real widget-test pipeline (actual `AdaptiveAvatarShell` rendering
under a `ProviderScope` override of the landed provider seam) rather than a
human-attended GUI launch. A human interactive launch of a scratch flavor
carrying `assets/profile/` remains AVAILABLE AND OPTIONAL before PR; nothing
in this record substitutes for reviewer judgment on visual quality — only for
the behavioral assertions above, which are machine-checked.

## Naked-mode contrast (same run set)

`test/naked_mode/regression_test.dart` pins the zero-regression half: no
bundle ⇒ conversation start, full neutral chip row, fixed handoff panel, no
declared controls, NO persona invented, a11y toggles default-off and user-
operable (SC-002 counterpart evidence).
