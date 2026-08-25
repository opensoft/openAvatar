// The XF_LAB developer harness entrypoint — the FULL lab harness (T086 — US5 /
// F4; FR-032/FR-031; contracts/shell-and-ui.md § Keyboard focus note).
//
// COMPILED OUT OF PRODUCTION: this is the DEV harness entrypoint, distinct from
// the production `main.dart` (T088). It is gated by the `XF_LAB` compile-out
// ([kHarnessCompiledIn] via `bool.fromEnvironment`): the harness runs only when
// built with `--dart-define=XF_LAB=true`; the production build never compiles this
// surface, and every harness widget mounts behind a [HarnessBoundary] that trips
// an assertion in a non-lab build (FR-031). Gate vii additionally asserts absence.
//
// The FULL harness controls (FR-032) — all FIXTURE OPERATIONS only:
//   1. SCENARIO SELECTOR over the vendored deterministic seeds (the fixture-replay
//      seam, a `sessionScenarioProvider` override per selection).
//   2. EVENT STEP / SCRUB BY SEQUENCE — step the next ordered `InboundFrame`,
//      step all, reset, or SCRUB to an arbitrary sequence via the slider.
//   3. LATENCY + FAILURE INJECTION — a HARNESS-SIDE transport decoration (injected
//      virtual-clock delta + a frame-stream transform; [InjectingScenario]), never
//      a reducer/adapter-lib change (determinism law binds the pure packages).
//   4. VIEWPORT SWITCH — render the production shell at a selectable viewport size.
//   5. PSEUDO-LOCALE + REDUCED-MOTION toggles — drive the SAME production flags the
//      shell reads (a `PseudoLocaleScope` + `MediaQuery.disableAnimations`), FR-032:
//      one source, exercised on the production surface, never a second one.
//   6. EMITTED-EVENT INSPECTOR — the ordered AVC-04 effect log + `state_revision` +
//      `last_event_sequence` (descriptors only; never executed here).
//
// The seeds are the VENDORED deterministic fixtures (read-only assets); the harness
// loads them from disk through the SAME pure surfaces the gates use (the fixture
// loader → `m0FramesFromSeed`), never ad-hoc YAML traversal. Seed resolution puts
// the PACKAGED location first (`<dir of Platform.resolvedExecutable>/fixtures/
// deterministic`, populated by tool/build_linux_releases.sh) ahead of the
// development working-directory candidates, so a release bundle launched from any
// working directory finds its seeds.
//
// THE LAB DEMO PROFILE BUNDLE (change harden-patient-intake-demo-release § 4 —
// profile-driven demo identity). The demo's DOMAIN identity — persona id, display
// name, starting emphasis, handoff roles, declared controls, accessibility
// baseline — is NOT authored in this file and appears nowhere in this
// repository's source. It is DATA: a lab-only bundle at `packages/app/demo/
// profile/` (a profile document plus the persona catalog it references), resolved
// beside the packaged executable exactly like the fixture seeds, and seeded
// through the SAME `avatarProfileProvider` override the production entrypoint
// uses. The three-outcome decision is production's own: [resolveProfileBoot] is
// reused verbatim over a directory-backed [AssetBundle], so ABSENT ⇒ NAKED LAB
// (an override-free launch of today's neutral harness) and PRESENT-but-INVALID ⇒
// FAIL CLOSED (only [ProfileBootErrorScreen] mounts; nothing from the bundle is
// applied and the harness never boots) hold identically here (FR-002/FR-003).
// The bundle is lab-only: `lib/main.dart` never references it, the app package
// declares it under NO `assets:` key, and `gate-demo-release-surface` asserts
// both statically. The harness window/app-bar title stays the existing NEUTRAL
// harness string — it never becomes a domain title (this change takes no
// dependency on the unlanded branding overlay).
library;

import 'dart:async';
import 'dart:io' show Directory, File, Platform;
import 'dart:typed_data' show ByteData, Uint8List;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show CachingAssetBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yaml/yaml.dart' show loadYaml;

import 'package:avc_contracts/avc_contracts.dart' show AvatarProfileConfig;
import 'package:avc_contracts/fixtures/fixtures.dart';
import 'package:avc_session/avc_session.dart';

import 'adaptive_avatar_shell.dart';
import 'avatar_profile.dart'
    show ProfileBootErrorScreen, a11yToggleSeedsOf, avatarProfileProvider;
import 'harness/harness_guard.dart';
import 'harness/injecting_scenario.dart';
import 'localization/pseudo_locale.dart';
// The PRODUCTION boot decision seam, reused verbatim by the harness so the
// ABSENT-versus-INVALID distinction cannot drift between the two entrypoints.
// (Direction of dependency: harness → production. The reverse — production
// importing any harness surface — is what gate vii forbids.)
import 'main.dart'
    show
        ProfileBootInvalid,
        ProfileBootLoaded,
        ProfileBootNaked,
        ProfileBootOutcome,
        debugAssertNoBootError,
        resolveProfileBoot;
