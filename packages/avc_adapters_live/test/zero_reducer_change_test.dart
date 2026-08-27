// THE CONSTITUTIONAL PROOF — a live transport behind the existing
// `SessionTransport` port needs ZERO reducer or UI change (§6.4.3).
//
// Promoted canon, `avatar-client-lab` "Fail-closed deferral of voice, media,
// and Hermes", scenario "The live adapter is added later":
//
//   WHEN `qualify-avatar-live-voice` supplies a live transport behind the
//   existing `SessionTransport` port
//   THEN the session core reducer and the UI MUST require no change to
//   consume it
//
// THIS SUITE MIRRORS THE PATTERN THE REPO ALREADY USES for exactly this claim —
// `packages/avc_session/test/transport_swap_test.dart`, which proves it for the
// test-only `LiveControlTransport` double. That suite folds one ordered
// scenario through the reducer twice, via the fixture transport and via a live
// transport, and asserts the two normalized view-states are BYTE-IDENTICAL.
// This suite does the same thing with the REAL `avc_adapters_live` transport
// driven across a REAL socket.
//
// The mechanism of the proof is the point: `foldTransport` and `reduce` are
// imported UNCHANGED from `avc_session`, and the live transport is passed to
// the same `foldTransport` the fixture path uses. If the live transport needed
// anything the reducer does not already provide, this file could not compile.
library;

import 'package:avc_adapters_fixture/avc_adapters_fixture.dart';
import 'package:avc_adapters_live/avc_adapters_live.dart';
import 'package:avc_session/avc_session.dart';
import 'package:test/test.dart';

import 'support/fake_sideband_server.dart';
import 'support/scenario.dart';

/// The scenario built the FIXTURE/loader way — flat `InboundFrame`
/// constructors, exactly as the v1 binding builds them.
List<InboundFrame> _fixtureFrames() => const <InboundFrame>[
      Avc04EventFrame(
        sequence: 1,
        eventType: 'media_authorized',
        eventClass: 'authoritative',
        producer: 'broker',
      ),
      Avc04EventFrame(
        sequence: 2,
        eventType: 'command_accepted',
        eventClass: 'authoritative',
        producer: 'broker',
      ),
      Avc04EventFrame(
        sequence: 3,
        eventType: 'transcript_segment',
        eventClass: 'observation',
        producer: 'provider',
        payload: <String, Object?>{
          'segment': 'Hello',
          'provider_event_type': 'response.output_audio_transcript.delta',
        },
      ),
      Avc12SnapshotFrame(
        stateRevision: 1,
        lastEventSequence: 3,
        controlHealth: 'healthy',
      ),
    ];

/// The SAME scenario as it arrives on a live sideband.
List<Object> _liveScript() => <Object>[
      avc04(sequence: 1, eventType: 'media_authorized'),
      avc04(sequence: 2, eventType: 'command_accepted'),
      providerEvent(
        'response.output_audio_transcript.delta',
        sequence: 3,
        delta: 'Hello',
      ),
      avc12(lastEventSequence: 3, stateRevision: 1),
    ];

/// Fold the fixture path through the UNCHANGED reducer.
Future<NormalizedViewState> _foldFixture() async {
  final FixtureScenarioTransport transport = FixtureScenarioTransport(
    frames: _fixtureFrames(),
    clock: VirtualClock(start: DateTime.utc(2026)),
  );
  final SessionState state = await foldTransport(transport);
  return state.viewState;
}

/// Fold the LIVE path through the UNCHANGED reducer.
Future<NormalizedViewState> _foldLive(FakeSidebandServer server) async {
  final SessionTransport transport = LiveSessionTransport(
    sessionResult: grantFor(server.url),
    connector: const WebSocketSidebandConnector(),
    descriptor: liveAdapterDescriptor,
    clientInstanceId: 'inst-1',
  );
  final SessionState state = await foldTransport(transport);
  return state.viewState;
}

