/// T-Local-05 · LocalAuthService — username/password auth + Google OAuth.
///
/// Implements [AuthStateInterface] (defined in router.dart) so the router can
/// consume it without depending on a specific auth provider.
///
/// Talks to the backend endpoints:
///   POST /auth/register {username, email?, password} → 201 {sessionToken, userId, expiresAt}
///   POST /auth/login {username, password}            → 200 {sessionToken, userId, expiresAt}
///   POST /auth/google {idToken}                      → 201 {sessionToken, userId, displayName, expiresAt}
///
/// Google flows through the backend exchange: the google_sign_in SDK returns
/// an id_token, the backend verifies it with Google and issues the same
/// backend-signed session token shape as local accounts.
///
/// `sessionToken` is an HS256 JWT issued by the backend with a 4-hour TTL
/// (see apps/backend/src/LocalSessionSigner.ts). The token is persisted in
/// SharedPreferences alongside its expiry so a browser refresh or app
/// restart can resume the session — `restoreSession()` clears storage when
/// the stored expiry has elapsed.
///
/// Both auth endpoints are rate-limited server-side to 5 requests / minute
/// per IP across login + register combined; the limiter returns HTTP 429
/// with code RATE_LIMITED, which surfaces here as [LocalAuthTransport].
library;

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/user_profile.dart';
import 'sso/auth_errors.dart';
import 'sso/google_sign_in_service.dart';

/// Sealed error hierarchy for LocalAuthService calls.
sealed class LocalAuthError implements Exception {
  const LocalAuthError(this.message);
  final String message;
  @override
  String toString() => '$runtimeType($message)';
}

class LocalAuthBadRequest extends LocalAuthError {
  const LocalAuthBadRequest(super.message, {required this.code});
  final String code; // BAD_USERNAME, BAD_PASSWORD, BAD_BODY
}

/// The user cancelled the Google sign-in screen. Not an error to surface.
class LocalAuthCancelled extends LocalAuthError {
  const LocalAuthCancelled([super.message = 'Sign-in cancelled']);
}

/// The user authenticated with Google, but the server rejected the id_token.
class LocalAuthGoogleFailed extends LocalAuthError {
  const LocalAuthGoogleFailed(super.message);
}

/// The server is not configured for Google OAuth (GOOGLE_AUTH_DISABLED).
class LocalAuthGoogleDisabled extends LocalAuthError {
  const LocalAuthGoogleDisabled([super.message =
      'Google sign-in is not available on this server']);
}

class LocalAuthUsernameTaken extends LocalAuthError {
  const LocalAuthUsernameTaken(super.message);
}

class LocalAuthInvalidCredentials extends LocalAuthError {
  const LocalAuthInvalidCredentials(super.message);
}

class LocalAuthDisabled extends LocalAuthError {
  /// Server returned 503 LOCAL_AUTH_DISABLED. The deployment is SSO-only.
  const LocalAuthDisabled(super.message);
}

class LocalAuthTransport extends LocalAuthError {
  const LocalAuthTransport(super.message);
}

typedef HttpPoster = Future<http.Response> Function(
  Uri url, {
  Map<String, String>? headers,
  Object? body,
});

/// Obtains Google OAuth credentials via the Google Sign-In SDK.
///
/// Returns `null` if the user cancelled the sign-in UI.
typedef GoogleCredentialProvider = Future<GoogleOAuthTokens?> Function();

/// Result of a successful sign-in, registration, or Google exchange.
class _AuthResult {
  _AuthResult({
    required this.sessionToken,
    required this.userId,
    required this.username,
    required this.expiresAt,
    this.displayName,
  });
  final String sessionToken;
  final String userId;
  final String username;
  final int expiresAt;

  /// Display name from the backend (Google id_tokens carry the Google
  /// profile name; /auth/login does not send one).
  final String? displayName;
}

/// Storage keys used by [LocalAuthService] to persist a session across page
/// reloads. Kept centralised for tests.
class _Keys {
  static const sessionToken = 'auth.sessionToken';
  static const userId = 'auth.userId';
  static const username = 'auth.username';
  static const expiresAt = 'auth.expiresAtMs';
}

class LocalAuthService {
  LocalAuthService({
    required this.baseUrl,
    HttpPoster? postFn,
    Future<SharedPreferences>? prefs,
  })  : _post = postFn ?? _defaultPost,
        _prefs = prefs ?? SharedPreferences.getInstance();

  /// Backend origin — no trailing slash.
  final String baseUrl;
  final HttpPoster _post;
  final Future<SharedPreferences> _prefs;

  String? _sessionToken;
  UserProfile? _profile;
  int? _expiresAtMs;
  bool _restored = false;

  final StreamController<UserProfile?> _stateController =
      StreamController<UserProfile?>.broadcast();

  /// Restore a previously saved session from local storage if present and
  /// not expired. Safe to call multiple times. Emits the restored profile on
  /// [authStateStream] so listeners (router refresh) react. Call this once
  /// at app startup before [createRouter].
  Future<void> restoreSession() async {
    if (_restored) return;
    _restored = true;
    final p = await _prefs;
    final token = p.getString(_Keys.sessionToken);
    final exp = p.getInt(_Keys.expiresAt);
    final userId = p.getString(_Keys.userId);
    final username = p.getString(_Keys.username);
    if (token == null ||
        exp == null ||
        userId == null ||
        username == null ||
        exp <= DateTime.now().millisecondsSinceEpoch) {
      // Stale or absent — clear silently.
      await _clearStorage();
      return;
    }
    _sessionToken = token;
    _expiresAtMs = exp;
    _profile = UserProfile(userId: userId, displayName: username);
    _stateController.add(_profile);
  }

