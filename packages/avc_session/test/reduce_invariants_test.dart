// Reducer invariant tests (T029 — US1 / M0; FR-008; contracts/session-core.md).
//
// The pure, synchronous session-core reducer folds a SINGLE ordered event log
// and enforces the "mirror of the reference runtime" invariants
// (contracts/session-core.md § Enforced invariants). This suite pins EACH
// invariant as an observable property of `reduce`:
//
//   * monotonic `sequence`;
//   * `last_event_sequence` recovery cursor;
//   * `state_revision` / epoch fencing (two DISTINCT identifiers — settled law);
//   * `command_id` idempotency (resolved accepted/rejected/conflict, never
//     double-applied);
//   * media-authorized-observed-once (the barrier that unlocks speak/capture);
//   * producer-authority guard (an unauthorized-producer / observation-class
//     event is dropped and never reaches an authoritative transition — a
//     weakened media gate never enables speech);
//   * revocation bound (consent-withdrawn → a `TerminateMediaLeg` effect within a
//     fixed inbound-frame-sequence delta → a credential-free terminal);
//   * snapshot barrier (fix, buffer, drain once, overflow → restart — buffered
//     events beyond the barrier force a restart, NEVER a silent drop).
//
// Reduce signature under test (contracts/session-core.md):
//   (SessionState, List<Effect>) reduce(SessionState state, InboundFrame frame);
// Effects are DESCRIPTORS returned to the caller, never executed in-reduce; the
// reduce path is pure/synchronous (no dart:async, no ambient wall-clock read, no
// unseeded entropy, no sockets — the forbidden-API determinism gate scans this
// package).
//
// TDD posture (LAW): authored RED-first. The intended US1 surface —
// `session_state.dart` (SessionState / NormalizedViewState / Effect — T034),
// `reduce.dart` (reduce + `reduceSnapshotBufferCapacity` — T036), and
// `derive_avatar_state.dart` (deriveAvatarState — T037) — does NOT exist yet, so
// these imports fail to resolve TODAY. That is the by-design red for "the reducer
// does not exist yet"; T034/T036/T037 make this suite green.
//
// Purity note: this pure package forbids wall-clock / entropy / network APIs.
// Nothing here (nor the reducer it drives) touches a clock, an entropy source, or
// the network — frames are built in-line and folded synchronously.

import 'package:test/test.dart';

// The full US1 session-core surface — `SessionState` / `NormalizedViewState` /
// `Effect` (session_state.dart, T034), `InboundFrame` (inbound_frame.dart, T035),
// `reduce` + `reduceSnapshotBufferCapacity` (reduce.dart, T036), and
// `deriveAvatarState` (derive_avatar_state.dart, T037) — is re-exported by the
// package barrel.
import 'package:avc_session/avc_session.dart';

/// Fold an ordered iterable of frames from an initial state; return the final
/// state (effects discarded — effect assertions use `reduce` directly).
SessionState _foldAll(Iterable<InboundFrame> frames, {SessionState? from}) {
  SessionState state = from ?? SessionState.initial();
  for (final InboundFrame frame in frames) {
    final (SessionState next, List<Effect> _) = reduce(state, frame);
    state = next;
  }
  return state;
}

/// The two authoritative events that open the media gate in the deterministic
/// seed (session_started → media_authorized), producer omitted = trusted.
const List<InboundFrame> _openMediaGate = <InboundFrame>[
  Avc04EventFrame(
      sequence: 1, eventType: 'session_started', eventClass: 'authoritative'),
  Avc04EventFrame(
      sequence: 2, eventType: 'media_authorized', eventClass: 'authoritative'),
];

