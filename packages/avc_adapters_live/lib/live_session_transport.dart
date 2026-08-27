// The LIVE realization of the `SessionTransport` port (§6.4.3).
//
// SC-011 / FR-035 is settled law: a live transport substituted behind the
// EXISTING `SessionTransport` port compiles and passes the offline suite with
// ZERO changes to the session-core reducer or the UI. Promoted canon, from
// `avatar-client-lab` "Fail-closed deferral of voice, media, and Hermes":
//
//   WHEN `qualify-avatar-live-voice` supplies a live transport behind the
//   existing `SessionTransport` port
//   THEN the session core reducer and the UI MUST require no change to
//   consume it
//
// This class is that transport. It implements the SAME one-method port the
// fixture transport implements — `Stream<InboundFrame> frames()` — and feeds
// the SAME `InboundFrame` union through the EXISTING `.fromEnvelope` seam. The
// reducer's input never widens, so nothing above the port moves.
//
// -------------------------------------------------------------------------
// WHAT IT AUTHENTICATES WITH
// -------------------------------------------------------------------------
// An AVC-02 GRANT OBJECT, never a key. The grant carries
// `control_channel.{wss_url, control_credential}` — a short-lived, broker-scoped
// control-channel credential. The provider server key is held by the broker
// end-to-end (AVC-09 `authorization_mode: broker_held_server_key`), so no
// standard provider API key and no ephemeral client secret ever reaches the
// client. This class has no field, parameter or code path that could hold one,
// and it REFUSES TO START at all under either non-conforming custody mode.
//
// -------------------------------------------------------------------------
// THE TWO FROZEN ORDERING RULES IT HONORS
// -------------------------------------------------------------------------
// `interface-lock.yaml` `frozen.ordering`:
//   1. "sideband verified before AVC-02 grant answer is released" — a
//      BROKER-side obligation. The client's share is that it treats grant
//      receipt as proof of sideband verification and stamps `sideband_ready_ms`
//      there, and that it refuses a grant whose control channel it cannot open.
//   2. "authoritative media_authorized before answer application /
//      provider-bound audio" — a CLIENT-side obligation, and this class owns
//      it. [mediaAuthorization] stays closed until the authoritative
//      `media_authorized` event is folded. Anything that would apply the SDP
//      answer or admit provider-bound audio before that is refused with
//      [MediaAuthorizationOrderViolation].
//
// -------------------------------------------------------------------------
// THE OUTBOUND ALLOWLIST
// -------------------------------------------------------------------------
// `avatar-client-runtime` is explicit and closed: the client provider data
// channel's COMPLETE outbound set is `response.cancel` and
// `output_audio_buffer.clear`, used only for explicit stop/cancel. It MUST NOT
// expose generic provider JSON send, session updates, conversation or user
// text, instructions, tool definitions, function outputs,
// `input_audio_buffer.clear`, `input_audio_buffer.commit`, `response.create`,
// item truncation, or any privilege-bearing provider event. [interrupt] is
// therefore the ONLY method on this class that sends a provider event, and it
// sends exactly those two, in the provider's documented order. There is no
// general-purpose send.
//
// -------------------------------------------------------------------------
// REVOCATION IS CLIENT-ENFORCED
// -------------------------------------------------------------------------
// `avatar-client-runtime`: on any revocation trigger the client disables
// governed commands and pending confirmations, stops capture and playback,
// closes the media leg and issues the provider revocation request WITHIN 5,000
// ms of the trigger, on the client's own monotonic clock — "this client-side
// stop IS the revocation guarantee". F0 proved why that had to be the rule: the
// provider surfaces no terminal signal inside the bound (all ten F0-D trials
// recorded none; the earliest authoritative "gone" was ~8.1 s). So this class
// never waits for provider confirmation to consider a revocation honored.
//
// Purity: pure Dart. `Stream`/`Future` are the transport's async surface. This
// file opens NO socket — the wire is the injected `SidebandConnector` seam — so
// the owned surface stays clean under gate (vii).
library;

import 'dart:convert';

import 'package:avc_contracts/envelopes/envelopes.dart'
    show SessionEvent, SessionGrant, SessionResult, StateSnapshot, EventClass;
