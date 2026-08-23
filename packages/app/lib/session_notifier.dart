// The ONE thin Riverpod `Notifier` over the pure core (T039 — US1 / M0; locked
// decision 2 / research R3).
//
// Locked decision 2: state binding = Riverpod 2, ONE thin `Notifier` over the
// pure, synchronous session core. The reducer (`reduce`) is pure and
// synchronous, so this Notifier folds an ORDERED, in-memory scenario of
// [InboundFrame]s through `reduce` SYNCHRONOUSLY — no Stream/async layer that
// would inject ordering nondeterminism the runtime does not have. Keeping
// Riverpod to this single thin Notifier means a later state-management swap is a
// wrapper change.
//
// PROVIDER OVERRIDES ARE THE SEAM (locked decision 2): the four providers below
// are exactly the fixture-replay / injected-clock+id seam —
//   * [sessionScenarioProvider] — the ordered fixture-replay scenario (the
//     harness/tests OVERRIDE it per selected deterministic seed);
//   * [clockProvider] / [idSourceProvider] — the injected Clock / IdSource ports
//     (deterministic fixture bindings by default; a live binding overrides them
//     with ZERO reducer/UI change — SC-011);
//   * [sessionInitialStateProvider] — the replay's initial authority context.
// The Notifier reads them via `ref`; a test/harness swaps a binding by passing a
// provider override to `ProviderScope` — no reducer or UI change.
//
// M0 SCOPE: the fold is READ-ONLY (no command is emitted), so the injected
// Clock/IdSource are wired-but-quiescent seams (exposed via [SessionNotifier.clock]
// / [SessionNotifier.idSource] for the US2 command-submit path that mints
// `command_id`s and stamps them). The fold is stepped by the harness (T042):
// [SessionNotifier.stepNext] folds the next frame and records the emitted
// [Effect]s for the emitted-event inspector.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:avc_contracts/avc_contracts.dart'
    show AvatarProfileConfig, ProfilePresentationMode;
import 'package:avc_session/avc_session.dart';
import 'package:avc_adapters_fixture/avc_adapters_fixture.dart';

import 'avatar_profile.dart' show avatarProfileProvider, presentationModeOf;

/// The injected monotonic [Clock] seam (deterministic [VirtualClock] by default;
/// never a wall clock). Overridable — the live binding swaps in behind this exact
/// provider with zero reducer/UI change.
final Provider<Clock> clockProvider =
    Provider<Clock>((Ref ref) => VirtualClock());

/// The injected deterministic [IdSource] seam ([DeterministicIdSource] by
/// default; never ambient randomness). Overridable.
final Provider<IdSource> idSourceProvider =
    Provider<IdSource>((Ref ref) => DeterministicIdSource());

/// THE fixture-replay seam: the ordered [InboundFrame] scenario the Notifier
/// folds. Defaults to empty; the XF_LAB harness (T042) and tests OVERRIDE it per
/// selected deterministic seed (e.g. `m0FramesFromSeed(seed)`).
final Provider<List<InboundFrame>> sessionScenarioProvider =
    Provider<List<InboundFrame>>((Ref ref) => const <InboundFrame>[]);

/// The replay's initial authority context (M0 seeds the intake workflow
/// projection — see `m0InitialSessionState`). Overridable for other scenarios.
///
/// T015 (US1; data-model §5): the provider WATCHES [avatarProfileProvider] and
/// composes the seeded initial state — a config carrying
/// `presentation.surfaceDefault` ⇒ M0-equivalent construction with that
/// client-local emphasis seeded via `SessionState.initial(seedMode:)`
/// (mirroring `m0InitialSessionState`'s copyWith idiom so the authoritative
/// `workflowProjection` stays `intake`). No config, or a config without a
/// presentation block (FR-013 overlay semantics) ⇒ EXACTLY today's value.
/// The seed is PRESENTATION-ONLY (FR-010): it never touches authority.
///
/// Declares `dependencies: [avatarProfileProvider]` per the nested-scope
/// re-creation law (see the documented Step-0/0 note on
/// [sessionRunProvider]): a nested scope overriding the profile seam
/// re-creates this provider instead of silently reading the root binding.
final Provider<SessionState> sessionInitialStateProvider =
    Provider<SessionState>(
  (Ref ref) {
    final AvatarProfileConfig? config = ref.watch(avatarProfileProvider);
    final ProfilePresentationMode? declaredSeed =
        config?.presentation?.surfaceDefault;
    if (declaredSeed == null) {
      return m0InitialSessionState();
    }
    // M0-equivalent construction carrying the profile's starting emphasis:
    // same listening baseline, same authoritative intake projection — ONLY the
    // client-local emphasis differs (presentation-only law, FR-010).
    final SessionState base = SessionState.initial(
      seedMode: presentationModeOf(declaredSeed),
    );
    return base.copyWith(
      viewState: base.viewState.copyWith(
        workflowProjection: m0DefaultWorkflowProjection,
      ),
    );
  },
  dependencies: <ProviderOrFamily>[avatarProfileProvider],
);

