/// avc_session — PURE Dart session-core package.
///
/// Public surface so far:
///   * `ports.dart` — the five injected-seam ports (Clock, IdSource,
///     SessionTransport, CommandSink, MediaTransport) + the Command/CommandResult
///     value types (T025, contracts/ports.md);
///   * `inbound_frame.dart` — the ordered `InboundFrame` reducer-input union
///     (data-model §3; enriched by US1 T034–T036).
///
/// The synchronous reducer + the deriveAvatarState selector land in US1. This
/// package is deterministic by law: no wall-clock reads, no unseeded randomness,
/// no network I/O (see the determinism guard, T006).
library;

export 'inbound_frame.dart';
export 'ports.dart';
