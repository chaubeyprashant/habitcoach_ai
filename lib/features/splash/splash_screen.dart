import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_constants.dart';
import '../../core/constants/route_paths.dart';
import '../../core/theme/app_colors.dart';
import '../../providers/app_providers.dart';
import '../../providers/auth_providers.dart';
import '../../services/firebase/firebase_service.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _navigate();
  }

  Future<void> _navigate() async {
    // Long enough to read the tagline, short enough not to be a toll booth.
    await Future<void>.delayed(const Duration(milliseconds: 1400));
    if (!mounted) return;

    try {
      await ref.read(userProfileProvider.notifier).load();
      if (!mounted) return;

      final firebaseReady = FirebaseService.instance.isInitialized;
      if (firebaseReady) {
        final authState = ref.read(authStateProvider);
        await authState.when(
          data: (_) async {},
          loading: () async {
            await ref.read(authStateProvider.future);
          },
          error: (_, __) async {},
        );
        if (!mounted) return;

        final user = ref.read(authStateProvider).valueOrNull;
        if (user == null) {
          context.go(RoutePaths.login);
          return;
        }

        // Pull user data from Firestore on app start
        await ref.read(userSyncServiceProvider).pullFromCloud();
        await ref.read(userProfileProvider.notifier).load();
        if (!mounted) return;
      }

      final profile = ref.read(userProfileProvider).valueOrNull;
      if (!mounted) return;

      if (profile?.onboardingComplete ?? false) {
        context.go(RoutePaths.today);
      } else {
        context.go(RoutePaths.onboarding);
      }
    } catch (e) {
      // If anything fails during navigation (network error, parse error,
      // etc.), send the user to login instead of freezing on splash.
      if (mounted) {
        context.go(RoutePaths.login);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              AppColors.darkBackground,
              Color(0xFF1A1040),
              AppColors.darkBackground,
            ],
          ),
        ),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppColors.primary, AppColors.secondary],
                  ),
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.4),
                      blurRadius: 30,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.trending_down,
                  size: 48,
                  color: Colors.white,
                ),
              )
                  .animate()
                  .scale(
                    begin: const Offset(0.5, 0.5),
                    end: const Offset(1, 1),
                    duration: 600.ms,
                    curve: Curves.elasticOut,
                  ),
              const SizedBox(height: 32),
              Text(
                AppConstants.appName,
                style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
              ).animate().fadeIn(delay: 300.ms),
              const SizedBox(height: 8),
              Text(
                AppConstants.appTagline,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: Colors.white60,
                    ),
              ).animate().fadeIn(delay: 500.ms),
              const SizedBox(height: 48),
              const CircularProgressIndicator(
                color: AppColors.primary,
                strokeWidth: 2,
              ).animate().fadeIn(delay: 700.ms),
            ],
          ),
        ),
      ),
    );
  }
}
