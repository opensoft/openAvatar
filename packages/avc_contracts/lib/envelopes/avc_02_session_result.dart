part of 'envelopes.dart';

/// AVC-02 — the sole serialized response to AVC-01, discriminated by
/// `result_kind` into the grant / non-grant `oneOf`. Only [SessionGrant] may
/// carry an SDP answer, a control credential, or capabilities; [SessionNonGrant]
/// (denial | terminal) is STRUCTURALLY incapable of carrying SDP, an SDP answer,
/// or a credential (FR-007) — the sealed hierarchy encodes exactly that: those
/// fields exist only on the grant branch.
sealed class SessionResult {
  const SessionResult();

  /// Dispatch on `result_kind`: `grant` → [SessionGrant]; `denial`/`terminal` →
  /// [SessionNonGrant] (an unknown kind fails closed via [NonGrantKind.fromWire]).
  factory SessionResult.fromJson(Map<String, Object?> json) {
    final String kind = _reqStr(json, 'result_kind');
    if (kind == 'grant') return SessionGrant.fromJson(json);
    return SessionNonGrant.fromJson(json);
  }

  Map<String, Object?> toJson();
}

/// The `grant` branch — the only branch that legitimately carries an SDP answer
/// + control credential + resolved capabilities.
final class SessionGrant extends SessionResult {
  const SessionGrant({
    required this.requestId,
    required this.grantId,
    required this.logicalSessionId,
    required this.sessionEpoch,
    required this.mediaLeg,
    required this.sdpOfferSha256,
    required this.sdpAnswer,
    required this.controlChannel,
    required this.heartbeatIntervalMs,
    required this.leaseExpiresAtMs,
    required this.mediaAuthorizationState,
    this.mediaAttemptStatus,
    this.resolvedCapabilities,
    this.mediaReadinessTimeoutMs,
    this.resolvedSpeechGate,
    this.initialSnapshot,
  });

  factory SessionGrant.fromJson(Map<String, Object?> json) => SessionGrant(
    requestId: _reqStr(json, 'request_id'),
    grantId: _reqStr(json, 'grant_id'),
    logicalSessionId: _reqStr(json, 'logical_session_id'),
    sessionEpoch: _reqInt(json, 'session_epoch'),
    mediaLeg: MediaLeg.fromJson(_reqMap(json, 'media_leg')),
    sdpOfferSha256: _reqStr(json, 'sdp_offer_sha256'),
    sdpAnswer: _reqStr(json, 'sdp_answer'),
    controlChannel: ControlChannel.fromJson(_reqMap(json, 'control_channel')),
    heartbeatIntervalMs: _reqInt(json, 'heartbeat_interval_ms'),
    leaseExpiresAtMs: _reqInt(json, 'lease_expires_at_ms'),
    mediaAuthorizationState: MediaAuthorizationState.fromWire(
      _reqStr(json, 'media_authorization_state'),
    ),
    mediaAttemptStatus: _optStr(json, 'media_attempt_status'),
    resolvedCapabilities: _optStrList(json, 'resolved_capabilities'),
    mediaReadinessTimeoutMs: _optInt(json, 'media_readiness_timeout_ms'),
    resolvedSpeechGate: json.containsKey('resolved_speech_gate')
        ? SpeechGate.fromWire(_reqStr(json, 'resolved_speech_gate'))
        : null,
    initialSnapshot: _optMap(json, 'initial_snapshot'),
  );

  /// The `oneOf` discriminator for this branch (always `grant`).
  String get resultKind => 'grant';

  final String requestId;
  final String grantId;
  final String logicalSessionId;
  final int sessionEpoch;
  final MediaLeg mediaLeg;
  final String sdpOfferSha256;
  final String sdpAnswer;
  final ControlChannel controlChannel;
  final int heartbeatIntervalMs;
  final int leaseExpiresAtMs;
  final MediaAuthorizationState mediaAuthorizationState;
  final String? mediaAttemptStatus;

