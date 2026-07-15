// GENERATED CODE — DO NOT EDIT BY HAND.
//
// Source:    assets/contract-v1.7/contracts/avatar-client/registries/events.registry.yaml
// Registry:  events (registry_version 1)
// Regenerate: dart run packages/avc_contracts/tool/gen_contracts.dart
// Verify:     dart run packages/avc_contracts/tool/gen_contracts.dart --check
//
// Closed enum generated from the registry's `members[].id` set (research
// R5). The wire values are the load-bearing closed vocabulary; any drift
// from the vendored YAML is a CI failure via --check.
library;

/// EventType — closed registry enum (registry `events`).
///
/// Members carry their exact wire [EventType.wire] string for JSON
/// round-trips; [EventType.fromWire] fails closed on an unknown value.
enum EventType {
  /// Permits answer application + provider-bound audio
  mediaAuthorized('media_authorized'),

  /// Lease/consent revocation
  revocation('revocation'),

  /// Command accepted result
  commandAccepted('command_accepted'),

  /// Command rejected result
  commandRejected('command_rejected'),

  /// Revision-guard conflict result
  commandConflict('command_conflict'),

  /// Recovery snapshot frame
  snapshotDelivered('snapshot_delivered'),

  /// AVC-05 transcript-segment payload (ephemeral)
  transcriptSegment('transcript_segment'),

  /// Session lifecycle transition
  lifecycleTransition('lifecycle_transition'),

  /// Workflow/approval/execution result
  workflowResult('workflow_result');

  const EventType(this.wire);

  /// The exact registry `id` string used on the wire / in JSON.
  final String wire;

  /// Resolve a [wire] string to its enum value; throws [ArgumentError] on
  /// an unknown value (fail-closed — unknown members are never accepted).
  static EventType fromWire(String value) {
    for (final EventType member in values) {
      if (member.wire == value) return member;
    }
    throw ArgumentError.value(value, 'value', 'Unknown EventType');
  }

  /// Resolve a [wire] string, or `null` if it is not a known member.
  static EventType? tryFromWire(String value) {
    for (final EventType member in values) {
      if (member.wire == value) return member;
    }
    return null;
  }
}
