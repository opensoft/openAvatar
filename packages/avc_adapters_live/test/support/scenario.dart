// Shared scenario fixtures for the live-transport suite (§6.4.3 test support).
//
// One place to build the AVC-02 grant and the ordered sideband script, so the
// end-to-end suite, the marker suite and the zero-reducer-change proof all
// drive the SAME arc and a change to it cannot silently diverge between them.
library;

import 'package:avc_contracts/envelopes/envelopes.dart';
// The closed vocabularies a non-grant carries are GENERATED registry enums, not
// envelope-inline ones.
import 'package:avc_contracts/registries/registries.dart'
    show FallbackMode, SessionResultReason;

/// A usable AVC-02 grant pointing at [wssUrl].
///
/// Every bound is inside the interface lock's frozen ceilings:
/// `heartbeat_interval_ms` 1–5000, `lease_expires_at_ms` 0–10000,
/// `media_readiness_timeout_ms` 1000–5000.
SessionGrant grantFor(
  String wssUrl, {
  String credential = 'ctrl-cred-abc',
  MediaAuthorizationState state = MediaAuthorizationState.pending,
}) =>
    SessionGrant(
      requestId: 'req-1',
      grantId: 'grant-1',
      logicalSessionId: 'sess-1',
      sessionEpoch: 0,
      mediaLeg: const MediaLeg(mediaLegId: 'leg-1'),
      // A real 64-hex lowercase offer fingerprint (the schema pins the shape).
      sdpOfferSha256:
          '0000000000000000000000000000000000000000000000000000000000000000',
      sdpAnswer: 'v=0\r\no=- 0 0 IN IP4 127.0.0.1\r\n',
      controlChannel: ControlChannel(
        wssUrl: wssUrl,
        controlCredential: credential,
      ),
      heartbeatIntervalMs: 1000,
      leaseExpiresAtMs: 10000,
      mediaAuthorizationState: state,
      mediaReadinessTimeoutMs: 3000,
    );

/// A grant whose lease window has already elapsed — it authorizes nothing.
SessionGrant expiredGrantFor(String wssUrl) => SessionGrant(
      requestId: 'req-1',
      grantId: 'grant-1',
      logicalSessionId: 'sess-1',
      sessionEpoch: 0,
      mediaLeg: const MediaLeg(mediaLegId: 'leg-1'),
      sdpOfferSha256:
          '0000000000000000000000000000000000000000000000000000000000000000',
      sdpAnswer: 'v=0\r\n',
      controlChannel: ControlChannel(
        wssUrl: wssUrl,
        controlCredential: 'ctrl-cred-abc',
      ),
      heartbeatIntervalMs: 1000,
      leaseExpiresAtMs: 0,
      mediaAuthorizationState: MediaAuthorizationState.pending,
    );

/// A denial — structurally incapable of carrying a control channel.
SessionNonGrant denial() => const SessionNonGrant(
      requestId: 'req-1',
      resultKind: NonGrantKind.denial,
      reason: SessionResultReason.consentMissing,
      retryable: false,
      fallbackModes: <FallbackMode>[FallbackMode.text],
    );

// ---------------------------------------------------------------------------
// Sideband message builders — the wire shapes the adapter decodes.
// ---------------------------------------------------------------------------

/// An AVC-04 authoritative event, as the broker/control API emits it.
Map<String, Object?> avc04({
  required int sequence,
  required String eventType,
  String eventClass = 'authoritative',
  String producer = 'broker',
  Map<String, Object?>? payload,
}) =>
    <String, Object?>{
      'event_id': 'e-$sequence',
      'sequence': sequence,
      'event_type': eventType,
      'event_class': eventClass,
      'producer': producer,
      if (payload != null) 'payload': payload,
    };

/// An AVC-12 snapshot — the recovery / barrier frame.
Map<String, Object?> avc12({
  required int lastEventSequence,
  required int stateRevision,
  String controlHealth = 'healthy',
}) =>
    <String, Object?>{
      'logical_session_id': 'sess-1',
      'last_event_sequence': lastEventSequence,
      'state_revision': stateRevision,
      'control_health': controlHealth,
    };

/// A provider realtime event, relayed onto the ordered log.
///
/// The broker stamps the kernel `sequence` on the relayed event: the log is
/// single and ordered, and the client never invents an ordering of its own.
Map<String, Object?> providerEvent(
  String type, {
  int? sequence,
  String? delta,
  String? deltaField,
  String? itemId,
}) =>
    <String, Object?>{
      'type': type,
      'event_id': 'pe-${sequence ?? 0}',
      if (sequence != null) 'sequence': sequence,
      if (delta != null) (deltaField ?? 'delta'): delta,
      if (itemId != null) 'item_id': itemId,
    };

/// THE CANONICAL ARC the suite drives, in order:
///
///   1. provider `session.created`            → `provider_call_ms`
///   2. authoritative `media_authorized`      → opens the barrier; the origin
///                                              of the gated first-playable
///                                              interval
///   3. provider speech start                 → `speech_ms`
///   4. provider first audio delta            → `first_audio_ms`
///   5. provider output buffer started        → `playback_ms` (first-playable)
///   6. provider transcript delta             → an AVC-04 `transcript_segment`
///                                              observation FRAME
///   7. AVC-12 snapshot                       → the recovery cursor
List<Object> happyPathScript() => <Object>[
      providerEvent('session.created'),
      avc04(sequence: 1, eventType: 'media_authorized'),
      providerEvent('input_audio_buffer.speech_started'),
      providerEvent('response.output_audio.delta', delta: 'AAAA'),
      providerEvent('output_audio_buffer.started'),
      providerEvent(
        'response.output_audio_transcript.delta',
        sequence: 2,
        delta: 'Hello',
        itemId: 'item-1',
      ),
      avc12(lastEventSequence: 2, stateRevision: 1),
    ];