import 'package:avc_contracts/registries/registries.dart' show EventType;
import 'package:avc_session/avc_session.dart'
    show Avc04EventFrame, Avc12SnapshotFrame, InboundFrame, SessionTransport;

import 'avc_09_adapter_descriptor.dart';
import 'avc_10_latency_sample.dart';
import 'latency_recorder.dart';
import 'live_transport_refusal.dart';
import 'provider_event_mapping.dart';
import 'sideband_seam.dart';

/// The interface-lock's `revocation_ceiling`: once a revocation is triggered,
/// the client-side stop must complete inside this bound.
const Duration revocationCeiling = Duration(milliseconds: 5000);

/// The media-authorization barrier.
///
/// Closed until the authoritative AVC-04 `media_authorized` event is folded;
/// re-closed permanently on revocation. The media plane (deferred) consults
/// this before applying the SDP answer or admitting provider-bound audio.
final class MediaAuthorization {
  MediaAuthorization();

  bool _authorized = false;
  bool _revoked = false;

  /// Whether answer application and provider-bound audio are permitted RIGHT
  /// NOW. False before authorization and false forever after revocation.
  bool get isOpen => _authorized && !_revoked;

  /// Whether a revocation has been observed.
  bool get isRevoked => _revoked;

  /// Assert the barrier is open, or refuse.
  ///
  /// The media plane calls this immediately before applying the answer or
  /// enabling provider-bound audio. It throws rather than returning false so
  /// that a caller which forgets to check still cannot proceed.
  void requireOpen(String action) {
    if (_revoked) {
      throw const AuthorizationRevoked(
        'media authorization was revoked; the leg is closed',
        withinBound: true,
      );
    }
    if (!_authorized) {
      throw MediaAuthorizationOrderViolation(
        '$action was attempted before the authoritative media_authorized '
        'event was folded — the interface lock freezes "authoritative '
        'media_authorized before answer application / provider-bound audio"',
      );
    }
  }

  void _open() => _authorized = true;

  void _revoke() => _revoked = true;
}

/// The live `SessionTransport`.
final class LiveSessionTransport implements SessionTransport {
  /// Build a live transport over [sessionResult] — an AVC-02 result, which the
  /// transport refuses unless it is a usable grant.
  ///
  /// [clock] and [recorder] default to a `Stopwatch`-backed monotonic clock and
  /// a recorder anchored on it; a test injects its own to drive markers to
  /// exact values instead of sleeping.
  factory LiveSessionTransport({
    required SessionResult sessionResult,
    required SidebandConnector connector,
    required VoiceAdapterDescriptor descriptor,
    required String clientInstanceId,
    MonotonicClock? clock,
    LatencyRecorder? recorder,
    String monotonicOrigin = 'media-leg-open',
  }) {
    final MonotonicClock resolvedClock = clock ?? StopwatchMonotonicClock();
    return LiveSessionTransport._(
      sessionResult,
      connector,
      descriptor,
      clientInstanceId,
      resolvedClock,
      recorder ??
          LatencyRecorder(
            clock: resolvedClock,
            monotonicOrigin: monotonicOrigin,
          ),
    );
  }

  LiveSessionTransport._(
    this._sessionResult,
    this._connector,
    this._descriptor,
    this.clientInstanceId,
    this._clock,
    this._recorder,
  );

  final SessionResult _sessionResult;
  final SidebandConnector _connector;
  final VoiceAdapterDescriptor _descriptor;
  final MonotonicClock _clock;
  final LatencyRecorder _recorder;

  /// This running client application / browser tab.
  final String clientInstanceId;

  /// The media-authorization barrier the media plane consults.
  final MediaAuthorization mediaAuthorization = MediaAuthorization();

  SidebandConnection? _connection;
  int? _lastSequence;
  num? _revocationTriggeredAtMs;
  num? _revocationCompletedAtMs;

  /// The AVC-10 recorder, exposed so an embedder can stamp the markers only it
  /// can observe (`media_connected_ms` from the media plane, `playback_ms` on a
  /// transport with no server-managed output buffer) and can build the sample.
  LatencyRecorder get latency => _recorder;

  /// How long the client-side revocation stop actually took, once triggered.
  Duration? get revocationElapsed {
    final num? start = _revocationTriggeredAtMs;
    final num? end = _revocationCompletedAtMs;
    if (start == null || end == null) {
      return null;
    }
    return Duration(microseconds: ((end - start) * 1000).round());
  }

