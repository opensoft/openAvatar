/// avc_adapters_fixture — PURE Dart fixture-adapter package (Phase 1 scaffold).
///
/// The fixture-replay transport + command sink over a virtual Clock and
/// deterministic IdSource land in later phases (T027). This placeholder keeps
/// the package importable and the workspace analyzable. Deterministic by law:
/// no wall-clock reads, no unseeded randomness, no network I/O (see the
/// determinism guard, T006).
library;