  /// Open string vocabulary in the schema (NOT the closed [Capability] enum).
  final List<String>? resolvedCapabilities;
  final int? mediaReadinessTimeoutMs;
  final SpeechGate? resolvedSpeechGate;
  final Map<String, Object?>? initialSnapshot;

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'request_id': requestId,
    'result_kind': resultKind,
    if (mediaAttemptStatus != null) 'media_attempt_status': mediaAttemptStatus,
    'grant_id': grantId,
    'logical_session_id': logicalSessionId,
    'session_epoch': sessionEpoch,
    'media_leg': mediaLeg.toJson(),
    if (resolvedCapabilities != null)
      'resolved_capabilities': resolvedCapabilities,
    'sdp_offer_sha256': sdpOfferSha256,
    'sdp_answer': sdpAnswer,
    'control_channel': controlChannel.toJson(),
    'heartbeat_interval_ms': heartbeatIntervalMs,
    'lease_expires_at_ms': leaseExpiresAtMs,
    if (mediaReadinessTimeoutMs != null)
      'media_readiness_timeout_ms': mediaReadinessTimeoutMs,
    'media_authorization_state': mediaAuthorizationState.wire,
    if (resolvedSpeechGate != null)
      'resolved_speech_gate': resolvedSpeechGate!.wire,
    if (initialSnapshot != null) 'initial_snapshot': initialSnapshot,
  };

  @override
  bool operator ==(Object other) =>
      other is SessionGrant && _deepEquals(toJson(), other.toJson());

  @override
  int get hashCode => _deepHash(toJson());
}

/// The non-grant branch — a governed `denial` or a `terminal` outcome. Closed
/// reason + fallback vocabularies (generated registry enums). It carries NO
/// SDP / credential field: the schema's `not/anyOf` forbids them and this
/// binding simply has no such field.
final class SessionNonGrant extends SessionResult {
  const SessionNonGrant({
    required this.requestId,
    required this.resultKind,
    required this.reason,
    required this.retryable,
    required this.fallbackModes,
    this.retryAfterMs,
    this.safeMessageKey,
    this.mediaAttemptStatus,
  });

  factory SessionNonGrant.fromJson(Map<String, Object?> json) =>
      SessionNonGrant(
        requestId: _reqStr(json, 'request_id'),
        resultKind: NonGrantKind.fromWire(_reqStr(json, 'result_kind')),
        reason: SessionResultReason.fromWire(_reqStr(json, 'reason')),
        retryable: _reqBool(json, 'retryable'),
        fallbackModes: <FallbackMode>[
          for (final String s in _reqStrList(json, 'fallback_modes'))
            FallbackMode.fromWire(s),
        ],
        retryAfterMs: _optInt(json, 'retry_after_ms'),
        safeMessageKey: _optStr(json, 'safe_message_key'),
        mediaAttemptStatus: _optStr(json, 'media_attempt_status'),
      );

  final String requestId;

  /// The closed `denial` | `terminal` discriminator.
  final NonGrantKind resultKind;
  final SessionResultReason reason;
  final bool retryable;
  final List<FallbackMode> fallbackModes;
  final int? retryAfterMs;
  final String? safeMessageKey;
  final String? mediaAttemptStatus;

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'request_id': requestId,
    'result_kind': resultKind.wire,
    'reason': reason.wire,
    'retryable': retryable,
    if (retryAfterMs != null) 'retry_after_ms': retryAfterMs,
    'fallback_modes': <String>[
      for (final FallbackMode f in fallbackModes) f.wire,
    ],
    if (safeMessageKey != null) 'safe_message_key': safeMessageKey,
    if (mediaAttemptStatus != null) 'media_attempt_status': mediaAttemptStatus,
  };

  @override
  bool operator ==(Object other) =>
      other is SessionNonGrant && _deepEquals(toJson(), other.toJson());

  @override
  int get hashCode => _deepHash(toJson());
}