import 'session_notifier.dart';

/// An optional starting scenario id (`--dart-define=XF_LAB_SCENARIO=...`).
const String _kInitialScenario =
    String.fromEnvironment('XF_LAB_SCENARIO', defaultValue: 'offline-acceptance');

/// Whether an EXPLICIT `--dart-define=XF_LAB_SCENARIO` override was supplied. When
/// false the harness defaults to the curated intake track (never a hidden Advanced
/// seed); when true the named seed is honored (and, if non-intake, surfaced by
/// auto-enabling the Advanced selector).
const bool _kHasScenarioOverride = bool.hasEnvironment('XF_LAB_SCENARIO');

/// The explicit starting-scenario override, or null when none was supplied.
const String? _kScenarioOverride =
    _kHasScenarioOverride ? _kInitialScenario : null;

/// The curated "Patient intake" demo track: the five `intake-*` seeds in a FIXED
/// presentation order (matched by an id SUBSTRING so the disk enumeration order
/// is irrelevant), each with a short presenter label. The remaining vendored
/// seeds are never deleted — they move behind the "Advanced (all seeds)" toggle.
const List<(String, String)> kIntakeDemoTrack = <(String, String)>[
  ('intake-happy-path', 'Happy path'),
  ('intake-ask-only-the-gap', 'Ask only the gap'),
  ('intake-idempotency-conflict', 'Idempotency conflict'),
  ('intake-supersede-correction', 'Supersede correction'),
  ('intake-decline-withdraw', 'Decline / withdraw'),
];

/// The Kiosk presentation viewport — presenter mode hides the harness control
/// chrome at this size so the production shell fills the frame.
const Size kKioskViewport = Size(1440, 900);

/// THE harness window / app-bar title: the existing NEUTRAL harness string.
///
/// It is deliberately NOT a domain title and deliberately NOT read from a
/// branding overlay (`add-branding-overlay` is active and unlanded; this change
/// takes no dependency on it). Domain identity reaches rendered surfaces only as
/// profile-bundle data — see the library header.
const String kLabAppTitle = 'Avatar Client Lab — XF_LAB harness';

/// The key of the ONE capture [RepaintBoundary] mounted by [LabApp]'s
/// `MaterialApp.builder`, from which the real-window walkthrough grabs its named
/// checkpoints in-process.
const Key kLabWindowCaptureBoundaryKey =
    ValueKey<String>('lab-window-capture-boundary');

/// THE harness theme, shared by every surface the harness can mount (the
/// pending-boot screen, the fail-closed boot screen, and [LabApp] itself) so an
/// early frame never flashes a different chrome. Harness-side only — the
/// PRODUCTION shell inside it is unchanged, so no golden moves.
final ThemeData kLabTheme =
    ThemeData(brightness: Brightness.dark, useMaterial3: true);

/// The key of the harness viewport frame, carrying the SELECTED viewport label
/// (e.g. `lab-viewport:Kiosk 1440×900`), so the walkthrough can assert the exact
/// presented surface size.
Key labViewportKey(String label) => ValueKey<String>('lab-viewport:$label');

void main() {
  assert(
    kHarnessCompiledIn,
    'main_lab is the XF_LAB dev harness; build it with --dart-define=XF_LAB=true '
    '(production uses main.dart and never compiles this surface).',
  );
  // SYNCHRONOUS entrypoint (the platform walkthrough launches it as `lab.main()`
  // and pumps): the demo-bundle boot future is started here and resolved INSIDE
  // [LabRoot], which mounts the root [ProviderScope] — carrying the
  // `avatarProfileProvider` override — only once the outcome is known.
  runApp(LabRoot(profileBoot: resolveLabDemoProfileBoot()));
}

// ---------------------------------------------------------------------------
// The lab-only demo profile bundle (§4 profile-driven demo identity).
// ---------------------------------------------------------------------------

/// The bundle-root directory NAME of the lab demo profile bundle, relative to
/// the app package (and, in a release bundle, to the packaged executable).
///
/// Deliberately NOT `assets/profile/`: that is the PRODUCTION overlay convention
/// a distribution declares in its own pubspec. This bundle is lab-only and is
/// declared under no `assets:` key at all, so the production build neither
/// references nor carries it (`gate-demo-release-surface` asserts both).
const String kLabDemoProfileDir = 'demo/profile';

/// Resolve the lab demo profile bundle's directory, PACKAGED location first.
///
/// Candidate order mirrors [loadDeterministicScenarios]: beside the running
/// executable (where tool/build_linux_releases.sh copies it), then the
/// development working-directory candidates (workspace root, the app package,
/// a sibling member package). Returns null when no candidate exists — an ABSENT
/// bundle, which is a VALID configuration selecting the neutral defaults.
Directory? resolveLabDemoProfileDirectory() {
  final String executableDirectory =
      File(Platform.resolvedExecutable).parent.path;
  final List<String> candidates = <String>[
    '$executableDirectory/$kLabDemoProfileDir',
    'packages/app/$kLabDemoProfileDir',
    kLabDemoProfileDir,
    '../app/$kLabDemoProfileDir',
    '../../packages/app/$kLabDemoProfileDir',
  ];
  for (final String candidate in candidates) {
    final Directory dir = Directory(candidate);
    if (dir.existsSync()) {
      return dir;
    }
  }
  return null;
}

