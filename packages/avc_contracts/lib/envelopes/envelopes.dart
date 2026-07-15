/// Sealed, immutable AVC envelope value types (T018).
///
/// The STABLE half of the R5 contracts-binding strategy: the ~8 small AVC
/// envelopes are hand-written (pure codegen cannot express AVC-02's grant /
/// non-grant `oneOf`, the `not/anyOf` credential-exclusions, or AVC-04's
/// producer-authority `if/then`), while the VOLATILE closed registry enums are
/// generated (T017, `registries/`). Each envelope is an immutable value type
/// with structural value equality + JSON round-trip; closed vocabularies bind to
/// T017's generated registry enums wherever a registry defines them, and to the
/// small hand-written schema-inline enums here otherwise.
///
/// Faithfulness to the pinned schemas is proven end-to-end by replaying every
/// fixture through the real draft-2020-12 validator in CI (gate i / R1); these
/// bindings mirror the schema field shapes (fields, required-ness, closed enums)
/// and parse fail-closed (a missing required field or an unknown closed-enum
/// wire value throws).
///
/// Pure package: no Flutter import, no wall clock, no entropy source, no socket.
library;

import 'package:avc_contracts/registries/registries.dart';

part 'shared.dart';
part 'avc_01_session_request.dart';
part 'avc_02_session_result.dart';
part 'avc_04_session_event.dart';
part 'avc_06_structured_confirmation.dart';
part 'avc_07_retention_profile.dart';
part 'avc_08_persona_profile.dart';
part 'avc_11_session_command.dart';
part 'avc_12_state_snapshot.dart';

// ---------------------------------------------------------------------------
// Shared parsing helpers (fail-closed) — private to the envelopes library.
// ---------------------------------------------------------------------------

FormatException _missing(String field) =>
    FormatException('AVC envelope: missing or invalid required field "$field"');

String _reqStr(Map<String, Object?> j, String k) {
  final Object? v = j[k];
  if (v is String && v.isNotEmpty) return v;
  throw _missing(k);
}

int _reqInt(Map<String, Object?> j, String k) {
  final Object? v = j[k];
  if (v is int) return v;
  throw _missing(k);
}

bool _reqBool(Map<String, Object?> j, String k) {
  final Object? v = j[k];
  if (v is bool) return v;
  throw _missing(k);
}

Map<String, Object?> _reqMap(Map<String, Object?> j, String k) {
  final Object? v = j[k];
  if (v is Map) return v.cast<String, Object?>();
  throw _missing(k);
}

List<String> _reqStrList(Map<String, Object?> j, String k) {
  final Object? v = j[k];
  if (v is List) {
    return <String>[for (final Object? e in v) e as String];
  }
  throw _missing(k);
}

String? _optStr(Map<String, Object?> j, String k) {
  final Object? v = j[k];
  return v is String ? v : null;
}

int? _optInt(Map<String, Object?> j, String k) {
  final Object? v = j[k];
  return v is int ? v : null;
}

bool? _optBool(Map<String, Object?> j, String k) {
  final Object? v = j[k];
  return v is bool ? v : null;
}

Map<String, Object?>? _optMap(Map<String, Object?> j, String k) {
  final Object? v = j[k];
  return v is Map ? v.cast<String, Object?>() : null;
}

List<String>? _optStrList(Map<String, Object?> j, String k) {
  final Object? v = j[k];
  return v is List ? <String>[for (final Object? e in v) e as String] : null;
}

// ---------------------------------------------------------------------------
// Structural (deep) value equality over the JSON projection — private helpers.
// Two envelopes are equal iff their canonical `toJson()` maps are deep-equal;
// this correctly compares nested value objects, closed-enum wire strings, and
// the open `payload` / `workflow_projection` / `display_safe_fields` maps.
// ---------------------------------------------------------------------------

bool _deepEquals(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final Object? key in a.keys) {
      if (!b.containsKey(key) || !_deepEquals(a[key], b[key])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (!_deepEquals(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}

int _deepHash(Object? v) {
  if (v is Map) {
    int h = 0;
    for (final MapEntry<Object?, Object?> e in v.entries) {
      // Commutative combine so map-key order never affects the hash.
      h = h ^ Object.hash(_deepHash(e.key), _deepHash(e.value));
    }
    return h;
  }
  if (v is List) {
    return Object.hashAll(<int>[for (final Object? e in v) _deepHash(e)]);
  }
  return v.hashCode;
}
