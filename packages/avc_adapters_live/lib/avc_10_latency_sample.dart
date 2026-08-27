// AVC-10 avatar voice latency sample — the Dart binding (§6.4.3).
//
// The vendored `avc-10-voice-latency-sample.schema.yaml` had NO Dart binding
// before this change (AVC-09 and AVC-10 joined the kernel set only at
// contract-v1.46). This file is that binding, written to the pinned schema.
//
// THE SHAPE IS THE SCHEMA'S, NOT AN INTERPRETATION OF IT:
//   * `markers` is a CLOSED set of exactly TWELVE raw monotonic offsets
//     (`additionalProperties: false`), of which only `broker_request_ms` is
//     required — it anchors the setup path, and a teardown-only or
//     recovery-only sample legitimately carries few of the rest;
//   * `derived_intervals` is a CLOSED set of EIGHT intervals
//     (`additionalProperties: false`, `minProperties: 1`), of which the FIRST
//     TWO — `first_playable_after_authorized_ms` and
//     `sideband_ready_after_request_ms` — are the gated ones;
//   * a sample is ONE OBSERVATION. NO PERCENTILE IS EVER COMPUTED HERE. The
//     relative-regression SLO is evaluated by a READER over a set of samples
//     (fixtures/index.yaml `latency_comparison_cases`), never by the client.
//     There is deliberately no p50/p95/p99 field, no aggregate, and no budget
//     on this type — `latency_budget_ms` / `latency_ceiling_ms` are
//     structurally forbidden by the schema's `not`, and the percentile-named
//     budget keys are forbidden on AVC-09.
//
// A sample carries NO raw content and NO secret: no transcript, no captions,
// no media, no SDP, no credential (spec FR-018). This binding cannot express
// one — every field below is a timing, an identifier, or a closed enum.
//
// Purity: pure Dart value types. No wall-clock read, no entropy, no network.
library;

/// The gated delivery cells. Windows desktop and web canvas are the GATED
/// platforms; `linuxCi` is reference-generation only and is NEVER a gated
/// delivery platform, however clean its numbers
/// (`slo-linux-ci-is-not-a-gated-cell`).
enum LatencyPlatform {
  windowsDesktop('windows_desktop'),
  webCanvas('web_canvas'),
  linuxCi('linux_ci');

  const LatencyPlatform(this.wire);

  /// The exact wire spelling in the AVC-10 `platform` enum.
  final String wire;

  /// Parse fail-closed: an unknown wire value throws rather than degrading.
  static LatencyPlatform fromWire(String wire) => values.firstWhere(
        (LatencyPlatform v) => v.wire == wire,
        orElse: () => throw ArgumentError.value(
          wire,
          'wire',
          'not an AVC-10 platform (windows_desktop | web_canvas | linux_ci)',
        ),
      );
}

/// Only `nominal` produces gated evidence. Degraded and jittered runs MAY be
/// recorded but never substitute for a nominal-network gated cell.
enum NetworkClass {
  nominal('nominal'),
  degraded('degraded'),
  jittered('jittered');

  const NetworkClass(this.wire);

  final String wire;

  static NetworkClass fromWire(String wire) => values.firstWhere(
        (NetworkClass v) => v.wire == wire,
        orElse: () => throw ArgumentError.value(
          wire,
          'wire',
          'not an AVC-10 network_class (nominal | degraded | jittered)',
        ),
      );
}

/// Whether this sample measures the DIRECT client-to-provider reference or the
/// GOVERNED broker-mediated adapter. The relative-regression SLO compares a
/// `governed_adapter` set against a `direct_provider_reference` set taken in
/// the SAME cell — a comparison across cells is refused as evidence, not
/// evaluated.
enum ReferenceClassification {
  directProviderReference('direct_provider_reference'),
  governedAdapter('governed_adapter');

  const ReferenceClassification(this.wire);

  final String wire;

  static ReferenceClassification fromWire(String wire) => values.firstWhere(
        (ReferenceClassification v) => v.wire == wire,
        orElse: () => throw ArgumentError.value(
          wire,
          'wire',
          'not an AVC-10 reference_classification '
              '(direct_provider_reference | governed_adapter)',
        ),
      );
}

/// The clock a sample's markers were taken on.
enum ClockSource {
  monotonic('monotonic'),
  monotonicRaw('monotonic_raw'),
  performanceNow('performance_now'),
  systemWall('system_wall');

  const ClockSource(this.wire);

  final String wire;

  static ClockSource fromWire(String wire) => values.firstWhere(
        (ClockSource v) => v.wire == wire,
        orElse: () => throw ArgumentError.value(
          wire,
          'wire',
          'not an AVC-10 clock source',
        ),
      );
}

