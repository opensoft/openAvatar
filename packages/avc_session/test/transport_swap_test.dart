// SessionTransport-swap proof (T093 — US6 / Phase 8; FR-035 / SC-011).
//
// SC-011 / FR-035 (settled law): a live transport substituted behind the EXISTING
// `SessionTransport` port compiles and passes the offline suite with ZERO changes
// to the session-core reducer or the UI. This suite proves it by folding the SAME
// ordered scenario through the reducer TWICE:
//
//   * the FIXTURE path — `FixtureScenarioTransport` (v1 binding), fed frames built
//     the fixture/loader way (the flat `InboundFrame` constructors);
//   * the LIVE path — a test-only `LiveControlTransport` double that stands in for
//     a future live WSS control transport: it takes decoded AVC-04 / AVC-12
//     ENVELOPES and adapts them to `InboundFrame`s through the live-transport seam
//     (`Avc04EventFrame.fromEnvelope` / `Avc12SnapshotFrame.fromEnvelope`,
//     inbound_frame.dart), then streams them behind the SAME `SessionTransport`
//     port.
//
// Both fold through the UNCHANGED `reduce` (via `foldTransport`). The proof: the
// two normalized view-states are BYTE-IDENTICAL — swapping the transport needs no
// reducer/UI change. The double lives in `test/` (never `lib/`): it is a test-only
// live adapter, exactly the SC-011 seam.
//
// TDD posture (LAW — authored RED-first). The test-only live adapter double
// `test/support/live_control_transport.dart` is NOT authored yet — the sanctioned
// RED for T093 ("may fail only on the not-yet-written test-double"). The import
// below fails to resolve TODAY; authoring the ~40-line double turns this green
// with ZERO change to the reducer / ports / UI (that is the whole point of SC-011).
//
// The API this suite pins for the double (test-only, never in lib/):
//   final class LiveControlTransport implements SessionTransport {
//     LiveControlTransport(List<Object> wireEnvelopes);   // SessionEvent|StateSnapshot
//     @override Stream<InboundFrame> frames();            // decode via .fromEnvelope
//   }
//
// Purity: pure Dart. The pure package permits `Stream`/`Future` on the transport
// surface (the forbidden construct is dart:async in the REDUCE path, not here) and
// value-type envelope construction. No wall-clock, no entropy, no network.

import 'package:test/test.dart';

// The AVC envelope value types decoded off the wire (scoped to avoid the
// `PresentationMode` / `SessionOutcome` name clash with avc_session's view-state
// enums). `EventType` is the GENERATED closed registry enum (registries barrel);
// `EventClass` / `ControlHealth` are the inline envelope enums.
import 'package:avc_contracts/envelopes/envelopes.dart'
    show SessionEvent, StateSnapshot, EventClass, ControlHealth;
import 'package:avc_contracts/registries/registries.dart' show EventType;
import 'package:avc_adapters_fixture/avc_adapters_fixture.dart';
import 'package:avc_session/avc_session.dart';

// RED-first: the test-only live-transport double (the T093 impl step) is not
// authored yet. This is the sanctioned "not-yet-written test-double" failure mode.
import 'support/live_control_transport.dart';

/// The ordered scenario, built the FIXTURE/loader way (flat `InboundFrame`
/// constructors). It walks a real arc to `speaking`: the media gate opens
/// (`media_authorized` under healthy control ⇒ `capture_authorized`), a user
/// command is accepted (⇒ `processing`), a transcript segment streams (⇒
/// `speaking`), then an AVC-12 snapshot fixes the recovery cursor. Producers are
/// the approved `broker` so the frames match the envelope-derived ones exactly.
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
        producer: 'broker',
      ),
      Avc12SnapshotFrame(
        stateRevision: 1,
        lastEventSequence: 3,
        controlHealth: 'healthy',
      ),
    ];

/// The SAME scenario expressed as decoded AVC envelopes — the shape a LIVE WSS
/// control transport decodes off the wire before adapting to frames. Only
/// registry-valid `EventType`s are used (the closed wire vocabulary). The
/// `LiveControlTransport` double converts these via `.fromEnvelope`.
List<Object> _wireEnvelopes() => <Object>[
      const SessionEvent(
        eventId: 'e-1',
        sequence: 1,
        eventType: EventType.mediaAuthorized,
        eventClass: EventClass.authoritative,
        producer: 'broker',
      ),
      const SessionEvent(
        eventId: 'e-2',
        sequence: 2,
        eventType: EventType.commandAccepted,
        eventClass: EventClass.authoritative,
        producer: 'broker',
      ),
      const SessionEvent(
        eventId: 'e-3',
        sequence: 3,
        eventType: EventType.transcriptSegment,
        eventClass: EventClass.observation,
        producer: 'broker',
      ),
      const StateSnapshot(
        logicalSessionId: 'sess-1',
        lastEventSequence: 3,
        stateRevision: 1,
        controlHealth: ControlHealth.healthy,
      ),
    ];

/// Fold the fixture path → normalized view-state (the v1 binding).
Future<NormalizedViewState> _foldFixture() async {
  final FixtureScenarioTransport transport = FixtureScenarioTransport(
    frames: _fixtureFrames(),
    clock: VirtualClock(start: DateTime.utc(2026)),
  );
  final SessionState state = await foldTransport(transport);
  return state.viewState;
}

/// Fold the LIVE path (the swapped-in transport) → normalized view-state.
Future<NormalizedViewState> _foldLive() async {
  final SessionTransport transport = LiveControlTransport(_wireEnvelopes());
  final SessionState state = await foldTransport(transport);
  return state.viewState;
}

void main() {
  group('SC-011 — a live transport behind SessionTransport needs zero '
      'reducer/UI change', () {
    test('the live double binds the EXISTING SessionTransport port', () {
      final SessionTransport live = LiveControlTransport(_wireEnvelopes());
      expect(live, isA<SessionTransport>(),
          reason: 'the swapped-in transport implements the same port — no new '
              'seam, no reducer/UI change');
    });

    test('folding the SAME scenario through the fixture and the live transport '
        'yields a BYTE-IDENTICAL normalized view-state', () async {
      final NormalizedViewState viaFixture = await _foldFixture();
      final NormalizedViewState viaLive = await _foldLive();
      expect(viaLive.toCanonical(), equals(viaFixture.toCanonical()),
          reason: 'the SAME pure reduce() folds both — swapping the transport '
              'changes nothing downstream (SC-011)');
    });

    test('the live fold reaches a real streamed state (speaking) through the '
        'unchanged reducer', () async {
      final NormalizedViewState viaLive = await _foldLive();
      expect(viaLive.mediaState, 'speaking',
          reason: 'the envelope-decode path drove media_authorized → '
              'command_accepted → transcript_segment to speaking');
      expect(viaLive.controlState, ControlState.healthy);
    });

    test('the live transport is itself deterministic — two folds are '
        'byte-identical', () async {
      final NormalizedViewState a = await _foldLive();
      final NormalizedViewState b = await _foldLive();
      expect(a.toCanonical(), equals(b.toCanonical()));
    });
  });
}