void main() {
  group('SC-011 — the live adapter needs zero reducer or UI change', () {
    late FakeSidebandServer server;

    setUp(() async {
      server = await FakeSidebandServer.start(script: _liveScript());
    });

    tearDown(() async => server.stop());

    test('the live transport IS a SessionTransport — the same port, no new '
        'seam', () {
      final SessionTransport live = LiveSessionTransport(
        sessionResult: grantFor(server.url),
        connector: const WebSocketSidebandConnector(),
        descriptor: liveAdapterDescriptor,
        clientInstanceId: 'inst-1',
      );
      expect(live, isA<SessionTransport>());
    });

    test('the live transport folds through the UNCHANGED foldTransport/reduce',
        () async {
      // This test's real assertion is that it compiles and runs: `foldTransport`
      // and `reduce` come from avc_session exactly as published, and the live
      // transport is accepted by them without adaptation.
      final NormalizedViewState viaLive = await _foldLive(server);
      expect(viaLive, isNotNull);
    });

    test('folding the SAME scenario through the fixture and the LIVE transport '
        'yields a BYTE-IDENTICAL normalized view-state', () async {
      final NormalizedViewState viaFixture = await _foldFixture();
      final NormalizedViewState viaLive = await _foldLive(server);

      expect(viaLive.toCanonical(), equals(viaFixture.toCanonical()),
          reason: 'the SAME pure reduce() folds both — swapping in the live '
              'transport changes nothing downstream (SC-011)');
    });

    test('the live fold reaches a real streamed state through the unchanged '
        'reducer', () async {
      final NormalizedViewState viaLive = await _foldLive(server);
      expect(viaLive.mediaState, 'speaking',
          reason: 'media_authorized → command_accepted → transcript_segment '
              'drove the arc to speaking with no reducer change');
      expect(viaLive.controlState, ControlState.healthy);
    });
  });

  group('the reducer input never widens', () {
    test('every frame the live transport can emit is one of the THREE existing '
        'InboundFrame variants', () async {
      final FakeSidebandServer server =
          await FakeSidebandServer.start(script: _liveScript());
      addTearDown(server.stop);

      final LiveSessionTransport transport = LiveSessionTransport(
        sessionResult: grantFor(server.url),
        connector: const WebSocketSidebandConnector(),
        descriptor: liveAdapterDescriptor,
        clientInstanceId: 'inst-1',
      );

      final List<InboundFrame> frames = await transport.frames().toList();
      expect(frames, isNotEmpty);
      for (final InboundFrame frame in frames) {
        // `InboundFrame` is sealed; this switch is exhaustive over exactly the
        // variants that existed before this change. A new variant would not
        // compile here — and would have been a reducer change.
        final bool known = switch (frame) {
          Avc04EventFrame() => true,
          Avc12SnapshotFrame() => true,
          CommandResultFrame() => true,
        };
        expect(known, isTrue);
      }
    });

    test('the live transport emits frames through the EXISTING .fromEnvelope '
        'seam, producing frames equal to the fixture-built ones', () async {
      // Frame equality is structural, so this asserts the live path's decode
      // lands on exactly the value the fixture/loader path constructs by hand.
      final FakeSidebandServer server = await FakeSidebandServer.start(
        script: <Object>[avc04(sequence: 1, eventType: 'media_authorized')],
      );
      addTearDown(server.stop);

      final LiveSessionTransport transport = LiveSessionTransport(
        sessionResult: grantFor(server.url),
        connector: const WebSocketSidebandConnector(),
        descriptor: liveAdapterDescriptor,
        clientInstanceId: 'inst-1',
      );

      final List<InboundFrame> frames = await transport.frames().toList();
      expect(
        frames.single,
        const Avc04EventFrame(
          sequence: 1,
          eventType: 'media_authorized',
          eventClass: 'authoritative',
          producer: 'broker',
        ),
      );
    });
  });
}
