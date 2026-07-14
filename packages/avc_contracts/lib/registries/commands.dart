// GENERATED CODE — DO NOT EDIT BY HAND.
//
// Source:    assets/contract-v1.7/contracts/avatar-client/registries/commands.registry.yaml
// Registry:  commands (registry_version 1)
// Regenerate: dart run packages/avc_contracts/tool/gen_contracts.dart
// Verify:     dart run packages/avc_contracts/tool/gen_contracts.dart --check
//
// Closed enum generated from the registry's `members[].id` set (research
// R5). The wire values are the load-bearing closed vocabulary; any drift
// from the vendored YAML is a CI failure via --check.
library;

/// CommandType — closed registry enum (registry `commands`).
///
/// Members carry their exact wire [CommandType.wire] string for JSON
/// round-trips; [CommandType.fromWire] fails closed on an unknown value.
enum CommandType {
  /// Bind an AVC-06 decision (confirmation id + version)
  submitConfirmationDecision('submit_confirmation_decision'),

  /// User text over the control channel
  submitUserText('submit_user_text'),

  /// Revision-guarded value edit / workflow submission
  submitWorkflowValue('submit_workflow_value'),

  /// Pause capture/playback
  pauseSession('pause_session'),

  /// Resume within policy limits
  resumeSession('resume_session'),

  /// End the logical session
  endSession('end_session'),

  /// Client-local presentation mode hint
  setPresentationMode('set_presentation_mode');

  const CommandType(this.wire);

  /// The exact registry `id` string used on the wire / in JSON.
  final String wire;

  /// Resolve a [wire] string to its enum value; throws [ArgumentError] on
  /// an unknown value (fail-closed — unknown members are never accepted).
  static CommandType fromWire(String value) {
    for (final CommandType member in values) {
      if (member.wire == value) return member;
    }
    throw ArgumentError.value(value, 'value', 'Unknown CommandType');
  }

  /// Resolve a [wire] string, or `null` if it is not a known member.
  static CommandType? tryFromWire(String value) {
    for (final CommandType member in values) {
      if (member.wire == value) return member;
    }
    return null;
  }
}
