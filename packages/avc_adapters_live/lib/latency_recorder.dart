// AVC-10 marker capture (§6.4.3).
//
// WHAT THIS IS. The twelve AVC-10 markers are normatively frozen NAMES; the
// contract specifies nowhere WHEN each is stamped. This recorder defines those
// capture points for the governed adapter, and the table in
// [LatencyRecorder]'s doc comment is the record of that decision.
//
// FIRST-WRITE WINS. Every marker is stamped AT MOST ONCE per sample. A turn
// emits many `response.output_audio.delta` events but only the first is
// `first_audio_ms`; re-stamping would silently turn a first-audio marker into a
// last-audio marker and make one run's timings incomparable with another's.
//
// NO PERCENTILES, EVER. This class computes marker offsets and the plain
// marker-difference intervals. It does NOT compute p50/p95/p99, does not
// aggregate across samples, and does not compare anything to a budget. A sample
// is ONE OBSERVATION; the relative-regression SLO is evaluated by a READER over
// a set of samples. That division is the whole point of AVC-10's design, and
// AVC-09's `not` clause refuses the budget fields structurally so a client
// cannot smuggle a gate into the evidence it produces.
//
// THE ONE MARKER THAT IS NOT A MARKER. `first_playable_after_authorized_ms` is
// one of the two GATED intervals, and it is NOT derivable from the twelve
// markers: its origin is the authoritative AVC-04 `media_authorized` instant,
// which is not among them, and `markers` is `additionalProperties: false` so no
// thirteenth may be added. The recorder therefore tracks that instant
// SEPARATELY, in [_authorizedAtMs], and emits the interval from it. The instant
// itself is never published as a marker — that would violate the closed set.
// This is a real seam in the vendored contract, recorded here and in the PR
// rather than papered over.
//
// Purity: pure Dart over an injected [MonotonicClock]. No wall-clock read
// (`Stopwatch` is elapsed time, not a clock), no entropy, no network.
library;

import 'avc_10_latency_sample.dart';
import 'sideband_seam.dart';

/// Captures AVC-10 markers for ONE media leg and emits conformant samples.
///
/// CAPTURE POINTS — the decision this class records:
///
/// | Marker                | Stamped when                                              |
/// |-----------------------|-----------------------------------------------------------|
/// | `broker_request_ms`   | the AVC-01 request is handed to the broker (the origin)    |
/// | `provider_call_ms`    | provider `session.created` observed — the broker's onward  |
/// |                       | call became observable to the client                       |
/// | `sideband_ready_ms`   | the sideband is connected AND verified. The AVC-02 grant is |
/// |                       | released only after sideband verification, so grant receipt |
/// |                       | is a sound client-side stamp for it                        |
/// | `media_connected_ms`  | the direct media leg reports connected (supplied by the     |
/// |                       | media plane, which is deferred — hook, not observation)     |
/// | `speech_ms`           | provider `input_audio_buffer.speech_started`               |
/// | `first_audio_ms`      | the FIRST provider `response.output_audio.delta`           |
/// | `playback_ms`         | provider `output_audio_buffer.started` (WebRTC/SIP), or the |
/// |                       | embedder's playback hook on transports without it          |
/// | `interruption_ms`     | the client issues the ratified interruption pair           |
/// | `command_ms`          | an AVC-11 command is submitted                             |
/// | `tool_outcome_ms`     | an authoritative `workflow_result` event is folded         |
/// | `recovery_ms`         | reconnect/resume is initiated                              |
/// | `teardown_ms`         | teardown is initiated                                      |
final class LatencyRecorder {
  LatencyRecorder({
    required this.clock,
    required this.monotonicOrigin,
  });

  /// The monotonic time source every marker is an offset on.
  final MonotonicClock clock;

  /// Opaque label for the epoch the markers are offsets from.
  final String monotonicOrigin;

  final Map<LatencyMarker, num> _markers = <LatencyMarker, num>{};
  final Map<DerivedInterval, num> _extraIntervals = <DerivedInterval, num>{};

  /// The authoritative `media_authorized` instant. Tracked separately because
  /// it is NOT one of the twelve markers and must never be emitted as one.
  num? _authorizedAtMs;

  /// The origin offset. Markers are offsets from the moment the recorder was
  /// anchored, not from process start, so a sample is readable on its own.
  num? _originMs;

  /// The markers captured so far, unmodifiable.
  Map<LatencyMarker, num> get markers => Map<LatencyMarker, num>.unmodifiable(_markers);

  /// Whether [marker] has already been stamped.
  bool has(LatencyMarker marker) => _markers.containsKey(marker);

  /// Milliseconds since the anchored origin, on the same scale as the markers.
  ///
  /// This is what an interval-closing observation is measured at when the
  /// observation is NOT itself one of the twelve markers — it lets the end of
  /// an interval be read without minting a thirteenth marker for it.
  num elapsedSinceOrigin() {
    final num origin = _originMs ??= clock.elapsedMs();
    final num offset = clock.elapsedMs() - origin;
    return offset < 0 ? 0 : offset;
  }

