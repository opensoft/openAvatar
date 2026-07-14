// GENERATED CODE — DO NOT EDIT BY HAND.
//
// Source:    assets/contract-v1.7/contracts/avatar-client/registries/session-result-reasons.registry.yaml
// Registry:  session-result-reasons (registry_version 1)
// Regenerate: dart run packages/avc_contracts/tool/gen_contracts.dart
// Verify:     dart run packages/avc_contracts/tool/gen_contracts.dart --check
//
// Closed enum generated from the registry's `members[].id` set (research
// R5). The wire values are the load-bearing closed vocabulary; any drift
// from the vendored YAML is a CI failure via --check.
library;

/// SessionResultReason — closed registry enum (registry `session-result-reasons`).
///
/// Members carry their exact wire [SessionResultReason.wire] string for JSON
/// round-trips; [SessionResultReason.fromWire] fails closed on an unknown value.
enum SessionResultReason {
  /// Body identity not authorized by transport context
  identityDenied('identity_denied'),

  /// Required disclosure/consent absent, stale, or out of purpose
  consentMissing('consent_missing'),

  /// Resolved policy denies the session
  policyDenied('policy_denied'),

  /// Consumer cannot satisfy the required contract major
  contractIncompatible('contract_incompatible'),

  /// Requested model/profile is disabled
  profileDisabled('profile_disabled'),

  /// Requested interaction mode is unsupported
  interactionModeUnsupported('interaction_mode_unsupported'),

  /// Per-tenant cap or provider capacity/budget limit reached
  quotaBlocked('quota_blocked'),

  /// Another client instance holds the active lease
  secondInstanceDenied('second_instance_denied'),

  /// Request id reused with a changed non-volatile field
  idempotencyConflict('idempotency_conflict'),

  /// Sideband/WSS acknowledgement missed the readiness deadline
  mediaReadinessTimeout('media_readiness_timeout'),

  /// Provider create/connection failed
  providerUnavailable('provider_unavailable'),

  /// Grant already consumed by a successful media connection
  grantConsumed('grant_consumed'),

  /// Pending attempt expired
  attemptExpired('attempt_expired'),

  /// Pending attempt superseded/abandoned
  attemptAbandoned('attempt_abandoned'),

  /// Attempt revoked (e.g., consent withdrawal)
  attemptRevoked('attempt_revoked');

  const SessionResultReason(this.wire);

  /// The exact registry `id` string used on the wire / in JSON.
  final String wire;

  /// Resolve a [wire] string to its enum value; throws [ArgumentError] on
  /// an unknown value (fail-closed — unknown members are never accepted).
  static SessionResultReason fromWire(String value) {
    for (final SessionResultReason member in values) {
      if (member.wire == value) return member;
    }
    throw ArgumentError.value(value, 'value', 'Unknown SessionResultReason');
  }

  /// Resolve a [wire] string, or `null` if it is not a known member.
  static SessionResultReason? tryFromWire(String value) {
    for (final SessionResultReason member in values) {
      if (member.wire == value) return member;
    }
    return null;
  }
}