  /// Whether the client-side revocation stop completed inside the 5,000 ms
  /// ceiling. Null until a revocation has been triggered.
  bool? get revocationWithinBound {
    final Duration? elapsed = revocationElapsed;
    return elapsed == null ? null : elapsed <= revocationCeiling;
  }

  // -----------------------------------------------------------------------
  // The port.
  // -----------------------------------------------------------------------

  @override
  Stream<InboundFrame> frames() async* {
    final SessionGrant grant = _requireUsableGrant();

    // Anchor the monotonic origin at the AVC-01 hand-off. `broker_request_ms`
    // is 0 by construction and every other marker is a positive offset.
    _recorder.anchor();

    final SidebandConnection connection = await _openSideband(grant);
    _connection = connection;

    // The AVC-02 grant is released only AFTER the broker has verified the
    // sideband (frozen ordering rule 1), so having a grant in hand and an open
    // control channel is the client-side stamp for sideband readiness.
    _recorder.stamp(LatencyMarker.sidebandReady);

    // Establish the lease before any media: the broker emits authoritative
    // `media_authorized` only after validating this acknowledgement against
    // transport identity and the verified sideband.
    _sendLeaseAck(grant, connection);

    try {
      await for (final SidebandMessage raw in connection.messages) {
        final InboundFrame? frame = _decode(raw, grant);
        if (frame != null) {
          yield frame;
        }
        if (mediaAuthorization.isRevoked) {
          // The revocation frame has been folded and the client-side stop has
          // run. The leg is closed; nothing after it is admissible.
          break;
        }
      }
    } finally {
      await _closeQuietly();
    }
  }

  // -----------------------------------------------------------------------
  // Setup.
  // -----------------------------------------------------------------------

  /// Refuse anything that is not a usable grant under a conforming custody
  /// mode, BEFORE a socket is opened.
  SessionGrant _requireUsableGrant() {
    if (!_descriptor.ringCustodyConforming) {
      throw NonConformingCustody(
        'the adapter declares authorization_mode '
        '"${_descriptor.authorizationMode.wire}", but the internal-live ring '
        'REQUIRES broker_held_server_key — a mode that would put provider '
        'credential material in the client is refused before connect',
      );
    }
    final SessionResult result = _sessionResult;
    if (result is! SessionGrant) {
      throw const GrantUnusable(
        'the AVC-02 result is a denial or terminal, which is structurally '
        'incapable of carrying a control channel — the governed outcome is the '
        'result\'s own fallback (text / human handoff), never a live attempt',
      );
    }
    if (result.leaseExpiresAtMs <= 0) {
      throw GrantUnusable(
        'the grant\'s lease window is ${result.leaseExpiresAtMs} ms — an '
        'already-expired lease authorizes nothing',
      );
    }
    return result;
  }

  Future<SidebandConnection> _openSideband(SessionGrant grant) async {
    try {
      return await _connector.connect(
        wssUrl: grant.controlChannel.wssUrl,
        controlCredential: grant.controlChannel.controlCredential,
      );
    } on LiveTransportRefusal {
      rethrow;
    } catch (error) {
      // Deliberately does NOT interpolate the error: a connector failure can
      // carry URL or credential detail, and a refusal is a diagnosis, not a
      // transcript.
      throw SidebandUnavailable(
        'the sideband could not be opened (${error.runtimeType}); without a '
        'verified control channel there is no governed channel to hear a '
        'revocation on, so the client must not proceed to media',
      );
    }
  }

  /// Send `lease_ack` — the grant, logical session, epoch, media leg, client
  /// instance and last-applied event sequence.
  void _sendLeaseAck(SessionGrant grant, SidebandConnection connection) {
    connection.send(jsonEncode(<String, Object?>{
      'type': 'lease_ack',
      'grant_id': grant.grantId,
      'logical_session_id': grant.logicalSessionId,
      'session_epoch': grant.sessionEpoch,
      'media_leg': grant.mediaLeg.toJson(),
      'client_instance_id': clientInstanceId,
      'last_applied_sequence': _lastSequence ?? 0,
    }));
  }

  // -----------------------------------------------------------------------
  // Decode — the fail-closed core.
  // -----------------------------------------------------------------------

