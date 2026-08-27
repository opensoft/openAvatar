// End-to-end live-session suite — the adapter driven across a REAL socket
// (§6.4.3).
//
// Every test here connects the adapter to an actual local WebSocket server
// speaking the documented wire shapes: session setup, first-playable,
// transcript deltas, interruption, mid-session revocation, reconnect, teardown.
//
// WHAT THIS PROVES: that the adapter's decode, mapping, ordering enforcement,
// allowlist and revocation behaviour are correct against a wire that frames,
// delivers and closes like a real one.
//
// WHAT IT CANNOT PROVE: that a real provider emits these shapes in this order.
// No live credential exists here, and by constitution none ever reaches this
// client. See the PR body's "what the fake provider does and does not prove".
library;

import 'package:avc_adapters_live/avc_adapters_live.dart';
import 'package:avc_session/avc_session.dart';
import 'package:test/test.dart';

import 'support/fake_sideband_server.dart';
import 'support/scenario.dart';

void main() {
  group('session setup', () {
    late FakeSidebandServer server;

    tearDown(() async => server.stop());

    test('connects with the AVC-02 grant\'s control credential and sends '
        'lease_ack before anything else', () async {
      server = await FakeSidebandServer.start(script: happyPathScript());
      final LiveSessionTransport transport = LiveSessionTransport(
        sessionResult: grantFor(server.url),
        connector: const WebSocketSidebandConnector(),
        descriptor: liveAdapterDescriptor,
        clientInstanceId: 'inst-1',
      );

      await transport.frames().toList();

      expect(server.received, isNotEmpty,
          reason: 'the client must acknowledge the lease');
      final Map<String, Object?> first = server.received.first;
      expect(first['type'], 'lease_ack',
          reason: 'the broker emits authoritative media_authorized only after '
              'validating this acknowledgement');
      expect(first['grant_id'], 'grant-1');
      expect(first['logical_session_id'], 'sess-1');
      expect(first['session_epoch'], 0);
      expect(first['client_instance_id'], 'inst-1');
      expect((first['media_leg']! as Map<String, Object?>)['media_leg_id'],
          'leg-1');
    });

    test('a wrong control credential is rejected at the upgrade and surfaces '
        'as SidebandUnavailable', () async {
      server = await FakeSidebandServer.start(
        script: happyPathScript(),
        expectedCredential: 'the-real-credential',
      );
      final LiveSessionTransport transport = LiveSessionTransport(
        sessionResult: grantFor(server.url, credential: 'a-different-one'),
        connector: const WebSocketSidebandConnector(),
        descriptor: liveAdapterDescriptor,
        clientInstanceId: 'inst-1',
      );

      await expectLater(
        transport.frames().toList(),
        throwsA(isA<SidebandUnavailable>()),
      );
    });
  });

  group('the ordered fold', () {
    late FakeSidebandServer server;

    tearDown(() async => server.stop());

    test('the happy-path arc yields exactly the frames the port accepts, in '
        'wire order', () async {
      server = await FakeSidebandServer.start(script: happyPathScript());
      final LiveSessionTransport transport = LiveSessionTransport(
        sessionResult: grantFor(server.url),
        connector: const WebSocketSidebandConnector(),
        descriptor: liveAdapterDescriptor,
        clientInstanceId: 'inst-1',
      );

      final List<InboundFrame> frames = await transport.frames().toList();

      // Three frames: media_authorized, the transcript observation, the
      // snapshot. The five marker-only provider events yield NO frame — the
      // reducer's input never widens, which is what makes the swap free.
      expect(frames, hasLength(3));

      final Avc04EventFrame authorized = frames[0] as Avc04EventFrame;
      expect(authorized.eventType, 'media_authorized');
      expect(authorized.eventClass, 'authoritative');
      expect(authorized.producer, 'broker');
      expect(authorized.sequence, 1);

      final Avc04EventFrame transcript = frames[1] as Avc04EventFrame;
      expect(transcript.eventType, 'transcript_segment');
      expect(transcript.eventClass, 'observation',
          reason: 'a provider-originated event can only ever be an '
              'observation — AVC-04 producer authority forbids otherwise');
      expect(transcript.producer, 'provider');
      expect(transcript.sequence, 2);
      expect(transcript.payload!['segment'], 'Hello');
      expect(transcript.payload!['provider_event_type'],
          'response.output_audio_transcript.delta');

      final Avc12SnapshotFrame snapshot = frames[2] as Avc12SnapshotFrame;
      expect(snapshot.lastEventSequence, 2);
      expect(snapshot.stateRevision, 1);
      expect(snapshot.controlHealth, 'healthy');
    });

    test('every transcript-bearing provider event maps to a transcript_segment '
        'and reads its own delta field', () async {
      // The provider is not uniform: incremental events carry `delta`, the
      // terminal ones carry `transcript` or `text`. Naming the field per event
      // is what keeps the mapping byte-exact.
      server = await FakeSidebandServer.start(script: <Object>[
        providerEvent('response.output_audio_transcript.delta',
            sequence: 1, delta: 'a'),
        providerEvent('response.output_audio_transcript.done',
            sequence: 2, delta: 'ab', deltaField: 'transcript'),
        providerEvent('response.output_text.delta', sequence: 3, delta: 'c'),
        providerEvent('response.output_text.done',
            sequence: 4, delta: 'cd', deltaField: 'text'),
        providerEvent('conversation.item.input_audio_transcription.delta',
            sequence: 5, delta: 'user'),
        providerEvent('conversation.item.input_audio_transcription.completed',
            sequence: 6, delta: 'user said', deltaField: 'transcript'),
      ]);
      final LiveSessionTransport transport = LiveSessionTransport(
        sessionResult: grantFor(server.url),
        connector: const WebSocketSidebandConnector(),
        descriptor: liveAdapterDescriptor,
        clientInstanceId: 'inst-1',
      );

      final List<InboundFrame> frames = await transport.frames().toList();

      expect(frames, hasLength(6));
      expect(
        frames.map((InboundFrame f) => (f as Avc04EventFrame).payload!['segment']),
        <String>['a', 'ab', 'c', 'cd', 'user', 'user said'],
      );
      for (final InboundFrame f in frames) {
        expect((f as Avc04EventFrame).eventType, 'transcript_segment');
      }
    });

    test('recognized-but-inert provider events yield no frame at all',
        () async {
      server = await FakeSidebandServer.start(script: <Object>[
        providerEvent('session.updated'),
        providerEvent('conversation.created'),
        providerEvent('conversation.item.added'),
        providerEvent('conversation.item.created'),
        providerEvent('response.created'),
        providerEvent('response.done'),
        providerEvent('rate_limits.updated'),
      ]);
      final LiveSessionTransport transport = LiveSessionTransport(
        sessionResult: grantFor(server.url),
        connector: const WebSocketSidebandConnector(),
        descriptor: liveAdapterDescriptor,
        clientInstanceId: 'inst-1',
      );

      expect(await transport.frames().toList(), isEmpty);
    });
  });

  group('media authorization ordering', () {
    late FakeSidebandServer server;

    tearDown(() async => server.stop());

    test('the barrier is CLOSED until the authoritative media_authorized event '
        'is folded', () async {
      server = await FakeSidebandServer.start(script: <Object>[
        providerEvent('session.created'),
        const FakeServerAction.awaitClientMessage(1),
      ]);
      final LiveSessionTransport transport = LiveSessionTransport(
        sessionResult: grantFor(server.url),
        connector: const WebSocketSidebandConnector(),
        descriptor: liveAdapterDescriptor,
        clientInstanceId: 'inst-1',
      );

      await transport.frames().toList();

      expect(transport.mediaAuthorization.isOpen, isFalse);
      expect(
        () => transport.mediaAuthorization.requireOpen('answer application'),
        throwsA(isA<MediaAuthorizationOrderViolation>()),
        reason: 'the interface lock freezes "authoritative media_authorized '
            'before answer application / provider-bound audio"',
      );
    });

    test('the barrier OPENS on the authoritative event', () async {
      server = await FakeSidebandServer.start(script: happyPathScript());
      final LiveSessionTransport transport = LiveSessionTransport(
        sessionResult: grantFor(server.url),
        connector: const WebSocketSidebandConnector(),
        descriptor: liveAdapterDescriptor,
        clientInstanceId: 'inst-1',
      );

      await transport.frames().toList();

      expect(transport.mediaAuthorization.isOpen, isTrue);
      expect(
        () => transport.mediaAuthorization.requireOpen('answer application'),
        returnsNormally,
      );
    });

    test('media_authorized arriving as an OBSERVATION is refused — an '
        'observation may not open the gate', () async {
      server = await FakeSidebandServer.start(script: <Object>[
        avc04(
          sequence: 1,
          eventType: 'media_authorized',
          eventClass: 'observation',
          producer: 'provider',
        ),
      ]);
      final LiveSessionTransport transport = LiveSessionTransport(
        sessionResult: grantFor(server.url),
        connector: const WebSocketSidebandConnector(),
        descriptor: liveAdapterDescriptor,
        clientInstanceId: 'inst-1',
      );

      await expectLater(
        transport.frames().toList(),
        throwsA(isA<UndecodableMessage>()),
      );
      expect(transport.mediaAuthorization.isOpen, isFalse);
    });
  });

  group('interruption', () {
    late FakeSidebandServer server;

    tearDown(() async => server.stop());

    test('sends EXACTLY the two allowlisted provider events, in the '
        'documented order', () async {
      server = await FakeSidebandServer.start(script: <Object>[
        avc04(sequence: 1, eventType: 'media_authorized'),
        const FakeServerAction.awaitClientMessage(4),
      ]);
      final LiveSessionTransport transport = LiveSessionTransport(
        sessionResult: grantFor(server.url),
        connector: const WebSocketSidebandConnector(),
        descriptor: liveAdapterDescriptor,
        clientInstanceId: 'inst-1',
      );

      final List<InboundFrame> frames = <InboundFrame>[];
      final Stream<InboundFrame> stream = transport.frames();
      await for (final InboundFrame frame in stream) {
        frames.add(frame);
        transport.interrupt();
      }

      await server.waitForReceived(3);
      final List<Object?> sentTypes =
          server.received.map((Map<String, Object?> m) => m['type']).toList();
      expect(sentTypes, <Object?>[
        'lease_ack',
        'response.cancel',
        'output_audio_buffer.clear',
      ], reason: 'the complete outbound provider set is response.cancel and '
          'output_audio_buffer.clear, and the provider documents that the '
          'clear "should be preceded by a response.cancel client event"');
    });
  });

  group('revocation', () {
    late FakeSidebandServer server;

    tearDown(() async => server.stop());

    test('a mid-session revocation closes the leg CLIENT-SIDE, inside the '
        '5,000 ms bound, without waiting for the provider', () async {
      server = await FakeSidebandServer.start(script: <Object>[
        avc04(sequence: 1, eventType: 'media_authorized'),
        providerEvent('response.output_audio_transcript.delta',
            sequence: 2, delta: 'mid-sentence'),
        avc04(sequence: 3, eventType: 'revocation'),
        // Anything after the revocation must never be folded.
        providerEvent('response.output_audio_transcript.delta',
            sequence: 4, delta: 'MUST NOT ARRIVE'),
      ]);

      final ScriptedMonotonicClock clock = ScriptedMonotonicClock();
      final LiveSessionTransport transport = LiveSessionTransport(
        sessionResult: grantFor(server.url),
        connector: const WebSocketSidebandConnector(),
        descriptor: liveAdapterDescriptor,
        clientInstanceId: 'inst-1',
        clock: clock,
      );

      final List<InboundFrame> frames = await transport.frames().toList();

      expect(transport.mediaAuthorization.isRevoked, isTrue);
      expect(transport.mediaAuthorization.isOpen, isFalse,
          reason: 'the barrier is closed forever after revocation');
      expect(transport.revocationWithinBound, isTrue);
      expect(transport.revocationElapsed, lessThanOrEqualTo(revocationCeiling));

      // The stream stopped at the revocation frame.
      final List<String> segments = frames
          .whereType<Avc04EventFrame>()
          .where((Avc04EventFrame f) => f.eventType == 'transcript_segment')
          .map((Avc04EventFrame f) => f.payload!['segment']! as String)
          .toList();
      expect(segments, <String>['mid-sentence']);
      expect(segments, isNot(contains('MUST NOT ARRIVE')));
    });

    test('revocation issues the provider revocation request over the '
        'allowlisted surface', () async {
      server = await FakeSidebandServer.start(script: <Object>[
        avc04(sequence: 1, eventType: 'media_authorized'),
        avc04(sequence: 2, eventType: 'revocation'),
        const FakeServerAction.awaitClientMessage(3),
      ]);
      final LiveSessionTransport transport = LiveSessionTransport(
        sessionResult: grantFor(server.url),
        connector: const WebSocketSidebandConnector(),
        descriptor: liveAdapterDescriptor,
        clientInstanceId: 'inst-1',
      );

      await transport.frames().toList();
      await server.waitForReceived(3);

      expect(
        server.received.map((Map<String, Object?> m) => m['type']),
        containsAllInOrder(<String>[
          'lease_ack',
          'response.cancel',
          'output_audio_buffer.clear',
        ]),
      );
    });

    test('the revocation stop is recorded as teardown_to_terminal — the '
        'interval that pairs with the marker it stamps', () async {
      server = await FakeSidebandServer.start(script: <Object>[
        avc04(sequence: 1, eventType: 'media_authorized'),
        avc04(sequence: 2, eventType: 'revocation'),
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

      final Map<DerivedInterval, num> derived =
          transport.latency.deriveIntervals();
      expect(transport.latency.has(LatencyMarker.teardown), isTrue);
      expect(derived.containsKey(DerivedInterval.teardownToTerminal), isTrue);
      expect(
        derived.containsKey(DerivedInterval.interruptionToSilence),
        isFalse,
        reason: 'interruption_to_silence anchors on interruption_ms, which a '
            'revocation does not stamp — publishing it here would give a '
            'reader an interval with no marker to tie it back to',
      );
    });

    test('after revocation, requireOpen refuses with AuthorizationRevoked',
        () async {
      server = await FakeSidebandServer.start(script: <Object>[
        avc04(sequence: 1, eventType: 'media_authorized'),
        avc04(sequence: 2, eventType: 'revocation'),
      ]);
      final LiveSessionTransport transport = LiveSessionTransport(
        sessionResult: grantFor(server.url),
        connector: const WebSocketSidebandConnector(),
        descriptor: liveAdapterDescriptor,
        clientInstanceId: 'inst-1',
      );

      await transport.frames().toList();

      expect(
        () => transport.mediaAuthorization.requireOpen('provider-bound audio'),
        throwsA(isA<AuthorizationRevoked>()),
      );
    });
  });

  group('reconnect and teardown', () {
    late FakeSidebandServer server;

    tearDown(() async => server.stop());

    test('a snapshot re-fixes the recovery cursor so a resumed leg folds from '
        'the barrier', () async {
      server = await FakeSidebandServer.start(script: <Object>[
        avc04(sequence: 1, eventType: 'media_authorized'),
        // The barrier snapshot: everything at or below its cursor is already
        // applied, and the next event must be cursor + 1.
        avc12(lastEventSequence: 5, stateRevision: 2),
        avc04(sequence: 6, eventType: 'lifecycle_transition'),
      ]);
      final LiveSessionTransport transport = LiveSessionTransport(
        sessionResult: grantFor(server.url),
        connector: const WebSocketSidebandConnector(),
        descriptor: liveAdapterDescriptor,
        clientInstanceId: 'inst-1',
      );

      final List<InboundFrame> frames = await transport.frames().toList();

      expect(frames, hasLength(3));
      final Avc12SnapshotFrame snapshot = frames[1] as Avc12SnapshotFrame;
      expect(snapshot.lastEventSequence, 5);
      expect((frames[2] as Avc04EventFrame).sequence, 6);
    });

    test('a close carrying no application terminal ends the stream without '
        'inventing one', () async {
      // F0 observed the provider drop its control socket ~2.2 s after an
      // accepted hangup with an abnormal 1006 and no application-level
      // terminal, and recorded that such a close is indistinguishable from a
      // network blip — so it is not, on its own, evidence of termination.
      server = await FakeSidebandServer.start(script: <Object>[
        avc04(sequence: 1, eventType: 'media_authorized'),
        const FakeServerAction.closeAbruptly(),
      ]);
      final LiveSessionTransport transport = LiveSessionTransport(
        sessionResult: grantFor(server.url),
        connector: const WebSocketSidebandConnector(),
        descriptor: liveAdapterDescriptor,
        clientInstanceId: 'inst-1',
      );

      final List<InboundFrame> frames = await transport.frames().toList();

      expect(frames, hasLength(1));
      expect(transport.mediaAuthorization.isRevoked, isFalse,
          reason: 'a transport close is not a revocation — the client does not '
              'manufacture a terminal it was never told about');
    });

    test('teardown closes the socket', () async {
      server = await FakeSidebandServer.start(script: <Object>[
        avc04(sequence: 1, eventType: 'media_authorized'),
        const FakeServerAction.closeCleanly(),
      ]);
      final LiveSessionTransport transport = LiveSessionTransport(
        sessionResult: grantFor(server.url),
        connector: const WebSocketSidebandConnector(),
        descriptor: liveAdapterDescriptor,
        clientInstanceId: 'inst-1',
      );

      await transport.frames().toList();
      // Reaching here without hanging is the assertion: the stream terminated
      // and the finally-block closed the connection.
      expect(transport.mediaAuthorization.isOpen, isTrue);
    });
  });
}
