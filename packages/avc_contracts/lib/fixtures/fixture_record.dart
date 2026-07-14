// The normalized fixture record shape (T023 — Phase 2 Foundational).
//
// One common in-memory shape (data-model §2) produced by the SINGLE loader
// (T024, locked decision 6) from BOTH released on-disk fixture formats — the
// contract-v1.7 conformance `index.yaml` `cases` and the contract-v1.8
// UI-example fixtures — WITHOUT rewriting either file into the other's shape.
//
//   FixtureRecord {
//     id           : String            // case_id (index.yaml) | fixture_id (UI-example)
//     source       : FixtureSource     // conformanceIndex | uiExample
//     evidence_ids : List<String>      // [evidence_id] (TEST-*) | evidence_ids (AFU-*)
//     expectation  : Expectation       // tagged union (below)
//     payload      : FixturePayload    // instance | candidate | inputs+canonical
//   }
//
// Purity: pure Dart, no imports. These are plain immutable value types over
// already-parsed documents (`Object?` / `Map` — a YamlMap satisfies `Map`); the
// caller owns the file read + YAML parse (mirrors lib/afuv/afuv_rules.dart). No
// wall-clock, no entropy, no network — safe in the pure package.
library;

/// Which released on-disk format a record was normalized from.
enum FixtureSource {
  /// The contract-v1.7 conformance index (`fixtures/index.yaml` `cases`).
  conformanceIndex,

  /// A contract-v1.8 UI-example fixture (`examples/avatar-first-ui/fixtures/*`).
  uiExample,
}

/// The declared expectation of a fixture — a tagged union with EXACTLY one
/// variant per record (data-model §2). Sealed so a `switch` over it is
/// exhaustive.
sealed class Expectation {
  const Expectation();
}

/// `index.yaml` `expect: valid` — the instance MUST validate clean against
/// [targetSchema] (gate i Lane 1). Carries the target schema file only.
final class SchemaValid extends Expectation {
  const SchemaValid({required this.targetSchema});

  /// The target `*.schema.yaml` file the instance is validated against.
  final String targetSchema;

  @override
  String toString() => 'SchemaValid(target: $targetSchema)';
}

/// `index.yaml` `expect: invalid` — the instance MUST be rejected by
/// [targetSchema] (gate i Lane 1). Carries the target schema file + the
/// declared conformance [conformanceClass] (one of the eight: valid | invalid |
/// boundary | compatibility | unknown-field | unknown-authority | redaction |
/// adversarial).
final class SchemaInvalid extends Expectation {
  const SchemaInvalid({
    required this.targetSchema,
    required this.conformanceClass,
  });

  /// The target `*.schema.yaml` file the instance is validated against.
  final String targetSchema;

  /// The declared conformance class (why the instance is invalid).
  final String conformanceClass;

  @override
  String toString() =>
      'SchemaInvalid(target: $targetSchema, class: $conformanceClass)';
}

/// A contract-v1.8 UI-example NEGATIVE (`expect_error: AFUV-*`) — the bounded
/// AFUV port (gate i Lane 2) MUST fire exactly [rule].
final class ExpectError extends Expectation {
  const ExpectError({required this.rule});

  /// The single declared `AFUV-*` rule code that must fire.
  final String rule;

  @override
  String toString() => 'ExpectError(rule: $rule)';
}

/// A contract-v1.8 UI-example POSITIVE/COMPATIBILITY seed — a deterministic
/// [viewState] + [records] projection (deterministic seeds) or, for a
/// compatibility seed with no declared `expected` block, both null (a
/// validate-clean scenario seed). Not a schema-lane input (data-model §2
/// Lane-2 carve-out).
final class ExpectedViewState extends Expectation {
  const ExpectedViewState({this.viewState, this.records});

  /// The declared canonical view-state (`expected.view_state`), or null for a
  /// compatibility seed that declares no expected projection.
  final Map<String, Object?>? viewState;

  /// The declared canonical records (`expected.records`), or null for a
  /// compatibility seed.
  final List<Object?>? records;

  @override
  String toString() =>
      'ExpectedViewState(viewState: ${viewState == null ? 'null' : 'present'})';
}

/// The raw fixture payload — a tagged union of the three released payload
/// shapes (data-model §2), preserved verbatim so neither format is rewritten.
sealed class FixturePayload {
  const FixturePayload();
}

/// The raw AVC message from an `index.yaml` case (`instance:`).
final class InstancePayload extends FixturePayload {
  const InstancePayload({required this.instance});

  /// The raw AVC message, preserved as parsed (never reshaped).
  final Map<String, Object?> instance;
}

/// The raw UI-profile candidate from a negative / compatibility fixture
/// (`candidate:`), preserved as the parsed node (`Map`/`List`/scalar/null) —
/// consumed by the bounded AFUV port (lib/afuv/afuv_rules.dart), which itself
/// takes an already-parsed `Object?`.
final class CandidatePayload extends FixturePayload {
  const CandidatePayload({required this.candidate});

  /// The raw `candidate` node, preserved as parsed.
  final Object? candidate;
}

/// The `inputs:` + `canonical:` triple of a deterministic seed, preserved
/// verbatim — never flattened into an `instance` (locked decision 6).
final class SeedPayload extends FixturePayload {
  const SeedPayload({required this.inputs, required this.canonical});

  /// The seed's fixed clock/ids/font/locale/platform inputs.
  final Map<String, Object?> inputs;

  /// The canonical AVC command/event/snapshot inputs folded to the view-state.
  final Map<String, Object?> canonical;
}

/// One normalized fixture record — the ONE loader output (locked decision 6).
final class FixtureRecord {
  const FixtureRecord({
    required this.id,
    required this.source,
    required this.evidenceIds,
    required this.expectation,
    required this.payload,
  });

  /// `case_id` (index.yaml) | `fixture_id` (UI-example).
  final String id;

  /// Which released on-disk format this record was normalized from.
  final FixtureSource source;

  /// `[evidence_id]` (TEST-*, normalized to a list) | `evidence_ids` (AFU-*).
  final List<String> evidenceIds;

  /// The declared expectation (tagged union — exactly one variant).
  final Expectation expectation;

  /// The raw payload (tagged union — instance | candidate | inputs+canonical).
  final FixturePayload payload;

  @override
  String toString() =>
      'FixtureRecord(id: $id, source: $source, expectation: $expectation)';
}
