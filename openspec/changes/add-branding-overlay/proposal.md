# Proposal: add-branding-overlay

## Why

Distributions (MedxAvatar, LedgerxAvatar) need visual identity beyond what
the profile bundle expresses: application title, brand colors, and optional
wordmark text. Without a branding overlay, every distribution renders with
the neutral client's identity — correct for development but insufficient for
deployed products where the avatar is the face of a domain-specific service.

This was deliberately deferred from consume-domain-profile-bundles (non-goal,
locked by owner ruling) to keep that change focused on the consumption path.
This successor adds the branding surface as its own capability.

## What Changes

- Add a `branding.yaml` format: `app_title`, `seed_color`, and optional
  `wordmark_text`.
- Read at boot alongside the profile bundle probe (same ABSENT vs INVALID
  fail-closed distinction).
- Apply overrides to `MaterialApp.title` and the theme `ColorScheme.seedColor`
  when present; absent branding means exactly today's neutral defaults.
- Branding reaches ONLY presentation surfaces (MaterialApp-level), never
  session decision logic or AVC shapes.

## Capabilities

### New Capabilities

- `branding-overlay`: reading and applying distribution visual identity at
  boot — same ABSENT/INVALID/VALID tri-state as profile bundles.

## Impact

- **packages/app/lib/branding_overlay.dart** — new: `BrandingOverlay` config,
  `brandingOverlayProvider`, pure reader function.
- **packages/app/lib/main.dart** — extend the boot sequence to also probe
  `assets/branding/branding.yaml`; apply overrides via `MaterialApp`.
- **tests** — naked-mode byte-identity unchanged; loaded-mode assertions on
  title and seed color.
