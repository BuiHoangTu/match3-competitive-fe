import 'package:flutter/material.dart';

import '../theme/wild_theme.dart';

/// Shared form layout used by sign-in and account creation.
class WildAuthForm extends StatelessWidget {
  const WildAuthForm({
    super.key,
    required this.formKey,
    required this.subtitle,
    required this.usernameField,
    required this.passwordField,
    required this.submitLabel,
    required this.submitKey,
    required this.onSubmit,
    required this.switchLabel,
    required this.switchKey,
    required this.onSwitch,
    this.additionalFields = const [],
    this.footer,
  });

  final GlobalKey<FormState> formKey;
  final String subtitle;
  final Widget usernameField;
  final Widget passwordField;
  final List<Widget> additionalFields;
  final String submitLabel;
  final Key submitKey;
  final VoidCallback onSubmit;
  final String switchLabel;
  final Key switchKey;
  final VoidCallback onSwitch;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    return FocusTraversalGroup(
      policy: OrderedTraversalPolicy(),
      child: Form(
        key: formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Wild Match',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.foreground,
                fontSize: 26,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.3,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.mutedForeground,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 20),
            usernameField,
            for (final field in additionalFields) ...[
              const SizedBox(height: 12),
              field,
            ],
            const SizedBox(height: 12),
            passwordField,
            const SizedBox(height: 16),
            SizedBox(
              height: 48,
              child: FilledButton(
                key: submitKey,
                onPressed: onSubmit,
                child: Text(submitLabel,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
            ),
            TextButton(
              key: switchKey,
              onPressed: onSwitch,
              child: Text(switchLabel),
            ),
            if (footer != null) ...[
              const SizedBox(height: 4),
              footer!,
            ],
          ],
        ),
      ),
    );
  }
}
