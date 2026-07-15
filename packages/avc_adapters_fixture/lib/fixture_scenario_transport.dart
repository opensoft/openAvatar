// Fixture scenario transport + deterministic clock/id seams (T027 — Phase 2
// Foundational; FR-014, contracts/ports.md).
//
// FixtureScenarioTransport binds SessionTransport to an ordered, in-memory
// scenario (already-parsed InboundFrames — the loader / caller owns the file
// read + parse). It replays the frames IN ORDER on a VIRTUAL Clock, advancing
// the clock one fixed step per emitted frame so the replay timeline is fully
// deterministic. A live WSS control transport later swaps in behind the same
// SessionTransport port with zero reducer/UI change (SC-011).
//
// VirtualClock + DeterministicIdSource are the deterministic bindings of the
// Clock / IdSource ports: neither reads a wall clock nor draws ambient
// randomness (the determinism guard scans this package). VirtualClock is seeded
// with a fixed instant and advanced only by the adapter; DeterministicIdSource
// emits a fixed sequence.
//
// Purity: pure Dart. `Stream` (dart:async) is the transport's async surface —
// the forbidden construct is dart:async in the REDUCE path, not here. No
// wall-clock, no entropy, no network — safe in the pure package.
library;

import 'package:avc_session/avc_session.dart';

/// A deterministic [Clock] seeded with a fixed instant and advanced only by the
/// fixture adapter. Never reads a wall clock.
final class VirtualClock implements Clock {
  VirtualClock({
    DateTime? start,
    this.step = const Duration(milliseconds: 1),
  }) : _current = start ?? _defaultStart;

  /// A fixed default epoch (UTC) — a constant, never a wall-clock read.
  static final DateTime _defaultStart = DateTime.utc(2026);

  /// The fixed increment applied on each [advance].
  final Duration step;

  DateTime _current;

  @override
  DateTime now() => _current;

  /// Advance the virtual clock by [by], or by the fixed [step] when omitted.
  void advance([Duration? by]) {
    _current = _current.add(by ?? step);
  }
}

/// A deterministic [IdSource] emitting a fixed sequence (`<prefix>0`, `<prefix>1`,
/// …). Never uses randomness.
final class DeterministicIdSource implements IdSource {
  DeterministicIdSource({this.prefix = 'id-'});

  /// The id prefix (the counter is appended).
  final String prefix;

  int _counter = 0;

  @override
  String next() => '$prefix${_counter++}';
}

/// Replays an ORDERED, in-memory scenario of [InboundFrame]s through the
/// [SessionTransport] port, advancing a [VirtualClock] one [VirtualClock.step]
/// per emitted frame. The frames are emitted verbatim (never reshaped).
final class FixtureScenarioTransport implements SessionTransport {
  FixtureScenarioTransport({
    required List<InboundFrame> frames,
    required this.clock,
  }) : _frames = List<InboundFrame>.unmodifiable(frames);

  final List<InboundFrame> _frames;

  /// The virtual clock this transport advances one step per emitted frame
  /// (read-only reference to the injected clock).
  final VirtualClock clock;

  @override
  Stream<InboundFrame> frames() async* {
    for (final InboundFrame frame in _frames) {
      clock.advance();
      yield frame;
    }
  }
}
