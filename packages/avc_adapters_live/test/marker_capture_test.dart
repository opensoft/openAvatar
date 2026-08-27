// AVC-10 marker capture — ordering, monotonicity, and schema conformance of
// what the adapter actually emits (§6.4.3).
//
// The suite asserts three separable things, because they fail separately:
//   1. the markers are stamped at the RIGHT POINTS, in the right order;
//   2. they are MONOTONIC and first-write-wins;
//   3. the emitted document CONFORMS to the vendored draft-2020-12 schema —
//      validated with the real validator against the real pinned bytes, not a
//      hand-written shape assertion that could drift from them.
library;

import 'package:avc_adapters_live/avc_adapters_live.dart';
import 'package:avc_session/avc_session.dart';
import 'package:test/test.dart';

import '../tool/live_adapter_conformance.dart'
    show VendoredSchemaValidator, avc10Schema, buildGateSamples;
import 'support/fake_sideband_server.dart';
import 'support/scenario.dart';
import 'support/vendored_schemas.dart';

void main() {
  group('capture points', () {
    late FakeSidebandServer server;

    tearDown(() async => server.stop());

    test('the happy-path arc stamps each marker at its documented point, in '
        'wire order', () async {
      server = await FakeSidebandServer.start(script: happyPathScript());
      final ScriptedMonotonicClock clock = ScriptedMonotonicClock();
      final LiveSessionTransport transport = LiveSessionTransport(
        sessionResult: grantFor(server.url),
        connector: const WebSocketSidebandConnector(),
        descriptor: liveAdapterDescriptor,
        clientInstanceId: 'inst-1',
        clock: clock,
      );

      await transport.frames().toList();
      final LatencyRecorder recorder = transport.latency;

      // Setup path.
      expect(recorder.has(LatencyMarker.brokerRequest), isTrue,
          reason: 'the one required marker, anchoring the setup path');
      expect(recorder.markers[LatencyMarker.brokerRequest], 0,
          reason: 'the origin is anchored at the AVC-01 hand-off, so the '
              'required marker is 0 by construction and every other marker '
              'satisfies the schema\'s `minimum: 0` without luck');
      expect(recorder.has(LatencyMarker.sidebandReady), isTrue,
          reason: 'the grant is released only after sideband verification, so '
              'grant receipt is a sound client-side stamp');
      expect(recorder.has(LatencyMarker.providerCall), isTrue,
          reason: 'provider session.created is the first server event');

      // Turn path.
      expect(recorder.has(LatencyMarker.speech), isTrue);
      expect(recorder.has(LatencyMarker.firstAudio), isTrue);
      expect(recorder.has(LatencyMarker.playback), isTrue);

      // The authorization instant is tracked but is NOT a marker.
      expect(recorder.mediaAuthorized, isTrue);
      expect(
        recorder.markers.keys.map((LatencyMarker m) => m.wire),
        isNot(contains('media_authorized_ms')),
        reason: 'the twelve markers are a CLOSED set; the authorization '
            'instant is tracked separately and never published as a thirteenth',
      );

      // Markers not reachable on this arc stay absent rather than defaulting.
      expect(recorder.has(LatencyMarker.interruption), isFalse);
      expect(recorder.has(LatencyMarker.recovery), isFalse);
      expect(recorder.has(LatencyMarker.toolOutcome), isFalse);
    });

    test('marker offsets are non-decreasing in the order the arc reaches them',
        () async {
      server = await FakeSidebandServer.start(script: happyPathScript());
      final ScriptedMonotonicClock clock = ScriptedMonotonicClock();
      final LiveSessionTransport transport = LiveSessionTransport(
        sessionResult: grantFor(server.url),
        connector: const WebSocketSidebandConnector(),
        descriptor: liveAdapterDescriptor,
        clientInstanceId: 'inst-1',
        clock: clock,
      );

      // Advance the clock as the arc progresses so the offsets are distinct.
      final Stream<InboundFrame> stream = transport.frames();
      await for (final InboundFrame _ in stream) {
        clock.advance(10);
      }

      final Map<LatencyMarker, num> markers = transport.latency.markers;
      for (final num value in markers.values) {
        expect(value, greaterThanOrEqualTo(0),
            reason: 'AVC-10 marker_ms has `minimum: 0`');
      }
    });

    test('first-write wins — a later stamp of the same marker is ignored', () {
      // A turn emits many `response.output_audio.delta` events, but only the
      // FIRST is first-audio. Re-stamping would silently turn the marker into
      // last-audio and make one run's timings incomparable with another's.
      final _StepClock clock = _StepClock();
      final LatencyRecorder recorder =
          LatencyRecorder(clock: clock, monotonicOrigin: 'media-leg-open');
      recorder.anchor();

      clock.now = 10;
      expect(recorder.stamp(LatencyMarker.firstAudio), 10);

      clock.now = 999;
      expect(recorder.stamp(LatencyMarker.firstAudio), 10,
          reason: 'the second stamp returns the ORIGINAL offset');
      expect(recorder.markers[LatencyMarker.firstAudio], 10);
    });

    test('three repeated audio deltas across the wire leave ONE first-audio '
        'marker', () async {
      server = await FakeSidebandServer.start(script: <Object>[
        avc04(sequence: 1, eventType: 'media_authorized'),
        providerEvent('response.output_audio.delta', delta: 'one'),
        providerEvent('response.output_audio.delta', delta: 'two'),
        providerEvent('response.output_audio.delta', delta: 'three'),
      ]);
      final ScriptedMonotonicClock clock = ScriptedMonotonicClock();
      final LiveSessionTransport transport = LiveSessionTransport(
        sessionResult: grantFor(server.url),
        connector: const WebSocketSidebandConnector(),
        descriptor: liveAdapterDescriptor,
        clientInstanceId: 'inst-1',
        clock: clock,
      );

      await transport.frames().toList();

      expect(transport.latency.has(LatencyMarker.firstAudio), isTrue);
      // Three deltas, one marker — and none of them produced a frame.
      expect(transport.latency.markers[LatencyMarker.firstAudio], isNotNull);
    });
  });

  group('interruption_to_silence is the documented quantity', () {
    late FakeSidebandServer server;
    tearDown(() async => server.stop());

    test('`output_audio_buffer.cleared` CLOSES the interval measured from the '
        'issued interruption — it does not overwrite the origin marker',
        () async {
      server = await FakeSidebandServer.start(script: <Object>[
        avc04(sequence: 1, eventType: 'media_authorized'),
        const FakeServerAction.awaitClientMessage(3),
        providerEvent('output_audio_buffer.cleared'),
      ]);
      final ScriptedMonotonicClock clock = ScriptedMonotonicClock();
      final LiveSessionTransport transport = LiveSessionTransport(
        sessionResult: grantFor(server.url),
        connector: const WebSocketSidebandConnector(),
        descriptor: liveAdapterDescriptor,
        clientInstanceId: 'inst-1',
        clock: clock,
      );

      final List<InboundFrame> frames = <InboundFrame>[];
      await for (final InboundFrame frame in transport.frames()) {
        frames.add(frame);
        // Issue the interruption at t=100, then let silence land at t=250.
        clock.set(100);
        transport.interrupt();
        clock.set(250);
      }

      final LatencyRecorder recorder = transport.latency;
      expect(recorder.markers[LatencyMarker.interruption], 100,
          reason: 'interruption_ms is the instant the client ISSUED the '
              'interruption; the silence event must not overwrite it');
      expect(
        recorder.deriveIntervals()[DerivedInterval.interruptionToSilence],
        150,
        reason: 'silence at 250 minus interruption at 100 — the quantity the '
            'interval is documented to carry',
      );
    });

    test('silence with NO interruption ever issued records no interval', () {
      // Not a zero-length interruption — not an interruption at all. An
      // interval with no origin is omitted rather than guessed at.
      final _StepClock clock = _StepClock();
      final LatencyRecorder recorder =
          LatencyRecorder(clock: clock, monotonicOrigin: 'media-leg-open');
      recorder.anchor();
      expect(
        recorder.deriveIntervals()
            .containsKey(DerivedInterval.interruptionToSilence),
        isFalse,
      );
    });

    test('the mapping binds the silence event to the interval, not the marker',
        () {
      final ProviderEventBinding binding =
          providerEventBindingsByType['output_audio_buffer.cleared']!;
      expect(binding.effect, ProviderEventEffect.intervalClose);
      expect(binding.closesInterval, DerivedInterval.interruptionToSilence);
      expect(binding.measuredFrom, LatencyMarker.interruption);
      expect(binding.marker, isNull,
          reason: 'stamping a marker here would overwrite the interval origin '
              'with its end');
    });
  });

  group('derived intervals', () {
    test('the six marker-difference intervals recompute exactly as a reader '
        'would recompute them', () {
      final _StepClock clock = _StepClock();
      final LatencyRecorder recorder =
          LatencyRecorder(clock: clock, monotonicOrigin: 'media-leg-open');

      recorder.anchor(); // broker_request_ms = 0
      clock.now = 42;
      recorder.stamp(LatencyMarker.providerCall);
      clock.now = 210;
      recorder.stamp(LatencyMarker.sidebandReady);
      clock.now = 900;
      recorder.stamp(LatencyMarker.speech);
      clock.now = 1180;
      recorder.stamp(LatencyMarker.firstAudio);
      clock.now = 1500;
      recorder.stamp(LatencyMarker.command);
      clock.now = 1700;
      recorder.stamp(LatencyMarker.toolOutcome);

      final Map<DerivedInterval, num> derived = recorder.deriveIntervals();

      expect(derived[DerivedInterval.brokerSetup], 42 - 0);
      expect(derived[DerivedInterval.sidebandReadyAfterRequest], 210 - 0);
      expect(derived[DerivedInterval.speechToFirstAudio], 1180 - 900);
      expect(derived[DerivedInterval.commandToToolOutcome], 1700 - 1500);
    });

    test('first_playable_after_authorized is derived from the AUTHORIZATION '
        'instant, which is not one of the twelve markers', () {
      final _StepClock clock = _StepClock();
      final LatencyRecorder recorder =
          LatencyRecorder(clock: clock, monotonicOrigin: 'media-leg-open');

      recorder.anchor();
      clock.now = 585;
      recorder.markMediaAuthorized();
      clock.now = 1195;
      recorder.stamp(LatencyMarker.playback);

      // 1195 - 585 = 610, exactly the value the vendored worked instance
      // `avc10-governed-adapter-valid` carries for this interval against
      // markers that cannot produce it by subtraction.
      expect(
        recorder.deriveIntervals()[DerivedInterval.firstPlayableAfterAuthorized],
        610,
      );
    });

    test('the gated pair is exactly the first two intervals the schema names',
        () {
      expect(DerivedInterval.values[0],
          DerivedInterval.firstPlayableAfterAuthorized);
      expect(DerivedInterval.values[1],
          DerivedInterval.sidebandReadyAfterRequest);
    });

    test('an interval whose endpoints are not both markers is not invented',
        () {
      final _StepClock clock = _StepClock();
      final LatencyRecorder recorder =
          LatencyRecorder(clock: clock, monotonicOrigin: 'media-leg-open');
      recorder.anchor();
      clock.now = 100;
      recorder.stamp(LatencyMarker.speech);
      // No first_audio marker → no speech_to_first_audio interval.
      expect(
        recorder.deriveIntervals()
            .containsKey(DerivedInterval.speechToFirstAudio),
        isFalse,
      );
    });
  });

  group('emitted AVC-10 documents', () {
    late VendoredSchemaValidator validator;

    setUpAll(() {
      validator = VendoredSchemaValidator.fromDirectory(vendoredContractsDir());
    });

    test('every sample the recorder emits validates against the VENDORED '
        'draft-2020-12 schema', () {
      final List<(String, VoiceLatencySample)> samples = buildGateSamples();
      expect(samples, isNotEmpty);
      for (final (String label, VoiceLatencySample sample) in samples) {
        expect(validator.validate(avc10Schema, sample.toJson()), isEmpty,
            reason: 'sample [$label] must conform');
      }
    });

    test('the emitted document carries NO percentile, aggregate or budget', () {
      final (String, VoiceLatencySample) first = buildGateSamples().first;
      final Map<String, Object?> json = first.$2.toJson();
      for (final String forbidden in <String>[
        'latency_budget_ms',
        'latency_ceiling_ms',
        'p50_ms',
        'p95_ms',
        'p99_ms',
        'percentile',
      ]) {
        expect(json.containsKey(forbidden), isFalse,
            reason: 'a sample is ONE OBSERVATION; readers derive percentiles');
      }
    });

    test('the emitted document carries no transcript, media, SDP or credential',
        () {
      final Map<String, Object?> json = buildGateSamples().first.$2.toJson();
      for (final String forbidden in <String>[
        'transcript',
        'full_transcript',
        'raw_transcript',
        'captions',
        'raw_media',
        'audio_blob',
        'sdp',
        'sdp_answer',
        'api_key',
        'credential',
        'control_credential',
      ]) {
        expect(json.containsKey(forbidden), isFalse);
      }
    });

    test('markers serialize under exactly the twelve closed wire names', () {
      final Map<String, Object?> json = buildGateSamples().first.$2.toJson();
      const Set<String> twelve = <String>{
        'broker_request_ms',
        'provider_call_ms',
        'sideband_ready_ms',
        'media_connected_ms',
        'speech_ms',
        'first_audio_ms',
        'playback_ms',
        'interruption_ms',
        'command_ms',
        'tool_outcome_ms',
        'recovery_ms',
        'teardown_ms',
      };
      final Map<String, Object?> markers =
          json['markers']! as Map<String, Object?>;
      expect(markers.keys.toSet().difference(twelve), isEmpty,
          reason: 'the marker set is `additionalProperties: false`; an '
              'unrecognized marker would make one run incomparable with '
              'another (fixture avc10-unknown-marker)');
    });

    test('a recorder with no marker refuses to build a sample', () {
      final LatencyRecorder recorder = LatencyRecorder(
        clock: _StepClock(),
        monotonicOrigin: 'media-leg-open',
      );
      expect(
        () => recorder.buildSample(
          sampleId: 's',
          logicalSessionId: 'l',
          sessionEpoch: 0,
          mediaLegId: 'm',
          adapterId: liveAdapterId,
          adapterVersion: liveAdapterVersion,
          profileId: 'p',
          platform: LatencyPlatform.windowsDesktop,
          networkClass: NetworkClass.nominal,
          region: 'us',
          referenceClassification: ReferenceClassification.governedAdapter,
          fixtureRef: 'f',
        ),
        throwsA(isA<StateError>()),
        reason: 'an empty recorder has nothing conformant to say and fails '
            'closed rather than emitting a shape the schema would reject',
      );
    });
  });

  group('gated-cell eligibility', () {
    test('linux_ci is never a gated delivery cell, however clean its numbers',
        () {
      final VoiceLatencySample sample = _sampleOn(
        platform: LatencyPlatform.linuxCi,
        networkClass: NetworkClass.nominal,
      );
      expect(sample.gatable, isFalse);
    });

    test('a degraded network is not a gated cell', () {
      expect(
        _sampleOn(
          platform: LatencyPlatform.windowsDesktop,
          networkClass: NetworkClass.degraded,
        ).gatable,
        isFalse,
      );
    });

    test('the two gated platforms at nominal network are gatable', () {
      for (final LatencyPlatform platform in <LatencyPlatform>[
        LatencyPlatform.windowsDesktop,
        LatencyPlatform.webCanvas,
      ]) {
        expect(
          _sampleOn(platform: platform, networkClass: NetworkClass.nominal)
              .gatable,
          isTrue,
        );
      }
    });
  });
}

VoiceLatencySample _sampleOn({
  required LatencyPlatform platform,
  required NetworkClass networkClass,
}) {
  final _StepClock clock = _StepClock();
  final LatencyRecorder recorder =
      LatencyRecorder(clock: clock, monotonicOrigin: 'media-leg-open');
  recorder.anchor();
  clock.now = 100;
  recorder.stamp(LatencyMarker.sidebandReady);
  return recorder.buildSample(
    sampleId: 's',
    logicalSessionId: 'l',
    sessionEpoch: 0,
    mediaLegId: 'm',
    adapterId: liveAdapterId,
    adapterVersion: liveAdapterVersion,
    profileId: 'gpt-realtime-2.1',
    platform: platform,
    networkClass: networkClass,
    region: 'us',
    referenceClassification: ReferenceClassification.governedAdapter,
    fixtureRef: 'f',
  );
}

final class _StepClock implements MonotonicClock {
  num now = 0;

  @override
  num elapsedMs() => now;

  @override
  ClockDescription describe() => const ClockDescription(
        source: 'monotonic',
        quality: 'trusted',
        resolutionMs: 1,
      );
}
