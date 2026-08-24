// The PRODUCTION entrypoint (T088 — US5 / F4; FR-031; contracts/ci-gates.md gate
// vii).
//
// Distinct from the developer lab harness entrypoint (`main_lab.dart`, T086): this
// production `main.dart` wires `go_router` (the exact-pinned production router) and
// renders the production `AdaptiveAvatarShell`. The developer lab harness is
// COMPILED OUT of this build — `main.dart` imports NO harness surface
// (`main_lab.dart`, `harness/injecting_scenario.dart`, or any harness widget); it
// imports only the harness GUARD's compile flag to assert the boundary. Gate vii
// (production_boundary_gate) additionally scans that the harness is absent from the
// production import closure and that no owned surface carries a provider credential,
// live model call, WebRTC media plane, or session-broker network client.
//
// FR-031 cannot-mount assertion: a harness widget mounting in a non-lab build trips
// an assertion (the `HarnessBoundary` in `harness/harness_guard.dart`, proven by
// `test/harness_absent_test.dart`, T082). This entrypoint additionally fails closed
// if it is (mis)built WITH `--dart-define=XF_LAB=true` — the production build is
// defined by the ABSENCE of that flag, so `kHarnessCompiledIn` MUST be false here.
//
// T018 (US1) async profile-bundle bootstrap (FR-001/FR-002/FR-003): BEFORE
// mounting anything, the entrypoint probes the conventional
// `assets/profile/profile.yaml` location inside the application package and
// branches on exactly three outcomes:
//   * ABSENT (the asset not-found failure ONLY) ⇒ NAKED MODE: a normal,
//     OVERRIDE-FREE launch of today's neutral client — absence is a valid
//     choice of the neutral defaults, warning-free (FR-002);
//   * VALID ⇒ `avatarProfileProvider.overrideWithValue(config)` seeds every
//     profile-derived surface through the ONE provider seam;
//   * INVALID ⇒ fail closed: `runApp` mounts ONLY the dedicated
//     [ProfileBootErrorScreen] carrying the typed error — nothing from the
//     bundle is applied and the shell never boots (FR-003). Debug/lab builds
//     ADDITIONALLY assert-throw the typed error so a broken bundle fails loud
//     at development time too.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show AssetBundle, rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:yaml/yaml.dart' show YamlException, loadYaml;

import 'package:avc_contracts/avc_contracts.dart'
    show
        AccessibilityFlag,
        AvatarProfileConfig,
        ProfileLoadError,
        ProfileParseError,
        ProfilePresentationMode,
        ResolvedPersona,
        loadProfileBundle;
import 'package:avc_session/avc_session.dart' show NormalizedViewState;

import 'adaptive_avatar_shell.dart' show AdaptiveAvatarShell, SessionPersona, kAvatarLabFontFamily;
import 'avatar_profile.dart'
    show
        ProfileBootErrorScreen,
        a11yToggleSeedsOf,
        avatarProfileProvider;
import 'branding_overlay.dart'
    show BrandingOverlay, loadBrandingOverlay;
import 'harness/harness_guard.dart' show kHarnessCompiledIn;
import 'session_notifier.dart';

/// The conventional bundle-layout location probed at boot (contracts/
/// bundle-layout.md § layout convention; data-model §6). A distribution
/// overlay declares `assets/profile/` in ITS pubspec; the neutral client ships
/// no such directory, so the probe misses and naked mode launches (FR-002).
const String _kProfileAssetPath = 'assets/profile/profile.yaml';

/// The profile document's name WITHIN the bundle (data-model §2 locator
/// convention), used verbatim by typed errors raised about it.
const String _kProfileYamlName = 'profile.yaml';

/// THE client capability table (T018; data-model §3): the standard-control ids
/// this build implements, passed INTO the pure loader so `implemented` flags
/// derive without avc_contracts gaining app knowledge.
const Set<String> _kImplementedControlIds = <String>{
  'start_session',
  'pause_or_stop_session',
  'captions',
};

