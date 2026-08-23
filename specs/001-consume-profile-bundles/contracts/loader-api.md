# Contract: Profile Loader API (avc_contracts/lib/profiles/)

**Status**: Normative public surface of the pure loader module. Consumers:
`packages/app` bootstrap + `tool/profile_loader_gate.dart`.

## Entry point

```dart
AvatarProfileConfig loadProfileBundle({
  required String profileYaml,
  required Map<String, String> catalogs,
  required Set<String> implementedControlIds,
});
```

- Throws ONLY subtypes of `ProfileLoadError` on invalid input (never bare
  exceptions — every failure class is typed and SC-003-demonstrable).
- Pure: identical arguments ⇒ deeply-equal result or an equal typed error.
  Reads nothing but its arguments (no clock, randomness, network, filesystem).
- `implementedControlIds` is injected BY the caller so avc_contracts stays
  free of app-layer knowledge; control declarations outside it load fine and
  are marked unimplemented (`implemented: false`) with their required
  fallback explanation carried through.

## Error taxonomy (sealed — exactly these six)

| Subclass | Fired when |
|---|---|
| `ProfileParseError` | profile/catalog bytes fail YAML parse or wrong top-level shape |
| `ProfileMissingFieldError` | schema-required consumed key missing/ill-typed |
| `ProfileUnknownValueError` | unknown enum/kind; start emphasis outside declared set; start emphasis outside client vocabulary; empty supported-modes set (start ∉ ∅ — per tasks T006/T009, post-analyze H1) |
| `ProfileDanglingReferenceError` | catalog_locator file not among `catalogs` keys |
| `ProfileUnresolvedPersonaError` | id/version not found in the referenced catalog |
| `ProfileInvalidValueError` | tightening-law violation incl. weakening accessibility seed |

Every error message names the offending locator/key/value and the accepted
vocabulary where applicable (SC-003 human-readable requirement).

## Export surface

`package:avc_contracts/avc_contracts.dart` exports the three profiles/
libraries (config, loader, errors). Nothing else in the package API changes;
no existing export is removed or reshaped.

## Non-goals

- No runtime JSON-Schema evaluation in lib/ (schema-shape lives in code;
  `json_schema` stays dev/tool-only).
- No Flutter imports ever (import-split guard).
- No caching/memoization layer (callers load once pre-run).
