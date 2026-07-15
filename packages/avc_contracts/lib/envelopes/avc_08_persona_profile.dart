part of 'envelopes.dart';

/// AVC-08 — a persona profile. Persona is selected at session start and fixed
/// for the logical session; changing persona ends the session (FR-014). When
/// present, `immutable_per_session` is `true`. `lifecycle` is the closed inline
/// [PersonaLifecycle].
final class PersonaProfile {
  const PersonaProfile({
    required this.personaId,
    required this.disclosure,
    this.language,
    this.immutablePerSession,
    this.lifecycle,
  });

  factory PersonaProfile.fromJson(Map<String, Object?> json) => PersonaProfile(
    personaId: _reqStr(json, 'persona_id'),
    disclosure: _reqStr(json, 'disclosure'),
    language: _optStr(json, 'language'),
    immutablePerSession: _optBool(json, 'immutable_per_session'),
    lifecycle: json.containsKey('lifecycle')
        ? PersonaLifecycle.fromWire(_reqStr(json, 'lifecycle'))
        : null,
  );

  final String personaId;
  final String disclosure;
  final String? language;
  final bool? immutablePerSession;
  final PersonaLifecycle? lifecycle;

  Map<String, Object?> toJson() => <String, Object?>{
    'persona_id': personaId,
    'disclosure': disclosure,
    if (language != null) 'language': language,
    if (immutablePerSession != null)
      'immutable_per_session': immutablePerSession,
    if (lifecycle != null) 'lifecycle': lifecycle!.wire,
  };

  @override
  bool operator ==(Object other) =>
      other is PersonaProfile && _deepEquals(toJson(), other.toJson());

  @override
  int get hashCode => _deepHash(toJson());
}
