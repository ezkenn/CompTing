import 'package:compting/core/constants/app_colors.dart';
import 'package:compting/core/widgets/compting_logo.dart';
import 'package:flutter/material.dart';

abstract final class CompTingHeroTags {
  static const String logo = 'compting_brand_logo';
  static const String title = 'compting_brand_title';
}

/// Tampilan Splash Screen berlatar putih bersih dengan logo CompTing
/// yang siap melakukan Smart Animate (Hero flight) ke posisi logo LoginPage.
class CompTingSplashView extends StatelessWidget {
  const CompTingSplashView({
    super.key,
    this.errorMessage,
    this.onRetry,
    this.enableHero = true,
  });

  final String? errorMessage;
  final VoidCallback? onRetry;
  final bool enableHero;

  @override
  Widget build(BuildContext context) {
    final logoWidget = const CompTingLogo(size: 88);
    final titleWidget = const Material(
      type: MaterialType.transparency,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'CompTing',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 28,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.2,
            ),
          ),
          SizedBox(height: 4),
          Text(
            'Company Accounting Mobile',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (enableHero)
                  Hero(
                    tag: CompTingHeroTags.logo,
                    child: logoWidget,
                  )
                else
                  logoWidget,
                const SizedBox(height: 16),
                if (enableHero)
                  Hero(
                    tag: CompTingHeroTags.title,
                    child: titleWidget,
                  )
                else
                  titleWidget,
                const SizedBox(height: 36),
                if (errorMessage != null) ...[
                  Text(
                    errorMessage!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.danger,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (onRetry != null)
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.heroDark,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(180, 46),
                      ),
                      onPressed: onRetry,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Coba Lagi'),
                    ),
                ] else ...[
                  const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.3,
                      color: AppColors.accent,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
