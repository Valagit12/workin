import 'package:flutter/material.dart';

class AppStrings {
  static const appTitle = 'Workin';
  static const homeTitle = 'Training Hub';
  static const homeSubtitle =
      'Review your latest sessions, then start the next one.';
  static const addWorkout = 'Add Workout';
  static const trackWorkout = 'Track Workout';
}

class AppSpacing {
  static const xSmall = 8.0;
  static const small = 12.0;
  static const medium = 16.0;
  static const large = 24.0;
  static const xLarge = 32.0;
  static const xxLarge = 48.0;
}

class AppRadius {
  static const small = 14.0;
  static const medium = 20.0;
  static const large = 28.0;
}

class AppColors {
  static const accent = Color(0xFFC9F24D);

  static const lightBackground = Color(0xFFF4F0E7);
  static const lightSurface = Color(0xFFFFFCF4);
  static const lightSurfaceAlt = Color(0xFFECE6D9);
  static const lightBorder = Color(0xFFD8D0C0);
  static const lightInk = Color(0xFF171814);
  static const lightMuted = Color(0xFF6E6A61);

  static const darkBackground = Color(0xFF10120F);
  static const darkSurface = Color(0xFF1B1D18);
  static const darkSurfaceAlt = Color(0xFF282B24);
  static const darkBorder = Color(0xFF373B31);
  static const darkInk = Color(0xFFF4F0E7);
  static const darkMuted = Color(0xFFB8B2A6);
}

class AppActionStyles {
  static ButtonStyle appBarIcon(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return IconButton.styleFrom(
      backgroundColor: colorScheme.surfaceContainerHighest,
      foregroundColor: colorScheme.primary,
      side: BorderSide(color: colorScheme.outline),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.small),
      ),
    );
  }

  static ButtonStyle appBarPrimaryIcon(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return IconButton.styleFrom(
      backgroundColor: colorScheme.primary,
      foregroundColor: colorScheme.onPrimary,
      side: BorderSide(color: colorScheme.primary),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.small),
      ),
    );
  }

  static ButtonStyle appBarText(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return TextButton.styleFrom(
      backgroundColor: colorScheme.surfaceContainerHighest,
      foregroundColor: colorScheme.primary,
      side: BorderSide(color: colorScheme.outline),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.small),
      ),
      textStyle: const TextStyle(fontWeight: FontWeight.w900),
    );
  }
}
