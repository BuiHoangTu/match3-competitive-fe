/// T-Local-05 · LocalAuthService unit tests
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:shell/services/local_auth_service.dart';
import 'package:shell/services/sso/google_sign_in_service.dart';

LocalAuthService _make({required HttpPoster postFn}) {
  // Tests don't need persistence; provide an empty in-memory prefs.
  SharedPreferences.setMockInitialValues({});
  return LocalAuthService(
    baseUrl: 'http://test',
    postFn: postFn,
    prefs: SharedPreferences.getInstance(),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('LocalAuthService.register', () {
    test('201 sets isSignedIn true and emits profile on stream', () async {
      final svc = _make(
        
        postFn: (_, {headers, body}) async => http.Response(
          '{"sessionToken":"a.b","userId":"local:1","username":"alice","expiresAt":${DateTime.now().millisecondsSinceEpoch + 60000}}',
          201,
        ),
      );
      final emitted = <String?>[];
      svc.authStateStream.listen((p) => emitted.add(p?.userId));
      await svc.register(username: 'alice', password: 'secret123');
      expect(svc.isSignedIn, isTrue);
      expect(svc.currentUser?.userId, equals('local:1'));
      expect(svc.sessionToken, equals('a.b'));
      // Stream listeners are async; pump.
      await Future<void>.delayed(Duration.zero);
      expect(emitted, equals(['local:1']));
    });

    test('400 BAD_USERNAME maps to LocalAuthBadRequest', () async {
      final svc = _make(
        
        postFn: (_, {headers, body}) async =>
            http.Response('{"code":"BAD_USERNAME","message":"oops"}', 400),
      );
      await expectLater(
        svc.register(username: 'ab', password: 'secret123'),
        throwsA(isA<LocalAuthBadRequest>()),
      );
      expect(svc.isSignedIn, isFalse);
    });

    test('409 USERNAME_TAKEN maps to LocalAuthUsernameTaken', () async {
      final svc = _make(
        
        postFn: (_, {headers, body}) async =>
            http.Response('{"code":"USERNAME_TAKEN","message":"taken"}', 409),
      );
      await expectLater(
        svc.register(username: 'alice', password: 'secret123'),
        throwsA(isA<LocalAuthUsernameTaken>()),
      );
    });

    test('503 LOCAL_AUTH_DISABLED maps to LocalAuthDisabled', () async {
      final svc = _make(
        
        postFn: (_, {headers, body}) async => http.Response(
            '{"code":"LOCAL_AUTH_DISABLED","message":"off"}', 503),
      );
      await expectLater(
        svc.register(username: 'alice', password: 'secret123'),
        throwsA(isA<LocalAuthDisabled>()),
      );
    });

    test('network exception maps to LocalAuthTransport', () async {
      final svc = _make(
        
        postFn: (_, {headers, body}) async {
          throw Exception('connection refused');
        },
      );
      await expectLater(
        svc.register(username: 'alice', password: 'secret123'),
        throwsA(isA<LocalAuthTransport>()),
      );
    });
  });

  group('LocalAuthService.login', () {
    test('200 yields session token + profile', () async {
      final svc = _make(
        
        postFn: (_, {headers, body}) async => http.Response(
          '{"sessionToken":"a.b","userId":"local:2","username":"bob","expiresAt":${DateTime.now().millisecondsSinceEpoch + 60000}}',
          200,
        ),
      );
      await svc.login(username: 'bob', password: 'secret123');
      expect(svc.isSignedIn, isTrue);
      expect(svc.currentUser?.displayName, equals('bob'));
    });

    test('401 maps to LocalAuthInvalidCredentials', () async {
      final svc = _make(
        
        postFn: (_, {headers, body}) async =>
            http.Response('{"code":"INVALID_CREDENTIALS"}', 401),
      );
      await expectLater(
        svc.login(username: 'bob', password: 'wrong'),
        throwsA(isA<LocalAuthInvalidCredentials>()),
      );
    });
  });

  group('LocalAuthService.signInWithGoogle', () {
    GoogleOAuthTokens cred(String idToken) =>
        GoogleOAuthTokens(idToken: idToken, accessToken: 'at');

    test('201 POSTs idToken to /auth/google and signs in', () async {
      String? postedPath;
      Object? postedBody;
      final svc = _make(
        postFn: (Uri url, {Map<String, String>? headers, Object? body}) async {
          postedPath = url.path;
          postedBody = body;
          return http.Response(
            '{"sessionToken":"g.jwt","userId":"google:123",'
            '"displayName":"Jane D.","expiresAt":'
            '${DateTime.now().millisecondsSinceEpoch + 60000}}',
            201,
          );
        },
      );
      final profile = await svc.signInWithGoogle(
        credentialProvider: () async => cred('google-id-token-1'),
      );
      expect(postedPath, '/auth/google');
      final decoded = jsonDecode(postedBody as String) as Map<String, dynamic>;
      expect(decoded['idToken'], 'google-id-token-1');
      expect(svc.isSignedIn, isTrue);
      expect(profile.userId, 'google:123');
      expect(profile.displayName, 'Jane D.');
      expect(svc.currentUser?.displayName, 'Jane D.');
    });

    test('cancellation throws LocalAuthCancelled, not signed in', () async {
      final svc = _make(
        postFn: (_, {headers, body}) async =>
            http.Response('', 500), // must never be called
      );
      await expectLater(
        svc.signInWithGoogle(credentialProvider: () async => null),
        throwsA(isA<LocalAuthCancelled>()),
      );
      expect(svc.isSignedIn, isFalse);
    });

    test('401 GOOGLE_AUTH_FAILED maps to LocalAuthGoogleFailed', () async {
      final svc = _make(
        postFn: (_, {headers, body}) async => http.Response(
          '{"code":"GOOGLE_AUTH_FAILED","message":"Google id_token is not valid"}',
          401,
        ),
      );
      await expectLater(
        svc.signInWithGoogle(credentialProvider: () async => cred('bad')),
        throwsA(isA<LocalAuthGoogleFailed>()),
      );
      expect(svc.isSignedIn, isFalse);
    });

    test('503 GOOGLE_AUTH_DISABLED maps to LocalAuthGoogleDisabled', () async {
      final svc = _make(
        postFn: (_, {headers, body}) async => http.Response(
          '{"code":"GOOGLE_AUTH_DISABLED","message":"not configured"}',
          503,
        ),
      );
      await expectLater(
        svc.signInWithGoogle(credentialProvider: () async => cred('x')),
        throwsA(isA<LocalAuthGoogleDisabled>()),
      );
    });

    test('network error maps to LocalAuthTransport', () async {
      final svc = _make(
        postFn: (_, {headers, body}) async =>
            throw Exception('connection refused'),
      );
      await expectLater(
        svc.signInWithGoogle(credentialProvider: () async => cred('x')),
        throwsA(isA<LocalAuthTransport>()),
      );
    });
  });

  group('LocalAuthService.signOut', () {
    test('clears state and emits null', () async {
      final svc = _make(
        
        postFn: (_, {headers, body}) async => http.Response(
          '{"sessionToken":"a.b","userId":"local:3","username":"c","expiresAt":${DateTime.now().millisecondsSinceEpoch + 60000}}',
          200,
        ),
      );
      final emitted = <bool>[];
      svc.authStateStream.listen((p) => emitted.add(p != null));
      await svc.login(username: 'c', password: 'secret123');
      await svc.signOut();
      await Future<void>.delayed(Duration.zero);
      expect(svc.isSignedIn, isFalse);
      expect(svc.currentUser, isNull);
      expect(emitted, equals([true, false]));
    });
  });

  group('restoreSession (T-Local-09)', () {
    test('restores valid stored session into memory', () async {
      final futureExp = DateTime.now().millisecondsSinceEpoch + 600000;
      SharedPreferences.setMockInitialValues({
        'auth.sessionToken': 'persisted.tok',
        'auth.userId': 'local:9',
        'auth.username': 'persistent',
        'auth.expiresAtMs': futureExp,
      });
      final svc = LocalAuthService(
        baseUrl: 'http://test',
        postFn: (_, {headers, body}) async => http.Response('', 200),
        prefs: SharedPreferences.getInstance(),
      );
      expect(svc.isSignedIn, isFalse, reason: 'before restoreSession() runs');
      await svc.restoreSession();
      expect(svc.isSignedIn, isTrue);
      expect(svc.sessionToken, equals('persisted.tok'));
      expect(svc.currentUser?.userId, equals('local:9'));
    });

    test('drops stale stored session whose expiresAt is in the past', () async {
      SharedPreferences.setMockInitialValues({
        'auth.sessionToken': 'stale.tok',
        'auth.userId': 'local:10',
        'auth.username': 'stale',
        'auth.expiresAtMs': 1, // long past
      });
      final svc = LocalAuthService(
        baseUrl: 'http://test',
        postFn: (_, {headers, body}) async => http.Response('', 200),
        prefs: SharedPreferences.getInstance(),
      );
      await svc.restoreSession();
      expect(svc.isSignedIn, isFalse);
    });

    test('signOut clears persisted storage', () async {
      SharedPreferences.setMockInitialValues({});
      final svc = LocalAuthService(
        baseUrl: 'http://test',
        postFn: (_, {headers, body}) async => http.Response(
          '{"sessionToken":"new.tok","userId":"local:11","username":"x","expiresAt":${DateTime.now().millisecondsSinceEpoch + 60000}}',
          200,
        ),
        prefs: SharedPreferences.getInstance(),
      );
      await svc.login(username: 'x', password: 'secret123');
      expect(svc.isSignedIn, isTrue);
      final p = await SharedPreferences.getInstance();
      expect(p.getString('auth.sessionToken'), equals('new.tok'));
      await svc.signOut();
      expect(p.getString('auth.sessionToken'), isNull);
    });
  });

  group('isSignedIn expiry guard', () {
    test('returns false when expiresAt is in the past', () async {
      final svc = _make(
        
        postFn: (_, {headers, body}) async => http.Response(
          '{"sessionToken":"a.b","userId":"local:4","username":"d","expiresAt":1}',
          200,
        ),
      );
      await svc.login(username: 'd', password: 'secret123');
      expect(svc.isSignedIn, isFalse);
      expect(svc.sessionToken, isNull);
    });
  });
}