void main() {
  group('monotonic sequence + last_event_sequence recovery cursor', () {
    test('contiguous events advance the recovery cursor monotonically', () {
      final SessionState s = _foldAll(_openMediaGate);
      expect(s.lastEventSequence, 2,
          reason: 'the cursor tracks the last applied authoritative sequence');
    });

    test('a stale (lower-or-equal) sequence is fenced — the cursor never regresses',
        () {
      final SessionState s2 = _foldAll(_openMediaGate);
      final (SessionState s3, _) = reduce(
        s2,
        const Avc04EventFrame(
            sequence: 1,
            eventType: 'session_started',
            eventClass: 'authoritative'),
      );
      expect(s3.lastEventSequence, 2,
          reason: 'monotonic sequence: a replayed lower sequence is dropped');
    });
  });

  group('state_revision / epoch fencing (two DISTINCT identifiers)', () {
    test('a stale state_revision snapshot is fenced', () {
      final (SessionState s1, _) = reduce(
        SessionState.initial(),
        const Avc12SnapshotFrame(
            stateRevision: 5, lastEventSequence: 0, sessionEpoch: 2),
      );
      expect(s1.stateRevision, 5);
      final (SessionState s2, _) = reduce(
        s1,
        const Avc12SnapshotFrame(
            stateRevision: 3, lastEventSequence: 0, sessionEpoch: 2),
      );
      expect(s2.stateRevision, 5,
          reason: 'a lower state_revision is fenced (never regresses)');
    });

    test('epoch fencing is independent of state_revision — a stale epoch is '
        'fenced even under a higher revision', () {
      final (SessionState s1, _) = reduce(
        SessionState.initial(),
        const Avc12SnapshotFrame(
            stateRevision: 1, lastEventSequence: 0, sessionEpoch: 7),
      );
      expect(s1.sessionEpoch, 7);
      final (SessionState s2, _) = reduce(
        s1,
        const Avc12SnapshotFrame(
            stateRevision: 2, lastEventSequence: 0, sessionEpoch: 6),
      );
      expect(s2.sessionEpoch, 7,
          reason: 'session_epoch and state_revision are DISTINCT fencing '
              'identifiers — a stale epoch is fenced regardless of revision');
      expect(s2.stateRevision, 1,
          reason: 'the epoch-fenced frame does not advance state_revision');
    });
  });

  group('command_id idempotency', () {
    test('a repeated command result is resolved once — never double-applied', () {
      final (SessionState s1, _) = reduce(
        SessionState.initial(),
        const CommandResultFrame(
            commandId: 'cmd-1', disposition: CommandDisposition.accepted),
      );
      expect(s1.appliedCommandIds, <String>['cmd-1']);

      final (SessionState s2, _) = reduce(
        s1,
        const CommandResultFrame(
            commandId: 'cmd-1', disposition: CommandDisposition.accepted),
      );
      expect(s2.appliedCommandIds, <String>['cmd-1'],
          reason: 'a repeat resolves idempotently — applied exactly once');
    });

    test('distinct command_ids each resolve exactly once, in order', () {
      final SessionState s = _foldAll(const <InboundFrame>[
        CommandResultFrame(
            commandId: 'cmd-a', disposition: CommandDisposition.accepted),
        CommandResultFrame(
            commandId: 'cmd-b', disposition: CommandDisposition.rejected),
        CommandResultFrame(
            commandId: 'cmd-a', disposition: CommandDisposition.accepted),
      ]);
      expect(s.appliedCommandIds, <String>['cmd-a', 'cmd-b'],
          reason: 'each command_id applied once; the cmd-a repeat is idempotent');
    });
  });

  group('media-authorized-observed-once (the speak/capture barrier)', () {
    test('the barrier is locked until media_authorized, then unlocks once', () {
      final SessionState s0 = SessionState.initial();
      expect(s0.mediaAuthorized, isFalse,
          reason: 'speak/capture is locked until the barrier is observed');

      final SessionState s = _foldAll(_openMediaGate);
      expect(s.mediaAuthorized, isTrue,
          reason: 'the media-authorized barrier unlocks capture');
      expect(s.viewState.mediaState, 'capture_authorized');
    });

    test('a second media_authorized is idempotent — no double unlock', () {
      final SessionState s = _foldAll(<InboundFrame>[
        ..._openMediaGate,
        const Avc04EventFrame(
            sequence: 3,
            eventType: 'media_authorized',
            eventClass: 'authoritative'),
      ]);
      expect(s.mediaAuthorized, isTrue);
      expect(s.viewState.mediaState, 'capture_authorized',
          reason: 'the barrier is observed exactly once (no re-open/double)');
    });
  });

  group('producer-authority guard', () {
    test('an unauthorized-producer authoritative event is dropped — the media '
        'gate never opens (a weakened gate never enables speech)', () {
      final SessionState s = _foldAll(const <InboundFrame>[
        Avc04EventFrame(
            sequence: 1,
            eventType: 'session_started',
            eventClass: 'authoritative'),
        Avc04EventFrame(
            sequence: 2,
            eventType: 'media_authorized',
            eventClass: 'authoritative',
            producer: 'external.untrusted'),
      ]);
      expect(s.mediaAuthorized, isFalse,
          reason: 'an unauthorized producer cannot open the media gate');
      expect(s.viewState.mediaState, isNot('capture_authorized'));
      expect(deriveAvatarState(s.viewState), isNot(AvatarPresentationState.speaking),
          reason: 'the dropped event never reaches an authoritative transition');
    });

    test('an observation-class event never drives an authoritative transition',
        () {
      final (SessionState s1, _) = reduce(
        SessionState.initial(),
        const Avc04EventFrame(
            sequence: 1,
            eventType: 'media_authorized',
            eventClass: 'observation'),
      );
      expect(s1.mediaAuthorized, isFalse,
          reason: 'an observation never opens the authoritative barrier');
    });
  });

  group('revocation bound', () {
    test('consent-withdrawn emits TerminateMediaLeg within the bound to a '
        'credential-free terminal', () {
      final SessionState open = _foldAll(_openMediaGate);
      expect(open.mediaAuthorized, isTrue);

      final (SessionState next, List<Effect> effects) = reduce(
        open,
        const Avc04EventFrame(
            sequence: 3,
            eventType: 'consent_withdrawn',
            eventClass: 'authoritative'),
      );

      expect(effects.whereType<TerminateMediaLeg>(), isNotEmpty,
          reason: 'the revocation bound emits TerminateMediaLeg on the '
              'withdrawal frame (sequence delta 0 ≤ the fixed bound)');
      expect(next.mediaAuthorized, isFalse,
          reason: 'the media leg terminates — a credential-free terminal');
    });
  });

  group('snapshot barrier — fix, buffer, drain once, overflow → restart', () {
    test('fix + buffer + drain once — an early forward event buffers behind the '
        'gap, then drains in order exactly once', () {
      // Fix the barrier at last_event_sequence = 2 via a snapshot.
      final (SessionState fixed, _) = reduce(
        SessionState.initial(),
        const Avc12SnapshotFrame(
            stateRevision: 1, lastEventSequence: 2, sessionEpoch: 1),
      );
      expect(fixed.lastEventSequence, 2);

      // Event 4 arrives early (gap at 3) → buffered; the cursor holds at 2.
      final (SessionState buffered, _) = reduce(
        fixed,
        const Avc04EventFrame(
            sequence: 4, eventType: 'observed', eventClass: 'observation'),
      );
      expect(buffered.lastEventSequence, 2,
          reason: 'an early event is buffered behind the gap, not applied');

      // Event 3 fills the gap → 3 then buffered 4 drain contiguously → cursor 4.
      final (SessionState drained, _) = reduce(
        buffered,
        const Avc04EventFrame(
            sequence: 3, eventType: 'observed', eventClass: 'observation'),
      );
      expect(drained.lastEventSequence, 4,
          reason: 'the buffer drains ONCE, in contiguous order');
      expect(drained.restartRequired, isFalse);
    });

    test('overflow → restart — buffering beyond capacity forces a restart '
        '(RequestSnapshotRecovery), never a silent drop', () {
      final (SessionState seeded, _) = reduce(
        SessionState.initial(),
        const Avc12SnapshotFrame(
            stateRevision: 1, lastEventSequence: 0, sessionEpoch: 1),
      );

      // Hold a gap at sequence 1 while flooding forward events past the buffer
      // capacity — each is ahead of the expected next sequence, none fills it.
      SessionState s = seeded;
      List<Effect> lastEffects = const <Effect>[];
      for (int seq = 2; seq <= reduceSnapshotBufferCapacity + 2; seq++) {
        final (SessionState next, List<Effect> effects) = reduce(
          s,
          Avc04EventFrame(
              sequence: seq, eventType: 'flood', eventClass: 'observation'),
        );
        s = next;
        lastEffects = effects;
      }

      expect(s.restartRequired, isTrue,
          reason: 'buffered events beyond the barrier force a restart');
      expect(lastEffects.whereType<RequestSnapshotRecovery>(), isNotEmpty,
          reason: 'overflow requests snapshot recovery — never a silent drop');
    });
  });
}