Future<void> main() async {
  _assertHarnessCompiledOut();
  WidgetsFlutterBinding.ensureInitialized();

  // Branding overlay probe (add-branding-overlay): ABSENT ⇒ today's title;
  // PRESENT-but-invalid ⇒ fail closed immediately; VALID ⇒ override the
  // MaterialApp title. Runs BEFORE the profile probe so a branding defect
  // stops startup before anything else is resolved.
  var appTitle = 'Avatar Client';
  try {
    final String brandingYaml =
        await rootBundle.loadString('assets/branding/branding.yaml');
    final BrandingOverlay overlay = loadBrandingOverlay(brandingYaml);
    appTitle = overlay.appTitle;
  } on FlutterError catch (e) {
    if (!_isUnableToLoadAsset(FlutterError(e.message.toString()))) rethrow;
    // ABSENT branding ⇒ today's title (naked mode for identity).
  }

  final ProfileBootOutcome outcome = await resolveProfileBoot(rootBundle);
  // Debug/lab parity (T028 posture): an INVALID bundle additionally THROWS the
  // typed error in debug builds — developers see the failure fail loud in the
  // console, while production renders the static boot screen below.
  debugAssertNoBootError(outcome);
  if (outcome case ProfileBootInvalid(:final error)) {
    // Fail CLOSED (FR-003): the shell never mounts; nothing from the bundle is
    // applied; one static screen carries headline + full typed detail.
    runApp(MaterialApp(
      title: appTitle,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(fontFamily: kAvatarLabFontFamily, useMaterial3: false),
      home: Scaffold(body: ProfileBootErrorScreen(error: error)),
    ));
    return;
  }
  // ABSENT ⇒ naked mode: an override-FREE scope (FR-002). VALID ⇒ the single
  // provider seam override feeds persona/emphasis/handoff/controls/a11y seeds.
  final AvatarProfileConfig? config = switch (outcome) {
    ProfileBootLoaded(:final config) => config,
    _ => null,
  };
  runApp(ProviderScope(
    overrides: config == null
        ? const <Override>[]
        : <Override>[avatarProfileProvider.overrideWithValue(config)],
    child: AvatarClientApp(appTitle: appTitle),
  ));
}

/// FR-031 production boundary: the developer lab harness MUST be compiled OUT of
/// the production build. `main.dart` imports no harness surface, and this assertion
/// fails closed if the production entrypoint is (mis)built with `XF_LAB` on — the
/// harness can never mount in production.
void _assertHarnessCompiledOut() {
  assert(
    !kHarnessCompiledIn,
    'The production entrypoint (main.dart) MUST be built WITHOUT '
    '--dart-define=XF_LAB=true; the developer lab harness (main_lab.dart) is '
    'compiled OUT of production (FR-031).',
  );
}

// ---------------------------------------------------------------------------
// T018 — the boot-time bundle probe (FR-001/FR-002/FR-003; data-model §5).
//
// Asset IO lives HERE (the app layer), never in the pure loader — the
// import-split law. The probe is a pure function of PACKAGE CONTENTS: it reads
// only build-time assets inside the application package (no network, no clock,
// no chance), so an ABSENT bundle deterministically yields naked mode and a
// PRESENT-but-invalid one deterministically yields its typed failure (FR-004/
// FR-011).
// ---------------------------------------------------------------------------

/// The three-outcome boot decision, as a SEALED type: exactly one of the
/// following holds — [ProfileBootLoaded] (VALID), [ProfileBootNaked] (ABSENT ⇒
/// naked), or [ProfileBootInvalid] (INVALID ⇒ fail closed). Never a mixture.
///
/// Extracted verbatim from the inline `(config, error)` record the probe used
/// to return so the boot conformance suites (T022/T025/T028) can drive the
/// SAME decision seam with injected asset bundles; production behavior is
/// unchanged.
sealed class ProfileBootOutcome {
  const ProfileBootOutcome();
}

/// ABSENT bundle (the asset not-found failure ONLY) ⇒ NAKED MODE: a normal,
/// override-FREE launch of today's neutral client — absence is a valid choice
/// of the neutral defaults, warning-free (FR-002).
final class ProfileBootNaked extends ProfileBootOutcome {
  const ProfileBootNaked();
}

/// VALID bundle: the parsed configuration the single provider seam receives.
final class ProfileBootLoaded extends ProfileBootOutcome {
  const ProfileBootLoaded(this.config);

  /// The loaded profile configuration — nothing partial ever reaches here.
  final AvatarProfileConfig config;
}

