// Provider realtime event → AVC-04 port event mapping (§6.4.3).
//
// THE MAPPING RULE FALLS OUT OF THE REGISTRY, IT IS NOT A DESIGN CHOICE.
// `registries/events.registry.yaml` registers NINE AVC-04 event types. Eight are
// `class: authoritative` with producer `broker`, `control_api` or
// `authority_stub`. Exactly ONE is `class: observation` with
// `producer: provider` — `transcript_segment`.
//
// AVC-04's producer-authority `if/then` makes that binding normative:
//   authoritative ⇒ producer ∈ [broker, control_api, authority_stub, human]
//   observation   ⇒ producer ∈ [client, provider]
//
// So a provider-originated event can ONLY ever become a `transcript_segment`.
// The client cannot manufacture `media_authorized`, `revocation`,
// `lifecycle_transition`, a command result or a `workflow_result` out of
// something the provider said — those are authoritative facts owned by the
// broker and the control API, and they arrive on the sideband ALREADY FORMED as
// AVC-04 envelopes. The client grants no authority and executes no tool call.
//
// Every other provider event is therefore mapped to [ProviderEventEffect.marker]
// or [ProviderEventEffect.ignored] — it may move a LATENCY MARKER, but it never
// becomes a frame. That is the whole reason this adapter can be swapped in
// behind the existing port with zero reducer change: the reducer's input union
// never widens.
//
// PROVIDER VOCABULARY SOURCE. The `type` strings below are the GA Realtime API
// names read from `developers.openai.com` (API reference: realtime client-events
// and server-events; OpenAPI `info.version: 2.3.0`). The beta spellings
// (`response.text.delta`, `response.audio.delta`,
// `response.audio_transcript.delta`) are GONE and are deliberately NOT accepted
// here — accepting them would let a stale provider deployment look healthy.
//
// Purity: pure Dart. No wall-clock read, no entropy, no network.
library;

import 'avc_10_latency_sample.dart';

/// What the adapter does with one decoded provider event.
enum ProviderEventEffect {
  /// Becomes an AVC-04 `transcript_segment` observation frame.
  transcriptSegment,

  /// Moves a latency marker; never becomes a frame.
  marker,

  /// CLOSES a derived interval measured from an earlier marker; never becomes a
  /// frame.
  ///
  /// Distinct from [marker] because the observation is not itself one of the
  /// twelve — it is the END of an interval whose START is. Stamping a marker
  /// here instead would overwrite the interval's own origin and leave the
  /// interval uncomputed.
  intervalClose,

  /// Recognized, deliberately inert — neither a frame nor a marker.
  ignored,
}

/// One entry of the provider→port mapping table.
final class ProviderEventBinding {
  const ProviderEventBinding({
    required this.providerType,
    required this.effect,
    this.marker,
    this.closesInterval,
    this.measuredFrom,
    this.deltaField,
    this.note,
  });

  /// The exact provider `type` string.
  final String providerType;

  final ProviderEventEffect effect;

  /// The AVC-10 marker this event moves, when [effect] is
  /// [ProviderEventEffect.marker] — or the marker a transcript event ALSO
  /// moves.
  final LatencyMarker? marker;

  /// The derived interval this event closes, when [effect] is
  /// [ProviderEventEffect.intervalClose].
  final DerivedInterval? closesInterval;

  /// The marker [closesInterval] is measured FROM. The interval is recorded
  /// only if that marker has already been stamped — an interval with no origin
  /// is not evidence, and is omitted rather than guessed at.
  final LatencyMarker? measuredFrom;

  /// For a transcript-bearing event, the field carrying the text.
  ///
  /// The provider is not uniform here: incremental events carry `delta`, while
  /// the terminal ones carry `transcript` or `text`. Naming the field per event
  /// is why the adapter can stay byte-exact instead of guessing.
  final String? deltaField;

  /// Why this binding is what it is, where that is not obvious.
  final String? note;
}

