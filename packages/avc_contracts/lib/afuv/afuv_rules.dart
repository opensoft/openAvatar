// gate (i) Lane 2 — BOUNDED AFUV UI-profile semantic port (T021).
//
// A CONFORMANCE MIRROR of exactly the TEN AFUV rule codes the twelve
// `examples/avatar-first-ui/fixtures/negative/*` cases name. Its faithfulness is
// proven by REPLAY (test/afuv_semantic_conformance_test.dart, T020) — each
// negative's declared `expect_error` must fire exactly — the same hybrid
// prove-by-replay philosophy as the Workiva spike (locked decision 1) and the
// enum codegen `--check`.
//
// AUTHORITATIVE SOURCE (never superseded here): the neutral checker
// `openxFactory/scripts/validate-avatar-first-ui.py` — specifically its
// `check_profile()` and the frozen `avatar-client-parallel-v1` BASELINE it reads
// read-only. The kernel OWNS the registries/ceilings mirrored below; this port
// does NOT author them. When upstream and this port could disagree, UPSTREAM
// WINS — this port is a bounded, replay-verified projection, not a second
// source of truth.
//
// PO RULING 1 (LAW): port ONLY the ten rule codes below. Do NOT port the
// structure/parity IDs (AFUV-SCHEMA-SHAPE, -TEMPLATE-SHAPE, -PARITY-*,
// -RUNTIME-DRIFT, -EVIDENCE-UNKNOWN, -FIXTURE-EXPECT, -DETERMINISM-SHAPE),
// the schema/template/example/determinism/parity passes, or `--mode
// realization`. Those stay solely in the upstream authoritative validator.
//
// Purity: pure Dart, no imports. Operates over an ALREADY-PARSED candidate
// (`Object?` — a YAML mapping or null); the caller owns the file read + parse.
// No wall-clock, no entropy, no network — safe in the pure package.
library;

// --- The ten rule codes (closed set — PO RULING 1) --------------------------
const String afuvAccessibilityInvalid = 'AFUV-ACCESSIBILITY-INVALID';
const String afuvAuthorityTransition = 'AFUV-AUTHORITY-TRANSITION';
const String afuvControlFallbackMissing = 'AFUV-CONTROL-FALLBACK-MISSING';
const String afuvHeldAnswerActive = 'AFUV-HELD-ANSWER-ACTIVE';
const String afuvModeReserved = 'AFUV-MODE-RESERVED';
const String afuvPersonaUnresolved = 'AFUV-PERSONA-UNRESOLVED';
const String afuvPurposeInvalid = 'AFUV-PURPOSE-INVALID';
const String afuvRetentionUnresolved = 'AFUV-RETENTION-UNRESOLVED';
const String afuvTimingOutOfRange = 'AFUV-TIMING-OUT-OF-RANGE';
const String afuvUnsafeRender = 'AFUV-UNSAFE-RENDER';

/// The closed set of the ten rule codes this bounded port fires — nothing more
/// (PO RULING 1). Exposed so the replay harness can assert the surface is
/// exactly ten.
const Set<String> afuvRuleCodes = <String>{
  afuvAccessibilityInvalid,
  afuvAuthorityTransition,
  afuvControlFallbackMissing,
  afuvHeldAnswerActive,
  afuvModeReserved,
  afuvPersonaUnresolved,
  afuvPurposeInvalid,
  afuvRetentionUnresolved,
  afuvTimingOutOfRange,
  afuvUnsafeRender,
};

// --- Frozen baseline slices (read-only mirror; kernel-owned upstream) --------
// Mirrored verbatim from validate-avatar-first-ui.py's BASELINE — the frozen
// `avatar-client-parallel-v1` values the upstream checker resolves against. The
// KERNEL owns these; this is a read-only copy for the bounded rules only. Only
// the slices the ten ported rules consult are mirrored; upstream stays
// authoritative for the rest.

/// The three neutral consent-purpose IDs (rule: purpose mappings).
const Set<String> _consentPurposes = <String>{
  'avatar.media_capture',
  'avatar.provider_processing',
  'avatar.structured_record',
};

/// Reserved (fail-closed) interaction modes (rule: reserved mode).
const Set<String> _reservedInteractionModes = <String>{
  'server_vad',
  'push_to_talk',
};

/// Reserved (fail-closed) speech gates (rule: reserved mode).
const Set<String> _reservedSpeechGates = <String>{'pre_speech_review'};

/// Kernel-owned timing ceilings in milliseconds — a `null` bound means "no
/// bound on that side" (rule: timing out of range).
const Map<String, ({int? min, int? max})> _timingBounds =
    <String, ({int? min, int? max})>{
  'readiness_ms': (min: 1000, max: 5000),
  'heartbeat_ms': (min: 1, max: 5000),
  'lease_ms': (min: null, max: 10000),
};

