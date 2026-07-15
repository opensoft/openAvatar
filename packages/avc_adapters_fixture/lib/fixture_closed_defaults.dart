// The closed-default set the FIXTURE ADAPTERS hold (T097 — US6 / Phase 8;
// gate viii, FR-034).
//
// The deferred live ports ship fixture adapters whose defaults hold the vendored
// interface-lock closed set. This is the fixture-adapter layer's DECLARED,
// machine-readable copy of that set — an INDEPENDENT mirror of the vendored
// `interface-lock.yaml` `frozen.closed_defaults` block, and DISTINCT from the app
// closed-default policy (T095, `app/lib/policy/closed_defaults.dart`). The
// fail-closed-seam gate (T097, `tool/fail_closed_seam_gate.dart`) reads the closed
// set FROM the vendored `interface-lock.yaml` and asserts THIS declaration matches
// it key-for-key; a drift (a mutated adapter default, a missing/extra key) fails
// the gate. The gate NEVER hard-codes the closed set — the lock is the source of
// truth and this map is the fixture side it audits.
//
// Each value is the interface-lock closed-default sentinel verbatim:
//   * push_to_talk               ⇒ preflight_fails_to_text_or_handoff
//   * pre_speech_review          ⇒ reserved_fails_preflight
//   * offline_drafts             ⇒ disabled
//   * attachments                ⇒ reference_only
//   * second_instance            ⇒ denied
//   * reserved_retention_classes ⇒ forbidden
//
// Purity: pure Dart const data — no wall-clock, no entropy, no network, no
// Flutter import (safe under the determinism + import-split guards).
library;

/// The fixture-adapter-held closed defaults — a verbatim mirror of the vendored
/// interface-lock `frozen.closed_defaults`. Cross-checked against
/// `interface-lock.yaml` by gate viii (T097); a drift fails the gate.
const Map<String, String> fixtureAdapterClosedDefaults = <String, String>{
  'push_to_talk': 'preflight_fails_to_text_or_handoff',
  'pre_speech_review': 'reserved_fails_preflight',
  'offline_drafts': 'disabled',
  'attachments': 'reference_only',
  'second_instance': 'denied',
  'reserved_retention_classes': 'forbidden',
};