/// INVALID bundle ⇒ fail closed with the EXACT typed subclass (SC-003);
/// nothing from the bundle is applied and the shell never boots (FR-003).
final class ProfileBootInvalid extends ProfileBootOutcome {
  const ProfileBootInvalid(this.error);

  /// The typed load failure the fail-closed screen renders verbatim.
  final ProfileLoadError error;
}

/// Debug/lab parity gate (T028 posture; design decision 3): in DEBUG builds an
/// INVALID bundle outcome THROWS its typed error so a broken bundle fails loud
/// at development time; release builds compile the assert away and proceed to
/// render the static boot screen. Production `main()` calls this at exactly
/// the point the inline assert used to sit — after resolution, before any
/// mount branch — so debug/release observable behavior is unchanged.
void debugAssertNoBootError(ProfileBootOutcome outcome) {
  assert(() {
    if (outcome case ProfileBootInvalid(:final error)) {
      throw error;
    }
    return true;
  }());
}

/// Probe + parse the conventional bundle location out of [bundle], returning
/// the three-outcome [ProfileBootOutcome]. See the library doc for the
/// three-outcome contract.
///
/// Asset IO lives HERE (the app layer), never in the pure loader — the
/// import-split law. The probe is a pure function of PACKAGE CONTENTS: it reads
/// only build-time assets inside the application package (no network, no clock,
/// no chance), so an ABSENT bundle deterministically yields naked mode and a
/// PRESENT-but-invalid one deterministically yields its typed failure (FR-004/
/// FR-011). The optional capability tables ([performableEmphases] /
/// [neutralA11yDefaults]) default to null exactly as production passes them;
/// they exist ONLY so conformance suites can drive the capability-table-
/// dependent negative fixtures through THIS SAME seam (T025).
Future<ProfileBootOutcome> resolveProfileBoot(
  AssetBundle bundle, {
  Set<ProfilePresentationMode>? performableEmphases,
  Map<AccessibilityFlag, bool>? neutralA11yDefaults,
}) async {
  final String profileYaml;
  try {
    profileYaml = await bundle.loadString(_kProfileAssetPath);
  } on FlutterError catch (e) {
    if (_isUnableToLoadAsset(e)) {
      // ABSENT bundle ⇒ naked mode: a valid choice of the neutral defaults
      // (FR-002) — NOT an error, so no typed failure is produced.
      return const ProfileBootNaked();
    }
    // Present but unreadable as an asset ⇒ the parse class names the file.
    return ProfileBootInvalid(ProfileParseError(file: _kProfileYamlName));
  } on Exception catch (_) {
    // Present but undecodable bytes (e.g. bad encoding) ⇒ same class.
    return ProfileBootInvalid(ProfileParseError(file: _kProfileYamlName));
  }
  final Map<String, String> catalogs =
      await _readReferencedCatalog(bundle, profileYaml);
  try {
    return ProfileBootLoaded(
      loadProfileBundle(
        profileYaml: profileYaml,
        catalogs: catalogs,
        implementedControlIds: _kImplementedControlIds,
        performableEmphases: performableEmphases,
        neutralA11yDefaults: neutralA11yDefaults,
      ),
    );
  } on ProfileLoadError catch (e) {
    // INVALID ⇒ fail closed with the EXACT typed subclass (SC-003); nothing
    // partial is ever surfaced.
    return ProfileBootInvalid(e);
  }
}

/// Read the persona catalog referenced by the profile's
/// `persona_reference.catalog_locator`, resolved RELATIVE to the bundle root
/// (`assets/profile/`; contracts/bundle-layout.md), into the loader's
/// locator→bytes map.
///
/// This is IO PLANNING only — never validation. Any read failure (malformed
/// document, absent key, catalog file not shipped) yields an EMPTY map and the
/// PURE loader raises the exact typed class itself (`ProfileParseError`,
/// missing-field, or dangling-reference naming the locator path) — the client
/// here never invents a defect class.
Future<Map<String, String>> _readReferencedCatalog(
  AssetBundle bundle,
  String profileYaml,
) async {
  String? locator;
  try {
    final Object? document = loadYaml(profileYaml);
    if (document is Map) {
      final Object? reference = document['persona_reference'];
      if (reference is Map) {
        final Object? rawLocator = reference['catalog_locator'];
        if (rawLocator is String && rawLocator.isNotEmpty) {
          locator = rawLocator;
        }
      }
    }
  } on YamlException catch (_) {
    return const <String, String>{}; // the loader re-raises the parse defect
  }
  if (locator == null) {
    return const <String, String>{};
  }
  try {
    final String bytes = await bundle.loadString('assets/profile/$locator');
    return <String, String>{locator: bytes};
  } on FlutterError catch (_) {
    return const <String, String>{}; // ⇒ loader fires dangling-reference
  } on Exception catch (_) {
    return const <String, String>{}; // unreadable ⇒ same, per taxonomy
  }
}

