// T018 — sealed AVC envelope tests (TDD: authored BEFORE the implementation).
//
// Asserts, for the ~8 hand-written sealed AVC envelopes:
//   * JSON round-trip fidelity — `fromJson(json).toJson()` reproduces the input
//     map (required + optional fields, closed-enum wire values), and re-parsing
//     the serialized form yields an equal object;
//   * value equality — two envelopes parsed from equal JSON are `==` with equal
//     hashCodes; a single differing field makes them unequal;
//   * schema-faithful shape — required-ness (a missing required field throws),
//     closed enums resolve to T017's generated registry enums (and an unknown
//     enum wire fails closed), and AVC-02's grant/non-grant `oneOf` resolves to
//     the correct sealed subtype.
//
// These use hand-crafted schema-shaped JSON maps (the vendored schemas' field
// shapes) so the test is self-contained (no fixture loader dependency).

import 'package:avc_contracts/avc_contracts.dart';
import 'package:test/test.dart';

/// 64-hex SDP offer fingerprint (shared-definitions `sdp_offer_sha256` pattern).
final String _sha = '0' * 64;

void main() {
  group('AVC-01 SessionRequest', () {
    final Map<String, Object?> json = <String, Object?>{
      'request_id': 'req-1',
      'client': <String, Object?>{
        'client_id': 'c1',
        'client_instance_id': 'ci1',
      },
      'actor': <String, Object?>{'actor_id': 'a1'},
      'subject': <String, Object?>{'subject_id': 's1'},
      'workflow_purpose': <String, Object?>{
        'workflow_id': 'wf1',
        'purpose_id': 'p1',
      },
      'consent': <String, Object?>{
        'consent_record_ref': 'cr1',
        'consent_version': 2,
        'required_purpose_ids': <String>[
          'avatar.media_capture',
          'avatar.provider_processing',
        ],
      },
      'requested_capabilities': <String>['live_voice', 'text_chat'],
      'interaction_mode': 'provider_vad',
      'contract_major': 1,
      'app_version': '1.2.3',
      'persona_id': 'persona-1',
      'language': 'en',
      'profile_version': 0,
      'sdp_offer': 'v=0-offer',
      'resume': <String, Object?>{
        'logical_session_id': 'ls1',
        'session_epoch': 3,
        'last_applied_sequence': 7,
      },
    };

    test('round-trips and reproduces the input JSON', () {
      final SessionRequest r = SessionRequest.fromJson(json);
      expect(r.toJson(), equals(json));
      expect(SessionRequest.fromJson(r.toJson()), equals(r));
    });

    test('resolves closed registry enums via the generated types', () {
      final SessionRequest r = SessionRequest.fromJson(json);
      expect(r.requestedCapabilities, <Capability>[
        Capability.liveVoice,
        Capability.textChat,
      ]);
      expect(r.interactionMode, InteractionMode.providerVad);
      expect(r.consent.requiredPurposeIds, <ConsentPurpose>[
        ConsentPurpose.avatarMediaCapture,
        ConsentPurpose.avatarProviderProcessing,
      ]);
    });

    test('value equality + hashCode; a differing field breaks equality', () {
      final SessionRequest a = SessionRequest.fromJson(json);
      final SessionRequest b = SessionRequest.fromJson(json);
      expect(a, equals(b));
      expect(a.hashCode, b.hashCode);

      final Map<String, Object?> other = Map<String, Object?>.of(json)
        ..['request_id'] = 'req-2';
      expect(SessionRequest.fromJson(other), isNot(equals(a)));
    });

    test('missing a required field throws (fail-closed binding)', () {
      final Map<String, Object?> bad = Map<String, Object?>.of(json)
        ..remove('consent');
      expect(() => SessionRequest.fromJson(bad), throwsA(isA<Object>()));
    });

    test('an unknown closed-enum wire value fails closed', () {
      final Map<String, Object?> bad = Map<String, Object?>.of(json)
        ..['interaction_mode'] = 'push_to_talk';
      expect(() => SessionRequest.fromJson(bad), throwsA(isA<ArgumentError>()));
    });
  });

  group('AVC-02 SessionResult (grant / non-grant oneOf)', () {
    final Map<String, Object?> grantJson = <String, Object?>{
      'request_id': 'req-1',
      'result_kind': 'grant',
      'grant_id': 'g1',
      'logical_session_id': 'ls1',
      'session_epoch': 1,
      'media_leg': <String, Object?>{'media_leg_id': 'ml1'},
      'sdp_offer_sha256': _sha,
      'sdp_answer': 'v=0-answer',
      'control_channel': <String, Object?>{
        'wss_url': 'wss://ctrl',
        'control_credential': 'tok',
      },
      'heartbeat_interval_ms': 1000,
      'lease_expires_at_ms': 5000,
      'media_authorization_state': 'authorized',
      'media_attempt_status': 'connecting',
      'resolved_capabilities': <String>['live_voice'],
      'media_readiness_timeout_ms': 2000,
      'resolved_speech_gate': 'confirmation_before_action',
      'initial_snapshot': <String, Object?>{
        'logical_session_id': 'ls1',
        'last_event_sequence': 0,
        'state_revision': 0,
      },
    };

    final Map<String, Object?> denialJson = <String, Object?>{
      'request_id': 'req-2',
      'result_kind': 'denial',
      'reason': 'consent_missing',
      'retryable': false,
      'fallback_modes': <String>['text', 'human_handoff'],
      'safe_message_key': 'denied.consent',
      'media_attempt_status': 'none',
    };

    test('grant resolves to SessionGrant and round-trips', () {
      final SessionResult r = SessionResult.fromJson(grantJson);
      expect(r, isA<SessionGrant>());
      final SessionGrant g = r as SessionGrant;
      expect(g.resultKind, 'grant');
      expect(g.sdpAnswer, 'v=0-answer');
      expect(g.mediaAuthorizationState, MediaAuthorizationState.authorized);
      expect(g.resolvedSpeechGate, SpeechGate.confirmationBeforeAction);
      expect(g.toJson(), equals(grantJson));
      expect(SessionResult.fromJson(g.toJson()), equals(g));
    });

    test('denial resolves to SessionNonGrant with closed enums', () {
      final SessionResult r = SessionResult.fromJson(denialJson);
      expect(r, isA<SessionNonGrant>());
      final SessionNonGrant d = r as SessionNonGrant;
      expect(d.resultKind, NonGrantKind.denial);
      expect(d.reason, SessionResultReason.consentMissing);
      expect(d.fallbackModes, <FallbackMode>[
        FallbackMode.text,
        FallbackMode.humanHandoff,
      ]);
      expect(d.toJson(), equals(denialJson));
      expect(SessionResult.fromJson(d.toJson()), equals(d));
    });

    test('grant and non-grant are never equal', () {
      expect(
        SessionResult.fromJson(grantJson),
        isNot(equals(SessionResult.fromJson(denialJson))),
      );
    });

    test('terminal is a valid non-grant result_kind', () {
      final Map<String, Object?> terminal = Map<String, Object?>.of(denialJson)
        ..['result_kind'] = 'terminal'
        ..['reason'] = 'attempt_expired';
      final SessionNonGrant t =
          SessionResult.fromJson(terminal) as SessionNonGrant;
      expect(t.resultKind, NonGrantKind.terminal);
      expect(t.reason, SessionResultReason.attemptExpired);
    });
  });

  group('AVC-04 SessionEvent', () {
    final Map<String, Object?> json = <String, Object?>{
      'event_id': 'e1',
      'sequence': 5,
      'event_type': 'media_authorized',
      'event_class': 'authoritative',
      'producer': 'broker',
      'session_epoch': 1,
      'logical_session_id': 'ls1',
      'payload': <String, Object?>{'note': 'ok', 'n': 3},
    };

    test('round-trips with closed event_type + event_class', () {
      final SessionEvent e = SessionEvent.fromJson(json);
      expect(e.eventType, EventType.mediaAuthorized);
      expect(e.eventClass, EventClass.authoritative);
      expect(e.toJson(), equals(json));
      expect(SessionEvent.fromJson(e.toJson()), equals(e));
    });

    test('deep value equality over the nested payload map', () {
      final SessionEvent a = SessionEvent.fromJson(json);
      final SessionEvent b = SessionEvent.fromJson(
        Map<String, Object?>.of(json)
          ..['payload'] = <String, Object?>{'note': 'ok', 'n': 3},
      );
      expect(a, equals(b));
      expect(a.hashCode, b.hashCode);

      final SessionEvent c = SessionEvent.fromJson(
        Map<String, Object?>.of(json)
          ..['payload'] = <String, Object?>{'note': 'ok', 'n': 4},
      );
      expect(a, isNot(equals(c)));
    });
  });

  group('AVC-06 StructuredConfirmation', () {
    final Map<String, Object?> json = <String, Object?>{
      'confirmation_id': 'cf1',
      'confirmation_version': 0,
      'effect_summary': 'Transfer 10.00 to acct',
      'risk_class': 'high',
      'issuing_state_revision': 4,
      'scope': <String, Object?>{'action': 'transfer', 'field': 'amount'},
      'display_safe_fields': <String, Object?>{'amount': '10.00'},
      'policy_version': 1,
      'consent_version': 2,
      'expires_at_ms': 9999,
    };

    test('round-trips with the closed risk_class enum', () {
      final StructuredConfirmation c = StructuredConfirmation.fromJson(json);
      expect(c.riskClass, RiskClass.high);
      expect(c.scope?.action, 'transfer');
      expect(c.toJson(), equals(json));
      expect(StructuredConfirmation.fromJson(c.toJson()), equals(c));
    });

    test('minimal required-only confirmation round-trips', () {
      final Map<String, Object?> minimal = <String, Object?>{
        'confirmation_id': 'cf2',
        'confirmation_version': 1,
        'effect_summary': 'ok',
        'risk_class': 'low',
        'issuing_state_revision': 0,
      };
      final StructuredConfirmation c = StructuredConfirmation.fromJson(minimal);
      expect(c.scope, isNull);
      expect(c.toJson(), equals(minimal));
    });
  });

  group('AVC-07 RetentionProfile', () {
    final Map<String, Object?> json = <String, Object?>{
      'retention_class': 'structured_record',
      'applies_to': 'confirmations',
      'local_persistence': false,
    };

    test('round-trips with the closed retention_class enum', () {
      final RetentionProfile p = RetentionProfile.fromJson(json);
      expect(p.retentionClass, RetentionClass.structuredRecord);
      expect(p.localPersistence, isFalse);
      expect(p.toJson(), equals(json));
      expect(RetentionProfile.fromJson(p.toJson()), equals(p));
    });
  });

  group('AVC-08 PersonaProfile', () {
    final Map<String, Object?> json = <String, Object?>{
      'persona_id': 'per1',
      'disclosure': 'I am an assistant',
      'language': 'en',
      'immutable_per_session': true,
      'lifecycle': 'active',
    };

    test('round-trips with the closed lifecycle enum', () {
      final PersonaProfile p = PersonaProfile.fromJson(json);
      expect(p.lifecycle, PersonaLifecycle.active);
      expect(p.immutablePerSession, isTrue);
      expect(p.toJson(), equals(json));
      expect(PersonaProfile.fromJson(p.toJson()), equals(p));
    });
  });

  group('AVC-11 SessionCommand', () {
    final Map<String, Object?> json = <String, Object?>{
      'command_id': 'cmd1',
      'command_type': 'submit_workflow_value',
      'logical_session_id': 'ls1',
      'session_epoch': 1,
      'expected_state_revision': 3,
      'client_observed_time': '2026-01-01T00:00:00Z',
      'attachment_reference': 'att://ref',
      'payload': <String, Object?>{'value': 42},
    };

    test('round-trips with the closed command_type enum', () {
      final SessionCommand c = SessionCommand.fromJson(json);
      expect(c.commandType, CommandType.submitWorkflowValue);
      expect(c.expectedStateRevision, 3);
      expect(c.toJson(), equals(json));
      expect(SessionCommand.fromJson(c.toJson()), equals(c));
    });

    test('media/presentation commands omit expected_state_revision', () {
      final Map<String, Object?> pauseJson = <String, Object?>{
        'command_id': 'cmd2',
        'command_type': 'pause_session',
        'logical_session_id': 'ls1',
        'session_epoch': 1,
      };
      final SessionCommand c = SessionCommand.fromJson(pauseJson);
      expect(c.commandType, CommandType.pauseSession);
      expect(c.expectedStateRevision, isNull);
      expect(c.toJson(), equals(pauseJson));
    });
  });

  group('AVC-12 StateSnapshot', () {
    final Map<String, Object?> json = <String, Object?>{
      'logical_session_id': 'ls1',
      'last_event_sequence': 9,
      'state_revision': 4,
      'session_lifecycle': 'active',
      'control_health': 'healthy',
      'media_state': 'idle',
      'workflow_projection': <String, Object?>{'step': 'intake'},
      'session_outcome': 'completed',
      'presentation_mode': 'conversation',
    };

    test('round-trips with closed control_health/outcome/mode enums', () {
      final StateSnapshot s = StateSnapshot.fromJson(json);
      expect(s.controlHealth, ControlHealth.healthy);
      expect(s.sessionOutcome, SessionOutcome.completed);
      expect(s.presentationMode, PresentationMode.conversation);
      expect(s.mediaState, 'idle');
      expect(s.toJson(), equals(json));
      expect(StateSnapshot.fromJson(s.toJson()), equals(s));
    });

    test('minimal required-only snapshot round-trips', () {
      final Map<String, Object?> minimal = <String, Object?>{
        'logical_session_id': 'ls1',
        'last_event_sequence': 0,
        'state_revision': 0,
      };
      final StateSnapshot s = StateSnapshot.fromJson(minimal);
      expect(s.controlHealth, isNull);
      expect(s.sessionOutcome, isNull);
      expect(s.toJson(), equals(minimal));
    });
  });
}
