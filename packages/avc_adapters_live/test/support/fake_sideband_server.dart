// A REAL local WebSocket server standing in for the broker sideband + the
// provider's relayed realtime events (§6.4.3 test support).
//
// WHY A REAL SERVER AND NOT A STREAM DOUBLE. The adapter's whole job is to be
// correct against a wire, so the tests drive it across one: an actual
// `HttpServer` on loopback, an actual WebSocket upgrade, actual JSON text
// frames. That exercises the framing, the upgrade handshake, the credential
// header, ordering under real async delivery, and close semantics — none of
// which an in-memory `Stream<String>` would touch.
//
// WHY THIS LIVES IN `test/`. Gate (vii) `production_boundary_gate` scans
// `packages/*/lib/**` and forbids `WebSocket`, `HttpServer` and friends on the
// owned, production-shippable surface. Test code is NOT shipped and is NOT
// scanned — which is exactly the split the adapter's seam design is built for:
// the protocol lives in `lib/`, the socket lives here, and the gate stays green
// with no change to it.
//
// WHAT IT DOES NOT DO. It is not a provider. It performs no SDP negotiation,
// runs no model, and produces no audio. It replays a SCRIPT of messages in the
// documented shapes so the adapter's decode, mapping, ordering and refusal
// paths can be driven deterministically. See the PR body for the precise list
// of what the fake proves and what only a real provider can.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:avc_adapters_live/avc_adapters_live.dart';

/// A scripted fake sideband: a real WebSocket server that replays [script] to
/// the client in order and records everything the client sends back.
final class FakeSidebandServer {
  FakeSidebandServer._(this._server, this._script, this.expectedCredential);

  final HttpServer _server;
  final List<Object> _script;

  /// The credential the client must present. A mismatch is rejected before the
  /// upgrade, so the test can prove the adapter actually sends the grant's
  /// credential and not something else.
  final String expectedCredential;

  final List<Map<String, Object?>> _received = <Map<String, Object?>>[];
  final Completer<void> _clientConnected = Completer<void>();

  WebSocket? _socket;

  /// Every JSON message the client sent, in order.
  List<Map<String, Object?>> get received =>
      List<Map<String, Object?>>.unmodifiable(_received);

  /// The `wss_url` to put on the AVC-02 grant. (Loopback `ws://`, since the
  /// test is not exercising TLS.)
  String get url => 'ws://127.0.0.1:${_server.port}/sideband';

  /// Resolves once the client has connected and been accepted.
  Future<void> get clientConnected => _clientConnected.future;

  /// Start a server that replays [script].
  ///
  /// Each script entry is either a `Map` (sent as JSON) or a
  /// [FakeServerAction].
  static Future<FakeSidebandServer> start({
    required List<Object> script,
    String expectedCredential = 'ctrl-cred-abc',
  }) async {
    final HttpServer server = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    final FakeSidebandServer fake =
        FakeSidebandServer._(server, script, expectedCredential);
    unawaited(fake._serve());
    return fake;
  }

  Future<void> _serve() async {
    await for (final HttpRequest request in _server) {
      final String? auth = request.headers.value(HttpHeaders.authorizationHeader);
      if (auth != 'Bearer $expectedCredential') {
        request.response.statusCode = HttpStatus.unauthorized;
        await request.response.close();
        continue;
      }
      final WebSocket socket = await WebSocketTransformer.upgrade(request);
      _socket = socket;
      if (!_clientConnected.isCompleted) {
        _clientConnected.complete();
      }

      socket.listen(
        (Object? data) {
          if (data is String) {
            final Object? decoded = jsonDecode(data);
            if (decoded is Map<String, Object?>) {
              _received.add(decoded);
            }
          }
        },
        onDone: () {},
        onError: (Object _) {},
      );

      await _replay(socket);
    }
  }

  Future<void> _replay(WebSocket socket) async {
    for (final Object entry in _script) {
      if (entry is FakeServerAction) {
        switch (entry.kind) {
          case FakeServerActionKind.closeAbruptly:
            // Close carrying NO application status code (the peer observes
            // 1005 "no status received"). 1006 itself cannot be sent — it is a
            // reserved code a stack synthesizes locally for a dropped
            // connection — so this is the closest a WebSocket peer can come to
            // "the channel ended without telling you anything". That is the
            // property under test: the client is given no application-level
            // terminal and must not invent one.
            await socket.close();
            return;
          case FakeServerActionKind.closeCleanly:
            await socket.close(1000);
            return;
          case FakeServerActionKind.awaitClientMessage:
            await _waitForReceived(entry.count);
            // Dart 3 switch statements do not fall through and do not require
            // a terminating `break` — these two `break`s are redundant to the
            // compiler. They are here because a reviewer read this switch as
            // unintended fallthrough, and test-support code should not need a
            // language-version argument to be read correctly.
            break;
          case FakeServerActionKind.sendRaw:
            socket.add(entry.raw!);
            break;
        }
        continue;
      }
      socket.add(jsonEncode(entry));
      // Yield so delivery order is observable rather than coalesced.
      await Future<void>.delayed(Duration.zero);
    }
    await socket.close(1000);
  }