/// Whether [e] is rootBundle's asset-not-found failure (the ONLY signal that
/// maps to ABSENT — any other asset failure stays INVALID, FR-002 vs FR-003).
bool _isUnableToLoadAsset(FlutterError e) =>
    e.message.toString().startsWith('Unable to load asset');

/// The production application root — `MaterialApp.router` over the `go_router`
/// configuration (the exact-pinned production router).
class AvatarClientApp extends StatelessWidget {
  const AvatarClientApp({super.key, this.appTitle = 'Avatar Client'});

  /// The application title shown in the task switcher / app bar. Defaults to
  /// the neutral `'Avatar Client'`; overridden when a branding overlay is
  /// loaded.
  final String appTitle;

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: appTitle,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(fontFamily: kAvatarLabFontFamily, useMaterial3: false),
      routerConfig: buildRouter(),
    );
  }
}

/// Build the production `go_router` configuration. Two routes: the avatar-first
/// home shell and a settings surface (handoff/settings). Kept a factory so a test
/// can build an isolated router without the ambient singleton.
GoRouter buildRouter() => GoRouter(
      initialLocation: '/',
      routes: <RouteBase>[
        GoRoute(
          path: '/',
          name: 'home',
          builder: (BuildContext context, GoRouterState state) =>
              const _AvatarHomeScreen(),
        ),
        GoRoute(
          path: '/settings',
          name: 'settings',
          builder: (BuildContext context, GoRouterState state) =>
              const _SettingsScreen(),
        ),
      ],
    );

/// The avatar-first home — renders the production `AdaptiveAvatarShell` from the
/// read-only session view-state (the default deterministic binding; a live
/// transport swaps in behind `SessionTransport` with zero UI change, SC-011).
///
/// T016–T019 shell consumption (data-model §5): the home screen derives the
/// profile-surface values from `ref.watch(avatarProfileProvider)` — persona
/// identity (converted app-side), declared handoff roles, declared standard
/// controls, the emphasis-switcher allowlist, and the a11y toggle seeds — and
/// passes them into the shell's optional named parameters. A null config
/// (naked mode) passes all-null ⇒ byte-identical neutral rendering.
class _AvatarHomeScreen extends ConsumerWidget {
  const _AvatarHomeScreen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final NormalizedViewState viewState =
        ref.watch(sessionRunProvider).viewState;
    final AvatarProfileConfig? profile = ref.watch(avatarProfileProvider);
    return AdaptiveAvatarShell(
      viewState: viewState,
      profilePersona: _sessionPersonaOf(profile?.persona),
      profileHandoffRoles: profile?.handoffRoles?.roles,
      profileStandardControls: profile?.standardControls?.controls,
      profileSupportedEmphases: profile?.presentation?.supportedModes,
      profileA11yToggleSeeds: a11yToggleSeedsOf(profile),
    );
  }
}

/// Convert a resolved catalog persona into the app-layer [SessionPersona]
/// identity the shell renders — field-for-field (data-model §1: avc_contracts
/// stays SessionPersona-free; the APP converts). Returns null for a null input
/// (a profile declaring no `persona_reference`): the client MUST NOT invent
/// identity (FR-007).
SessionPersona? _sessionPersonaOf(ResolvedPersona? persona) => persona == null
    ? null
    : SessionPersona(
        id: persona.id,
        version: persona.version,
        displayName: persona.displayName,
      );

/// A minimal settings surface reached via the router (handoff/settings). Renders
/// no authority; a plain back-navigation to the home shell.
class _SettingsScreen extends StatelessWidget {
  const _SettingsScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: Center(
        child: TextButton(
          onPressed: () => context.go('/'),
          child: const Text('Back to the avatar'),
        ),
      ),
    );
  }
}