/// Boot the lab demo profile bundle through PRODUCTION's own decision seam.
///
/// The bundle lives on DISK (it is not a packaged Flutter asset), so the disk
/// directory is adapted to the [AssetBundle] interface [resolveProfileBoot]
/// consumes ([_DirectoryAssetBundle]) rather than re-implementing the
/// three-outcome logic: ABSENT ⇒ [ProfileBootNaked], VALID ⇒
/// [ProfileBootLoaded], PRESENT-but-invalid ⇒ [ProfileBootInvalid] with the
/// EXACT typed error, decided by the same code production runs, against the same
/// client capability table.
Future<ProfileBootOutcome> resolveLabDemoProfileBoot() async {
  final Directory? root = resolveLabDemoProfileDirectory();
  if (root == null) {
    return const ProfileBootNaked();
  }
  return resolveLabDemoProfileBootIn(root);
}

/// Boot decision for an EXPLICIT bundle root — the injectable seam the boot
/// conformance suites drive (absent file, malformed document, dangling catalog),
/// identical to what [resolveLabDemoProfileBoot] runs in the harness.
@visibleForTesting
Future<ProfileBootOutcome> resolveLabDemoProfileBootIn(Directory root) =>
    resolveProfileBoot(_DirectoryAssetBundle(root));

/// A read-only [AssetBundle] over ONE on-disk bundle root, mapping the
/// conventional `assets/profile/<name>` asset keys production probes onto
/// `<root>/<name>` files.
///
/// A missing file raises rootBundle's own `Unable to load asset` [FlutterError]
/// — the ONLY signal production maps to ABSENT — so ABSENT-versus-INVALID is
/// decided identically for a disk bundle and a packaged one. Pure file reads:
/// no clock, no entropy, no network.
class _DirectoryAssetBundle extends CachingAssetBundle {
  _DirectoryAssetBundle(this.root);

  /// The bundle root on disk (the directory holding `profile.yaml`).
  final Directory root;

  static const String _keyPrefix = 'assets/profile/';

  @override
  Future<ByteData> load(String key) async {
    if (!key.startsWith(_keyPrefix)) {
      throw FlutterError('Unable to load asset: "$key".');
    }
    final File file = File('${root.path}/${key.substring(_keyPrefix.length)}');
    if (!file.existsSync()) {
      throw FlutterError('Unable to load asset: "$key".');
    }
    final Uint8List bytes = file.readAsBytesSync();
    return ByteData.view(bytes.buffer, bytes.offsetInBytes, bytes.lengthInBytes);
  }
}

/// The harness ROOT: resolves the demo-bundle boot outcome, then mounts exactly
/// one of the three outcomes — the SAME shape production `main()` mounts.
///
/// * PRESENT-but-INVALID ⇒ FAIL CLOSED: only [ProfileBootErrorScreen] mounts.
///   [LabApp] (and therefore every harness surface) never boots.
/// * ABSENT ⇒ NAKED LAB: an override-FREE [ProviderScope] — today's neutral
///   harness, byte-for-byte.
/// * VALID ⇒ the ONE provider seam: `avatarProfileProvider.overrideWithValue`.
class LabRoot extends StatelessWidget {
  const LabRoot({super.key, required this.profileBoot});

  /// The in-flight demo-bundle boot decision.
  final Future<ProfileBootOutcome> profileBoot;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ProfileBootOutcome>(
      future: profileBoot,
      builder:
          (BuildContext context, AsyncSnapshot<ProfileBootOutcome> snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return MaterialApp(
            title: kLabAppTitle,
            debugShowCheckedModeBanner: false,
            theme: kLabTheme,
            home: const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            ),
          );
        }
        return labRootFor(snapshot.data ?? const ProfileBootNaked());
      },
    );
  }
}

/// Build the mounted tree for a resolved [outcome] (the branch [LabRoot] shows).
///
/// Exposed so the boot-conformance suites can assert the three branches without
/// a disk bundle; harness behaviour is unchanged.
@visibleForTesting
Widget labRootFor(ProfileBootOutcome outcome) {
  // Debug/lab parity with production: an INVALID bundle additionally THROWS its
  // typed error in debug builds, so a broken demo bundle fails LOUD on the bench.
  debugAssertNoBootError(outcome);
  if (outcome case ProfileBootInvalid(:final error)) {
    return MaterialApp(
      title: kLabAppTitle,
      debugShowCheckedModeBanner: false,
      theme: kLabTheme,
      home: Scaffold(body: ProfileBootErrorScreen(error: error)),
    );
  }
  final AvatarProfileConfig? config = switch (outcome) {
    ProfileBootLoaded(:final config) => config,
    _ => null,
  };
  return ProviderScope(
    overrides: config == null
        ? const <Override>[]
        : <Override>[avatarProfileProvider.overrideWithValue(config)],
    child: const LabApp(),
  );
}

