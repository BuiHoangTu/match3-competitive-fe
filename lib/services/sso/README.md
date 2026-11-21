# Google OAuth (SSO)

The active auth path is local username/password via `../local_auth_service.dart`.
App sessions are backend-issued.

Google is wired up as an identity provider only. `google_sign_in_service.dart`
is a thin Google Sign-In token collector: it obtains the provider's `idToken`
and hands it to the backend exchange endpoint — no app session is created by
the client. The backend (`be/backend/src/GoogleTokenExchange.ts` +
`POST /auth/google`) verifies the token with Google, upserts the user profile
(display name + avatar), and returns the normal
`{sessionToken, userId, expiresAt}` payload that local accounts use.

Flow:
1. User taps "Sign in with Google" (`SignInScreen` →
   `LocalAuthService.signInWithGoogle()`).
2. `google_sign_in_service.dart` collects the `GoogleOAuthTokens`.
3. `LocalAuthService` POSTs `{ idToken }` to `/auth/google`.
4. Backend verifies the id_token and returns `201 { sessionToken, userId,
   displayName, expiresAt }` — the same backend-signed app session shape.

Cancellation propagates as `LocalAuthCancelled` and is not surfaced as an
error; server-side misconfiguration (`GOOGLE_AUTH_DISABLED`) surfaces as
`LocalAuthGoogleDisabled`, a bad token as `LocalAuthGoogleFailed`.

Apple Sign-In and external-auth-backend SSO files were removed from this
directory.
