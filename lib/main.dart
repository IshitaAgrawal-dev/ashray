import "package:firebase_core/firebase_core.dart";
import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";

import "firebase_options.dart";
import "memory/memory_config.dart";
import "models/enums.dart";
import "providers/app_providers.dart";
import "screens/admin/institution_dashboard_screen.dart";
import "screens/admin/super_admin_dashboard_screen.dart";
import "screens/auth/login_screen.dart";
import "screens/provider/provider_home_screen.dart";
import "screens/requester/requester_home_screen.dart";
import "screens/role_selector_screen.dart";
import "theme/app_theme.dart";

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kUseMemoryBackend) {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  }
  runApp(const ProviderScope(child: AshrayApp()));
}

class AshrayApp extends ConsumerStatefulWidget {
  const AshrayApp({super.key});

  @override
  ConsumerState<AshrayApp> createState() => _AshrayAppState();
}

class _AshrayAppState extends ConsumerState<AshrayApp> {
  @override
  void initState() {
    super.initState();
    // Requests notification permission on first launch (this drives the
    // Android 13+ POST_NOTIFICATIONS prompt) and sets up the foreground
    // notification channel. Token registration happens separately, once we
    // know who is signed in; see _RootRouter.
    ref.read(pushServiceProvider).initialize();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: "Ashray",
      debugShowCheckedModeBanner: false,
      theme: AshrayTheme.light,
      // Text scaling is never clamped, so users with a large system font size
      // get that size here too.
      home: const _RootRouter(),
    );
  }
}

/// Decides the first screen from auth and role state, so a returning approved
/// user lands in their home screen instead of the role selector. It also
/// registers the FCM token for the signed-in user once per session.
class _RootRouter extends ConsumerStatefulWidget {
  const _RootRouter();

  @override
  ConsumerState<_RootRouter> createState() => _RootRouterState();
}

class _RootRouterState extends ConsumerState<_RootRouter> {
  String? _registeredForUid;

  void _maybeRegisterToken(String uid) {
    if (_registeredForUid == uid) return;
    _registeredForUid = uid;
    ref.read(pushServiceProvider).registerTokenForUser(uid);
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authStateProvider);

    return authState.when(
      loading: () => const _SplashScreen(),
      error: (_, __) => const RoleSelectorScreen(),
      data: (firebaseUser) {
        if (firebaseUser == null) return const RoleSelectorScreen();

        _maybeRegisterToken(firebaseUser.uid);

        final userAsync = ref.watch(currentUserProvider);
        return userAsync.when(
          loading: () => const _SplashScreen(),
          error: (_, __) => const LoginScreen(),
          data: (user) {
            if (user == null) return const _SplashScreen();
            return switch (user.role) {
              UserRole.requester => const RequesterHomeScreen(),
              UserRole.sarthi => const ProviderHomeScreen(),
              UserRole.institutionAdmin => const InstitutionDashboardScreen(),
              UserRole.superAdmin => const SuperAdminDashboardScreen(),
            };
          },
        );
      },
    );
  }
}

class _SplashScreen extends StatelessWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: CircularProgressIndicator()),
    );
  }
}