/// One selectable harness scenario: a named vendored deterministic seed reduced
/// to its ordered [InboundFrame]s (via `m0FramesFromSeed`).
class LabScenario {
  const LabScenario({required this.id, required this.frames});

  final String id;
  final List<InboundFrame> frames;
}

/// Load every vendored deterministic seed as a [LabScenario], resolving the seeds
/// directory across the desktop run working directories, mirroring the gate (iii)
/// runner's candidates.
Future<List<LabScenario>> loadDeterministicScenarios() async {
  // PACKAGED location FIRST: tool/build_linux_releases.sh copies the vendored
  // deterministic seeds to `fixtures/deterministic` beside the lab binary, so a
  // release bundle launched from an unrelated working directory still populates
  // the curated intake track. The development candidates follow unchanged.
  final String executableDirectory =
      File(Platform.resolvedExecutable).parent.path;
  final List<String> candidates = <String>[
    '$executableDirectory/fixtures/deterministic',
    'packages/avc_contracts/assets/contract-v1.8/examples/avatar-first-ui/fixtures/deterministic',
    '../avc_contracts/assets/contract-v1.8/examples/avatar-first-ui/fixtures/deterministic',
    '../../packages/avc_contracts/assets/contract-v1.8/examples/avatar-first-ui/fixtures/deterministic',
  ];
  Directory? dir;
  for (final String candidate in candidates) {
    if (Directory(candidate).existsSync()) {
      dir = Directory(candidate);
      break;
    }
  }
  if (dir == null) {
    return const <LabScenario>[];
  }

  final List<File> files = dir
      .listSync()
      .whereType<File>()
      .where((File f) => f.path.endsWith('.yaml'))
      .toList()
    ..sort((File a, File b) => a.path.compareTo(b.path));

  const FixtureLoader loader = FixtureLoader();
  final List<LabScenario> scenarios = <LabScenario>[];
  for (final File file in files) {
    final Object? doc = loadYaml(file.readAsStringSync());
    final FixtureRecord record = loader.loadUiExampleFixture(doc);
    final FixturePayload payload = record.payload;
    if (payload is! SeedPayload) {
      continue; // not a deterministic seed
    }
    scenarios.add(
      LabScenario(id: record.id, frames: m0FramesFromSeed(payload)),
    );
  }
  return scenarios;
}

/// Test-only seam: build the harness home over an in-memory scenario list
/// (bypassing the disk fixture loader) so a widget test can drive the real
/// `_LabHomeState` rebuild path — the memoized-decorated-frames behaviour
/// (cursor survival under an active failure mode). Not referenced by the
/// production `main.dart` or the harness `main()`; harness behaviour is
/// unchanged.
@visibleForTesting
Widget buildLabHomeForTest(
  List<LabScenario> scenarios, {
  String? scenarioOverride,
}) =>
    _LabHome(scenarios: scenarios, scenarioOverride: scenarioOverride);

/// THE harness application, launchable by the platform walkthrough.
///
/// Public (was private) for exactly one reason: the real-window walkthrough
/// drives THIS app class in a platform window on the Linux desktop device. Its
/// [MaterialApp.builder] mounts the keyed capture [RepaintBoundary] the
/// walkthrough grabs its checkpoints from (Flutter 3.44.4 implements no
/// `integration_test` screenshot channel on Linux).
class LabApp extends StatelessWidget {
  const LabApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      // The NEUTRAL harness title — never a domain title (§4.3). Domain identity
      // reaches a rendered surface only as profile-bundle data.
      title: kLabAppTitle,
      debugShowCheckedModeBanner: false,
      theme: kLabTheme,
      // The in-process capture surface: everything the harness renders sits
      // inside ONE keyed RepaintBoundary, so a walkthrough checkpoint is the
      // rendered Flutter surface (window-manager decoration excluded).
      builder: (BuildContext context, Widget? child) => RepaintBoundary(
        key: kLabWindowCaptureBoundaryKey,
        child: child,
      ),
      // Every harness surface mounts behind the boundary — a harness widget in a
      // non-lab build trips an assertion (FR-031).
      home: HarnessBoundary(
        child: FutureBuilder<List<LabScenario>>(
          future: loadDeterministicScenarios(),
          builder:
              (BuildContext context, AsyncSnapshot<List<LabScenario>> snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }
            final List<LabScenario> scenarios =
                snap.data ?? const <LabScenario>[];
            if (scenarios.isEmpty) {
              return const Scaffold(
                body: Center(
                    child: Text('No vendored deterministic seeds found.')),
              );
            }
            return _LabHome(
              scenarios: scenarios,
              scenarioOverride: _kScenarioOverride,
            );
          },
        ),
      ),
    );
  }
}

