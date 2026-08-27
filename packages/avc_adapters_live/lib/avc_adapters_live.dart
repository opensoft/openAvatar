/// avc_adapters_live — PURE Dart. The LIVE realization of the `SessionTransport`
/// port (`qualify-avatar-live-voice` §6.4.3).
///
/// Public surface:
///   * `live_session_transport.dart` — `LiveSessionTransport`, the live
///     realization of the EXISTING `SessionTransport` port, plus the
///     `MediaAuthorization` barrier and the 5,000 ms `revocationCeiling`;
///   * `sideband_seam.dart` — the injected `SidebandConnector` / `MonotonicClock`
///     seams through which this package reaches the wire and the clock (it owns
///     neither);
///   * `provider_event_mapping.dart` — the provider realtime event → AVC-04 port
///     event mapping table, and the two-event outbound allowlist;
///   * `latency_recorder.dart` — AVC-10 marker capture and sample emission;
///   * `avc_09_adapter_descriptor.dart` / `avc_10_latency_sample.dart` — the
///     Dart bindings for the two schemas that joined the kernel set at
///     contract-v1.46 and had none;
///   * `live_adapter_registration.dart` — this adapter's AVC-09 descriptor,
///     `status: candidate`;
///   * `live_transport_refusal.dart` — the typed fail-closed refusal vocabulary.
///
/// THE CONSTITUTIONAL PROPERTIES, in one place:
///
///   1. ZERO REDUCER OR UI CHANGE. The transport implements the same one-method
///      port the fixture transport implements and emits the same `InboundFrame`
///      union through the same `.fromEnvelope` seam. Nothing above the port
///      moves. Proven by `test/zero_reducer_change_test.dart`, which folds one
///      scenario through both transports and asserts the normalized view-states
///      are byte-identical.
///   2. NO KEY. The transport authenticates with an AVC-02 grant object and its
///      short-lived, broker-scoped `control_credential`. No field, parameter or
///      code path can hold a provider key, and the adapter refuses to start
///      under either non-conforming custody mode.
///   3. NO SOCKET ON THE OWNED SURFACE. `lib/` reaches the wire only through the
///      injected `SidebandConnector`, so gate (vii) stays green unmodified.
///   4. FAIL-CLOSED ON EVERY AMBIGUITY. Malformed JSON, an unknown event type,
///      an unmapped provider event, a regressing sequence, an observation
///      claiming to authorize media, an expired lease — each is a named,
///      typed refusal, never a guess.
///   5. NO PERCENTILES. The client emits raw markers and the plain
///      marker-difference intervals. Readers derive.
library;

export 'avc_09_adapter_descriptor.dart';
export 'avc_10_latency_sample.dart';
export 'latency_recorder.dart';
export 'live_adapter_registration.dart';
export 'live_session_transport.dart';
export 'live_transport_refusal.dart';
export 'provider_event_mapping.dart';
export 'sideband_seam.dart';
