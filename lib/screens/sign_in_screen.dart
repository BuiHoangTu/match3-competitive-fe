// T-v0.6-A03 — Sign-in screen UI
// T-v0.7-01 — Keyboard focus + tab order
// T-Local-06 — Username + password local-account form (alongside SSO buttons)
//
// Layout (top → bottom):
//   - Logo + title
//   - Username + password fields + "Sign in" button + "Create account" link
//   - "or" divider
//   - Apple Sign-In button (shows "under development")
//   - Google Sign-In button (wired to the backend id_token exchange)
//   - Privacy / Terms links
//
// Tab order: username → password → sign in → create → apple → google → privacy → terms.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../services/sso/google_sign_in_service.dart';
import '../services/sso/google_web_button.dart';

/// Sign-in screen. Accepts callbacks for local + SSO auth and legal nav.
class SignInScreen extends StatefulWidget {
  const SignInScreen({
    super.key,
    required this.onLocalSignInPressed,
    required this.onRegisterPressed,
    required this.onAppleSignInPressed,
    required this.onGoogleSignInPressed,
    this.onGoogleWebTokens,
    required this.onPrivacyPressed,
    required this.onTermsPressed,
  });

  /// Called with (username, password) when the user submits the form.
  final void Function(String username, String password) onLocalSignInPressed;

  /// Called when the user taps "Create account" — should navigate to /register.
  final VoidCallback onRegisterPressed;

  /// SSO buttons. Apple is wired to a "Under development" toast; Google runs
  /// the real backend id_token exchange (LocalAuthService.signInWithGoogle).
  final VoidCallback onAppleSignInPressed;
  final VoidCallback onGoogleSignInPressed;

  /// Web-only GIS callback invoked when `renderButton()` emits a sign-in event.
  final Future<void> Function(GoogleOAuthTokens tokens)? onGoogleWebTokens;

  final VoidCallback onPrivacyPressed;
  final VoidCallback onTermsPressed;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  StreamSubscription<GoogleOAuthTokens>? _googleWebSub;

  bool get _useGoogleWebButton =>
      kIsWeb && !kAuthStubMode && widget.onGoogleWebTokens != null;

  @override
  void initState() {
    super.initState();
    if (_useGoogleWebButton) {
      unawaited(_initGoogleWebSignIn());
    }
  }

