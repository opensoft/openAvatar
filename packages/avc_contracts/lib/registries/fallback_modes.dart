// GENERATED CODE — DO NOT EDIT BY HAND.
//
// Source:    assets/contract-v1.7/contracts/avatar-client/registries/fallback-modes.registry.yaml
// Registry:  fallback-modes (registry_version 1)
// Regenerate: dart run packages/avc_contracts/tool/gen_contracts.dart
// Verify:     dart run packages/avc_contracts/tool/gen_contracts.dart --check
//
// Closed enum generated from the registry's `members[].id` set (research
// R5). The wire values are the load-bearing closed vocabulary; any drift
// from the vendored YAML is a CI failure via --check.
library;

/// FallbackMode — closed registry enum (registry `fallback-modes`).
///
/// Members carry their exact wire [FallbackMode.wire] string for JSON
/// round-trips; [FallbackMode.fromWire] fails closed on an unknown value.
enum FallbackMode {
  /// Fall back to text interaction
  text('text'),

  /// Hand off to a human
  humanHandoff('human_handoff'),

  /// Retry later (bounded)
  retryLater('retry_later'),

  /// Client/contract upgrade required
  upgradeRequired('upgrade_required'),

  /// No fallback available
  none('none');

  const FallbackMode(this.wire);

  /// The exact registry `id` string used on the wire / in JSON.
  final String wire;

  /// Resolve a [wire] string to its enum value; throws [ArgumentError] on
  /// an unknown value (fail-closed — unknown members are never accepted).
  static FallbackMode fromWire(String value) {
    for (final FallbackMode member in values) {
      if (member.wire == value) return member;
    }
    throw ArgumentError.value(value, 'value', 'Unknown FallbackMode');
  }

  /// Resolve a [wire] string, or `null` if it is not a known member.
  static FallbackMode? tryFromWire(String value) {
    for (final FallbackMode member in values) {
      if (member.wire == value) return member;
    }
    return null;
  }
}
