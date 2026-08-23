# Contract: Profile Bundle Layout & ABSENT-vs-INVALID (assets/profile/)

**Status**: Normative convention for distributions shipping a profile bundle
into an openAvatar-derived application package.

## Layout

```text
<application package>/
└── assets/profile/
    ├── profile.yaml        # xfactory_avatar_first_ui_profile document
    └── <catalog file(s)>   # every persona_reference.catalog_locator target
```

- The distribution declares `assets/profile/` in ITS overlaid pubspec; the
  neutral client ships NO such directory.
- Every `catalog_locator` in the profile MUST resolve to a file inside this
  directory (self-containment, FR-011). Locators are bundle-relative paths.

## ABSENT vs INVALID — the one distinction that governs boot

| State | Detection | Boot behavior |
|---|---|---|
| **ABSENT** | the asset lookup for `assets/profile/profile.yaml` fails as not-declared/not-present | naked mode: null config, today's defaults, NO warning/error in production logs (FR-002). This is a VALID configuration. |
| **PRESENT, VALID** | bytes load and parse; loader returns config | profile seeds presentation seams before shell mounts; no neutral default overrides a provided value |
| **PRESENT, INVALID** | any `ProfileLoadError` | fail closed: single static screen (plain-language headline top, full typed detail beneath, no interaction), NOTHING applied, no silent fallback to naked (FR-003) |

ABSENT must be detected by the specific "asset not found" failure class of
the asset registry — a corrupt/partially-shipped package that fails asset
loading with a non-not-found error is INVALID-classed (loud), because a
half-delivered bundle is exactly the packaging mistake this feature exists
to surface.

## Ownership rules

1. Bundles are build-time assets owned by the distribution overlay. The
   neutral client NEVER authors one at runtime, never fetches one, never
   writes to the directory.
2. Vendored contract assets under avc_contracts are NOT bundle inputs
   (boundary law); test fixtures live under
   `packages/avc_contracts/test/fixtures/profiles/` only.
3. Adding consumed fields to the profile subset is a deliberate change to
   the `profile-bundle-loading` capability (closed enumeration, FR-005).
