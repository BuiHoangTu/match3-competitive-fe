// T-v0.6-A01..A02 + T-Local-07/09 — App entrypoint with splash, router + LocalAuthService.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'router.dart';
import 'screens/splash_screen.dart';
import 'services/local_auth_service.dart';

const _backendUrl = String.fromEnvironment(
  'BACKEND_URL',
  defaultValue: 'http://localhost:3001',
);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final localAuth = LocalAuthService(baseUrl: _backendUrl);
  runApp(Match3BootstrapApp(localAuth: localAuth));
}

/// Shows [SplashScreen] for at least 3 seconds while restoring any stored
/// session, then mounts [Match3App] with the initialized [GoRouter].
class Match3BootstrapApp extends StatefulWidget {
  const Match3BootstrapApp({
    super.key,
    required this.localAuth,
    this.minimumSplashDuration = const Duration(seconds: 3),
  });

  final LocalAuthService localAuth;
  final Duration minimumSplashDuration;

  @override
  State<Match3BootstrapApp> createState() => _Match3BootstrapAppState();
}

class _Match3BootstrapAppState extends State<Match3BootstrapApp> {
  late final Future<void> _restoreFuture;
  GoRouter? _router;

  @override
  void initState() {
    super.initState();
    // Restore any previously stored session while the splash screen runs so
    // page reloads do not bounce back to /sign-in when a valid token exists.
    _restoreFuture = widget.localAuth.restoreSession().then((_) {});
  }

  void _onSplashFinished() {
    if (!mounted || _router != null) return;
    final authState = LocalAuthStateAdapter(widget.localAuth);
    setState(() {
      _router = createRouter(auth: authState, localAuth: widget.localAuth);
    });
  }

  @override
  Widget build(BuildContext context) {
    final router = _router;
    if (router != null) {
      return Match3App(router: router);
    }
    return MaterialApp(
      title: 'Wild Match',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFE85D2A),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: SplashScreen(
        minimumDuration: widget.minimumSplashDuration,
        initializationFuture: _restoreFuture,
        onFinished: _onSplashFinished,
      ),
    );
  }
}

class Match3App extends StatelessWidget {
  const Match3App({super.key, required this.router});
  final GoRouter router;

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Wild Match',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
      ),
      routerConfig: SingleUrlRouterConfig(router),
    );
  }
}
