import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/apps/apps_screen.dart';
import '../../features/auth/forgot_password_screen.dart';
import '../../features/auth/login_screen.dart';
import '../../features/auth/signup_screen.dart';
import '../../features/feedback/feedback_screen.dart';
import '../../features/onboarding/onboarding_screen.dart';
import '../../features/plan/plan_screen.dart';
import '../../features/privacy/privacy_policy_screen.dart';
import '../../features/profile/profile_screen.dart';
import '../../features/session/session_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../features/splash/splash_screen.dart';
import '../../features/today/today_screen.dart';
import '../../features/trends/trends_screen.dart';
import '../../providers/app_providers.dart';
import '../../providers/auth_providers.dart';
import '../../services/firebase/firebase_service.dart';
import '../constants/route_paths.dart';

class GoRouterRefreshNotifier extends ChangeNotifier {
  GoRouterRefreshNotifier(Ref ref, List<ProviderListenable<dynamic>> providers) {
    for (final provider in providers) {
      ref.listen(provider, (_, __) => notifyListeners());
    }
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  ref.watch(cloudSyncProvider);

  return GoRouter(
    initialLocation: RoutePaths.splash,
    refreshListenable: GoRouterRefreshNotifier(ref, [
      authStateProvider,
      userProfileProvider,
    ]),
    redirect: (context, state) {
      final firebaseReady = FirebaseService.instance.isInitialized;
      final authState = ref.read(authStateProvider);
      final profileState = ref.read(userProfileProvider);
      final location = state.matchedLocation;

      final isSplash = location == RoutePaths.splash;
      final isAuthRoute = location == RoutePaths.login ||
          location == RoutePaths.signUp ||
          location == RoutePaths.forgotPassword;
      final isOnboarding = location == RoutePaths.onboarding;

      if (isSplash) return null;

      if (firebaseReady) {
        if (authState.isLoading) return RoutePaths.splash;

        final isLoggedIn = authState.valueOrNull != null;

        if (!isLoggedIn && !isAuthRoute) {
          return RoutePaths.login;
        }

        if (isLoggedIn && isAuthRoute) {
          return RoutePaths.splash;
        }
      }

      final onboardingComplete = profileState.when(
        data: (profile) => profile?.onboardingComplete ?? false,
        loading: () => null,
        error: (_, __) => false,
      );

      if (onboardingComplete == null) return RoutePaths.splash;

      if (!onboardingComplete && !isOnboarding && !isAuthRoute) {
        return RoutePaths.onboarding;
      }

      if (onboardingComplete && isOnboarding) {
        return RoutePaths.today;
      }

      return null;
    },
    routes: [
      GoRoute(
        path: RoutePaths.splash,
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: RoutePaths.login,
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: RoutePaths.signUp,
        builder: (context, state) => const SignUpScreen(),
      ),
      GoRoute(
        path: RoutePaths.forgotPassword,
        builder: (context, state) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: RoutePaths.onboarding,
        builder: (context, state) => const OnboardingScreen(),
      ),
      ShellRoute(
        builder: (context, state, child) => MainShell(child: child),
        routes: [
          GoRoute(
            path: RoutePaths.today,
            pageBuilder: (context, state) =>
                const NoTransitionPage(child: TodayScreen()),
          ),
          GoRoute(
            path: RoutePaths.trends,
            pageBuilder: (context, state) =>
                const NoTransitionPage(child: TrendsScreen()),
          ),
          GoRoute(
            path: RoutePaths.plan,
            pageBuilder: (context, state) =>
                const NoTransitionPage(child: PlanScreen()),
          ),
          GoRoute(
            path: RoutePaths.profile,
            pageBuilder: (context, state) =>
                const NoTransitionPage(child: ProfileScreen()),
          ),
        ],
      ),
      GoRoute(
        path: RoutePaths.apps,
        builder: (context, state) => const AppsScreen(),
      ),
      GoRoute(
        path: RoutePaths.session,
        builder: (context, state) => const SessionScreen(),
      ),
      GoRoute(
        path: RoutePaths.settings,
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: RoutePaths.privacyPolicy,
        builder: (context, state) => const PrivacyPolicyScreen(),
      ),
      GoRoute(
        path: RoutePaths.feedback,
        builder: (context, state) => const FeedbackScreen(),
      ),
    ],
  );
});

/// Bottom navigation shell.
///
/// Four tabs, in the order you'd use them: what happened today, whether it's
/// trending anywhere, what the plan says, and how you're doing overall.
class MainShell extends StatelessWidget {
  const MainShell({super.key, required this.child});

  final Widget child;

  static const _tabs = [
    RoutePaths.today,
    RoutePaths.trends,
    RoutePaths.plan,
    RoutePaths.profile,
  ];

  int _currentIndex(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    final index = _tabs.indexWhere(location.startsWith);
    return index < 0 ? 0 : index;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: child,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex(context),
        onDestinationSelected: (i) => context.go(_tabs[i]),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.today_outlined),
            selectedIcon: Icon(Icons.today),
            label: 'Today',
          ),
          NavigationDestination(
            icon: Icon(Icons.insights_outlined),
            selectedIcon: Icon(Icons.insights),
            label: 'Trends',
          ),
          NavigationDestination(
            icon: Icon(Icons.trending_down_outlined),
            selectedIcon: Icon(Icons.trending_down),
            label: 'Plan',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'You',
          ),
        ],
      ),
    );
  }
}
