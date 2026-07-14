// GENERATED CODE — DO NOT EDIT BY HAND.
//
// Source:    assets/contract-v1.7/contracts/avatar-client/registries/capabilities.registry.yaml
// Registry:  capabilities (registry_version 1)
// Regenerate: dart run packages/avc_contracts/tool/gen_contracts.dart
// Verify:     dart run packages/avc_contracts/tool/gen_contracts.dart --check
//
// Closed enum generated from the registry's `members[].id` set (research
// R5). The wire values are the load-bearing closed vocabulary; any drift
// from the vendored YAML is a CI failure via --check.
library;

/// Capability — closed registry enum (registry `capabilities`).
///
/// Members carry their exact wire [Capability.wire] string for JSON
/// round-trips; [Capability.fromWire] fails closed on an unknown value.
enum Capability {
  /// Live realtime voice interaction
  liveVoice('live_voice'),

  /// Live captions (ephemeral presentation)
  captions('captions'),

  /// Text interaction over the control channel
  textChat('text_chat'),

  /// Opaque authorized attachment references
  attachments('attachments');

  const Capability(this.wire);

  /// The exact registry `id` string used on the wire / in JSON.
  final String wire;

  /// Resolve a [wire] string to its enum value; throws [ArgumentError] on
  /// an unknown value (fail-closed — unknown members are never accepted).
  static Capability fromWire(String value) {
    for (final Capability member in values) {
      if (member.wire == value) return member;
    }
    throw ArgumentError.value(value, 'value', 'Unknown Capability');
  }

  /// Resolve a [wire] string, or `null` if it is not a known member.
  static Capability? tryFromWire(String value) {
    for (final Capability member in values) {
      if (member.wire == value) return member;
    }
    return null;
  }
}