/// The complete provider→port mapping table.
///
/// A provider `type` absent from this table is REFUSED
/// ([UnmappedProviderEvent]), never silently dropped: an unmapped event may be
/// one that changes turn state, and dropping it would let the client's view of
/// the turn drift from the provider's with nothing observably wrong.
const List<ProviderEventBinding> providerEventBindings = <ProviderEventBinding>[
  // ---------------------------------------------------------------------
  // Transcript-bearing → AVC-04 `transcript_segment` (observation/provider).
  // Retention class is `ephemeral_presentation`: a segment is presented, never
  // persisted by the client.
  // ---------------------------------------------------------------------
  ProviderEventBinding(
    providerType: 'response.output_audio_transcript.delta',
    effect: ProviderEventEffect.transcriptSegment,
    deltaField: 'delta',
    note: 'the model\'s spoken output, incrementally transcribed — the primary '
        'streaming transcript of a voice turn',
  ),
  ProviderEventBinding(
    providerType: 'response.output_audio_transcript.done',
    effect: ProviderEventEffect.transcriptSegment,
    deltaField: 'transcript',
    note: 'terminal segment of the spoken output transcript',
  ),
  ProviderEventBinding(
    providerType: 'response.output_text.delta',
    effect: ProviderEventEffect.transcriptSegment,
    deltaField: 'delta',
    note: 'text-modality output, incrementally',
  ),
  ProviderEventBinding(
    providerType: 'response.output_text.done',
    effect: ProviderEventEffect.transcriptSegment,
    deltaField: 'text',
    note: 'terminal text-modality segment',
  ),
  ProviderEventBinding(
    providerType: 'conversation.item.input_audio_transcription.delta',
    effect: ProviderEventEffect.transcriptSegment,
    deltaField: 'delta',
    note: 'the USER\'s speech, incrementally transcribed',
  ),
  ProviderEventBinding(
    providerType: 'conversation.item.input_audio_transcription.completed',
    effect: ProviderEventEffect.transcriptSegment,
    deltaField: 'transcript',
    note: 'terminal segment of the user\'s speech transcript; runs '
        'ASYNCHRONOUSLY with response creation, so it may arrive before or '
        'after the response events — the kernel sequence, not arrival, orders it',
  ),

  // ---------------------------------------------------------------------
  // Marker-moving → AVC-10 only. Never a frame.
  // ---------------------------------------------------------------------
  ProviderEventBinding(
    providerType: 'session.created',
    effect: ProviderEventEffect.marker,
    marker: LatencyMarker.providerCall,
    note: 'documented as THE FIRST server event — the provider session now '
        'exists, which is the instant the broker\'s onward call became '
        'observable to the client',
  ),
  ProviderEventBinding(
    providerType: 'input_audio_buffer.speech_started',
    effect: ProviderEventEffect.marker,
    marker: LatencyMarker.speech,
    note: 'server VAD detected the start of the user turn',
  ),
  ProviderEventBinding(
    providerType: 'response.output_audio.delta',
    effect: ProviderEventEffect.marker,
    marker: LatencyMarker.firstAudio,
    note: 'FIRST occurrence per response only — the recorder keeps first-write '
        'wins, so later deltas of the same turn do not move the marker',
  ),
  ProviderEventBinding(
    providerType: 'output_audio_buffer.started',
    effect: ProviderEventEffect.marker,
    marker: LatencyMarker.playback,
    note: 'WebRTC/SIP only: the server-managed output buffer began playing, '
        'which is first-playable. Over a plain WebSocket this event does not '
        'exist and the client owns playback, so the embedder supplies the '
        'marker instead',
  ),
  ProviderEventBinding(
    providerType: 'output_audio_buffer.cleared',
    effect: ProviderEventEffect.intervalClose,
    closesInterval: DerivedInterval.interruptionToSilence,
    measuredFrom: LatencyMarker.interruption,
    note: 'silence ACTUALLY REACHED after an interruption. This CLOSES '
        '`interruption_to_silence_ms`; it does NOT stamp `interruption_ms`, '
        'which is the instant the client ISSUED the interruption. Stamping it '
        'here would overwrite the interval\'s own origin with its end and '
        'leave the documented quantity uncomputed',
  ),

  // ---------------------------------------------------------------------
  // Recognized and inert. Listed EXPLICITLY so that "recognized but carries no
  // port meaning" is distinguishable from "unknown", which is refused.
  // ---------------------------------------------------------------------
  ProviderEventBinding(
    providerType: 'session.updated',
    effect: ProviderEventEffect.ignored,
    note: 'session configuration is server-owned; the client never branches on '
        'it (avatar-client-runtime "Server-owned model profiles")',
  ),
  ProviderEventBinding(
    providerType: 'conversation.created',
    effect: ProviderEventEffect.ignored,
  ),
  ProviderEventBinding(
    providerType: 'conversation.item.added',
    effect: ProviderEventEffect.ignored,
    note: 'GA turn boundary; the kernel takes its turn boundaries from the '
        'authoritative log, not from provider items',
  ),
  ProviderEventBinding(
    providerType: 'conversation.item.done',
    effect: ProviderEventEffect.ignored,
  ),
  ProviderEventBinding(
    providerType: 'conversation.item.created',
    effect: ProviderEventEffect.ignored,
    note: 'legacy sibling of conversation.item.added; the reference marks '
        'neither deprecated, so both are tolerated',
  ),
  ProviderEventBinding(
    providerType: 'conversation.item.truncated',
    effect: ProviderEventEffect.ignored,
  ),
  ProviderEventBinding(
    providerType: 'input_audio_buffer.speech_stopped',
    effect: ProviderEventEffect.ignored,
  ),
  ProviderEventBinding(
    providerType: 'input_audio_buffer.committed',
    effect: ProviderEventEffect.ignored,
  ),
  ProviderEventBinding(
    providerType: 'input_audio_buffer.cleared',
    effect: ProviderEventEffect.ignored,
  ),
  ProviderEventBinding(
    providerType: 'response.created',
    effect: ProviderEventEffect.ignored,
  ),
  ProviderEventBinding(
    providerType: 'response.output_item.added',
    effect: ProviderEventEffect.ignored,
  ),
  ProviderEventBinding(
    providerType: 'response.output_item.done',
    effect: ProviderEventEffect.ignored,
  ),
  ProviderEventBinding(
    providerType: 'response.content_part.added',
    effect: ProviderEventEffect.ignored,
  ),
  ProviderEventBinding(
    providerType: 'response.content_part.done',
    effect: ProviderEventEffect.ignored,
  ),
  ProviderEventBinding(
    providerType: 'response.output_audio.done',
    effect: ProviderEventEffect.ignored,
  ),
  ProviderEventBinding(
    providerType: 'response.done',
    effect: ProviderEventEffect.ignored,
    note: 'carries the turn\'s terminal status, INCLUDING cancellation as '
        '`status: cancelled` — there is no `response.cancelled` event, despite '
        'one guide page saying otherwise. The kernel learns of an interruption '
        'from the authoritative log, so this stays inert here',
  ),
  ProviderEventBinding(
    providerType: 'output_audio_buffer.stopped',
    effect: ProviderEventEffect.ignored,
  ),
  ProviderEventBinding(
    providerType: 'rate_limits.updated',
    effect: ProviderEventEffect.ignored,
  ),
];

/// The mapping table keyed by provider `type`.
final Map<String, ProviderEventBinding> providerEventBindingsByType =
    <String, ProviderEventBinding>{
  for (final ProviderEventBinding b in providerEventBindings) b.providerType: b,
};

/// The provider CLIENT events this adapter is permitted to send.
///
/// Interruption is ratified (OQ-2, `avatar-state-derivation-table.yaml` rule R4
/// `interruption_of_active_turn`) as binding to `response.cancel` /
/// `output_audio_buffer.clear`. The provider documents the ordering explicitly:
/// `output_audio_buffer.clear` "should be preceded by a `response.cancel`
/// client event", so [interruptionSequence] sends them in exactly that order.
abstract final class ProviderClientEvent {
  /// Cancel the in-progress response.
  static const String responseCancel = 'response.cancel';

  /// Cut off audio already buffered for playback (WebRTC/SIP).
  static const String outputAudioBufferClear = 'output_audio_buffer.clear';

  /// The ratified interruption pair, in the provider's documented order.
  static const List<String> interruptionSequence = <String>[
    responseCancel,
    outputAudioBufferClear,
  ];
}
