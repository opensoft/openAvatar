/// avc_session — PURE Dart session-core package.
///
/// Public surface:
///   * `ports.dart` — the five injected-seam ports (Clock, IdSource,
///     SessionTransport, CommandSink, MediaTransport) + the Command/CommandResult
///     value types (T025, contracts/ports.md);
///   * `inbound_frame.dart` — the ordered `InboundFrame` reducer-input union,
///     built on the avc_contracts AVC envelopes (data-model §3; T035);
///   * `session_state.dart` — `SessionState`, the normalized view-state, and the
///     `Effect` descriptor union (data-model §4–5; T034);
///   * `reduce.dart` — the pure, synchronous session-core reducer + the snapshot
///     buffer capacity (contracts/session-core.md; T036);
///   * `derive_avatar_state.dart` — the pure avatar-state selector (data-model
///     §6; T037 M0 subset).
///   * `m0_replay.dart` — the M0 replay entrypoint (`m0FramesFromSeed` +
///     `foldTransport`) folding a vendored deterministic seed through the
///     fixture-replay / injected-clock seam (data-model §3; T038).
///
/// This package is deterministic by law: no wall-clock reads, no unseeded
/// randomness, no network I/O (see the determinism guard, T006).
library;

export 'derive_avatar_state.dart';
export 'inbound_frame.dart';
export 'm0_replay.dart';
export 'ports.dart';
export 'reduce.dart';
export 'session_state.dart';
