import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shell/models/user_profile.dart';
import 'package:shell/router.dart';

class _FakeAuth implements AuthStateInterface {
  _FakeAuth({required this.signedIn});

  final bool signedIn;

  @override
  bool get isSignedIn => signedIn;

  @override
  UserProfile? get currentUser => signedIn
      ? const UserProfile(userId: 'u1', displayName: 'Test Player')
      : null;

  @override
  String? get sessionToken => signedIn ? 'tok' : null;

  @override
  Future<void> signOut() async {}
}

void main() {
  testWidgets(
      'SingleUrlRouterConfig keeps game routes at / and exposes /legal/*',
      (tester) async {
    final router = createRouter(auth: _FakeAuth(signedIn: false));
    addTearDown(router.dispose);
    final config = SingleUrlRouterConfig(router);

    await tester.pumpWidget(MaterialApp.router(routerConfig: config));
    await tester.pumpAndSettle();

    // Sign-in screen renders, but reported URI stays '/'.
    expect(find.text('Sign in'), findsWidgets);
    expect(router.routeInformationProvider.value.uri.path, '/');

    // Navigating to /legal/privacy reports '/legal/privacy'.
    router.goNamed(Routes.privacy);
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/legal/privacy');

    // Returning to /sign-in resets reported URI back to '/'.
    router.goNamed(Routes.signIn);
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/');
  });

  testWidgets('Visiting / redirects based on auth state', (tester) async {
    final router = createRouter(auth: _FakeAuth(signedIn: true));
    addTearDown(router.dispose);
    final config = SingleUrlRouterConfig(router);

    await tester.pumpWidget(MaterialApp.router(routerConfig: config));
    await tester.pumpAndSettle();

    router.go('/');
    await tester.pumpAndSettle();
    expect(router.state.matchedLocation, '/home');
    expect(router.routeInformationProvider.value.uri.path, '/');
  });
}
