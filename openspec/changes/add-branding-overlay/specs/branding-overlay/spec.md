# Delta Spec: branding-overlay

## ADDED Requirements

### Requirement: Optional branding with naked fallback
The client MUST attempt to load a branding overlay from the conventional
location (`assets/branding/branding.yaml`) during startup, and MUST treat an
ABSENT branding file as valid configuration selecting today's neutral visual
defaults without error or warning in production logs.

#### Scenario: No branding shipped
- **WHEN** the app boots and no `assets/branding/branding.yaml` exists
- **THEN** MaterialApp title and theme use exactly today's neutral defaults,
  byte-identical to pre-change rendering

#### Scenario: Valid branding shipped
- **WHEN** the app boots and a schema-conformant branding document exists
- **THEN** MaterialApp.title equals the declared `app_title` and the theme's
  `ColorScheme.seedColor` matches the declared `seed_color`; all other
  neutral defaults are preserved unless explicitly overridden

### Requirement: Fail-closed on invalid branding
The loader MUST distinguish ABSENT from PRESENT-but-invalid, and MUST fail
closed on any invalid branding document (parse failure, unknown fields, or
type mismatch): nothing applied, typed reason surfaced, no silent fallback.
A bare non-taxonomy exception escaping the loader is itself a defect.

#### Scenario: Malformed branding document
- **WHEN** the branding YAML cannot be parsed or contains wrong-typed values
- **THEN** boot fails immediately with the corresponding typed error; zero
  partial branding is applied

### Requirement: Branding reaches only presentation surfaces
Branding-derived values MUST configure MaterialApp-level presentation ONLY
(title string, ColorScheme seedColor). They MUST NOT parameterize the session
reducer, alter AVC shapes, or relax any fail-closed invariant.

#### Scenario: Reducer isolation under branding
- **WHEN** any branding overlay is loaded
- **THEN** folding deterministic seeds through the reducer yields identical
  view-state to naked mode
