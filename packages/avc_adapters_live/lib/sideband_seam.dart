// The sideband seam — how `avc_adapters_live` reaches the wire WITHOUT owning
// a socket (§6.4.3).
//
// WHY A SEAM AND NOT A SOCKET. Gate (vii) `production_boundary_gate` scans the
// OWNED, PRODUCTION-SHIPPABLE surface — every `packages/*/lib/**/*.dart` — and
// fails on the precise identifiers of a socket connect, an HTTP client
// constructor, a peer-connection or media-capture API, a provider host, or a
// credential literal. (Those identifiers are deliberately not spelled out in
// this comment: the gate matches the literal text, and it is right to, so a file
// that merely DISCUSSES them is a file that could have used them.) That gate is
// not an obstacle to route around; it is the repo's statement that the shipped
// client opens no socket of its own accord. The determinism guard states the
// remedy in its own failure message: "move network use behind a seam".
//
// So this package's `lib/` holds the ENTIRE protocol — the message framing, the
// envelope decode, the provider-event mapping, the ordering rules, the
// fail-closed refusals and the marker capture — and reaches the wire only
// through [SidebandConnector], which the EMBEDDER binds. The transport is
// therefore testable against a REAL local server (the tests bind a real
// socket-backed connector from `test/`, which the gate does not scan because
// test code is not shipped) while the shipped surface stays clean and the gate
// stays green UNMODIFIED.
//
// WHAT RIDES THE SIDEBAND. The AVC-02 grant's `control_channel` is the single
// ordered stream into the reducer: authoritative AVC-04 events and AVC-12
// snapshots from the broker/control API, and the provider's realtime events
// surfaced onto the same ordered log as OBSERVATION-class events. One log, one
// monotonic sequence — the client never invents an ordering of its own.
//
// Purity: pure Dart. `Stream`/`Future` are the transport's async surface; the
// forbidden construct is `dart:async` in the REDUCE path, not here. This file
// names no socket class and opens nothing.
library;

/// One inbound text frame lifted off the sideband, in arrival order.
///
/// Deliberately a `String`, not a decoded map: decoding is the adapter's job
/// and must fail closed inside the adapter, where the refusal is observable and
/// tested — not in whatever glue happens to bind the socket.
typedef SidebandMessage = String;

/// An open sideband connection.
///
/// The connector hands one back after it has connected and authenticated. The
/// adapter never learns how that happened.
abstract interface class SidebandConnection {
  /// Inbound messages in arrival order. The adapter treats this order as the
  /// wire order and re-checks the kernel's monotonic `sequence` on top of it.
  Stream<SidebandMessage> get messages;

  /// Send one outbound message (a heartbeat, an AVC-11 command, or a provider
  /// client event such as an interruption).
  void send(SidebandMessage message);

  /// Close the connection and release the socket.
  Future<void> close();
}

/// The injected seam that opens the sideband.
///
/// The adapter calls this with the AVC-02 grant's `control_channel.wss_url` and
/// its short-lived `control_credential` — NEVER a provider key, which by
/// constitution never reaches the client at all (AVC-09
/// `authorization_mode: broker_held_server_key`).
abstract interface class SidebandConnector {
  /// Open and authenticate a sideband connection to [wssUrl] using
  /// [controlCredential].
  ///
  /// Throws to fail the session closed; the adapter turns any throw into a
  /// [SidebandUnavailable] refusal rather than degrading to an ungoverned path.
  Future<SidebandConnection> connect({
    required String wssUrl,
    required String controlCredential,
  });
}

/// A monotonic time source for AVC-10 markers.
///
/// AVC-10 markers are offsets from an opaque `monotonic_origin`, so what is
/// needed is elapsed time that never steps backwards — NOT a wall clock. A
/// `system_wall` or `unsynchronized` sample is recordable but can never carry a
/// gated percentile, because a wall clock that steps mid-session makes an
/// interval unreadable.
///
/// This is a seam for the same reason the sideband is: the shipped surface
/// takes its time from an injected source, so a test can drive markers to exact
/// values and assert ordering and monotonicity rather than sleep and hope.
abstract interface class MonotonicClock {
  /// Milliseconds elapsed since this clock's origin. MUST be non-decreasing.
  num elapsedMs();

  /// How this clock should be described in an AVC-10 sample's `clock` block.
  ClockDescription describe();
}

/// How a [MonotonicClock] describes itself into an AVC-10 `clock` block.
final class ClockDescription {
  const ClockDescription({
    required this.source,
    required this.quality,
    this.resolutionMs,
  });

  /// One of the AVC-10 `clock.source` wire values.
  final String source;

  /// One of the AVC-10 `clock.quality` wire values.
  final String quality;

  final num? resolutionMs;
}

/// A [MonotonicClock] backed by a `Stopwatch`.
///
/// `Stopwatch` is a monotonic elapsed-time source, not a wall clock: it reads
/// no `DateTime.now` and draws no entropy, so it is safe on the shipped surface
/// and cannot step backwards when the system clock is adjusted mid-session.
final class StopwatchMonotonicClock implements MonotonicClock {
  StopwatchMonotonicClock() : _stopwatch = Stopwatch()..start();

  final Stopwatch _stopwatch;

  @override
  num elapsedMs() => _stopwatch.elapsedMicroseconds / 1000.0;

  @override
  ClockDescription describe() => const ClockDescription(
        source: 'monotonic',
        quality: 'trusted',
        resolutionMs: 0.001,
      );
}
