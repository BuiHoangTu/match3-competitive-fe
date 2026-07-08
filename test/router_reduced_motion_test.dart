// T-v0.7-03 · prefers-reduced-motion router tests
//
// Verifies that when MediaQuery.disableAnimations is true, navigating between
// routes uses NoTransitionPage (no animation frames between the old and new
// screen), and when false, uses MaterialPage (animated).
//
// Approach: wrap the MaterialApp.router in a MediaQuery that overrides
// disableAnimations. After calling router.go() and pumpAndSettle(), check
// that the destination screen renders. The NoTransitionPage is also verified
// by asserting that pump() (single frame) is sufficient to show the new
// screen — no additional pumpAndSettle() required for the transition.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;

import 'package:shell/models/user_profile.dart';
import 'package:shell/net/matchmaking_socket_client.dart';
import 'package:shell/router.dart';
import 'package:shell/services/account_client.dart';
import 'package:shell/services/matchmaking_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ---------------------------------------------------------------------------
// Fake auth implementations
// ---------------------------------------------------------------------------

class _SignedInAuth implements AuthStateInterface {
  @override
  bool get isSignedIn => true;

  @override
  UserProfile get currentUser =>
      const UserProfile(userId: 'u1', displayName: 'Test Player');

  @override
  String? get sessionToken => null;

  @override
  Future<void> signOut() async {}
}

class _SignedOutAuth implements AuthStateInterface {
  @override
  bool get isSignedIn => false;

  @override
  UserProfile? get currentUser => null;

  @override
  String? get sessionToken => null;

  @override
  Future<void> signOut() async {}
}

class _MutableSignedInAuth implements AuthStateInterface {
  _MutableSignedInAuth({this.token});

  final String? token;
  var signedIn = true;
  var signOutCalls = 0;

  @override
  bool get isSignedIn => signedIn;

  @override
  UserProfile? get currentUser => signedIn
      ? const UserProfile(userId: 'u1', displayName: 'Test Player')
      : null;

  @override
  String? get sessionToken => signedIn ? token : null;

  @override
  Future<void> signOut() async {
    signOutCalls++;
    signedIn = false;
  }
}

class _FakeQueueConnection implements MatchmakingQueueConnection {
  _FakeQueueConnection({this.onConnect});

  final VoidCallback? onConnect;
  final _matchReady = StreamController<MatchReadyEvent>.broadcast();
  final _matchConfirmed = StreamController<MatchConfirmedEvent>.broadcast();
  final _matchCancelled = StreamController<void>.broadcast();
  final _matchError = StreamController<String>.broadcast();

  @override
  Stream<MatchReadyEvent> get matchReady => _matchReady.stream;

  @override
  Stream<MatchConfirmedEvent> get matchConfirmed => _matchConfirmed.stream;

  @override
  Stream<void> get matchCancelled => _matchCancelled.stream;

  @override
  Stream<String> get matchError => _matchError.stream;

  @override
  Future<void> get connected => Future.value();

  @override
  void cancel() {}

  @override
  void confirmCharacter(String characterId) {}

  @override
  void connect() => onConnect?.call();

  @override
  void dispose() {
    _matchReady.close();
    _matchConfirmed.close();
    _matchCancelled.close();
    _matchError.close();
  }
}

// ---------------------------------------------------------------------------
// Helper to pump a router with a given disableAnimations value
// ---------------------------------------------------------------------------

Widget _buildApp(GoRouter router, {required bool disableAnimations}) {
  return MediaQuery(
    data: MediaQueryData(disableAnimations: disableAnimations),
    child: MaterialApp.router(routerConfig: router),
  );
}

