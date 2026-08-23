// Reducer-isolation proof of the PRESENTATION-ONLY law (T015 deliverable;
// analyze H2; FR-010; data-model §5).
//
// LAW UNDER TEST (FR-010): profile-derived configuration reaches presentation
// surfaces only. Concretely: folding the SAME deterministic intake seed frames
// through the pure `reduce()` from the SEEDED initial state (composed by
// `sessionInitialStateProvider` when a bundle declares a surfaceDefault) and
// from the NAKED initial state (`m0InitialSessionState`) yields IDENTICAL
// normalized authority projection and identical reducer bookkeeping/effects —
// every field except the presentation EMPHASIS equal.
//
// The deterministic seed deliberately carries an AVC-12 snapshot WITHOUT a
// `presentation_mode` hint, so the authority stream never rewrites emphasis:
// whatever emphasis the profile seeded at boot SURVIVES the fold unchanged,
// which is exactly why the two final projections may differ in that one field
// alone. (A snapshot hint, when present, is itself a client-local presentation
// hint — reduce.dart keeps a bad hint fail-open precisely because it is not an
// authority axis.)
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// `hide PresentationMode`: avc_contracts' AVC-12 envelope enum shares the name;
// these tests mean avc_session's view-state enum ONLY.
import 'package:avc_contracts/avc_contracts.dart'
    hide PresentationMode;
import 'package:avc_session/avc_session.dart';

import 'package:app/avatar_profile.dart';
import 'package:app/session_notifier.dart';

/// A minimal loaded-bundle config declaring starting emphasis `work`
/// (shape mirrors the trio's bundles; only `presentation` matters here).
const AvatarProfileConfig kSeededBundle = AvatarProfileConfig(
  profileId: 'medx.reducer-isolation.test',
  presentation: PresentationConfig(
    surfaceDefault: ProfilePresentationMode.work,
    supportedModes: <ProfilePresentationMode>[
      ProfilePresentationMode.conversation,
      ProfilePresentationMode.work,
      ProfilePresentationMode.review,
    ],
  ),
);

/// A vendored-mirroring offline-acceptance seed whose authority stream NEVER
/// hints an emphasis (no `presentation_mode` in its AVC-12 snapshot block), so
/// the seeded emphasis is the only emphasis input to either fold.
SeedPayload _intakeSeedWithoutEmphasisHint() => SeedPayload(
      inputs: const <String, Object?>{
        'ids': <String, Object?>{
          'session_id': 'sess-0001',
          'persona_id': 'neutral.guide',
          'persona_version': 1,
        },
      },
      canonical: <String, Object?>{
        'events': <Object?>[
          <String, Object?>{
            'event_type': 'session_started',
            'authority': 'authoritative',
          },
          <String, Object?>{
            'event_type': 'media_authorized',
            'authority': 'authoritative',
          },
        ],
        'snapshot': <String, Object?>{
          'state_revision': 1,
        },
      },
    );

/// Fold [frames] through the PURE `reduce()` from [initial], accumulating the
/// emitted effect descriptors. No transport, no clock read — the fold itself is
/// synchronous and side-effect-free (effects are DESCRIPTORS).
(SessionState, List<Effect>) _foldAll(
  SessionState initial,
  List<InboundFrame> frames,
) {
  SessionState state = initial;
  final List<Effect> effects = <Effect>[];
  for (final InboundFrame frame in frames) {
    final (SessionState next, List<Effect> emitted) = reduce(state, frame);
    state = next;
    effects.addAll(emitted);
  }
  return (state, effects);
}

/// The canonical authority projection with the presentation emphasis REMOVED —
/// the compared surface for "identical except presentation emphasis".
String _authorityProjectionWithoutEmphasis(NormalizedViewState vs) {
  final Map<String, Object?> map = vs.toCanonicalMap()
    ..remove('presentation_mode');
  return jsonEncode(map);
}

