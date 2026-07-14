// GENERATED CODE — DO NOT EDIT BY HAND.
//
// Source:    assets/contract-v1.7/contracts/avatar-client/registries/consent-purposes.registry.yaml
// Registry:  consent-purposes (registry_version 1)
// Regenerate: dart run packages/avc_contracts/tool/gen_contracts.dart
// Verify:     dart run packages/avc_contracts/tool/gen_contracts.dart --check
//
// Closed enum generated from the registry's `members[].id` set (research
// R5). The wire values are the load-bearing closed vocabulary; any drift
// from the vendored YAML is a CI failure via --check.
library;

/// ConsentPurpose — closed registry enum (registry `consent-purposes`).
///
/// Members carry their exact wire [ConsentPurpose.wire] string for JSON
/// round-trips; [ConsentPurpose.fromWire] fails closed on an unknown value.
enum ConsentPurpose {
  /// Local microphone capture
  avatarMediaCapture('avatar.media_capture'),

  /// Provider session creation/processing
  avatarProviderProcessing('avatar.provider_processing'),

  /// Retention of a structured workflow record
  avatarStructuredRecord('avatar.structured_record');

  const ConsentPurpose(this.wire);

  /// The exact registry `id` string used on the wire / in JSON.
  final String wire;

  /// Resolve a [wire] string to its enum value; throws [ArgumentError] on
  /// an unknown value (fail-closed — unknown members are never accepted).
  static ConsentPurpose fromWire(String value) {
    for (final ConsentPurpose member in values) {
      if (member.wire == value) return member;
    }
    throw ArgumentError.value(value, 'value', 'Unknown ConsentPurpose');
  }

  /// Resolve a [wire] string, or `null` if it is not a known member.
  static ConsentPurpose? tryFromWire(String value) {
    for (final ConsentPurpose member in values) {
      if (member.wire == value) return member;
    }
    return null;
  }
}
