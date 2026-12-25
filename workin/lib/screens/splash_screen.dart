import 'package:flutter/material.dart';

import '../appconstants.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: AppColors.darkBackground,
      body: SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 140,
                height: 140,
                child: Image.asset(
                  'assets/logo.png',
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) =>
                      const _LogoFallback(),
                  frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
                    if (frame == null) {
                      return const _LogoFallback();
                    }
                    return child;
                  },
                ),
              ),
              const SizedBox(height: AppSpacing.medium),
              Text(
                AppStrings.appTitle,
                style: theme.textTheme.headlineLarge?.copyWith(
                  color: AppColors.darkInk,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LogoFallback extends StatelessWidget {
  const _LogoFallback();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.accent,
        borderRadius: BorderRadius.circular(AppRadius.large),
      ),
      alignment: Alignment.center,
      child: const Text(
        'W',
        style: TextStyle(
          color: AppColors.lightInk,
          fontWeight: FontWeight.w900,
          fontSize: 72,
        ),
      ),
    );
  }
}
