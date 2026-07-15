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
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:avc_session/avc_session.dart' show NormalizedViewState;

import 'adaptive_avatar_shell.dart';
import 'harness/harness_guard.dart' show kHarnessCompiledIn;
import 'session_notifier.dart';

void main() {
  _assertHarnessCompiledOut();
  runApp(const ProviderScope(child: AvatarClientApp()));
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

/// The production application root — `MaterialApp.router` over the `go_router`
/// configuration (the exact-pinned production router).
class AvatarClientApp extends StatelessWidget {
  const AvatarClientApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Avatar Client',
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
class _AvatarHomeScreen extends ConsumerWidget {
  const _AvatarHomeScreen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final NormalizedViewState viewState =
        ref.watch(sessionRunProvider).viewState;
    return AdaptiveAvatarShell(viewState: viewState);
  }
}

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
