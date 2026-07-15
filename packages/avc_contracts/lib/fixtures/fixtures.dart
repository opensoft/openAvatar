/// The ONE fixture loader + its normalized record shape (locked decision 6).
///
/// Barrel for `package:avc_contracts/fixtures/fixtures.dart`:
///   * [FixtureRecord] + the [Expectation] / [FixturePayload] tagged unions
///     (T023, data-model §2);
///   * [FixtureLoader] normalizing both released on-disk formats into one
///     record without rewriting either (T024).
library;

export 'fixture_loader.dart';
export 'fixture_record.dart';
