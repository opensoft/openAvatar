// Reducer fail-closed tests (T030 — US1 / M0; FR-009 / FR-016;
// contracts/session-core.md § Fail-closed rule).
//
// Fail-closed is settled LAW:
//   * unknown enum / unknown producer / forbidden key ⇒ transition to a SAFE
//     view-state — the input is NEVER accepted;
//   * loss of the control or policy channel ⇒ governed actions pause
//     immediately; authority is NEVER assumed (the client never continues as
//     though it holds authority).
//
// These are OBSERVABLE properties of `reduce`:
//   * a refused input leaves `viewState.failClosed == true` and never opens the
//     media/authority barrier (`mediaAuthorized` stays false);
//   * a control/policy-channel-loss frame sets `viewState.governedActionsPaused`
//     and drives `deriveAvatarState` to `blocked` (never `speaking`) — and a
//     later authoritative event under lost control does NOT open the gate
//     (authority never assumed).
//
// TDD posture (LAW): authored RED-first. `session_state.dart` (T034),
// `reduce.dart` (T036), and `derive_avatar_state.dart` (T037) do not exist yet,
// so these imports fail to resolve TODAY — the by-design red. T036/T037 (with the
// T034 models) make this suite green.
//
// Purity note: pure package — no wall-clock / entropy / network; frames are built
// in-line and folded synchronously.

import 'package:test/test.dart';

// The full US1 session-core surface (SessionState / NormalizedViewState / Effect
// / InboundFrame / reduce / deriveAvatarState) is re-exported by the barrel.
import 'package:avc_session/avc_session.dart';

void main() {
  group('unknown enum / producer / forbidden key ⇒ safe view-state (input never '
      'accepted)', () {
    test('an unknown event enum is refused to a fail-closed safe view-state', () {
      final (SessionState s1, _) = reduce(
        SessionState.initial(),
        const Avc04EventFrame(
            sequence: 1,
            eventType: '__unknown_event_enum__',
            eventClass: 'authoritative'),
      );
      expect(s1.viewState.failClosed, isTrue,
          reason: 'an unknown enum transitions to the protective safe view-state');
      expect(s1.mediaAuthorized, isFalse,
          reason: 'authority is never assumed from an unrecognized input');
    });

    test('an unknown producer is refused to a fail-closed safe view-state', () {
      final (SessionState s1, _) = reduce(
        SessionState.initial(),
        const Avc04EventFrame(
            sequence: 1,
            eventType: 'media_authorized',
            eventClass: 'authoritative',
            producer: '__unknown_producer__'),
      );
      expect(s1.viewState.failClosed, isTrue,
          reason: 'an unknown producer is refused, never accepted');
      expect(s1.mediaAuthorized, isFalse,
          reason: 'a weakened/unknown producer never opens the media gate');
    });

    test('a forbidden payload key (a structurally-forbidden credential) is '
        'refused to a fail-closed safe view-state', () {
      final (SessionState s1, _) = reduce(
        SessionState.initial(),
        const Avc04EventFrame(
          sequence: 1,
          eventType: 'session_started',
          eventClass: 'authoritative',
          payload: <String, Object?>{'access_token': 'must-never-be-carried'},
        ),
      );
      expect(s1.viewState.failClosed, isTrue,
          reason: 'a forbidden key is refused to the safe view-state '
              '(AVC-02: terminals cannot carry a credential/SDP)');
      expect(s1.mediaAuthorized, isFalse);
    });

    test('a fail-closed safe view-state derives the safe avatar state (blocked), '
        'never speaking', () {
      final (SessionState s1, _) = reduce(
        SessionState.initial(),
        const Avc04EventFrame(
            sequence: 1,
            eventType: '__unknown_event_enum__',
            eventClass: 'authoritative'),
      );
      expect(deriveAvatarState(s1.viewState), AvatarPresentationState.blocked);
      expect(deriveAvatarState(s1.viewState),
          isNot(AvatarPresentationState.speaking));
    });
  });

  group('control / policy channel loss ⇒ governed actions paused, authority '
      'never assumed', () {
    test('a control_health: lost snapshot pauses governed actions immediately '
        'and derives blocked (never speaking)', () {
      // Open an authoritative media leg first.
      SessionState s = SessionState.initial();
      for (final InboundFrame f in const <InboundFrame>[
        Avc04EventFrame(
            sequence: 1,
            eventType: 'session_started',
            eventClass: 'authoritative'),
        Avc04EventFrame(
            sequence: 2,
            eventType: 'media_authorized',
            eventClass: 'authoritative'),
      ]) {
        final (SessionState next, _) = reduce(s, f);
        s = next;
      }
      expect(s.viewState.governedActionsPaused, isFalse);

      final (SessionState lost, _) = reduce(
        s,
        const Avc12SnapshotFrame(
            stateRevision: 2, lastEventSequence: 2, controlHealth: 'lost'),
      );
      expect(lost.viewState.controlState, ControlState.lost);
      expect(lost.viewState.governedActionsPaused, isTrue,
          reason: 'control loss pauses governed actions immediately');
      expect(deriveAvatarState(lost.viewState), AvatarPresentationState.blocked,
          reason: 'control_lost derives blocked, never speaking');
      expect(deriveAvatarState(lost.viewState),
          isNot(AvatarPresentationState.speaking));
    });

    test('a control_health: degraded snapshot pauses governed actions and '
        'derives blocked', () {
      final (SessionState degraded, _) = reduce(
        SessionState.initial(),
        const Avc12SnapshotFrame(
            stateRevision: 1, lastEventSequence: 0, controlHealth: 'degraded'),
      );
      expect(degraded.viewState.controlState, ControlState.degraded);
      expect(degraded.viewState.governedActionsPaused, isTrue);
      expect(
          deriveAvatarState(degraded.viewState), AvatarPresentationState.blocked);
    });

    test('authority is never assumed under lost control — a subsequent '
        'media_authorized does NOT open the gate', () {
      final (SessionState lost, _) = reduce(
        SessionState.initial(),
        const Avc12SnapshotFrame(
            stateRevision: 1, lastEventSequence: 0, controlHealth: 'lost'),
      );
      expect(lost.viewState.controlState, ControlState.lost);

      final (SessionState after, _) = reduce(
        lost,
        const Avc04EventFrame(
            sequence: 1,
            eventType: 'media_authorized',
            eventClass: 'authoritative'),
      );
      expect(after.mediaAuthorized, isFalse,
          reason: 'authority is never assumed while the control channel is lost');
    });
  });
}