  /// Block until the client has sent at least [count] messages, or the timeout
  /// elapses.
  ///
  /// A test asserting on what the client SENT must wait for the server to have
  /// actually observed it: the client's send and the server's read are separate
  /// async events, and asserting the instant the client's stream completes is a
  /// race that passes or fails on scheduling.
  Future<void> waitForReceived(
    int count, {
    Duration timeout = const Duration(seconds: 5),
  }) async {
    final DateTime deadline = DateTime.now().add(timeout);
    while (_received.length < count && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  Future<void> _waitForReceived(int count) => waitForReceived(count);

  Future<void> stop() async {
    await _socket?.close();
    await _server.close(force: true);
  }
}

/// A non-message step in a server script.
enum FakeServerActionKind {
  /// Close with an abnormal 1006 — F0 observed exactly this from the provider
  /// ~2.2 s after an accepted hangup, and recorded that a bare 1006 is
  /// indistinguishable from a network blip.
  closeAbruptly,

  /// Close cleanly (1000).
  closeCleanly,

  /// Block until the client has sent at least N messages.
  awaitClientMessage,

  /// Send a raw, unparsed string (used to drive the malformed-JSON refusal).
  sendRaw,
}

/// One non-message step.
final class FakeServerAction {
  const FakeServerAction.closeAbruptly()
      : kind = FakeServerActionKind.closeAbruptly,
        count = 0,
        raw = null;

  const FakeServerAction.closeCleanly()
      : kind = FakeServerActionKind.closeCleanly,
        count = 0,
        raw = null;

  const FakeServerAction.awaitClientMessage(this.count)
      : kind = FakeServerActionKind.awaitClientMessage,
        raw = null;

  const FakeServerAction.sendRaw(this.raw)
      : kind = FakeServerActionKind.sendRaw,
        count = 0;

  final FakeServerActionKind kind;
  final int count;
  final String? raw;
}

// ---------------------------------------------------------------------------
// The socket-backed connector — the binding the EMBEDDER supplies in
// production, realized here over a real WebSocket.
// ---------------------------------------------------------------------------

/// A [SidebandConnector] backed by a real WebSocket.
///
/// This is the ~20 lines of platform glue the shipped package deliberately does
/// NOT contain. It presents the AVC-02 grant's short-lived control credential
/// as a bearer token and hands back the duplex channel.
final class WebSocketSidebandConnector implements SidebandConnector {
  const WebSocketSidebandConnector();

  @override
  Future<SidebandConnection> connect({
    required String wssUrl,
    required String controlCredential,
  }) async {
    final WebSocket socket = await WebSocket.connect(
      wssUrl,
      headers: <String, Object>{
        HttpHeaders.authorizationHeader: 'Bearer $controlCredential',
      },
    );
    return _WebSocketSidebandConnection(socket);
  }
}

final class _WebSocketSidebandConnection implements SidebandConnection {
  _WebSocketSidebandConnection(this._socket);

  final WebSocket _socket;

  @override
  Stream<String> get messages =>
      _socket.where((Object? d) => d is String).cast<String>();

  @override
  void send(String message) => _socket.add(message);

  @override
  Future<void> close() => _socket.close();
}

/// A connector that always fails — drives the [SidebandUnavailable] refusal.
final class UnreachableSidebandConnector implements SidebandConnector {
  const UnreachableSidebandConnector();

  @override
  Future<SidebandConnection> connect({
    required String wssUrl,
    required String controlCredential,
  }) async =>
      throw const SocketException('refused');
}

// ---------------------------------------------------------------------------
// A deterministic monotonic clock for marker assertions.
// ---------------------------------------------------------------------------

/// A [MonotonicClock] the test advances by hand.
///
/// Markers become exact, so the suite asserts real values and orderings instead
/// of sleeping and hoping — and a marker-ordering bug fails deterministically
/// rather than flaking.
final class ScriptedMonotonicClock implements MonotonicClock {
  ScriptedMonotonicClock({num start = 0}) : _now = start;

  num _now;

  void advance(num ms) => _now += ms;

  void set(num ms) => _now = ms;

  @override
  num elapsedMs() => _now;

  @override
  ClockDescription describe() => const ClockDescription(
        source: 'monotonic',
        quality: 'trusted',
        resolutionMs: 1,
      );
}