  /// Anchor the monotonic origin. Called once, at the instant
  /// `broker_request_ms` is stamped — so `broker_request_ms` is always 0 and
  /// every other marker is a positive offset from it, satisfying the schema's
  /// `minimum: 0` by construction rather than by luck.
  void anchor() {
    _originMs ??= clock.elapsedMs();
    stamp(LatencyMarker.brokerRequest);
  }

  /// Stamp [marker] at now, unless it is already stamped (first-write wins).
  ///
  /// Returns the offset actually recorded, or the pre-existing one.
  num stamp(LatencyMarker marker) {
    final num origin = _originMs ??= clock.elapsedMs();
    final num existing = _markers[marker] ?? -1;
    if (existing >= 0) {
      return existing;
    }
    final num offset = clock.elapsedMs() - origin;
    // Guard the schema's `minimum: 0` even against a clock that reports a
    // fractional regression: a marker is never negative.
    final num safe = offset < 0 ? 0 : offset;
    _markers[marker] = safe;
    return safe;
  }

  /// Record the authoritative `media_authorized` instant.
  ///
  /// NOT a marker — the twelve are a closed set. It is the origin of the gated
  /// `first_playable_after_authorized_ms` interval and nothing else.
  void markMediaAuthorized() {
    final num origin = _originMs ??= clock.elapsedMs();
    _authorizedAtMs ??= clock.elapsedMs() - origin;
  }

  /// Whether media authorization has been observed.
  bool get mediaAuthorized => _authorizedAtMs != null;

  /// Record an interval whose endpoints are not both markers.
  ///
  /// Used for the two the schema names but no marker pair yields —
  /// `interruption_to_silence_ms` and `recovery_to_resume_ms` — and for
  /// `teardown_to_terminal_ms`, whose end is the terminal frame.
  void recordInterval(DerivedInterval interval, num valueMs) {
    _extraIntervals[interval] = valueMs < 0 ? 0 : valueMs;
  }

  /// Compute the derived intervals from the captured markers.
  ///
  /// Six of the eight are a plain difference of two markers and are recomputed
  /// here exactly as a READER would recompute them — which is the point of
  /// publishing the raw markers beside them. The two that are not derivable
  /// come from [_authorizedAtMs] and [recordInterval].
  Map<DerivedInterval, num> deriveIntervals() {
    final Map<DerivedInterval, num> out = <DerivedInterval, num>{};

    for (final DerivedInterval interval in DerivedInterval.values) {
      final (LatencyMarker, LatencyMarker)? pair = interval.markerDifference;
      if (pair == null) {
        continue;
      }
      final num? end = _markers[pair.$1];
      final num? start = _markers[pair.$2];
      if (end == null || start == null) {
        continue;
      }
      final num value = end - start;
      out[interval] = value < 0 ? 0 : value;
    }

    // The gated interval the markers cannot yield: playback minus the
    // authoritative media_authorized instant.
    final num? authorized = _authorizedAtMs;
    final num? playback = _markers[LatencyMarker.playback];
    if (authorized != null && playback != null) {
      final num value = playback - authorized;
      out[DerivedInterval.firstPlayableAfterAuthorized] = value < 0 ? 0 : value;
    }

    out.addAll(_extraIntervals);
    return out;
  }

  /// Build one AVC-10 sample.
  ///
  /// Throws [StateError] if no marker has been captured — the schema requires
  /// `broker_request_ms` and at least one derived interval, so an empty
  /// recorder has nothing conformant to say and fails closed rather than
  /// emitting a shape the vendored schema would reject.
  VoiceLatencySample buildSample({
    required String sampleId,
    required String logicalSessionId,
    required int sessionEpoch,
    required String mediaLegId,
    required String adapterId,
    required String adapterVersion,
    required String profileId,
    required LatencyPlatform platform,
    required NetworkClass networkClass,
    required String region,
    required ReferenceClassification referenceClassification,
    required String fixtureRef,
    String? turnId,
  }) {
    if (!has(LatencyMarker.brokerRequest)) {
      throw StateError(
        'LatencyRecorder: cannot build an AVC-10 sample without '
        'broker_request_ms — it is the one required marker and it anchors the '
        'setup path. Call anchor() when the AVC-01 request is sent.',
      );
    }
    final Map<DerivedInterval, num> intervals = deriveIntervals();
    if (intervals.isEmpty) {
      throw StateError(
        'LatencyRecorder: cannot build an AVC-10 sample with no derived '
        'interval — the schema requires derived_intervals to carry at least '
        'one (minProperties: 1).',
      );
    }

    final ClockDescription described = clock.describe();
    return VoiceLatencySample(
      sampleId: sampleId,
      logicalSessionId: logicalSessionId,
      sessionEpoch: sessionEpoch,
      mediaLegId: mediaLegId,
      adapterId: adapterId,
      adapterVersion: adapterVersion,
      profileId: profileId,
      platform: platform,
      networkClass: networkClass,
      region: region,
      clock: LatencyClock(
        source: ClockSource.fromWire(described.source),
        quality: ClockQuality.fromWire(described.quality),
        resolutionMs: described.resolutionMs,
      ),
      monotonicOrigin: monotonicOrigin,
      markers: markers,
      derivedIntervals: intervals,
      referenceClassification: referenceClassification,
      fixtureRef: fixtureRef,
      turnId: turnId,
    );
  }
}