void main() {
  group('Router reduced-motion (T-v0.7-03)', () {
    late GoRouter router;

    tearDown(() => router.dispose());

    testWidgets(
        'disableAnimations=true: navigating to /home renders '
        'HomeScreen immediately (no transition frames)', (tester) async {
      router = createRouter(auth: _SignedInAuth());
      await tester.pumpWidget(_buildApp(router, disableAnimations: true));
      await tester.pumpAndSettle();

      // Should be on /home since signed in.
      expect(find.text('Choose a mode'), findsOneWidget);

      // Navigate to /account — with NoTransitionPage, a single pump is enough.
      router.goNamed(Routes.account);
      await tester.pump(); // single frame — no animation needed

      expect(find.text('Account'), findsOneWidget,
          reason: 'With disableAnimations=true, NoTransitionPage should make '
              'the destination visible in a single frame');
    });

    testWidgets(
        'disableAnimations=false: navigating to /account still works '
        '(uses MaterialPage — destination visible after pumpAndSettle)',
        (tester) async {
      router = createRouter(auth: _SignedInAuth());
      await tester.pumpWidget(_buildApp(router, disableAnimations: false));
      await tester.pumpAndSettle();

      expect(find.text('Choose a mode'), findsOneWidget);

      router.goNamed(Routes.account);
      await tester.pumpAndSettle();

      expect(find.text('Account'), findsOneWidget,
          reason: 'With disableAnimations=false, MaterialPage transition '
              'should complete after pumpAndSettle');
    });

    testWidgets(
        'disableAnimations=true: unauthenticated user reaches /sign-in '
        'with no transition', (tester) async {
      router = createRouter(auth: _SignedOutAuth());
      await tester.pumpWidget(_buildApp(router, disableAnimations: true));
      await tester.pump(); // single frame

      expect(find.text('Sign in to play'), findsOneWidget,
          reason: 'Sign-in screen should render in one frame when '
              'disableAnimations=true');
    });

    testWidgets(
        'disableAnimations=true: /home → /account → back to /home all render '
        'correctly', (tester) async {
      router = createRouter(auth: _SignedInAuth());
      await tester.pumpWidget(_buildApp(router, disableAnimations: true));
      await tester.pump();

      expect(find.text('Choose a mode'), findsOneWidget);

      router.goNamed(Routes.account);
      await tester.pump();
      expect(find.text('Account'), findsOneWidget);

      router.goNamed(Routes.home);
      await tester.pump();
      expect(find.text('Choose a mode'), findsOneWidget);
    });

    testWidgets('logout button signs out and routes to /sign-in',
        (tester) async {
      final auth = _MutableSignedInAuth();
      router = createRouter(auth: auth);
      await tester.pumpWidget(_buildApp(router, disableAnimations: true));
      await tester.pump();

      router.goNamed(Routes.account);
      await tester.pump();

      await tester.tap(find.byKey(const Key('logout_button')));
      await tester.pumpAndSettle();

      expect(auth.signOutCalls, 1);
      expect(find.text('Sign in to play'), findsOneWidget);
    });

    testWidgets('expired PvP session shows sign-in dialog instead of snackbar',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final auth = _MutableSignedInAuth(token: 'expired-token');
      var joinCalls = 0;
      final matchmaking = MatchmakingClient(
        baseUrl: 'http://backend.test',
        getFn: (_, {headers}) async => http.Response('{"active":false}', 200),
        postFn: (_, {headers, body}) async {
          joinCalls++;
          return http.Response('{"code":"AUTH_INVALID_TOKEN"}', 401);
        },
      );
      var progressCalls = 0;
      var userStateCalls = 0;
      final account = AccountClient(
        baseUrl: 'http://backend.test',
        getFn: (uri, {headers}) async {
          if (uri.path == '/user/state') {
            userStateCalls++;
            return http.Response(
              '{"xp":0,"level":1,"expToNext":100,"defaultCharacterId":"cat","coins":0}',
              200,
            );
          }
          progressCalls++;
          return http.Response(
            '{"xp":0,"level":1,"expToNext":100,"defaultCharacterId":"cat"}',
            200,
          );
        },
      );
      var queueConnects = 0;
      router = createRouter(
        auth: auth,
        accountClient: account,
        matchmaking: matchmaking,
        matchmakingQueueConnectionFactory: ({
          required serverUrl,
          required sessionToken,
        }) =>
            _FakeQueueConnection(onConnect: () => queueConnects++),
      );
      await tester.pumpWidget(_buildApp(router, disableAnimations: true));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('vs_human_button')));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        if (find
            .byKey(const Key('session_expired_dialog'))
            .evaluate()
            .isNotEmpty) {
          break;
        }
      }

      expect(progressCalls, 1);
      expect(userStateCalls, 1);
      expect(queueConnects, 1);
      expect(joinCalls, 1);
      expect(find.byKey(const Key('session_expired_dialog')), findsOneWidget);
      expect(find.text('Account logged out'), findsOneWidget);
      expect(find.text('Please sign in again.'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);

      await tester.tap(find.byKey(const Key('session_expired_sign_in_button')));
      await tester.pump();
      await tester.pump();

      expect(auth.signOutCalls, 1);
      expect(find.text('Sign in to play'), findsOneWidget);
    });
  });
}
