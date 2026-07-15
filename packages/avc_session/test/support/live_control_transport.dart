// Test-only live-transport double (T093 — US6 / Phase 8; FR-035 / SC-011).
//
// SC-011 / FR-035 (settled law): a live transport substituted behind the EXISTING
// `SessionTransport` port compiles and passes the offline suite with ZERO changes
// to the session-core reducer or the UI. This double stands in for a future live
// WSS control transport: it takes decoded AVC-04 / AVC-12 wire ENVELOPES
// (`SessionEvent` / `StateSnapshot`) and adapts each to an `InboundFrame` through
// the EXISTING live-transport seam (`Avc04EventFrame.fromEnvelope` /
// `Avc12SnapshotFrame.fromEnvelope`, inbound_frame.dart), then streams them behind
// the SAME `SessionTransport` port the fixture transport binds.
//
// It lives in `test/support/` (NEVER `lib/`): it is a TEST-ONLY live adapter —
// exactly the SC-011 seam. Authoring it needs ZERO change to the reducer, the
// ports, or the UI — that zero-change swap IS the proof (transport_swap_test.dart).
//
// Purity: pure Dart. `Stream` (dart:async) is the transport's async surface — the
// forbidden construct is dart:async in the REDUCE path, not the transport. No
// wall-clock, no entropy, no network — the "live" wire is an in-memory envelope
// list, so the double stays deterministic (two folds are byte-identical).
library;

import 'package:avc_contracts/envelopes/envelopes.dart'
    show SessionEvent, StateSnapshot;
import 'package:avc_session/avc_session.dart'
    show
        Avc04EventFrame,
        Avc12SnapshotFrame,
        InboundFrame,
        SessionTransport;

/// A test-only live control transport: decodes an ordered list of AVC wire
/// envelopes (`SessionEvent` | `StateSnapshot`) into `InboundFrame`s via the
/// existing `.fromEnvelope` seam and streams them behind the SAME
/// [SessionTransport] port the v1 fixture transport binds. The swap needs no
/// reducer / port / UI change (SC-011).
final class LiveControlTransport implements SessionTransport {
  LiveControlTransport(List<Object> wireEnvelopes)
      : _wireEnvelopes = List<Object>.unmodifiable(wireEnvelopes);

  /// The ordered wire envelopes a live WSS transport would decode off the wire.
  /// Each is a `SessionEvent` (AVC-04) or a `StateSnapshot` (AVC-12).
  final List<Object> _wireEnvelopes;

  @override
  Stream<InboundFrame> frames() async* {
    for (final Object envelope in _wireEnvelopes) {
      switch (envelope) {
        case final SessionEvent event:
          yield Avc04EventFrame.fromEnvelope(event);
        case final StateSnapshot snapshot:
          yield Avc12SnapshotFrame.fromEnvelope(snapshot);
        default:
          throw ArgumentError(
            'LiveControlTransport: unsupported wire envelope '
            '${envelope.runtimeType} — only SessionEvent (AVC-04) and '
            'StateSnapshot (AVC-12) decode through the live-transport seam.',
          );
      }
    }
  }
}
