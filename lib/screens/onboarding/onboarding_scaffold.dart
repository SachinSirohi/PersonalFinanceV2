import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../theme/app_widgets.dart';

/// Common layout for onboarding: progress indicator, back button, content, CTA.
class OnboardingScaffold extends StatelessWidget {
  final int currentStep;
  final int totalSteps;
  final Widget child;
  final String continueLabel;
  final VoidCallback? onContinue;
  final bool continueLoading;
  /// Shown below the button when [continueLoading] is true (e.g. "Retrying in 1 minute…").
  final String? continueLoadingLabel;
  final bool showBackButton;

  const OnboardingScaffold({
    super.key,
    required this.currentStep,
    required this.totalSteps,
    required this.child,
    this.continueLabel = 'Continue',
    this.onContinue,
    this.continueLoading = false,
    this.continueLoadingLabel,
    this.showBackButton = true,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: AppWidgets.screenGradient(),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Row(
                  children: [
                    if (showBackButton)
                      IconButton(
                        icon: const Icon(Icons.arrow_back_ios_rounded, color: AppColors.textPrimary, size: 20),
                        onPressed: () => Navigator.maybePop(context),
                      ),
                    if (showBackButton) const SizedBox(width: 8),
                    Expanded(
                      child: Row(
                        children: List.generate(totalSteps, (i) {
                          final active = i <= currentStep;
                          return Expanded(
                            child: Container(
                              margin: const EdgeInsets.symmetric(horizontal: 2),
                              height: 4,
                              decoration: BoxDecoration(
                                color: active ? AppColors.primary : AppColors.border,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          );
                        }),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: child,
                ),
              ),
              if (onContinue != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppWidgets.primaryButton(
                        label: continueLabel,
                        onPressed: continueLoading ? () {} : onContinue!,
                        loading: continueLoading,
                      ),
                      if (continueLoading && continueLoadingLabel != null && continueLoadingLabel!.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Text(
                          continueLoadingLabel!,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
