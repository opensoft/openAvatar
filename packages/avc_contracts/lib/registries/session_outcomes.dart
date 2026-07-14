// GENERATED CODE — DO NOT EDIT BY HAND.
//
// Source:    assets/contract-v1.7/contracts/avatar-client/registries/session-outcomes.registry.yaml
// Registry:  session-outcomes (registry_version 1)
// Regenerate: dart run packages/avc_contracts/tool/gen_contracts.dart
// Verify:     dart run packages/avc_contracts/tool/gen_contracts.dart --check
//
// Closed enum generated from the registry's `members[].id` set (research
// R5). The wire values are the load-bearing closed vocabulary; any drift
// from the vendored YAML is a CI failure via --check.
library;

/// SessionOutcome — closed registry enum (registry `session-outcomes`).
///
/// Members carry their exact wire [SessionOutcome.wire] string for JSON
/// round-trips; [SessionOutcome.fromWire] fails closed on an unknown value.
enum SessionOutcome {
  /// Session authorized
  granted('granted'),

  /// Session denied at preflight
  denied('denied'),

  /// Logical session completed
  completed('completed'),

  /// Attempt/leg abandoned
  abandoned('abandoned'),

  /// Lease/attempt expired
  expired('expired'),

  /// Lease/consent revoked
  revoked('revoked'),

  /// Duration/context limit reached; resume state
  sessionLimitReached('session_limit_reached');

  const SessionOutcome(this.wire);

  /// The exact registry `id` string used on the wire / in JSON.
  final String wire;

  /// Resolve a [wire] string to its enum value; throws [ArgumentError] on
  /// an unknown value (fail-closed — unknown members are never accepted).
  static SessionOutcome fromWire(String value) {
    for (final SessionOutcome member in values) {
      if (member.wire == value) return member;
    }
    throw ArgumentError.value(value, 'value', 'Unknown SessionOutcome');
  }

  /// Resolve a [wire] string, or `null` if it is not a known member.
  static SessionOutcome? tryFromWire(String value) {
    for (final SessionOutcome member in values) {
      if (member.wire == value) return member;
    }
    return null;
  }
}
