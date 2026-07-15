// GENERATED CODE — DO NOT EDIT BY HAND.
//
// Source:    assets/contract-v1.7/contracts/avatar-client/registries/interaction-modes.registry.yaml
// Registry:  interaction-modes (registry_version 1)
// Regenerate: dart run packages/avc_contracts/tool/gen_contracts.dart
// Verify:     dart run packages/avc_contracts/tool/gen_contracts.dart --check
//
// Closed enum generated from the registry's `members[].id` set (research
// R5). The wire values are the load-bearing closed vocabulary; any drift
// from the vendored YAML is a CI failure via --check.
library;

/// InteractionMode — closed registry enum (registry `interaction-modes`).
///
/// Members carry their exact wire [InteractionMode.wire] string for JSON
/// round-trips; [InteractionMode.fromWire] fails closed on an unknown value.
enum InteractionMode {
  /// Provider-managed voice activity detection
  providerVad('provider_vad'),

  /// Text-only interaction (no live voice)
  textOnly('text_only');

  const InteractionMode(this.wire);

  /// The exact registry `id` string used on the wire / in JSON.
  final String wire;

  /// Resolve a [wire] string to its enum value; throws [ArgumentError] on
  /// an unknown value (fail-closed — unknown members are never accepted).
  static InteractionMode fromWire(String value) {
    for (final InteractionMode member in values) {
      if (member.wire == value) return member;
    }
    throw ArgumentError.value(value, 'value', 'Unknown InteractionMode');
  }

  /// Resolve a [wire] string, or `null` if it is not a known member.
  static InteractionMode? tryFromWire(String value) {
    for (final InteractionMode member in values) {
      if (member.wire == value) return member;
    }
    return null;
  }
}