/// A selectable harness viewport (the viewport-switch control).
class _LabViewport {
  const _LabViewport(this.label, this.size);
  final String label;
  final Size? size; // null = fill (responsive to the window)

  static const List<_LabViewport> all = <_LabViewport>[
    _LabViewport('Fill', null),
    _LabViewport('Compact 390×844', Size(390, 844)),
    _LabViewport('Tablet 768×1024', Size(768, 1024)),
    _LabViewport('Kiosk 1440×900', Size(1440, 900)),
  ];
}

/// Holds the current scenario selection + the harness injection/toggle state; a
/// keyed [ProviderScope] re-initializes the thin Notifier with the DECORATED
/// seed frames (the fixture-replay + failure-injection seam).
class _LabHome extends StatefulWidget {
  const _LabHome({required this.scenarios, this.scenarioOverride});

  final List<LabScenario> scenarios;

  /// The explicit starting-scenario override (null = none → default to the
  /// curated intake track). Test seam for the launch-selection behaviour.
  final String? scenarioOverride;

  @override
  State<_LabHome> createState() => _LabHomeState();
}

class _LabHomeState extends State<_LabHome> {
  late int _selected = _initialIndex();
  Duration _latency = Duration.zero;
  HarnessFailureMode _failureMode = HarnessFailureMode.none;
  _LabViewport _viewport = _LabViewport.all.first;
  bool _pseudoLocale = false;
  bool _reducedMotion = false;

  int _initialIndex() {
    final String? override = widget.scenarioOverride;
    if (override == null) {
      // No explicit override → default to the FIRST resolved intake-track entry
      // (a visible, selected intake seed with a functional presenter) rather than
      // a hidden Advanced (non-intake) seed with no intake radio checked.
      final int intakeFirst = _firstIntakeIndex();
      if (intakeFirst >= 0) {
        return intakeFirst;
      }
      return 0; // no intake seed present — fall back to the first scenario
    }
    // An explicit override → honor the named seed (a non-intake seed is surfaced
    // by the auto-enabled Advanced toggle, see `_LabBodyState._advanced`).
    final int i = widget.scenarios
        .indexWhere((LabScenario s) => s.id.contains(override));
    if (i >= 0) {
      return i;
    }
    final int intakeFirst = _firstIntakeIndex();
    return intakeFirst >= 0 ? intakeFirst : 0;
  }

  /// The index of the first resolved intake-track entry (in fixed demo order), or
  /// -1 when none of the curated intake seeds is present.
  int _firstIntakeIndex() {
    for (final (String idPart, String _) in kIntakeDemoTrack) {
      final int i = widget.scenarios
          .indexWhere((LabScenario s) => s.id.contains(idPart));
      if (i >= 0) {
        return i;
      }
    }
    return -1;
  }

  /// Memoized decorated frames + the key they were computed for. Under a failure
  /// mode `InjectingScenario.frames` returns a fresh `base.sublist(...)` on every
  /// call, so recomputing it on every `build` would hand the SAME keyed
  /// `ProviderScope` a NEW-identity override value on unrelated rebuilds
  /// (latency, viewport, pseudo-locale, reduced-motion) — re-running
  /// `SessionNotifier.build` and resetting the run cursor mid-demo. Memoizing by
  /// exactly the frame-affecting inputs `(scenario, failureMode)` keeps the list
  /// identity stable across those rebuilds.
  List<InboundFrame>? _decoratedFrames;
  String? _decoratedFramesKey;

  List<InboundFrame> _memoizedDecoratedFrames(LabScenario scenario) {
    final String key = 'scenario-${scenario.id}-${_failureMode.name}';
    if (_decoratedFramesKey != key || _decoratedFrames == null) {
      _decoratedFramesKey = key;
      // Latency does not change the frames (it is applied by the stepper), so it
      // is deliberately excluded from the memo key.
      _decoratedFrames = InjectingScenario(
        base: scenario.frames,
        failureMode: _failureMode,
      ).frames;
    }
    return _decoratedFrames!;
  }

  @override
  Widget build(BuildContext context) {
    final LabScenario scenario = widget.scenarios[_selected];
    final List<InboundFrame> decoratedFrames =
        _memoizedDecoratedFrames(scenario);
    return ProviderScope(
      // Re-key on the frame-affecting inputs so the Notifier re-arms from the
      // decorated stream (scenario selection + failure-injection transform).
      key: ValueKey<String>('scenario-${scenario.id}-${_failureMode.name}'),
      overrides: <Override>[
        // THE fixture-replay + failure-injection seam (memoized identity).
        sessionScenarioProvider.overrideWithValue(decoratedFrames),
      ],
      child: _LabBody(
        scenarios: widget.scenarios,
        selected: _selected,
        latency: _latency,
        failureMode: _failureMode,
        viewport: _viewport,
        pseudoLocale: _pseudoLocale,
        reducedMotion: _reducedMotion,
        onSelect: (int i) => setState(() => _selected = i),
        onLatency: (Duration d) => setState(() => _latency = d),
        onFailureMode: (HarnessFailureMode m) =>
            setState(() => _failureMode = m),
        onViewport: (_LabViewport v) => setState(() => _viewport = v),
        onPseudoLocale: (bool v) => setState(() => _pseudoLocale = v),
        onReducedMotion: (bool v) => setState(() => _reducedMotion = v),
      ),
    );
  }
}

