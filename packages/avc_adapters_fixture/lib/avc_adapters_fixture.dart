/// avc_adapters_fixture — PURE Dart fixture-adapter package.
///
/// Public surface:
///   * `fixture_scenario_transport.dart` — `FixtureScenarioTransport`
///     (SessionTransport binding) + the deterministic `VirtualClock` /
///     `DeterministicIdSource` seams (T027);
///   * `fixture_command_sink.dart` — `FixtureCommandSink` (CommandSink binding)
///     scripting accepted/rejected/conflict with `command_id` idempotency (T027);
///   * `media_preflight.dart` — `FixtureMediaPreflight`, the fail-closed binding
///     of the interface-only `MediaTransport` port (T094);
///   * `fixture_closed_defaults.dart` — the fixture-adapter-held closed-default
///     set (mirrors the vendored interface-lock; gate viii cross-checks it, T097).
///
/// Deterministic by law: no wall-clock reads, no unseeded randomness, no network
/// I/O (see the determinism guard, T006).
library;

export 'fixture_closed_defaults.dart';
export 'fixture_command_sink.dart';
export 'fixture_scenario_transport.dart';
export 'media_preflight.dart';