/// Clock quality. An `unsynchronized` or `systemWall` sample is recorded but
/// cannot carry a gated percentile, because a wall clock that steps mid-session
/// makes an interval unreadable.
enum ClockQuality {
  trusted('trusted'),
  adjusted('adjusted'),
  unsynchronized('unsynchronized');

  const ClockQuality(this.wire);

  final String wire;

  static ClockQuality fromWire(String wire) => values.firstWhere(
        (ClockQuality v) => v.wire == wire,
        orElse: () => throw ArgumentError.value(
          wire,
          'wire',
          'not an AVC-10 clock quality',
        ),
      );
}

/// The AVC-10 `clock` block — source and quality, plus an optional resolution.
final class LatencyClock {
  const LatencyClock({
    required this.source,
    required this.quality,
    this.resolutionMs,
  });

  final ClockSource source;
  final ClockQuality quality;
  final num? resolutionMs;

  /// Whether a sample on this clock may carry a GATED percentile. A wall clock
  /// that steps mid-session makes an interval unreadable, so `system_wall` and
  /// `unsynchronized` samples are recorded but never gate.
  bool get gatable =>
      source != ClockSource.systemWall &&
      quality != ClockQuality.unsynchronized;

  Map<String, Object?> toJson() => <String, Object?>{
        'source': source.wire,
        'quality': quality.wire,
        if (resolutionMs != null) 'resolution_ms': resolutionMs,
      };
}

/// The TWELVE raw monotonic markers AVC-10 names, in schema order. Each is an
/// offset in milliseconds from the sample's `monotonic_origin`.
///
/// The set is CLOSED (`additionalProperties: false`): an unrecognized marker
/// would make one run's timings incomparable with another's, which is exactly
/// what fixture `avc10-unknown-marker` refuses. [toJson] therefore emits ONLY
/// these keys and omits every unset one.
enum LatencyMarker {
  /// Anchors the setup path — the ONLY required marker. Captured when the
  /// AVC-01 session request leaves the client for the broker.
  brokerRequest('broker_request_ms'),

  /// The broker's onward call to the provider becomes observable to the client.
  providerCall('provider_call_ms'),

  /// The sideband (the AVC-02 grant's WSS control channel) is verified ready.
  sidebandReady('sideband_ready_ms'),

  /// The direct client-to-provider media leg reports connected.
  mediaConnected('media_connected_ms'),

  /// The user's speech turn is detected as started.
  speech('speech_ms'),

  /// The first provider audio frame of the response arrives.
  firstAudio('first_audio_ms'),

  /// Playback of that first audio actually begins (first-playable).
  playback('playback_ms'),

  /// An interruption of the active turn is issued.
  interruption('interruption_ms'),

  /// A session command is submitted.
  command('command_ms'),

  /// The tool/workflow outcome for that command is observed.
  toolOutcome('tool_outcome_ms'),

  /// Recovery (reconnect / resume) is initiated.
  recovery('recovery_ms'),

  /// Teardown of the session is initiated.
  teardown('teardown_ms');

  const LatencyMarker(this.wire);

  /// The exact key inside the AVC-10 `markers` object.
  final String wire;
}

/// The EIGHT derived intervals AVC-10 names, in schema order.
///
/// The FIRST TWO are the GATED intervals the relative-regression SLO is
/// evaluated on; the rest are recorded tail evidence and never gate the
/// internal-live ring.
///
/// These are RECORDED ALONGSIDE the raw markers so a reader can RECOMPUTE
/// rather than trust. Six of the eight are a plain difference of two markers
/// ([markerDifference] names which); the two that are not —
/// `first_playable_after_authorized_ms` (whose origin is the authoritative
/// AVC-04 `media_authorized` instant, which is NOT one of the twelve markers)
/// and `teardown_to_terminal_ms` (whose end is the terminal frame) — are
/// supplied by the producer from instants it observed.
enum DerivedInterval {
  /// GATED. Playback minus the authoritative `media_authorized` instant.
  firstPlayableAfterAuthorized('first_playable_after_authorized_ms'),

  /// GATED. `sideband_ready_ms` − `broker_request_ms`.
  sidebandReadyAfterRequest('sideband_ready_after_request_ms'),

  /// `provider_call_ms` − `broker_request_ms`.
  brokerSetup('broker_setup_ms'),

  /// `first_audio_ms` − `speech_ms`.
  speechToFirstAudio('speech_to_first_audio_ms'),

  /// Silence observed after `interruption_ms`.
  interruptionToSilence('interruption_to_silence_ms'),

  /// `tool_outcome_ms` − `command_ms`.
  commandToToolOutcome('command_to_tool_outcome_ms'),

