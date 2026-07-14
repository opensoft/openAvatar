/// avc_adapters_fixture — PURE Dart fixture-adapter package.
///
/// Public surface:
///   * `fixture_scenario_transport.dart` — `FixtureScenarioTransport`
///     (SessionTransport binding) + the deterministic `VirtualClock` /
///     `DeterministicIdSource` seams (T027);
///   * `fixture_command_sink.dart` — `FixtureCommandSink` (CommandSink binding)
///     scripting accepted/rejected/conflict with `command_id` idempotency (T027).
///
/// Deterministic by law: no wall-clock reads, no unseeded randomness, no network
/// I/O (see the determinism guard, T006).
library;

export 'fixture_command_sink.dart';
export 'fixture_scenario_transport.dart';
