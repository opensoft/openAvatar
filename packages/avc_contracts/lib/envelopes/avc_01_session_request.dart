part of 'envelopes.dart';

/// AVC-01 — client-authored avatar session request. Body fields are references
/// checked against server-derived transport identity, never proof (FR-009).
/// `sdp_offer` is transient and never persisted. Open object: additive optional
/// fields on the same major are preserved; the vocabularies stay closed.
final class SessionRequest {
  const SessionRequest({
    required this.requestId,
    required this.client,
    required this.actor,
    required this.workflowPurpose,
    required this.consent,
    required this.requestedCapabilities,
    required this.interactionMode,
    required this.contractMajor,
    this.subject,
    this.appVersion,
    this.personaId,
    this.language,
    this.profileVersion,
    this.sdpOffer,
    this.resume,
  });

  factory SessionRequest.fromJson(Map<String, Object?> json) => SessionRequest(
    requestId: _reqStr(json, 'request_id'),
    client: ClientRef.fromJson(_reqMap(json, 'client')),
    actor: ActorRef.fromJson(_reqMap(json, 'actor')),
    workflowPurpose: WorkflowPurpose.fromJson(
      _reqMap(json, 'workflow_purpose'),
    ),
    consent: ConsentRef.fromJson(_reqMap(json, 'consent')),
    requestedCapabilities: <Capability>[
      for (final String s in _reqStrList(json, 'requested_capabilities'))
        Capability.fromWire(s),
    ],
    interactionMode: InteractionMode.fromWire(
      _reqStr(json, 'interaction_mode'),
    ),
    contractMajor: _reqInt(json, 'contract_major'),
    subject: json.containsKey('subject')
        ? SubjectRef.fromJson(_reqMap(json, 'subject'))
        : null,
    appVersion: _optStr(json, 'app_version'),
    personaId: _optStr(json, 'persona_id'),
    language: _optStr(json, 'language'),
    profileVersion: _optInt(json, 'profile_version'),
    sdpOffer: _optStr(json, 'sdp_offer'),
    resume: json.containsKey('resume')
        ? Resume.fromJson(_reqMap(json, 'resume'))
        : null,
  );

  final String requestId;
  final ClientRef client;
  final ActorRef actor;
  final WorkflowPurpose workflowPurpose;
  final ConsentRef consent;
  final List<Capability> requestedCapabilities;
  final InteractionMode interactionMode;
  final int contractMajor;
  final SubjectRef? subject;
  final String? appVersion;
  final String? personaId;
  final String? language;
  final int? profileVersion;
  final String? sdpOffer;
  final Resume? resume;

  Map<String, Object?> toJson() => <String, Object?>{
    'request_id': requestId,
    'client': client.toJson(),
    'actor': actor.toJson(),
    if (subject != null) 'subject': subject!.toJson(),
    'workflow_purpose': workflowPurpose.toJson(),
    'consent': consent.toJson(),
    'requested_capabilities': <String>[
      for (final Capability c in requestedCapabilities) c.wire,
    ],
    'interaction_mode': interactionMode.wire,
    'contract_major': contractMajor,
    if (appVersion != null) 'app_version': appVersion,
    if (personaId != null) 'persona_id': personaId,
    if (language != null) 'language': language,
    if (profileVersion != null) 'profile_version': profileVersion,
    if (sdpOffer != null) 'sdp_offer': sdpOffer,
    if (resume != null) 'resume': resume!.toJson(),
  };

  @override
  bool operator ==(Object other) =>
      other is SessionRequest && _deepEquals(toJson(), other.toJson());

  @override
  int get hashCode => _deepHash(toJson());
}