  /// Decode one sideband message into a frame, or null when the message moves
  /// only a marker.
  InboundFrame? _decode(SidebandMessage raw, SessionGrant grant) {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      throw const UndecodableMessage(
        'a sideband message was not valid JSON; the transport does not guess '
        'at malformed wire content',
      );
    }
    if (decoded is! Map<String, Object?>) {
      throw const UndecodableMessage(
        'a sideband message decoded to something other than a JSON object',
      );
    }

    // An AVC-12 snapshot is discriminated by its own required fields; it
    // carries no `event_type` and no provider `type`.
    if (decoded.containsKey('state_revision') &&
        decoded.containsKey('last_event_sequence')) {
      return _decodeAvc12(decoded);
    }

    // An AVC-04 authoritative/observation envelope from the broker or control
    // API, already formed. The client never manufactures one.
    if (decoded.containsKey('event_type')) {
      return _decodeAvc04(decoded);
    }

    // A provider realtime event, relayed onto the ordered log.
    if (decoded.containsKey('type')) {
      return _decodeProviderEvent(decoded, grant);
    }

    throw const UndecodableMessage(
      'a sideband message carried neither an AVC envelope discriminator nor a '
      'provider event `type`',
    );
  }

  /// Decode an AVC-12 snapshot — the recovery / barrier frame.
  ///
  /// Two obligations beyond parsing:
  ///
  ///   * PARSE FAILURES BECOME A TYPED REFUSAL. A malformed snapshot would
  ///     otherwise surface as a bare `FormatException` / `ArgumentError`,
  ///     escaping the fail-closed taxonomy a caller switches on to tell a
  ///     governed refusal from a retryable transport fault.
  ///
  ///   * THE BARRIER ADVANCES THE ORDERING CURSOR. The snapshot's
  ///     `last_event_sequence` is the recovery cursor: everything at or below
  ///     it is already applied. Without folding it into [_lastSequence], the
  ///     transport would keep enforcing monotonicity against a STALE cursor and
  ///     happily pass an event that regresses behind the barrier — e.g. after a
  ///     snapshot at 5, an event at 3 would pass because the last event seen
  ///     was 1. The cursor only ever moves FORWARD, so a snapshot that lags the
  ///     events already folded cannot rewind it.
  InboundFrame _decodeAvc12(Map<String, Object?> json) {
    final StateSnapshot snapshot;
    try {
      snapshot = StateSnapshot.fromJson(json);
    } on FormatException catch (error) {
      throw UndecodableMessage(
        'an AVC-12 snapshot failed to parse: ${error.message}',
      );
    } on ArgumentError {
      throw const UndecodableMessage(
        'an AVC-12 snapshot carried a value outside a closed vocabulary',
      );
    }

    final int? last = _lastSequence;
    if (last == null || snapshot.lastEventSequence > last) {
      _lastSequence = snapshot.lastEventSequence;
    }

    return Avc12SnapshotFrame.fromEnvelope(snapshot);
  }

  InboundFrame _decodeAvc04(Map<String, Object?> json) {
    final SessionEvent event;
    try {
      event = SessionEvent.fromJson(json);
    } on FormatException catch (error) {
      throw UndecodableMessage(
        'an AVC-04 envelope failed to parse: ${error.message}',
      );
    } on ArgumentError {
      // `EventType.fromWire` throws on a wire value outside the closed
      // nine-member registry.
      throw UndecodableMessage(
        'an AVC-04 envelope carried an event_type outside the closed registry',
      );
    }

    _requireMonotonic(event.sequence);

    switch (event.eventType) {
      case EventType.mediaAuthorized:
        _requireAuthoritative(event);
        mediaAuthorization._open();
        _recorder.markMediaAuthorized();
      case EventType.revocation:
        _requireAuthoritative(event);
        _runClientEnforcedRevocation();
      case EventType.workflowResult:
        _recorder.stamp(LatencyMarker.toolOutcome);
      case EventType.commandAccepted:
      case EventType.commandRejected:
      case EventType.commandConflict:
      case EventType.snapshotDelivered:
      case EventType.transcriptSegment:
      case EventType.lifecycleTransition:
        break;
    }

    return Avc04EventFrame.fromEnvelope(event);
  }

  /// An authoritative event must declare an authoritative class. A `revocation`
  /// or `media_authorized` arriving as an observation is refused — those are
  /// the two events that move the media barrier, and accepting a downgraded one
  /// would let an observation open the gate.
  void _requireAuthoritative(SessionEvent event) {
    if (event.eventClass != EventClass.authoritative) {
      throw UndecodableMessage(
        '${event.eventType.wire} arrived as an observation; it is registered '
        'authoritative and only an authoritative event may move the media '
        'authorization barrier',
      );
    }
  }

  /// The kernel folds a SINGLE ordered log keyed by monotonic sequence, so the
  /// ordering is re-checked here rather than trusted from arrival order.
  void _requireMonotonic(int sequence) {
    final int? last = _lastSequence;
    if (last != null && sequence <= last) {
      throw SequenceViolation(
        'sequence $sequence did not advance past $last — a repeated or '
        'regressing sequence would corrupt the reducer\'s fold',
      );
    }
    _lastSequence = sequence;
  }

  /// Map a provider realtime event.
  ///
  /// Returns a `transcript_segment` observation frame, or null when the event
  /// only moves a marker or is recognized-and-inert. An unrecognized `type` is
  /// REFUSED — see [UnmappedProviderEvent] for why it is not skipped.
  InboundFrame? _decodeProviderEvent(
    Map<String, Object?> json,
    SessionGrant grant,
  ) {
    final Object? type = json['type'];
    if (type is! String || type.isEmpty) {
      throw const UndecodableMessage(
        'a provider event carried no `type`',
      );
    }

    final ProviderEventBinding? binding = providerEventBindingsByType[type];
    if (binding == null) {
      throw UnmappedProviderEvent(
        'provider event `$type` is outside the mapped vocabulary; an unmapped '
        'event may change turn state, so it is refused rather than dropped',
        type,
      );
    }

    switch (binding.effect) {
      case ProviderEventEffect.marker:
        _recorder.stamp(binding.marker!);
        return null;

      case ProviderEventEffect.intervalClose:
        // Record the interval only when its origin marker was actually
        // stamped. Silence reached with no interruption ever issued is not a
        // zero-length interruption — it is not an interruption at all, and an
        // interval with no origin is omitted rather than guessed at.
        final num? origin = _recorder.markers[binding.measuredFrom];
        if (origin != null) {
          _recorder.recordInterval(
            binding.closesInterval!,
            _recorder.elapsedSinceOrigin() - origin,
          );
        }
        return null;

      case ProviderEventEffect.ignored:
        return null;

      case ProviderEventEffect.transcriptSegment:
        // A transcript segment is an OBSERVATION with producer `provider`. It
        // rides the ordered log, so it carries a broker-stamped sequence like
        // every other message; the client does not invent one.
        final Object? sequence = json['sequence'];
        if (sequence is! int) {
          throw const SequenceViolation(
            'a provider transcript event carried no kernel `sequence` — it '
            'rides the single ordered log and the client does not invent an '
            'ordering of its own',
          );
        }
        _requireMonotonic(sequence);

        // The text field is REQUIRED, and its absence is refused rather than
        // coerced to ''. Coercing would accept wire-shape drift silently: a
        // provider or broker regression that stopped carrying the delta would
        // surface as a stream of empty transcript segments — a fault that
        // looks like a quiet conversation instead of like a fault. That is the
        // exact failure mode the refused-not-dropped rule exists to prevent.
        //
        // An EMPTY string is legal and is NOT refused: providers do emit
        // zero-length deltas, and the observation "the provider sent nothing
        // this tick" is different from "the field was missing".
        final String? field = binding.deltaField;
        final Object? text = field == null ? null : json[field];
        if (text is! String) {
          throw UndecodableMessage(
            'provider event `$type` carried no string `$field` — a '
            'transcript-bearing event without its text field is wire drift, '
            'and coercing it to an empty segment would hide the regression '
            'behind a silent conversation',
          );
        }
        return Avc04EventFrame(
          sequence: sequence,
          eventType: EventType.transcriptSegment.wire,
          eventClass: EventClass.observation.wire,
          producer: 'provider',
          payload: <String, Object?>{
            'segment': text,
            'provider_event_type': type,
            if (json['item_id'] is String) 'item_id': json['item_id'],
          },
        );
    }
  }

  // -----------------------------------------------------------------------
  // Interruption — the entire permitted outbound provider surface.
  // -----------------------------------------------------------------------

  /// Interrupt the active turn.
  ///
  /// Sends EXACTLY the two allowlisted provider client events, in the
  /// provider's documented order (`output_audio_buffer.clear` "should be
  /// preceded by a `response.cancel` client event"). This is the complete
  /// outbound provider surface of this client — there is deliberately no
  /// general send.
  ///
  /// Ordinary VAD interruption stays provider-managed; this is the explicit
  /// stop/cancel path only.
  void interrupt() {
    final SidebandConnection? connection = _connection;
    if (connection == null) {
      throw const SidebandUnavailable(
        'cannot interrupt without an open sideband',
      );
    }
    _recorder.stamp(LatencyMarker.interruption);
    for (final String type in ProviderClientEvent.interruptionSequence) {
      connection.send(jsonEncode(<String, Object?>{'type': type}));
    }
  }

  // -----------------------------------------------------------------------
  // Revocation.
  // -----------------------------------------------------------------------

  /// Run the client-enforced revocation stop.
  ///
  /// The client-side stop IS the revocation guarantee: it disables governed
  /// commands and pending confirmations, stops capture and playback, closes the
  /// media leg and issues the provider revocation request — all inside the
  /// 5,000 ms ceiling, on the client's own monotonic clock. Provider-side
  /// confirmation may settle later and is never the sole evidence that
  /// revocation occurred.
  void _runClientEnforcedRevocation() {
    _revocationTriggeredAtMs = _clock.elapsedMs();

    // Close the barrier FIRST. Everything downstream — answer application,
    // provider-bound audio, governed commands — consults it, so closing it is
    // what actually stops the leg.
    mediaAuthorization._revoke();

    // Issue the provider revocation request over the allowlisted surface. The
    // same two events that cut off an active turn are what stop provider audio
    // here; nothing else is permitted outbound.
    final SidebandConnection? connection = _connection;
    if (connection != null) {
      for (final String type in ProviderClientEvent.interruptionSequence) {
        connection.send(jsonEncode(<String, Object?>{'type': type}));
      }
    }

    _recorder.stamp(LatencyMarker.teardown);
    _revocationCompletedAtMs = _clock.elapsedMs();

    // Record the stop as `teardown_to_terminal_ms`, which is the interval that
    // pairs with the `teardown_ms` marker just stamped. NOT
    // `interruption_to_silence_ms`: that one anchors on `interruption_ms`,
    // which a revocation does not stamp, so recording it here would publish an
    // interval no reader could tie back to a marker.
    //
    // This interval is RECORDED, never gated — and that is the right tier for
    // it. The five-second revocation bound stays a pass-or-fail requirement
    // rather than a budgeted percentile, and it is carried by
    // [revocationWithinBound], not by this number.
    final Duration? elapsed = revocationElapsed;
    if (elapsed != null) {
      _recorder.recordInterval(
        DerivedInterval.teardownToTerminal,
        elapsed.inMicroseconds / 1000.0,
      );
    }
  }

  /// Note that recovery (reconnect / resume) is being initiated.
  void markRecoveryStarted() => _recorder.stamp(LatencyMarker.recovery);

  /// Note that a session command has been submitted.
  void markCommandSubmitted() => _recorder.stamp(LatencyMarker.command);

  Future<void> _closeQuietly() async {
    final SidebandConnection? connection = _connection;
    _connection = null;
    if (connection == null) {
      return;
    }
    // Let queued outbound frames drain before the close frame goes out. The
    // revocation path issues the provider revocation request and then ends the
    // stream immediately; closing in the same turn of the event loop can drop
    // that request on the floor, and "issue the provider revocation request"
    // is part of what the 5,000 ms bound actually requires — an unsent request
    // is not a slow request, it is a missing one.
    await Future<void>.delayed(Duration.zero);
    try {
      await connection.close();
    } catch (_) {
      // A teardown failure must not mask the reason the stream ended. F0
      // proved the provider surfaces no clean close inside the bound anyway
      // (an abnormal 1006 at ~2.2 s, indistinguishable from a network blip),
      // so a close that throws tells us nothing actionable.
    }
  }
}
