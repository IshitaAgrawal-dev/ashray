import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";

import "../providers/app_providers.dart";
import "../screens/role_selector_screen.dart";

/// App bar action that signs the current user out and returns to the
/// role selector, clearing the navigation stack so the back button
/// cannot return to a signed-in screen.
class LogOutButton extends ConsumerWidget {
  const LogOutButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return IconButton(
      icon: const Icon(Icons.logout_rounded),
      tooltip: "Log out",
      onPressed: () async {
        final navigator = Navigator.of(context);
        await ref.read(authServiceProvider).signOut();
        navigator.pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const RoleSelectorScreen()),
          (route) => false,
        );
      },
    );
  }
}