void main() {
  test(
    'naked provider default: sessionInitialStateProvider is EXACTLY today\'s '
    'value (conversation start, intake projection)',
    () {
      final ProviderContainer container = ProviderContainer();
      addTearDown(container.dispose);
      final SessionState initial = container.read(sessionInitialStateProvider);
      expect(initial.viewState.presentationMode, PresentationMode.conversation);
      expect(initial.viewState.workflowProjection, 'intake');
      expect(initial, m0InitialSessionState(),
          reason: 'the naked composition MUST be byte-equivalent to '
              'm0InitialSessionState()');
    },
  );

  test(
    'seeded composition: sessionInitialStateProvider composes seedMode from '
    'avatarProfileProvider while workflowProjection stays intake',
    () {
      final ProviderContainer container = ProviderContainer(
        overrides: <Override>[
          avatarProfileProvider.overrideWithValue(kSeededBundle),
        ],
      );
      addTearDown(container.dispose);
      final SessionState initial = container.read(sessionInitialStateProvider);
      expect(
        initial.viewState.presentationMode,
        PresentationMode.work,
        reason: 'the declared surfaceDefault (work) MUST seed the initial '
            'client-local emphasis',
      );
      expect(
        initial.viewState.workflowProjection,
        'intake',
        reason: 'the composition MUST mirror m0InitialSessionState\'s copyWith '
            'idiom so the authoritative intake projection survives',
      );
    },
  );

  test(
    'FR-010 reducer isolation: folding the deterministic seeds from the '
    'seeded vs the naked initial state yields IDENTICAL normalized authority '
    'projection except presentation emphasis',
    () {
      final ProviderContainer container = ProviderContainer(
        overrides: <Override>[
          avatarProfileProvider.overrideWithValue(kSeededBundle),
        ],
      );
      addTearDown(container.dispose);

      final SessionState nakedInitial = m0InitialSessionState();
      final SessionState seededInitial =
          container.read(sessionInitialStateProvider);

      // Sanity: the ONLY difference between the two initial states is the
      // presentation emphasis (+ nothing else).
      expect(seededInitial.viewState.presentationMode, PresentationMode.work);
      expect(nakedInitial.viewState.presentationMode,
          PresentationMode.conversation);
      expect(
        _authorityProjectionWithoutEmphasis(seededInitial.viewState),
        _authorityProjectionWithoutEmphasis(nakedInitial.viewState),
        reason: 'precondition: the compositions differ ONLY in emphasis',
      );
      expect(
        seededInitial.copyWith(viewState: nakedInitial.viewState),
        nakedInitial,
        reason: 'precondition: reducer bookkeeping starts identical too',
      );

      final List<InboundFrame> frames =
          m0FramesFromSeed(_intakeSeedWithoutEmphasisHint());

      final (SessionState nakedFinal, List<Effect> nakedEffects) =
          _foldAll(nakedInitial, frames);
      final (SessionState seededFinal, List<Effect> seededEffects) =
          _foldAll(seededInitial, frames);

      // THE LAW (FR-010): identical normalized AUTHORITY projection…
      expect(
        _authorityProjectionWithoutEmphasis(seededFinal.viewState),
        _authorityProjectionWithoutEmphasis(nakedFinal.viewState),
        reason: 'folding the same deterministic seeds from the seeded vs the '
            'naked initial state MUST produce identical authority projection '
            '(every field except presentation emphasis)',
      );
      // …identical reducer bookkeeping (fencing / recovery / idempotency /
      // barrier state)…
      expect(seededFinal.stateRevision, nakedFinal.stateRevision);
      expect(seededFinal.lastEventSequence, nakedFinal.lastEventSequence);
      expect(seededFinal.sessionEpoch, nakedFinal.sessionEpoch);
      expect(seededFinal.mediaAuthorized, nakedFinal.mediaAuthorized);
      expect(seededFinal.appliedCommandIds, nakedFinal.appliedCommandIds);
      expect(seededFinal.restartRequired, nakedFinal.restartRequired);
      expect(seededFinal.pendingEvents, nakedFinal.pendingEvents);
      // …and identical emitted effect descriptors.
      expect(
        seededEffects,
        nakedEffects,
        reason: 'the profile seed MUST NOT change what the reducer EMITS '
            '(presentation-only law, FR-010)',
      );

      // And the one allowed difference persists end-to-end: the seeded
      // emphasis survived the authority stream untouched (the seed carried no
      // emphasis hint), proving emphasis is client-local presentation only.
      expect(seededFinal.viewState.presentationMode, PresentationMode.work,
          reason: 'the profile-seeded emphasis is the client-local starting '
              'state and survives folds that carry no emphasis hint');
      expect(nakedFinal.viewState.presentationMode, PresentationMode.conversation,
          reason: 'the naked fold keeps today\'s conversation baseline');
    },
  );
}