class _LabBody extends ConsumerStatefulWidget {
  const _LabBody({
    required this.scenarios,
    required this.selected,
    required this.latency,
    required this.failureMode,
    required this.viewport,
    required this.pseudoLocale,
    required this.reducedMotion,
    required this.onSelect,
    required this.onLatency,
    required this.onFailureMode,
    required this.onViewport,
    required this.onPseudoLocale,
    required this.onReducedMotion,
  });

  final List<LabScenario> scenarios;
  final int selected;
  final Duration latency;
  final HarnessFailureMode failureMode;
  final _LabViewport viewport;
  final bool pseudoLocale;
  final bool reducedMotion;
  final ValueChanged<int> onSelect;
  final ValueChanged<Duration> onLatency;
  final ValueChanged<HarnessFailureMode> onFailureMode;
  final ValueChanged<_LabViewport> onViewport;
  final ValueChanged<bool> onPseudoLocale;
  final ValueChanged<bool> onReducedMotion;

  @override
  ConsumerState<_LabBody> createState() => _LabBodyState();
}

class _LabBodyState extends ConsumerState<_LabBody> {
  /// The running emitted-event log — appended each step (the inspector's source).
  final List<String> _emittedLog = <String>[];

  /// True while a latency-paced "play" loop is advancing frames.
  bool _playing = false;

  /// Whether the "Advanced (all seeds)" selector is revealed (purely a harness
  /// presentation toggle — it does not affect the fixture-replay scope key).
  /// Auto-enabled at launch when the initial selection is a non-intake (Advanced)
  /// seed — e.g. an explicit non-intake `XF_LAB_SCENARIO` override — so that
  /// selection is VISIBLE rather than a hidden, silently-driven scenario (F3).
  late bool _advanced = _advancedSeedIndices.contains(widget.selected);

  void _resetLog() => setState(_emittedLog.clear);

  /// The curated intake track resolved against the loaded scenarios: `(index,
  /// label)` for every demo-track entry whose seed is present, in fixed demo
  /// order.
  List<(int, String)> get _intakeTrack {
    final List<(int, String)> track = <(int, String)>[];
    for (final (String idPart, String label) in kIntakeDemoTrack) {
      final int i = widget.scenarios
          .indexWhere((LabScenario s) => s.id.contains(idPart));
      if (i >= 0) {
        track.add((i, label));
      }
    }
    return track;
  }

  /// The remaining (non-intake) seed indices — reachable behind the advanced
  /// toggle, never deleted.
  List<int> get _advancedSeedIndices {
    final List<int> out = <int>[];
    for (int i = 0; i < widget.scenarios.length; i++) {
      if (!widget.scenarios[i].id.contains('intake')) {
        out.add(i);
      }
    }
    return out;
  }

  /// Scrub to [sequence]: reset then fold that many frames (event step/scrub).
  void _scrubTo(int sequence) {
    final SessionNotifier notifier = ref.read(sessionRunProvider.notifier);
    notifier.reset();
    _resetLog();
    for (int i = 0; i < sequence; i++) {
      notifier.stepNext();
    }
  }

