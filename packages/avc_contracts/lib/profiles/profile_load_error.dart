// The profile-load error taxonomy (T005 — Phase 2 Foundational; data-model §2).
//
// One typed failure per SC-003 demonstrated negative class, produced only by
// the pure loader (profile_bundle_loader.dart, T006). Bundle ABSENCE is not an
// error (FR-002 — it is represented as a null config); every value of this
// hierarchy means the bundle was present and INVALID. That absent-vs-invalid
// distinction lives outside these types by design.
//
// The taxonomy is CLOSED: EXACTLY the six subclasses below exist, one per
// SC-003 class (parse, missing-field, unknown-value, dangling-reference,
// unresolved-persona, invalid-value/tightening-law). Adding another subclass is
// a DELIBERATE CAPABILITY CHANGE under FR-005's closed-subset law — expanding
// what loading can fail on means reviewing the failure matrix (SC-003), never a
// drive-by edit.
//
// Every subclass carries STRUCTURED identity fields (file / key path /
// offending value / accepted vocabulary / locator path / persona id+version)
// so tests assert failure identity WITHOUT string matching, plus a derived
// [ProfileLoadError.message] that names the defect in human-readable form (the
// SC-003 startup detail beneath the fail-closed boot headline). Messages are a
// pure function of those fields, and equality is deep over them, so identical
// bundle bytes deterministically produce EQUAL errors (FR-004 replay
// stability).
//
// Purity: pure Dart, no imports. No wall clock, no entropy, no network — safe
// in the pure package (the forbidden-API determinism guard scans it).
library;

/// A profile-bundle load failure — one sealed variant per demonstrated
/// negative class (data-model §2). Sealed so a `switch` over the taxonomy is
/// exhaustive and compiler-checked; the set of subclasses is CLOSED (adding one
/// is a deliberate capability change under FR-005/SC-003, see the file header).
sealed class ProfileLoadError {
  const ProfileLoadError();

  /// Human-readable, defect-naming description (SC-003): distinct per
  /// subclass, deterministic function of the structured fields. It names the
  /// defect and its location in the bundle, and frames it as a packaging error
  /// of the shipped bundle — never as a safety denial or an online-channel
  /// problem (FR-003 boot-screen constraints).
  String get message;
}

/// The profile document (or a referenced catalog document) could not be read
/// or parsed at all — malformed YAML, wrong document shape (data-model §2:
/// "YAML/document unreadable").
final class ProfileParseError extends ProfileLoadError {
  const ProfileParseError({required this.file});

  /// The failing file name WITHIN the bundle (e.g. `profile.yaml` or a
  /// catalog file), relative to the bundle root convention (data-model §6).
  final String file;

  @override
  String get message =>
      'Profile file "$file" could not be parsed: '
      'the document is malformed or unreadable.';

  @override
  bool operator ==(Object other) => other is ProfileParseError &&
      other.file == file;

  @override
  int get hashCode => file.hashCode;

  @override
  String toString() => 'ProfileParseError(file: $file)';
}

/// A schema-required CONSUMED key is absent from the document or present with
/// the wrong type (data-model §2: "absent/ill-typed").
final class ProfileMissingFieldError extends ProfileLoadError {
  const ProfileMissingFieldError({required this.path, required this.expectedType});

  /// The dotted key path of the required field within the document (e.g.
  /// `presentation.surface_default`).
  final String path;

  /// The expected type of the field at [path] (a human-readable Dart-side type
  /// name, e.g. `String` or `List<String>`).
  final String expectedType;

  @override
  String get message =>
      'Required profile key "$path" is missing or has the wrong type; '
      'expected $expectedType.';

  @override
  bool operator ==(Object other) =>
      other is ProfileMissingFieldError &&
      other.path == path &&
      other.expectedType == expectedType;

  @override
  int get hashCode => Object.hash(path, expectedType);

  @override
  String toString() =>
      'ProfileMissingFieldError(path: $path, expectedType: $expectedType)';
}

/// A consumed field carries a value outside its closed vocabulary: an unknown
/// enum member or kind, a starting emphasis outside the profile's own declared
/// supported set, a start outside this client's performable vocabulary (fatal
/// for the START only — FR-006), or an empty supported-modes set (auto-fatal
/// via the start-in-set check, clarify R5).
final class ProfileUnknownValueError extends ProfileLoadError {
  const ProfileUnknownValueError({
    required this.path,
    required this.value,
    required this.acceptedValues,
  });

  /// The dotted key path of the offending field within the document.
  final String path;

  /// The offending wire value as written in the document (for the
  /// empty-supported-modes case: the declared starting emphasis, rejected
  /// because the declared set it must fall inside is empty).
  final String value;

