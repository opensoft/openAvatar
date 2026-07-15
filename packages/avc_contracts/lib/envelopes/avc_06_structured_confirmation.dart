part of 'envelopes.dart';

/// AVC-06 — a server-issued confirmation challenge bound to the exact proposed
/// effect. The bound AVC-11 decision carries only confirmation_id, version,
/// decision, and command_id (FR-013). `risk_class` is the closed inline
/// [RiskClass]. Open object for additive fields.
final class StructuredConfirmation {
  const StructuredConfirmation({
    required this.confirmationId,
    required this.confirmationVersion,
    required this.effectSummary,
    required this.riskClass,
    required this.issuingStateRevision,
    this.scope,
    this.displaySafeFields,
    this.policyVersion,
    this.consentVersion,
    this.expiresAtMs,
  });

  factory StructuredConfirmation.fromJson(Map<String, Object?> json) =>
      StructuredConfirmation(
        confirmationId: _reqStr(json, 'confirmation_id'),
        confirmationVersion: _reqInt(json, 'confirmation_version'),
        effectSummary: _reqStr(json, 'effect_summary'),
        riskClass: RiskClass.fromWire(_reqStr(json, 'risk_class')),
        issuingStateRevision: _reqInt(json, 'issuing_state_revision'),
        scope: json.containsKey('scope')
            ? ConfirmationScope.fromJson(_reqMap(json, 'scope'))
            : null,
        displaySafeFields: _optMap(json, 'display_safe_fields'),
        policyVersion: _optInt(json, 'policy_version'),
        consentVersion: _optInt(json, 'consent_version'),
        expiresAtMs: _optInt(json, 'expires_at_ms'),
      );

  final String confirmationId;
  final int confirmationVersion;
  final String effectSummary;
  final RiskClass riskClass;
  final int issuingStateRevision;
  final ConfirmationScope? scope;
  final Map<String, Object?>? displaySafeFields;
  final int? policyVersion;
  final int? consentVersion;
  final int? expiresAtMs;

  Map<String, Object?> toJson() => <String, Object?>{
    'confirmation_id': confirmationId,
    'confirmation_version': confirmationVersion,
    if (scope != null) 'scope': scope!.toJson(),
    if (displaySafeFields != null) 'display_safe_fields': displaySafeFields,
    'effect_summary': effectSummary,
    'risk_class': riskClass.wire,
    if (policyVersion != null) 'policy_version': policyVersion,
    if (consentVersion != null) 'consent_version': consentVersion,
    if (expiresAtMs != null) 'expires_at_ms': expiresAtMs,
    'issuing_state_revision': issuingStateRevision,
  };

  @override
  bool operator ==(Object other) =>
      other is StructuredConfirmation && _deepEquals(toJson(), other.toJson());

  @override
  int get hashCode => _deepHash(toJson());
}
