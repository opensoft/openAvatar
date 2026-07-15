part of 'envelopes.dart';

/// AVC-04 — an immutable event on the single authoritative log. Each event is
/// classified observation | authoritative with a registered producer (FR-011).
/// `event_type` is the closed generated [EventType]; `event_class` is the
/// inline [EventClass]. The producer-authority `if/then` (only broker /
/// control_api / authority_stub / human may emit authoritative results) is a
/// schema-validation invariant proven by replay (gate i), not re-encoded here;
/// this binding carries the producer verbatim.
final class SessionEvent {
  const SessionEvent({
    required this.eventId,
    required this.sequence,
    required this.eventType,
    required this.eventClass,
    required this.producer,
    this.sessionEpoch,
    this.logicalSessionId,
    this.payload,
  });

  factory SessionEvent.fromJson(Map<String, Object?> json) => SessionEvent(
    eventId: _reqStr(json, 'event_id'),
    sequence: _reqInt(json, 'sequence'),
    eventType: EventType.fromWire(_reqStr(json, 'event_type')),
    eventClass: EventClass.fromWire(_reqStr(json, 'event_class')),
    producer: _reqStr(json, 'producer'),
    sessionEpoch: _optInt(json, 'session_epoch'),
    logicalSessionId: _optStr(json, 'logical_session_id'),
    payload: _optMap(json, 'payload'),
  );

  final String eventId;
  final int sequence;
  final EventType eventType;
  final EventClass eventClass;
  final String producer;
  final int? sessionEpoch;
  final String? logicalSessionId;
  final Map<String, Object?>? payload;

  Map<String, Object?> toJson() => <String, Object?>{
    'event_id': eventId,
    'sequence': sequence,
    'event_type': eventType.wire,
    'event_class': eventClass.wire,
    'producer': producer,
    if (sessionEpoch != null) 'session_epoch': sessionEpoch,
    if (logicalSessionId != null) 'logical_session_id': logicalSessionId,
    if (payload != null) 'payload': payload,
  };

  @override
  bool operator ==(Object other) =>
      other is SessionEvent && _deepEquals(toJson(), other.toJson());

  @override
  int get hashCode => _deepHash(toJson());
}