  /// Fold the remaining frames one-by-one, waiting the injected latency between
  /// each (the virtual-clock delta — harness-side only).
  Future<void> _play() async {
    if (_playing) {
      return;
    }
    setState(() => _playing = true);
    try {
      while (mounted && ref.read(sessionRunProvider).hasNext) {
        if (widget.latency > Duration.zero) {
          await Future<void>.delayed(widget.latency);
        }
        if (!mounted) {
          return;
        }
        ref.read(sessionRunProvider.notifier).stepNext();
      }
    } finally {
      if (mounted) {
        setState(() => _playing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Append each step's emitted effects to the running inspector log.
    ref.listen<SessionRun>(sessionRunProvider,
        (SessionRun? prev, SessionRun next) {
      if (next.lastEffects.isEmpty) {
        return;
      }
      setState(() {
        for (final Effect e in next.lastEffects) {
          _emittedLog.add('#${next.cursor}  ${e.runtimeType}: $e');
        }
      });
    });

    final SessionRun run = ref.watch(sessionRunProvider);
    final AvatarPresentationState avatarState =
        ref.watch(avatarPresentationProvider);
    // THE profile seam — the SAME provider the production home screen watches.
    // Null (naked lab: no demo bundle present) ⇒ every profile-derived parameter
    // below is null ⇒ byte-identical neutral rendering.
    final AvatarProfileConfig? profile = ref.watch(avatarProfileProvider);

    // The live rendered PRODUCTION surface, driven by the harness toggles through
    // the SAME production flags the shell reads (FR-032): pseudo-locale via a
    // PseudoLocaleScope, reduced motion via MediaQuery.disableAnimations.
    final Widget shell = PseudoLocaleScope(
      enabled: widget.pseudoLocale,
      child: Builder(
        builder: (BuildContext context) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(disableAnimations: widget.reducedMotion),
          // The profile-derived surfaces are passed EXACTLY as the production
          // home screen passes them (persona identity, declared handoff roles,
          // declared standard controls, the emphasis allowlist, the a11y toggle
          // seeds) — one consumption shape, so a harness walkthrough is real
          // evidence for the production profile-consumption path.
          child: AdaptiveAvatarShell(
            viewState: run.viewState,
            profilePersona: sessionPersonaOf(profile?.persona),
            profileHandoffRoles: profile?.handoffRoles?.roles,
            profileStandardControls: profile?.standardControls?.controls,
            profileSupportedEmphases: profile?.presentation?.supportedModes,
            profileA11yToggleSeeds: a11yToggleSeedsOf(profile),
          ),
        ),
      ),
    );

    // The presenter next/prev overlay — guided demo chrome on TOP of the shell
    // (so it stays reachable in kiosk presentation), reusing the existing
    // step/play/reset controls.
    Widget surface = Stack(
      children: <Widget>[
        Positioned.fill(child: shell),
        Positioned(
          left: 12,
          right: 12,
          bottom: 12,
          child: _presenterOverlay(run),
        ),
      ],
    );
    final Size? vp = widget.viewport.size;
    if (vp != null) {
      surface = Center(
        child: SizedBox(
          key: labViewportKey(widget.viewport.label),
          width: vp.width,
          height: vp.height,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0xFF2C3547)),
            ),
            child: surface,
          ),
        ),
      );
    }

    // Kiosk presentation: hide the harness control chrome so the shell fills the
    // frame (harness-side only — the production shell is unchanged, so the
    // f1_shell_kiosk golden is unaffected).
    final bool kiosk = widget.viewport.size == kKioskViewport;

    return Scaffold(
      appBar: kiosk
          ? null
          : AppBar(title: const Text(kLabAppTitle)),
      body: kiosk
          ? surface
          : Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // The live rendered surface (the production shell).
          Expanded(flex: 3, child: surface),
          const VerticalDivider(width: 1),
          // The harness control panel.
          Expanded(
            flex: 2,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  _section('Patient intake'),
                  RadioGroup<int>(
                    groupValue: widget.selected,
                    onChanged: (int? i) {
                      if (i != null) {
                        _resetLog();
                        widget.onSelect(i);
                      }
                    },
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        for (final (int index, String label) in _intakeTrack)
                          RadioListTile<int>(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            value: index,
                            title: Text(label),
                          ),
                      ],
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Advanced (all seeds)'),
                    value: _advanced,
                    onChanged: (bool v) => setState(() => _advanced = v),
                  ),
                  if (_advanced)
                    DropdownButton<int>(
                      key: const ValueKey<String>('advanced-seed-dropdown'),
                      value: _advancedSeedIndices.contains(widget.selected)
                          ? widget.selected
                          : null,
                      isExpanded: true,
                      hint: const Text('Advanced seed…'),
                      items: <DropdownMenuItem<int>>[
                        for (final int i in _advancedSeedIndices)
                        DropdownMenuItem<int>(
                          value: i,
                          child: Text(widget.scenarios[i].id),
                        ),
                    ],
                    onChanged: (int? i) {
                      if (i != null) {
                        _resetLog();
                        widget.onSelect(i);
                      }
                    },
                  ),
                  const SizedBox(height: 16),

                  // (2) EVENT STEP / SCRUB BY SEQUENCE.
                  _section('Step ${run.cursor} / ${run.total}'),
                  Wrap(
                    spacing: 8,
                    children: <Widget>[
                      FilledButton(
                        onPressed: run.hasNext && !_playing
                            ? () => ref
                                .read(sessionRunProvider.notifier)
                                .stepNext()
                            : null,
                        child: const Text('Step'),
                      ),
                      OutlinedButton(
                        onPressed: run.hasNext && !_playing ? _play : null,
                        child: Text(_playing ? 'Playing…' : 'Play'),
                      ),
                      OutlinedButton(
                        onPressed: run.hasNext && !_playing
                            ? () => ref
                                .read(sessionRunProvider.notifier)
                                .stepAll()
                            : null,
                        child: const Text('Step all'),
                      ),
                      OutlinedButton(
                        onPressed: _playing
                            ? null
                            : () {
                                ref
                                    .read(sessionRunProvider.notifier)
                                    .reset();
                                _resetLog();
                              },
                        child: const Text('Reset'),
                      ),
                    ],
                  ),
                  if (run.total > 0)
                    Slider(
                      value: run.cursor.toDouble(),
                      max: run.total.toDouble(),
                      divisions: run.total,
                      label: 'seq ${run.cursor}',
                      onChanged: _playing
                          ? null
                          : (double v) => _scrubTo(v.round()),
                    ),
                  Text('avatar: ${avatarState.name}'),
                  const SizedBox(height: 16),

                  // (3) LATENCY + FAILURE INJECTION (harness-side decoration).
                  _section('Injection (harness-side transport decoration)'),
                  Text('Latency: ${widget.latency.inMilliseconds} ms'),
                  Slider(
                    value: widget.latency.inMilliseconds.toDouble(),
                    max: 2000,
                    divisions: 20,
                    label: '${widget.latency.inMilliseconds} ms',
                    onChanged: (double v) =>
                        widget.onLatency(Duration(milliseconds: v.round())),
                  ),
                  DropdownButton<HarnessFailureMode>(
                    value: widget.failureMode,
                    isExpanded: true,
                    items: const <DropdownMenuItem<HarnessFailureMode>>[
                      DropdownMenuItem<HarnessFailureMode>(
                        value: HarnessFailureMode.none,
                        child: Text('Failure: none'),
                      ),
                      DropdownMenuItem<HarnessFailureMode>(
                        value: HarnessFailureMode.dropFirst,
                        child: Text('Failure: drop first frame (gap)'),
                      ),
                      DropdownMenuItem<HarnessFailureMode>(
                        value: HarnessFailureMode.stallAfterFirst,
                        child: Text('Failure: stall after first frame'),
                      ),
                    ],
                    onChanged: (HarnessFailureMode? m) {
                      if (m != null) {
                        _resetLog();
                        widget.onFailureMode(m);
                      }
                    },
                  ),
                  const SizedBox(height: 16),

                  // (4) VIEWPORT SWITCH.
                  _section('Viewport'),
                  DropdownButton<_LabViewport>(
                    value: widget.viewport,
                    isExpanded: true,
                    items: <DropdownMenuItem<_LabViewport>>[
                      for (final _LabViewport v in _LabViewport.all)
                        DropdownMenuItem<_LabViewport>(
                          value: v,
                          child: Text(v.label),
                        ),
                    ],
                    onChanged: (_LabViewport? v) {
                      if (v != null) {
                        widget.onViewport(v);
                      }
                    },
                  ),
                  const SizedBox(height: 16),

                  // (5) PSEUDO-LOCALE + REDUCED-MOTION (drive the production flags).
                  _section('Locale / motion (production flags)'),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Pseudo-locale'),
                    value: widget.pseudoLocale,
                    onChanged: widget.onPseudoLocale,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Reduced motion'),
                    value: widget.reducedMotion,
                    onChanged: widget.onReducedMotion,
                  ),
                  const SizedBox(height: 16),

                  // (6) EMITTED-EVENT INSPECTOR (ordered log + revision + cursor).
                  _section('Emitted effects (descriptors)'),
                  Text(
                    'state_revision ${run.session.stateRevision}  ·  '
                    'last_event_sequence ${run.session.lastEventSequence}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    height: 220,
                    padding: const EdgeInsets.all(8),
                    color: const Color(0xFF10131A),
                    child: _emittedLog.isEmpty
                        ? const Text('(none emitted yet)')
                        : ListView(
                            children: <Widget>[
                              for (final String line in _emittedLog)
                                Text(line,
                                    style: const TextStyle(fontSize: 12)),
                            ],
                          ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _section(String title) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(title,
            style: const TextStyle(fontWeight: FontWeight.bold)),
      );

  /// The presenter next/prev overlay — guided demo chrome mounted ON the shell so
  /// it survives the kiosk chrome-hiding. Reuses the existing step/play/reset
  /// stepper (Next = step the next ordered frame; Prev = scrub back one), with a
  /// short per-step caption. Presentation only — it folds no new frame.
  Widget _presenterOverlay(SessionRun run) => Material(
        color: const Color(0xE610131A),
        elevation: 6,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              OutlinedButton(
                onPressed: run.cursor > 0 && !_playing
                    ? () => _scrubTo(run.cursor - 1)
                    : null,
                child: const Text('Prev'),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Text(
                  'Frame ${run.cursor} of ${run.total}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 12),
              FilledButton(
                onPressed: run.hasNext && !_playing
                    ? () => ref.read(sessionRunProvider.notifier).stepNext()
                    : null,
                child: const Text('Next'),
              ),
              const SizedBox(width: 12),
              OutlinedButton(
                onPressed: run.hasNext && !_playing ? _play : null,
                child: Text(_playing ? 'Playing…' : 'Play'),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: _playing
                    ? null
                    : () {
                        ref.read(sessionRunProvider.notifier).reset();
                        _resetLog();
                      },
                child: const Text('Reset'),
              ),
            ],
          ),
        ),
      );
}