/// The thin Notifier's exposed run — the folded [SessionState] plus the harness
/// bookkeeping (how many frames applied, of how many, and the [Effect]s the last
/// step emitted for the inspector). Immutable value snapshot.
class SessionRun {
  const SessionRun({
    required this.session,
    required this.cursor,
    required this.total,
    this.lastEffects = const <Effect>[],
  });

  /// The immutable folded session state up to [cursor].
  final SessionState session;

  /// Frames applied so far (0..[total]).
  final int cursor;

  /// Total frames in the loaded scenario.
  final int total;

  /// The effects the MOST RECENT step emitted (the emitted-event inspector's
  /// source). Empty before the first step and after a reset.
  final List<Effect> lastEffects;

  /// The compared normalized view-state projection (what the shell renders).
  NormalizedViewState get viewState => session.viewState;

  /// Whether every frame in the scenario has been folded.
  bool get isComplete => cursor >= total;

  /// Whether at least one more frame remains to step.
  bool get hasNext => cursor < total;
}

/// The ONE thin Notifier over the pure core. Folds the injected scenario through
/// `reduce` synchronously, stepped by the harness.
class SessionNotifier extends Notifier<SessionRun> {
  late List<InboundFrame> _frames;
  late Clock _clock;
  late IdSource _idSource;

  @override
  SessionRun build() {
    _frames = ref.watch(sessionScenarioProvider);
    _clock = ref.watch(clockProvider);
    _idSource = ref.watch(idSourceProvider);
    final SessionState initial = ref.watch(sessionInitialStateProvider);
    return SessionRun(
      session: initial,
      cursor: 0,
      total: _frames.length,
    );
  }

  /// The injected clock seam — the US2 command-submit path stamps with it. Never
  /// a wall clock (a [VirtualClock] in v1).
  Clock get clock => _clock;

  /// The injected id seam — the US2 command-submit path mints `command_id`s from
  /// it. Never ambient randomness (a [DeterministicIdSource] in v1).
  IdSource get idSource => _idSource;

  /// Fold the NEXT frame in the scenario (the harness "event step-by-sequence"
  /// control). No-op once complete. Records the emitted effects for the
  /// inspector. Pure + synchronous — the reducer emits descriptors, never
  /// executed here.
  void stepNext() {
    final SessionRun run = state;
    if (run.cursor >= _frames.length) {
      return;
    }
    final InboundFrame frame = _frames[run.cursor];
    final (SessionState next, List<Effect> effects) =
        reduce(run.session, frame);
    state = SessionRun(
      session: next,
      cursor: run.cursor + 1,
      total: _frames.length,
      lastEffects: effects,
    );
  }

  /// Fold EVERY remaining frame at once (accumulating the last step's effects).
  void stepAll() {
    while (state.hasNext) {
      stepNext();
    }
  }

  /// Reset to the initial authority context (the harness scenario re-arm).
  void reset() {
    state = SessionRun(
      session: ref.read(sessionInitialStateProvider),
      cursor: 0,
      total: _frames.length,
    );
  }
}

/// THE single thin Notifier binding (locked decision 2).
///
/// Declares `dependencies` on EVERY overridable seam `build()` watches — the
/// fixture-replay scenario AND the injected clock / id / initial-state seams — so
/// the Notifier RE-CREATES inside a nested `ProviderScope` that overrides ANY of
/// them and observes that override, rather than rooting in the top-level scope and
/// silently reading the DEFAULT/parent seam (the "Step 0 / 0" bug — and, for a
/// scope overriding only the clock/id/initial-state, a notifier that reads the
/// parent binding instead). An INCOMPLETE `dependencies` list leaves the notifier
/// rooted whenever a scope overrides a watched-but-undeclared seam. Inert in
/// production (`main.dart` mounts a root-only scope with no overrides, so scoping
/// never triggers) — the seam invariant "provider overrides ARE the seam" is
/// preserved at the declaration site.
final NotifierProvider<SessionNotifier, SessionRun> sessionRunProvider =
    NotifierProvider<SessionNotifier, SessionRun>(
  SessionNotifier.new,
  dependencies: <ProviderOrFamily>[
    sessionScenarioProvider,
    clockProvider,
    idSourceProvider,
    sessionInitialStateProvider,
  ],
);

/// The DERIVED avatar presentation state — the pure selector over the folded
/// view-state (presentation is derived from authority; the renderer sees no
/// kernel state). Recomputes as the run advances.
///
/// Declares `dependencies: [sessionRunProvider]` so it, too, re-creates inside
/// the nested demo scope and derives from the RE-SCOPED run — otherwise it would
/// resolve the root-rooted (empty) run even after the run itself re-scopes.
final Provider<AvatarPresentationState> avatarPresentationProvider =
    Provider<AvatarPresentationState>(
  (Ref ref) => deriveAvatarState(ref.watch(sessionRunProvider).viewState),
  dependencies: <ProviderOrFamily>[sessionRunProvider],
);
