import 'package:flutter/material.dart';

import '../widgets/wild_auth_form.dart';
import '../widgets/wild_auth_panel.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({
    super.key,
    required this.onRegisterPressed,
    required this.onCancelPressed,
  });

  final void Function(String username, String password, String? email)
      onRegisterPressed;
  final VoidCallback onCancelPressed;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;

  @override
  void dispose() {
    _usernameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final email = _emailController.text.trim();
    widget.onRegisterPressed(
      _usernameController.text.trim(),
      _passwordController.text,
      email.isEmpty ? null : email,
    );
  }

  @override
  Widget build(BuildContext context) => WildAuthPanel(
        child: WildAuthForm(
          formKey: _formKey,
          subtitle: 'Create your account',
          usernameField: TextFormField(
            key: const Key('register_username_field'),
            controller: _usernameController,
            autofillHints: const [AutofillHints.newUsername],
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.person_outline),
              labelText: 'Username',
              helperText: '3–32 chars, letters / digits / _ / -',
            ),
            validator: (value) {
              final v = (value ?? '').trim();
              if (v.isEmpty) return 'Username required';
              if (!RegExp(r'^[a-zA-Z0-9_-]{3,32}$').hasMatch(v)) {
                return 'Username must be 3–32 chars (letters, digits, _, -)';
              }
              return null;
            },
          ),
          additionalFields: [
            TextFormField(
              key: const Key('register_email_field'),
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.email_outlined),
                labelText: 'Email (optional)',
                helperText: 'Used for recovery only — not verified',
              ),
            ),
          ],
          passwordField: TextFormField(
            key: const Key('register_password_field'),
            controller: _passwordController,
            obscureText: _obscurePassword,
            autofillHints: const [AutofillHints.newPassword],
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.lock_outline),
              labelText: 'Password',
              helperText: 'Minimum 6 characters',
              suffixIcon: IconButton(
                key: const Key('register_password_toggle_button'),
                icon: Icon(_obscurePassword
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined),
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
              ),
            ),
            validator: (value) {
              if (value == null || value.length < 6) {
                return 'Password must be at least 6 characters';
              }
              return null;
            },
          ),
          submitLabel: 'Create account',
          submitKey: const Key('register_submit_button'),
          onSubmit: _submit,
          switchLabel: 'Back to sign in',
          switchKey: const Key('register_cancel_button'),
          onSwitch: widget.onCancelPressed,
        ),
      );
}
