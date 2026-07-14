part of 'envelopes.dart';

/// AVC-11 — the sole neutral client-to-control mutation envelope. `command_id`
/// is the idempotency key; `command_type` is the closed generated [CommandType].
/// `expected_state_revision` is required only on revision-guarded command types
/// and is omitted by media/presentation commands (FR-011) — modeled here as an
/// optional field (the revision-guard rule is a schema/registry invariant proven
/// by replay, gate i). May carry only an opaque authorized attachment reference,
/// never file bytes (FR-016).
final class SessionCommand {
  const SessionCommand({
    required this.commandId,
    required this.commandType,
    required this.logicalSessionId,
    required this.sessionEpoch,
    this.expectedStateRevision,
    this.clientObservedTime,
    this.attachmentReference,
    this.payload,
  });

  factory SessionCommand.fromJson(Map<String, Object?> json) => SessionCommand(
    commandId: _reqStr(json, 'command_id'),
    commandType: CommandType.fromWire(_reqStr(json, 'command_type')),
    logicalSessionId: _reqStr(json, 'logical_session_id'),
    sessionEpoch: _reqInt(json, 'session_epoch'),
    expectedStateRevision: _optInt(json, 'expected_state_revision'),
    clientObservedTime: _optStr(json, 'client_observed_time'),
    attachmentReference: _optStr(json, 'attachment_reference'),
    payload: _optMap(json, 'payload'),
  );

  final String commandId;
  final CommandType commandType;
  final String logicalSessionId;
  final int sessionEpoch;
  final int? expectedStateRevision;
  final String? clientObservedTime;
  final String? attachmentReference;
  final Map<String, Object?>? payload;

  Map<String, Object?> toJson() => <String, Object?>{
    'command_id': commandId,
    'command_type': commandType.wire,
    'logical_session_id': logicalSessionId,
    'session_epoch': sessionEpoch,
    if (expectedStateRevision != null)
      'expected_state_revision': expectedStateRevision,
    if (clientObservedTime != null) 'client_observed_time': clientObservedTime,
    if (attachmentReference != null)
      'attachment_reference': attachmentReference,
    if (payload != null) 'payload': payload,
  };

  @override
  bool operator ==(Object other) =>
      other is SessionCommand && _deepEquals(toJson(), other.toJson());

  @override
  int get hashCode => _deepHash(toJson());
}
