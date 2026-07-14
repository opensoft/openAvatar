part of 'envelopes.dart';

/// AVC-12 — a server-issued projection used to initialize or recover
/// authoritative state. `last_event_sequence` is the ONLY recovery stream
/// cursor; `state_revision` guards state-changing commands (FR-011/FR-012).
/// `control_health`, `session_outcome`, and `presentation_mode` are closed
/// (inline [ControlHealth] / generated [SessionOutcome] / inline
/// [PresentationMode]); `media_state` is an open schema string (a fixture
/// obligation delivers a closed ten-enum value upstream, not a schema guarantee
/// — data-model §4). The snapshot is a canonical record structurally incapable
/// of carrying a credential / SDP / raw media payload (the schema `not/anyOf`,
/// proven by replay).
final class StateSnapshot {
  const StateSnapshot({
    required this.logicalSessionId,
    required this.lastEventSequence,
    required this.stateRevision,
    this.sessionLifecycle,
    this.controlHealth,
    this.mediaState,
    this.workflowProjection,
    this.sessionOutcome,
    this.presentationMode,
  });

  factory StateSnapshot.fromJson(Map<String, Object?> json) => StateSnapshot(
    logicalSessionId: _reqStr(json, 'logical_session_id'),
    lastEventSequence: _reqInt(json, 'last_event_sequence'),
    stateRevision: _reqInt(json, 'state_revision'),
    sessionLifecycle: _optStr(json, 'session_lifecycle'),
    controlHealth: json.containsKey('control_health')
        ? ControlHealth.fromWire(_reqStr(json, 'control_health'))
        : null,
    mediaState: _optStr(json, 'media_state'),
    workflowProjection: _optMap(json, 'workflow_projection'),
    sessionOutcome: json.containsKey('session_outcome')
        ? SessionOutcome.fromWire(_reqStr(json, 'session_outcome'))
        : null,
    presentationMode: json.containsKey('presentation_mode')
        ? PresentationMode.fromWire(_reqStr(json, 'presentation_mode'))
        : null,
  );

  final String logicalSessionId;
  final int lastEventSequence;
  final int stateRevision;
  final String? sessionLifecycle;
  final ControlHealth? controlHealth;

  /// Open schema string (NOT the closed ten-enum on its own — see class doc).
  final String? mediaState;
  final Map<String, Object?>? workflowProjection;
  final SessionOutcome? sessionOutcome;
  final PresentationMode? presentationMode;

  Map<String, Object?> toJson() => <String, Object?>{
    'logical_session_id': logicalSessionId,
    'last_event_sequence': lastEventSequence,
    'state_revision': stateRevision,
    if (sessionLifecycle != null) 'session_lifecycle': sessionLifecycle,
    if (controlHealth != null) 'control_health': controlHealth!.wire,
    if (mediaState != null) 'media_state': mediaState,
    if (workflowProjection != null) 'workflow_projection': workflowProjection,
    if (sessionOutcome != null) 'session_outcome': sessionOutcome!.wire,
    if (presentationMode != null) 'presentation_mode': presentationMode!.wire,
  };

  @override
  bool operator ==(Object other) =>
      other is StateSnapshot && _deepEquals(toJson(), other.toJson());

  @override
  int get hashCode => _deepHash(toJson());
}
