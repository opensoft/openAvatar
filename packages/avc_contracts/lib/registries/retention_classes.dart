// GENERATED CODE — DO NOT EDIT BY HAND.
//
// Source:    assets/contract-v1.7/contracts/avatar-client/registries/retention-classes.registry.yaml
// Registry:  retention-classes (registry_version 1)
// Regenerate: dart run packages/avc_contracts/tool/gen_contracts.dart
// Verify:     dart run packages/avc_contracts/tool/gen_contracts.dart --check
//
// Closed enum generated from the registry's `members[].id` set (research
// R5). The wire values are the load-bearing closed vocabulary; any drift
// from the vendored YAML is a CI failure via --check.
library;

/// RetentionClass — closed registry enum (registry `retention-classes`).
///
/// Members carry their exact wire [RetentionClass.wire] string for JSON
/// round-trips; [RetentionClass.fromWire] fails closed on an unknown value.
enum RetentionClass {
  /// Captions, partial transcript deltas — expire with the session
  ephemeralPresentation('ephemeral_presentation'),

  /// Redacted telemetry under its policy
  operationalTelemetry('operational_telemetry'),

  /// Confirmation decisions, consent versions, approvals, tool/workflow outcomes
  structuredRecord('structured_record');

  const RetentionClass(this.wire);

  /// The exact registry `id` string used on the wire / in JSON.
  final String wire;

  /// Resolve a [wire] string to its enum value; throws [ArgumentError] on
  /// an unknown value (fail-closed — unknown members are never accepted).
  static RetentionClass fromWire(String value) {
    for (final RetentionClass member in values) {
      if (member.wire == value) return member;
    }
    throw ArgumentError.value(value, 'value', 'Unknown RetentionClass');
  }

  /// Resolve a [wire] string, or `null` if it is not a known member.
  static RetentionClass? tryFromWire(String value) {
    for (final RetentionClass member in values) {
      if (member.wire == value) return member;
    }
    return null;
  }
}