  Future<void> _clearStorage() async {
    final p = await _prefs;
    await p.remove(_Keys.sessionToken);
    await p.remove(_Keys.userId);
    await p.remove(_Keys.username);
    await p.remove(_Keys.expiresAt);
  }

  Future<void> _persist() async {
    final p = await _prefs;
    if (_sessionToken == null ||
        _expiresAtMs == null ||
        _profile == null) {
      return;
    }
    await p.setString(_Keys.sessionToken, _sessionToken!);
    await p.setInt(_Keys.expiresAt, _expiresAtMs!);
    await p.setString(_Keys.userId, _profile!.userId);
    await p.setString(_Keys.username, _profile!.displayName);
  }

  /// Emits the current profile on sign-in, null on sign-out.
  Stream<UserProfile?> get authStateStream => _stateController.stream;

  bool get isSignedIn =>
      _sessionToken != null &&
      _expiresAtMs != null &&
      _expiresAtMs! > DateTime.now().millisecondsSinceEpoch;

  UserProfile? get currentUser => isSignedIn ? _profile : null;

  String? get sessionToken => isSignedIn ? _sessionToken : null;

  static Future<http.Response> _defaultPost(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
  }) =>
      http.post(url, headers: headers, body: body);

  Future<UserProfile> register({
    required String username,
    required String password,
    String? email,
  }) async {
    final result = await _hitAuth(
      path: '/auth/register',
      body: {
        'username': username,
        'password': password,
        if (email != null && email.isNotEmpty) 'email': email,
      },
      successCodes: const {201},
    );
    await _setAuthState(result);
    return _profile!;
  }

  Future<UserProfile> login({
    required String username,
    required String password,
  }) async {
    final result = await _hitAuth(
      path: '/auth/login',
      body: {'username': username, 'password': password},
      successCodes: const {200},
    );
    await _setAuthState(result);
    return _profile!;
  }

  /// Signs in with Google OAuth via the backend exchange.
  ///
  /// The caller taps the "Sign in with Google" button, which runs
  /// [credentialProvider] (defaults to [getGoogleCredential]) to obtain the
  /// provider's [GoogleOAuthTokens]. The [idToken] is then POSTed to
  /// `/auth/google`, where the backend verifies it with Google and returns
  /// the normal app session token shape — the same shape [register] /
  /// [login] return.
  ///
  /// Throws [LocalAuthCancelled] when the user cancels the provider screen.
  Future<UserProfile> signInWithGoogle({
    GoogleCredentialProvider? credentialProvider,
  }) async {
    final GoogleOAuthTokens? cred;
    try {
      cred = await (credentialProvider ?? getGoogleCredential)();
    } on AuthNetworkError catch (e) {
      throw LocalAuthTransport(e.message);
    } on AuthError catch (e) {
      throw LocalAuthGoogleFailed(e.message);
    }
    if (cred == null) {
      throw const LocalAuthCancelled();
    }
    final result = await _hitAuth(
      path: '/auth/google',
      body: {'idToken': cred.idToken},
      successCodes: const {201},
    );
    await _setAuthState(result);
    return _profile!;
  }

  Future<void> signOut() async {
    _sessionToken = null;
    _profile = null;
    _expiresAtMs = null;
    await _clearStorage();
    _stateController.add(null);
  }

  Future<void> _setAuthState(_AuthResult r) async {
    _sessionToken = r.sessionToken;
    _expiresAtMs = r.expiresAt;
    // Google exchange returns `displayName`; local accounts use `username`.
    _profile = UserProfile(userId: r.userId, displayName: r.displayName ?? r.username);
    await _persist();
    _stateController.add(_profile);
  }

  Future<_AuthResult> _hitAuth({
    required String path,
    required Map<String, Object?> body,
    required Set<int> successCodes,
  }) async {
    late http.Response response;
    try {
      response = await _post(
        Uri.parse('$baseUrl$path'),
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );
    } on Exception catch (e) {
      throw LocalAuthTransport('Network error: $e');
    }

    Map<String, Object?> parsed = const {};
    if (response.body.isNotEmpty) {
      try {
        parsed = jsonDecode(response.body) as Map<String, Object?>;
      } on FormatException {
        // ignore
      }
    }

    if (successCodes.contains(response.statusCode)) {
      return _AuthResult(
        sessionToken: parsed['sessionToken'] as String,
        userId: parsed['userId'] as String,
        username: (parsed['displayName'] as String?) ?? (parsed['username'] as String?) ?? '',
        expiresAt: (parsed['expiresAt'] as num).toInt(),
        displayName: parsed['displayName'] as String?,
      );
    }

    final code = (parsed['code'] as String?) ?? 'UNKNOWN';
    final message = (parsed['message'] as String?) ?? 'Auth failed';
    switch (response.statusCode) {
      case 400:
        throw LocalAuthBadRequest(message, code: code);
      case 401:
        // /auth/google: the backend rejected the id_token.
        if (code == 'GOOGLE_AUTH_FAILED') {
          throw LocalAuthGoogleFailed(message);
        }
        throw LocalAuthInvalidCredentials(message);
      case 409:
        throw LocalAuthUsernameTaken(message);
      case 503:
        // /auth/google: server not configured for Google OAuth.
        if (code == 'GOOGLE_AUTH_DISABLED') {
          throw LocalAuthGoogleDisabled(message);
        }
        throw LocalAuthDisabled(message);
      default:
        throw LocalAuthTransport('Unexpected status ${response.statusCode}: $message');
    }
  }

  void dispose() {
    _stateController.close();
  }
}