/// The only safe rendering modes for untrusted content (rule: unsafe render).
const Set<String> _safeRenderModes = <String>{'plain_text', 'narrow_sanitized'};

/// Markers of unsafe markup / URI schemes scanned in rendered text (rule:
/// unsafe render). Verbatim from upstream `UNSAFE_TEXT_MARKERS`.
const List<String> _unsafeTextMarkers = <String>[
  '<script',
  '<iframe',
  '<img',
  'javascript:',
  'data:text/html',
  'onerror=',
  'vbscript:',
];

/// Markers that a persona catalog locator carries a secret (rule: persona
/// unresolved). Verbatim from upstream `SECRET_MARKERS`.
const List<String> _secretMarkers = <String>[
  'token=',
  'secret',
  'apikey',
  'api_key',
  'bearer',
  'password',
  'key=',
  '@',
];

/// The eleven known accessibility-baseline capabilities (rule: accessibility
/// invalid). Verbatim from upstream `ACCESSIBILITY_CAPABILITIES`.
const Set<String> _accessibilityCapabilities = <String>{
  'keyboard_operation',
  'stable_focus',
  'visible_focus',
  'screen_reader_announcements',
  'captions',
  'text_only_mode',
  'reduced_motion',
  'high_contrast',
  'non_color_cues',
  'zoom_reflow',
  'pseudo_locale_coverage',
};

/// Python-style truthiness for the loosely-typed candidate values the rules
/// test as booleans (mirrors upstream's bare `if x:` / `not x` checks):
/// null/false/0/empty-string/empty-collection are falsy; everything else truthy.
bool _isTruthy(Object? value) {
  if (value == null) return false;
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) return value.isNotEmpty;
  if (value is Map) return value.isNotEmpty;
  if (value is List) return value.isNotEmpty;
  return true;
}

/// Mirrors upstream `_looks_secret`: any secret marker present (case-folded).
bool _looksSecret(String value) {
  final String low = value.toLowerCase();
  return _secretMarkers.any(low.contains);
}

/// Mirrors upstream `_has_unsafe_text`: recursively scan every string value for
/// an unsafe markup / URI marker (case-folded).
bool _hasUnsafeText(Object? node) {
  if (node is String) {
    final String low = node.toLowerCase();
    return _unsafeTextMarkers.any(low.contains);
  }
  if (node is Map) {
    return node.values.any(_hasUnsafeText);
  }
  if (node is List) {
    return node.any(_hasUnsafeText);
  }
  return false;
}