  Future<void> _initGoogleWebSignIn() async {
    try {
      await ensureGoogleSignInInitialized();
      if (!mounted) return;
      _googleWebSub = googleWebSignInTokens.listen(
        (tokens) {
          if (!mounted) return;
          unawaited(widget.onGoogleWebTokens!(tokens));
        },
        onError: (Object error) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Google sign-in failed: $error')),
          );
        },
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Google sign-in init failed: $e')),
      );
    }
  }

  @override
  void dispose() {
    unawaited(_googleWebSub?.cancel());
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _submit() {
    if (_formKey.currentState?.validate() ?? false) {
      widget.onLocalSignInPressed(
        _usernameController.text.trim(),
        _passwordController.text,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    const surfaceBg = Color(0xEB161C19);
    const inputBg = Color(0xFF0E1310);
    const borderColor = Color(0xFF2E3B33);
    const ember = Color(0xFFE85D2A);
    const amber = Color(0xFFE5A93B);
    const parchment = Color(0xFFF4EFE6);
    const muted = Color(0xFFA3B0A8);

    return Scaffold(
      backgroundColor: const Color(0xFF161C19),
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            'assets/images/splash_art.jpg',
            fit: BoxFit.cover,
            alignment: Alignment.center,
            errorBuilder: (_, __, ___) => const ColoredBox(
              color: Color(0xFF161C19),
            ),
          ),
          const ColoredBox(color: Color(0x660E1310)),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 400),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 24, vertical: 24),
                    decoration: BoxDecoration(
                      color: surfaceBg,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: borderColor, width: 1),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x88000000),
                          blurRadius: 24,
                          offset: Offset(0, 12),
                        ),
                      ],
                    ),
                    child: FocusTraversalGroup(
                      policy: OrderedTraversalPolicy(),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                              'Wild Match',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: parchment,
                                fontSize: 26,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.3,
                              ),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Sign in to play',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: muted, fontSize: 13),
                            ),
                            const SizedBox(height: 20),

                            // ─── Local auth form ───────────────────────────────────────
                            FocusTraversalOrder(
                              order: const NumericFocusOrder(1),
                              child: TextFormField(
                                key: const Key('username_field'),
                                controller: _usernameController,
                                autofillHints: const [AutofillHints.username],
                                textInputAction: TextInputAction.next,
                                style: const TextStyle(color: parchment),
                                decoration: InputDecoration(
                                  labelText: 'Username',
                                  labelStyle: const TextStyle(color: muted),
                                  filled: true,
                                  fillColor: inputBg,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(8),
                                    borderSide:
                                        const BorderSide(color: borderColor),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(8),
                                    borderSide:
                                        const BorderSide(color: borderColor),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(8),
                                    borderSide: const BorderSide(color: amber),
                                  ),
                                  prefixIcon: const Icon(Icons.person_outline,
                                      color: muted),
                                ),
                                validator: (value) {
                                  if (value == null || value.trim().isEmpty) {
                                    return 'Username required';
                                  }
                                  return null;
                                },
                              ),
                            ),
                            const SizedBox(height: 12),
                            FocusTraversalOrder(
                              order: const NumericFocusOrder(2),
                              child: TextFormField(
                                key: const Key('password_field'),
                                controller: _passwordController,
                                obscureText: _obscurePassword,
                                autofillHints: const [AutofillHints.password],
                                textInputAction: TextInputAction.done,
                                onFieldSubmitted: (_) => _submit(),
                                style: const TextStyle(color: parchment),
                                decoration: InputDecoration(
                                  labelText: 'Password',
                                  labelStyle: const TextStyle(color: muted),
                                  filled: true,
                                  fillColor: inputBg,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(8),
                                    borderSide:
                                        const BorderSide(color: borderColor),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(8),
                                    borderSide:
                                        const BorderSide(color: borderColor),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(8),
                                    borderSide: const BorderSide(color: amber),
                                  ),
                                  prefixIcon: const Icon(Icons.lock_outline,
                                      color: muted),
                                  suffixIcon: IconButton(
                                    key: const Key('password_toggle_button'),
                                    color: muted,
                                    icon: Icon(_obscurePassword
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined),
                                    onPressed: () => setState(() =>
                                        _obscurePassword = !_obscurePassword),
                                  ),
                                ),
                                validator: (value) {
                                  if (value == null || value.isEmpty) {
                                    return 'Password required';
                                  }
                                  return null;
                                },
                              ),
                            ),
                            const SizedBox(height: 16),
                            FocusTraversalOrder(
                              order: const NumericFocusOrder(3),
                              child: SizedBox(
                                height: 48,
                                child: FilledButton(
                                  key: const Key('local_sign_in_button'),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: ember,
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                  ),
                                  onPressed: _submit,
                                  child: const Text('Sign in',
                                      style: TextStyle(
                                          fontWeight: FontWeight.w600)),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            FocusTraversalOrder(
                              order: const NumericFocusOrder(4),
                              child: TextButton(
                                key: const Key('register_link'),
                                style: TextButton.styleFrom(
                                  foregroundColor: amber,
                                ),
                                onPressed: widget.onRegisterPressed,
                                child: const Text('Create new account'),
                              ),
                            ),

                            const SizedBox(height: 16),
                            const Row(
                              children: [
                                Expanded(child: Divider(color: borderColor)),
                                Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 12),
                                  child: Text('or',
                                      style: TextStyle(
                                          color: muted, fontSize: 12)),
                                ),
                                Expanded(child: Divider(color: borderColor)),
                              ],
                            ),
                            const SizedBox(height: 16),

                            // ─── SSO buttons ───────────────────────────────────────────
                            FocusTraversalOrder(
                              order: const NumericFocusOrder(5),
                              child: Semantics(
                                label: 'Sign in with Apple',
                                button: true,
                                child: _ProviderButton(
                                  key: const Key('apple_sign_in_button'),
                                  label: 'Sign in with Apple',
                                  icon: Icons.apple,
                                  backgroundColor: Colors.black,
                                  foregroundColor: Colors.white,
                                  onPressed: widget.onAppleSignInPressed,
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            FocusTraversalOrder(
                              order: const NumericFocusOrder(6),
                              child: Semantics(
                                label: 'Sign in with Google',
                                button: true,
                                child: (_useGoogleWebButton
                                        ? buildGoogleWebSignInButton()
                                        : null) ??
                                    _ProviderButton(
                                      key: const Key('google_sign_in_button'),
                                      label: 'Sign in with Google',
                                      icon: Icons.g_mobiledata_rounded,
                                      backgroundColor: Colors.white,
                                      foregroundColor: Colors.black87,
                                      onPressed: widget.onGoogleSignInPressed,
                                    ),
                              ),
                            ),

                            const SizedBox(height: 18),
                            Wrap(
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                FocusTraversalOrder(
                                  order: const NumericFocusOrder(7),
                                  child: Semantics(
                                    label: 'Privacy Policy',
                                    link: true,
                                    child: TextButton(
                                      key: const Key('privacy_link'),
                                      style: TextButton.styleFrom(
                                          foregroundColor: muted),
                                      onPressed: widget.onPrivacyPressed,
                                      child: const Text('Privacy Policy'),
                                    ),
                                  ),
                                ),
                                const Text('·', style: TextStyle(color: muted)),
                                FocusTraversalOrder(
                                  order: const NumericFocusOrder(8),
                                  child: Semantics(
                                    label: 'Terms of Service',
                                    link: true,
                                    child: TextButton(
                                      key: const Key('terms_link'),
                                      style: TextButton.styleFrom(
                                          foregroundColor: muted),
                                      onPressed: widget.onTermsPressed,
                                      child: const Text('Terms of Service'),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProviderButton extends StatelessWidget {
  const _ProviderButton({
    super.key,
    required this.label,
    required this.icon,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final Color backgroundColor;
  final Color foregroundColor;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: ElevatedButton.icon(
        style: ElevatedButton.styleFrom(
          backgroundColor: backgroundColor,
          foregroundColor: foregroundColor,
          elevation: 1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: BorderSide(color: Colors.grey.shade300),
          ),
        ),
        icon: Icon(icon),
        label: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        onPressed: onPressed,
      ),
    );
  }
}
