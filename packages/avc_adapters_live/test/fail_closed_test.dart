// Fail-closed negatives (§6.4.3).
//
// The port contract is fail-closed, so every ambiguity the live wire can
// present must end in a NAMED refusal. Each test here drives one ambiguity and
// asserts the EXACT refusal type — "it threw something" would not distinguish a
// governed refusal that must never be retried from a transport fault that may.
//
// A transport that guesses is worse than one that stops: a mis-decoded
// authoritative event moves the reducer's state on evidence that was never
// actually authorized.
library;

import 'package:avc_adapters_live/avc_adapters_live.dart';
import 'package:test/test.dart';

import 'support/fake_sideband_server.dart';
import 'support/scenario.dart';

/// Build a transport over [script] and drain it.
Future<void> drain(
  FakeSidebandServer server, {
  VoiceAdapterDescriptor? descriptor,
}) async {
  final LiveSessionTransport transport = LiveSessionTransport(
    sessionResult: grantFor(server.url),
    connector: const WebSocketSidebandConnector(),
    descriptor: descriptor ?? liveAdapterDescriptor,
    clientInstanceId: 'inst-1',
  );
  await transport.frames().toList();
}

void main() {
  group('custody — refused before a socket is opened', () {
    test('an adapter declaring provider_ephemeral_client_secret will not start',
        () async {
      final VoiceAdapterDescriptor nonConforming = VoiceAdapterDescriptor(
        adapterId: liveAdapterDescriptor.adapterId,
        adapterVersion: liveAdapterDescriptor.adapterVersion,
        provider: liveAdapterDescriptor.provider,
        supportedProfiles: liveAdapterDescriptor.supportedProfiles,
        requestedModel: liveAdapterDescriptor.requestedModel,
        providerResolvedModel: liveAdapterDescriptor.providerResolvedModel,
        serverComponent: liveAdapterDescriptor.serverComponent,
        clientComponent: liveAdapterDescriptor.clientComponent,
        authorizationMode: AuthorizationMode.providerEphemeralClientSecret,
        sidebandReadiness: liveAdapterDescriptor.sidebandReadiness,
        directMediaRequired: liveAdapterDescriptor.directMediaRequired,
        contractCompatibility: liveAdapterDescriptor.contractCompatibility,
        regionAndDataControls: liveAdapterDescriptor.regionAndDataControls,
        status: liveAdapterDescriptor.status,
        latencyEvidenceRefs: liveAdapterDescriptor.latencyEvidenceRefs,
      );

      final LiveSessionTransport transport = LiveSessionTransport(
        // A connector that would fail anyway — the point is that the custody
        // refusal happens FIRST, before any connect is attempted.
        sessionResult: grantFor('ws://127.0.0.1:1/never'),
        connector: const UnreachableSidebandConnector(),
        descriptor: nonConforming,
        clientInstanceId: 'inst-1',
      );

      await expectLater(
        transport.frames().toList(),
        throwsA(isA<NonConformingCustody>()),
      );
    });

    test('client_provider_api_key is refused the same way', () async {
      final VoiceAdapterDescriptor keyed = VoiceAdapterDescriptor(
        adapterId: liveAdapterDescriptor.adapterId,
        adapterVersion: liveAdapterDescriptor.adapterVersion,
        provider: liveAdapterDescriptor.provider,
        supportedProfiles: liveAdapterDescriptor.supportedProfiles,
        requestedModel: liveAdapterDescriptor.requestedModel,
        providerResolvedModel: liveAdapterDescriptor.providerResolvedModel,
        serverComponent: liveAdapterDescriptor.serverComponent,
        clientComponent: liveAdapterDescriptor.clientComponent,
        authorizationMode: AuthorizationMode.clientProviderApiKey,
        sidebandReadiness: liveAdapterDescriptor.sidebandReadiness,
        directMediaRequired: liveAdapterDescriptor.directMediaRequired,
        contractCompatibility: liveAdapterDescriptor.contractCompatibility,
        regionAndDataControls: liveAdapterDescriptor.regionAndDataControls,
        status: liveAdapterDescriptor.status,
        latencyEvidenceRefs: liveAdapterDescriptor.latencyEvidenceRefs,
      );
      final LiveSessionTransport transport = LiveSessionTransport(
        sessionResult: grantFor('ws://127.0.0.1:1/never'),
        connector: const UnreachableSidebandConnector(),
        descriptor: keyed,
        clientInstanceId: 'inst-1',
      );
      await expectLater(
        transport.frames().toList(),
        throwsA(isA<NonConformingCustody>()),
      );
    });
  });

  group('the grant', () {
    test('a DENIAL is refused — it cannot carry a control channel', () async {
      final LiveSessionTransport transport = LiveSessionTransport(
        sessionResult: denial(),
        connector: const UnreachableSidebandConnector(),
        descriptor: liveAdapterDescriptor,
        clientInstanceId: 'inst-1',
      );
      await expectLater(
        transport.frames().toList(),
        throwsA(isA<GrantUnusable>().having(
          (GrantUnusable e) => e.retryable,
          'retryable',
          isFalse,
        )),
      );
    });

    test('an already-expired lease authorizes nothing', () async {
      final LiveSessionTransport transport = LiveSessionTransport(
        sessionResult: expiredGrantFor('ws://127.0.0.1:1/never'),
        connector: const UnreachableSidebandConnector(),
        descriptor: liveAdapterDescriptor,
        clientInstanceId: 'inst-1',
      );
      await expectLater(
        transport.frames().toList(),
        throwsA(isA<GrantUnusable>()),
      );
    });
  });

  group('the sideband', () {
    test('an unreachable sideband is a RETRYABLE refusal, not a silent '
        'degrade', () async {
      final LiveSessionTransport transport = LiveSessionTransport(
        sessionResult: grantFor('ws://127.0.0.1:1/never'),
        connector: const UnreachableSidebandConnector(),
        descriptor: liveAdapterDescriptor,
        clientInstanceId: 'inst-1',
      );
      await expectLater(
        transport.frames().toList(),
        throwsA(isA<SidebandUnavailable>().having(
          (SidebandUnavailable e) => e.retryable,
          'retryable',
          isTrue,
        )),
      );
    });
  });

  group('the wire', () {
    late FakeSidebandServer server;
    tearDown(() async => server.stop());

    test('malformed JSON is refused, not guessed at', () async {
      server = await FakeSidebandServer.start(script: <Object>[
        const FakeServerAction.sendRaw('{not json at all'),
      ]);
      await expectLater(
        drain(server),
        throwsA(isA<UndecodableMessage>()),
      );
    });

    test('a JSON scalar where an object belongs is refused', () async {
      server = await FakeSidebandServer.start(script: <Object>[
        const FakeServerAction.sendRaw('"just a string"'),
      ]);
      await expectLater(drain(server), throwsA(isA<UndecodableMessage>()));
    });

    test('a message with no envelope discriminator and no provider type is '
        'refused', () async {
      server = await FakeSidebandServer.start(script: <Object>[
        <String, Object?>{'hello': 'world'},
      ]);
      await expectLater(drain(server), throwsA(isA<UndecodableMessage>()));
    });

    test('an AVC-04 event_type outside the closed nine-member registry is '
        'refused', () async {
      server = await FakeSidebandServer.start(script: <Object>[
        avc04(sequence: 1, eventType: 'definitely_not_registered'),
      ]);
      await expectLater(drain(server), throwsA(isA<UndecodableMessage>()));
    });

    test('a PROVIDER event outside the mapped vocabulary is REFUSED, not '
        'dropped', () async {
      server = await FakeSidebandServer.start(script: <Object>[
        providerEvent('response.some_future_event_we_do_not_know'),
      ]);
      await expectLater(
        drain(server),
        throwsA(isA<UnmappedProviderEvent>().having(
          (UnmappedProviderEvent e) => e.providerEventType,
          'providerEventType',
          'response.some_future_event_we_do_not_know',
        )),
      );
    });

    test('a BETA-era provider event name is refused — accepting it would let a '
        'stale deployment look healthy', () async {
      // `response.audio_transcript.delta` was the beta spelling; the GA name is
      // `response.output_audio_transcript.delta`.
      server = await FakeSidebandServer.start(script: <Object>[
        providerEvent('response.audio_transcript.delta',
            sequence: 1, delta: 'x'),
      ]);
      await expectLater(
        drain(server),
        throwsA(isA<UnmappedProviderEvent>()),
      );
    });
  });

  group('ordering', () {
    late FakeSidebandServer server;
    tearDown(() async => server.stop());

    test('a regressing sequence is refused', () async {
      server = await FakeSidebandServer.start(script: <Object>[
        avc04(sequence: 5, eventType: 'media_authorized'),
        avc04(sequence: 3, eventType: 'lifecycle_transition'),
      ]);
      await expectLater(drain(server), throwsA(isA<SequenceViolation>()));
    });

    test('a REPEATED sequence is refused', () async {
      server = await FakeSidebandServer.start(script: <Object>[
        avc04(sequence: 2, eventType: 'media_authorized'),
        avc04(sequence: 2, eventType: 'lifecycle_transition'),
      ]);
      await expectLater(drain(server), throwsA(isA<SequenceViolation>()));
    });

    test('a provider transcript event with no kernel sequence is refused — the '
        'client does not invent an ordering', () async {
      server = await FakeSidebandServer.start(script: <Object>[
        providerEvent('response.output_audio_transcript.delta', delta: 'x'),
      ]);
      await expectLater(drain(server), throwsA(isA<SequenceViolation>()));
    });
  });

  group('refusal taxonomy', () {
    test('every refusal carries a stable code and a retryability verdict', () {
      const List<LiveTransportRefusal> all = <LiveTransportRefusal>[
        GrantUnusable('x'),
        SidebandUnavailable('x'),
        UndecodableMessage('x'),
        UnmappedProviderEvent('x', 'y'),
        SequenceViolation('x'),
        MediaAuthorizationOrderViolation('x'),
        AuthorizationRevoked('x', withinBound: true),
        NonConformingCustody('x'),
      ];
      final Set<String> codes =
          all.map((LiveTransportRefusal r) => r.code).toSet();
      expect(codes, hasLength(all.length),
          reason: 'codes are greppable and must not collide');
    });

    test('governed refusals are never retryable', () {
      expect(const GrantUnusable('x').retryable, isFalse);
      expect(const NonConformingCustody('x').retryable, isFalse);
      expect(
        const AuthorizationRevoked('x', withinBound: true).retryable,
        isFalse,
      );
      expect(const SequenceViolation('x').retryable, isFalse);
    });
  });
}