  /// Resume observed after `recovery_ms`.
  recoveryToResume('recovery_to_resume_ms'),

  /// Terminal frame observed after `teardown_ms`.
  teardownToTerminal('teardown_to_terminal_ms');

  const DerivedInterval(this.wire);

  /// The exact key inside the AVC-10 `derived_intervals` object.
  final String wire;

  /// The `(end, start)` marker pair this interval is a plain difference of, or
  /// null when the interval's endpoints are not both among the twelve markers.
  ///
  /// A reader recomputes exactly this subtraction to check a producer's
  /// arithmetic. The two null entries are the ones no reader can recompute from
  /// the markers alone, and are therefore the two a reader must take on trust —
  /// which is precisely why the raw markers are published beside them.
  (LatencyMarker, LatencyMarker)? get markerDifference => switch (this) {
        DerivedInterval.sidebandReadyAfterRequest => (
            LatencyMarker.sidebandReady,
            LatencyMarker.brokerRequest,
          ),
        DerivedInterval.brokerSetup => (
            LatencyMarker.providerCall,
            LatencyMarker.brokerRequest,
          ),
        DerivedInterval.speechToFirstAudio => (
            LatencyMarker.firstAudio,
            LatencyMarker.speech,
          ),
        DerivedInterval.firstPlayableAfterAuthorized => null,
        DerivedInterval.interruptionToSilence => null,
        DerivedInterval.commandToToolOutcome => (
            LatencyMarker.toolOutcome,
            LatencyMarker.command,
          ),
        DerivedInterval.recoveryToResume => null,
        DerivedInterval.teardownToTerminal => null,
      };
}

/// One AVC-10 latency sample — ONE OBSERVATION, never a percentile and never a
/// budget.
final class VoiceLatencySample {
  const VoiceLatencySample({
    required this.sampleId,
    required this.logicalSessionId,
    required this.sessionEpoch,
    required this.mediaLegId,
    required this.adapterId,
    required this.adapterVersion,
    required this.profileId,
    required this.platform,
    required this.networkClass,
    required this.region,
    required this.clock,
    required this.monotonicOrigin,
    required this.markers,
    required this.derivedIntervals,
    required this.referenceClassification,
    required this.fixtureRef,
    this.turnId,
  });

  final String sampleId;
  final String logicalSessionId;
  final int sessionEpoch;
  final String mediaLegId;
  final String adapterId;
  final String adapterVersion;
  final String profileId;
  final LatencyPlatform platform;
  final NetworkClass networkClass;
  final String region;
  final LatencyClock clock;

  /// Opaque label for the monotonic epoch the markers are offsets from.
  final String monotonicOrigin;

  /// The captured subset of the twelve closed markers.
  final Map<LatencyMarker, num> markers;

  /// The recorded subset of the eight closed intervals (at least one).
  final Map<DerivedInterval, num> derivedIntervals;

  final ReferenceClassification referenceClassification;

  /// The reproducible fixture reference — the run this sample regenerates from.
  final String fixtureRef;

  /// Present on per-turn samples; absent on setup and teardown samples.
  final String? turnId;

  /// Whether this sample may enter the GATED tier at all. A gated cell needs a
  /// gated delivery platform, a nominal network, and a readable clock. This is
  /// a property OF THE SAMPLE, not a percentile — the comparison itself still
  /// belongs to the reader.
  bool get gatable =>
      platform != LatencyPlatform.linuxCi &&
      networkClass == NetworkClass.nominal &&
      clock.gatable;

  /// Serialize to the AVC-10 wire shape. Emits only set markers/intervals, and
  /// only ever the closed key sets.
  Map<String, Object?> toJson() => <String, Object?>{
        'sample_id': sampleId,
        'logical_session_id': logicalSessionId,
        'session_epoch': sessionEpoch,
        'media_leg': <String, Object?>{'media_leg_id': mediaLegId},
        if (turnId != null) 'turn_id': turnId,
        'adapter_id': adapterId,
        'adapter_version': adapterVersion,
        'profile_id': profileId,
        'platform': platform.wire,
        'network_class': networkClass.wire,
        'region': region,
        'clock': clock.toJson(),
        'monotonic_origin': monotonicOrigin,
        'markers': <String, Object?>{
          for (final MapEntry<LatencyMarker, num> e in markers.entries)
            e.key.wire: e.value,
        },
        'derived_intervals': <String, Object?>{
          for (final MapEntry<DerivedInterval, num> e
              in derivedIntervals.entries)
            e.key.wire: e.value,
        },
        'reference_classification': referenceClassification.wire,
        'fixture_ref': fixtureRef,
      };
}
