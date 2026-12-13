import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'features/auth/login_screen.dart';
import 'features/crosses/cross_detail_screen.dart';
import 'features/home/home_shell.dart';
import 'features/auth/password_recovery_screen.dart';
import 'features/privacy/privacy_notice_screen.dart';
import 'state/providers.dart';

final _router = GoRouter(
  routes: [
    GoRoute(
      path: '/',
      builder: (context, state) => Consumer(
        builder: (context, ref, _) {
          final controller = ref.watch(appControllerProvider);
          if (controller.isPasswordRecovery) {
            return const PasswordRecoveryScreen();
          }
          final user = controller.currentUser;
          if (user == null) return const LoginScreen();
          return user.privacyNoticeVersion != privacyNoticeVersion
              ? const PrivacyNoticeScreen()
              : const HomeShell();
        },
      ),
    ),
    GoRoute(
      path: '/cross/:id',
      builder: (context, state) {
        final id = int.tryParse(state.pathParameters['id'] ?? '');
        return Consumer(
          builder: (context, ref, _) {
            final controller = ref.watch(appControllerProvider);
            if (controller.isPasswordRecovery) {
              return const PasswordRecoveryScreen();
            }
            final user = controller.currentUser;
            if (user == null) return const LoginScreen();
            if (user.privacyNoticeVersion != privacyNoticeVersion) {
              return const PrivacyNoticeScreen();
            }
            return id == null
                ? const _InvalidCrossLinkScreen()
                : CrossDetailScreen(crossId: id);
          },
        );
      },
    ),
  ],
);

class KreuzFinderApp extends StatelessWidget {
  const KreuzFinderApp({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF315B45),
      brightness: Brightness.light,
    );
    return MaterialApp.router(
      title: 'KreuzFinder',
      debugShowCheckedModeBanner: false,
      routerConfig: _router,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: scheme,
        scaffoldBackgroundColor: const Color(0xFFF7F8F5),
        cardTheme: CardThemeData(
          elevation: 1,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: scheme.surface,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }
}

class _InvalidCrossLinkScreen extends StatelessWidget {
  const _InvalidCrossLinkScreen();

  @override
  Widget build(BuildContext context) => const Scaffold(
    body: Center(child: Text('Der KreuzFinder-Link ist ungültig.')),
  );
}