  /// The ACCEPTED vocabulary at [path] — the closed enum members, the
  /// client-performable emphasis ids, or the profile-declared supported set.
  /// Element-wise ORDER-SENSITIVE comparison: the loader emits it in one
  /// canonical order, so equal failures carry byte-equal lists (deterministic
  /// replay, FR-004).
  final List<String> acceptedValues;

  @override
  String get message =>
      'Unknown value "$value" at "$path"; '
      'accepted values: ${_formatVocabulary(acceptedValues)}.';

  @override
  bool operator ==(Object other) =>
      other is ProfileUnknownValueError &&
      other.path == path &&
      other.value == value &&
      _listEquals(other.acceptedValues, acceptedValues);

  @override
  int get hashCode =>
      Object.hash(path, value, Object.hashAll(acceptedValues));

  @override
  String toString() =>
      'ProfileUnknownValueError(path: $path, value: $value, '
      'accepted: ${acceptedValues.join(', ')})';
}

/// A `persona_reference.catalog_locator` names a catalog file that is NOT
/// shipped in the bundle (data-model §2: "`catalog_locator` file absent from
/// bundle") — an unresolvable-at-boot reference, fatal by the recorded
/// taxonomy boundary.
final class ProfileDanglingReferenceError extends ProfileLoadError {
  const ProfileDanglingReferenceError({required this.locatorPath});

  /// The locator path named by `catalog_locator`, resolved against the bundle
  /// layout convention (data-model §6).
  final String locatorPath;

  @override
  String get message =>
      'Persona catalog reference "$locatorPath" is missing from the '
      'profile bundle.';

  @override
  bool operator ==(Object other) =>
      other is ProfileDanglingReferenceError &&
      other.locatorPath == locatorPath;

  @override
  int get hashCode => locatorPath.hashCode;

  @override
  String toString() =>
      'ProfileDanglingReferenceError(locatorPath: $locatorPath)';
}

/// The persona identified by `persona_reference` (id + version) does not exist
/// in the catalog the locator resolved to — the reference resolves to a FILE
/// but not to an ENTRY (data-model §2: "persona id/version absent from
/// referenced catalog").
final class ProfileUnresolvedPersonaError extends ProfileLoadError {
  const ProfileUnresolvedPersonaError({
    required this.personaId,
    required this.personaVersion,
    required this.catalogPath,
  });

  /// The expected persona id from `persona_reference`.
  final String personaId;

  /// The expected persona version from `persona_reference`.
  final int personaVersion;

  /// The catalog file (locator path) that was searched.
  final String catalogPath;

  @override
  String get message =>
      'Persona id "$personaId" version $personaVersion was not found in '
      'the referenced catalog "$catalogPath".';

  @override
  bool operator ==(Object other) =>
      other is ProfileUnresolvedPersonaError &&
      other.personaId == personaId &&
      other.personaVersion == personaVersion &&
      other.catalogPath == catalogPath;

  @override
  int get hashCode =>
      Object.hash(personaId, personaVersion, catalogPath);

  @override
  String toString() =>
      'ProfileUnresolvedPersonaError(id: $personaId, '
      'version: $personaVersion, catalog: $catalogPath)';
}

/// A tightening-law violation: the profile seeds a setting WEAKER than its
/// neutral default — including a weakening accessibility seed, where a flag
/// whose neutral default is `true` is seeded `false` (clarify R4; FR-012).
/// Profiles may STRENGTHEN neutral defaults, never weaken them.
final class ProfileInvalidValueError extends ProfileLoadError {
  const ProfileInvalidValueError({required this.path, required this.neutralDefault});

  /// The dotted key path of the offending field (e.g. an accessibility
  /// baseline flag path).
  final String path;

  /// The neutral default at [path] that the profile weakened below, rendered
  /// as its stable wire form (e.g. `true`).
  final String neutralDefault;

  @override
  String get message =>
      'Value at "$path" violates the tightening rule: a profile may '
      'strengthen but never weaken the neutral default ($neutralDefault).';

  @override
  bool operator ==(Object other) =>
      other is ProfileInvalidValueError &&
      other.path == path &&
      other.neutralDefault == neutralDefault;

  @override
  int get hashCode => Object.hash(path, neutralDefault);

  @override
  String toString() =>
      'ProfileInvalidValueError(path: $path, neutralDefault: $neutralDefault)';
}

/// Render an accepted vocabulary for [ProfileUnknownValueError.message]: the
/// members comma-separated, or `(none)` for an EMPTY declared set (the
/// empty-supported-modes fatality renders honestly rather than trailing on
/// nothing).
String _formatVocabulary(List<String> values) =>
    values.isEmpty ? '(none)' : values.join(', ');

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (int i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
