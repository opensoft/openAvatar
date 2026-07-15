/// avc_contracts — PURE Dart contracts package.
///
/// Public surface:
///   * `registries/` — the nine closed registry enums GENERATED from the
///     vendored registry YAML (T017, `tool/gen_contracts.dart --check`).
///   * `envelopes/` — the ~8 hand-written sealed AVC envelope value types with
///     value equality + JSON round-trip (T018).
///
/// The content-addressed contract assets land via their own surface (assets/);
/// the single fixture loader (T024) is `fixtures/`. This barrel keeps the
/// package importable as `package:avc_contracts/avc_contracts.dart`.
library;

export 'envelopes/envelopes.dart';
export 'fixtures/fixtures.dart';
export 'registries/registries.dart';