/// Evaluate the bounded AFUV rule set over a parsed profile [candidate],
/// returning the set of rule codes that fire. Mirrors the ten enforced/structural
/// rule classes of upstream `check_profile()`; each minimal negative fixture
/// fires exactly its one declared code (proven by replay, T020).
///
/// A non-map candidate fires nothing (upstream returns early on a non-dict);
/// omitted optional blocks are valid and fire nothing (fail-closed by omission).
Set<String> evaluateAfuvProfile(Object? candidate) {
  final Set<String> fired = <String>{};
  if (candidate is! Map) {
    return fired;
  }

  // 1) AFUV-AUTHORITY-TRANSITION — presentation must not author an authoritative
  //    axis transition (upstream rule 1). Fires if avatar_is_presentation_only
  //    is explicitly false, or presentation.authors_authoritative_state is truthy.
  final Object? ab = candidate['authority_boundaries'];
  final Object? pres = candidate['presentation'];
  final bool presentationOnlyIsFalse =
      ab is Map && ab['avatar_is_presentation_only'] == false;
  final bool authorsAuthoritative =
      pres is Map && _isTruthy(pres['authors_authoritative_state']);
  if (presentationOnlyIsFalse || authorsAuthoritative) {
    fired.add(afuvAuthorityTransition);
  }

  // 2) AFUV-TIMING-OUT-OF-RANGE — selected timing within kernel ceilings
  //    (upstream rule 2). A non-integer selected value FAILS CLOSED (the schema
  //    types these `integer`, so `6000.0` must not slip past the ceiling); an
  //    absent key is "not selected" and stays optional. NB: in Dart `bool` is
  //    not `int`, so `value is! int` already excludes the Python bool subtlety.
  final Object? timing = candidate['timing'];
  if (timing is Map) {
    for (final String field in _timingBounds.keys) {
      if (!timing.containsKey(field)) {
        continue;
      }
      final Object? value = timing[field];
      if (value is! int) {
        fired.add(afuvTimingOutOfRange);
        continue;
      }
      final ({int? min, int? max}) bounds = _timingBounds[field]!;
      final int? low = bounds.min;
      final int? high = bounds.max;
      if ((low != null && value < low) || (high != null && value > high)) {
        fired.add(afuvTimingOutOfRange);
      }
    }
  }

  // 3) AFUV-CONTROL-FALLBACK-MISSING — a control not explicitly `required: true`
  //    must declare a fallback (upstream rule 3). A control omitting `required`
  //    is treated fail-closed (not guaranteed required), so a missing fallback
  //    is still caught.
  final Object? controls = candidate['standard_controls'];
  if (controls is List) {
    for (final Object? control in controls) {
      if (control is Map &&
          control['required'] != true &&
          !_isTruthy(control['fallback'])) {
        fired.add(afuvControlFallbackMissing);
      }
    }
  }

  // 4) AFUV-PERSONA-UNRESOLVED — persona reference resolvable + non-secret
  //    locator (upstream rule 4).
  final Object? pr = candidate['persona_reference'];
  if (pr is Map) {
    final Object? version = pr['version'];
    if (!_isTruthy(pr['persona_id']) || version == null || version == '') {
      fired.add(afuvPersonaUnresolved);
    }
    final Object? locator = pr['catalog_locator'];
    if (locator is String && _looksSecret(locator)) {
      fired.add(afuvPersonaUnresolved);
    }
  }

  // 5) AFUV-MODE-RESERVED — a reserved interaction mode or speech gate needs a
  //    text/handoff fallback (upstream rule 5).
  final Object? im = candidate['interaction_mode'];
  if (im is Map &&
      _reservedInteractionModes.contains(im['value']) &&
      !_isTruthy(im['fallback'])) {
    fired.add(afuvModeReserved);
  }
  final Object? sg = candidate['speech_gate'];
  if (sg is Map &&
      _reservedSpeechGates.contains(sg['value']) &&
      !_isTruthy(sg['fallback'])) {
    fired.add(afuvModeReserved);
  }

  // 6) AFUV-UNSAFE-RENDER — safe rendering of untrusted content (upstream rule 6):
  //    rendering.mode must be a safe mode, and no string anywhere may carry an
  //    unsafe markup / URI marker.
  final Object? rendering = candidate['rendering'];
  if (rendering is Map) {
    final Object? mode = rendering['mode'];
    if (mode != null && !_safeRenderModes.contains(mode)) {
      fired.add(afuvUnsafeRender);
    }
  }
  if (_hasUnsafeText(candidate)) {
    fired.add(afuvUnsafeRender);
  }

  // 7) AFUV-PURPOSE-INVALID — consent-purpose mappings reference neutral IDs
  //    (upstream rule 7). An absent/unknown purpose_ref fires (fail-closed).
  final Object? mappings = candidate['consent_purpose_mappings'];
  if (mappings is List) {
    for (final Object? mapping in mappings) {
      if (mapping is Map && !_consentPurposes.contains(mapping['purpose_ref'])) {
        fired.add(afuvPurposeInvalid);
      }
    }
  }

  // 8) AFUV-HELD-ANSWER-ACTIVE — a held provider answer is never rendered active
  //    (upstream rule 8): it must stay connecting|pending.
  final Object? media = candidate['media'];
  if (media is Map) {
    final Object? held = media['held_answer_state'];
    if (held != null && held != 'connecting' && held != 'pending') {
      fired.add(afuvHeldAnswerActive);
    }
  }

  // 9) AFUV-RETENTION-UNRESOLVED — retention references resolve; no inline policy
  //    (upstream rule 9). Empty/blank/non-string policy_refs fail closed, and any
  //    inline policy field is forbidden.
  final Object? ro = candidate['retention_overlay'];
  if (ro is Map) {
    final Object? refs = ro['policy_refs'];
    if (refs != null &&
        (refs is! List ||
            refs.isEmpty ||
            refs.any((Object? x) => x is! String || x.trim().isEmpty))) {
      fired.add(afuvRetentionUnresolved);
    }
    for (final String forbidden in const <String>[
      'duration_days',
      'duration',
      'policy_text',
      'consent_evidence',
    ]) {
      if (ro.containsKey(forbidden)) {
        fired.add(afuvRetentionUnresolved);
      }
    }
  }

  // 10) AFUV-ACCESSIBILITY-INVALID — structured per-capability accessibility
  //     declarations (upstream rule 10). When present, the block must be a
  //     mapping of KNOWN capabilities to booleans; an unknown key or non-boolean
  //     value is malformed. Omission resolves to the schema closed default and
  //     fires nothing.
  final Object? accessibility = candidate['accessibility_baseline'];
  if (accessibility != null) {
    if (accessibility is! Map) {
      fired.add(afuvAccessibilityInvalid);
    } else {
      for (final MapEntry<Object?, Object?> entry in accessibility.entries) {
        if (!_accessibilityCapabilities.contains(entry.key)) {
          fired.add(afuvAccessibilityInvalid);
        } else if (entry.value is! bool) {
          fired.add(afuvAccessibilityInvalid);
        }
      }
    }
  }

  return fired;
}
