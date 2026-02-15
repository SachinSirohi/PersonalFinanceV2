import 'dart:ui';

import 'package:flutter/material.dart';

import 'app_theme.dart';

/// Shared widget builders used across the app.
class AppWidgets {
  AppWidgets._();
  
  /// Glassmorphism card with blur effect (iOS-style).
  static Widget glassCard({
    required Widget child,
    double? borderRadius,
    EdgeInsets? padding,
    Color? backgroundColor,
    Color? borderColor,
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius ?? AppRadius.lg),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          decoration: BoxDecoration(
            color: backgroundColor ?? AppColors.glassLight,
            borderRadius: BorderRadius.circular(borderRadius ?? AppRadius.lg),
            border: Border.all(
              color: borderColor ?? AppColors.glassStroke,
              width: 1,
            ),
          ),
          padding: padding ?? EdgeInsets.all(AppSpacing.md),
          child: child,
        ),
      ),
    );
  }
  
  /// Gradient header card (alternative to glass, more vibrant).
  static Widget gradientCard({
    required Widget child,
    List<Color>? gradientColors,
    double? borderRadius,
    EdgeInsets? padding,
  }) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: gradientColors ?? [
            AppColors.primary.withValues(alpha: 0.3),
            AppColors.accent.withValues(alpha: 0.2),
          ],
        ),
        borderRadius: BorderRadius.circular(borderRadius ?? AppRadius.lg),
        border: Border.all(
          color: AppColors.glassStroke,
          width: 1,
        ),
      ),
      padding: padding ?? EdgeInsets.all(AppSpacing.lg),
      child: child,
    );
  }
  
  /// Stat card with large value, label, and optional trend indicator.
  static Widget statCard({
    required String label,
    required String value,
    String? trend, // e.g., "+8%", "-3%"
    IconData? icon,
    Color? color,
    VoidCallback? onTap,
  }) {
    final cardColor = color ?? AppColors.primary;
    final isPositive = trend?.startsWith('+') ?? false;
    final isNegative = trend?.startsWith('-') ?? false;
    
    final content = Container(
      padding: EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(
          color: cardColor.withValues(alpha: 0.3),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (icon != null)
                Container(
                  padding: EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: cardColor.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Icon(icon, color: cardColor, size: 18),
                ),
              if (trend != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: isPositive
                        ? AppColors.success.withValues(alpha: 0.15)
                        : isNegative
                            ? AppColors.error.withValues(alpha: 0.15)
                            : AppColors.textTertiary.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isPositive ? Icons.trending_up_rounded : 
                        isNegative ? Icons.trending_down_rounded : 
                        Icons.trending_flat_rounded,
                        color: isPositive ? AppColors.success : 
                               isNegative ? AppColors.error : 
                               AppColors.textTertiary,
                        size: 14,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        trend,
                        style: AppTextStyles.caption.copyWith(
                          color: isPositive ? AppColors.success : 
                                 isNegative ? AppColors.error : 
                                 AppColors.textTertiary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          SizedBox(height: AppSpacing.sm),
          Text(label, style: AppTextStyles.caption),
          SizedBox(height: AppSpacing.xs),
          Text(
            value,
            style: AppTextStyles.kpiValue.copyWith(color: cardColor),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
    
    if (onTap != null) {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: content,
        ),
      );
    }
    return content;
  }
  
  /// Quick action chip with icon and label.
  static Widget quickActionChip({
    required String label,
    required IconData icon,
    required VoidCallback onTap,
    Color? color,
  }) {
    final chipColor = color ?? AppColors.primary;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          decoration: BoxDecoration(
            color: chipColor.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(AppRadius.xl),
            border: Border.all(
              color: chipColor.withValues(alpha: 0.3),
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: chipColor, size: 18),
              SizedBox(width: AppSpacing.sm),
              Text(
                label,
                style: AppTextStyles.label.copyWith(
                  color: chipColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }


  static BoxDecoration screenGradient() {
    return const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          AppColors.gradientStart,
          AppColors.gradientMid,
          AppColors.gradientEnd,
        ],
      ),
    );
  }

  static BoxDecoration cardDecoration({Color? borderColor}) {
    return BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(
        color: borderColor ?? AppColors.border,
        width: 1,
      ),
    );
  }

  static Widget sectionHeader(
    String title, {
    String? trailing,
    VoidCallback? onTrailingTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(title, style: AppTextStyles.heading3),
          if (trailing != null && onTrailingTap != null)
            GestureDetector(
              onTap: onTrailingTap,
              child: Text(
                trailing,
                style: AppTextStyles.body.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }

  static Widget kpiCard({
    required String label,
    required String value,
    required IconData icon,
    required Color color,
    VoidCallback? onTap,
  }) {
    final card = Container(
      padding: const EdgeInsets.all(14),
      decoration: cardDecoration(
        borderColor: color.withValues(alpha: 0.3),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 6),
              Text(label, style: AppTextStyles.kpiLabel),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: AppTextStyles.kpiValue.copyWith(color: color),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
    if (onTap != null) {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: card,
        ),
      );
    }
    return card;
  }

  static Widget actionTile({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
    String? subtitle,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: color, size: 22),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(label, style: AppTextStyles.bodyBold),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: AppTextStyles.caption,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.textTertiary,
                  size: 22,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static Widget primaryButton({
    required String label,
    required VoidCallback onPressed,
    bool loading = false,
  }) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: loading ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: loading
            ? const SizedBox(
                height: 24,
                width: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                ),
              )
            : Text(label, style: AppTextStyles.bodyBold),
      ),
    );
  }

  static Widget backButton(BuildContext context) {
    return IconButton(
      icon: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(Icons.arrow_back_ios_rounded, color: Colors.white, size: 20),
      ),
      onPressed: () => Navigator.maybePop(context),
    );
  }

  /// "FinPulse by Sachinsirohi.com" branding footer.
  static Widget brandingFooter() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Center(
        child: Text(
          'FinPulse by Sachinsirohi.com',
          style: AppTextStyles.caption.copyWith(
            color: AppColors.textTertiary,
            fontSize: 12,
          ),
        ),
      ),
    );
  }

  /// Skeleton loading placeholder for content.
  static Widget skeleton({double width = double.infinity, double height = 20, double borderRadius = 8}) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: AppColors.border.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(borderRadius),
      ),
    );
  }

  /// Loading state with optional message.
  static Widget loadingState({String? message}) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const CircularProgressIndicator(
            valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
          ),
          if (message != null) ...[
            const SizedBox(height: 16),
            Text(message, style: AppTextStyles.body),
          ],
        ],
      ),
    );
  }

  /// Error state with retry button.
  static Widget errorState({required String message, VoidCallback? onRetry}) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline_rounded, color: AppColors.error, size: 64),
            const SizedBox(height: 16),
            Text('Something went wrong', style: AppTextStyles.heading3),
            const SizedBox(height: 8),
            Text(
              message,
              style: AppTextStyles.body,
              textAlign: TextAlign.center,
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Retry'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Empty state with icon, title, and description.
  static Widget emptyState({
    required IconData icon,
    required String title,
    String? description,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: AppColors.textTertiary, size: 64),
            const SizedBox(height: 16),
            Text(title, style: AppTextStyles.heading3),
            if (description != null) ...[
              const SizedBox(height: 8),
              Text(
                description,
                style: AppTextStyles.body,
                textAlign: TextAlign.center,
              ),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: onAction,
                icon: const Icon(Icons.add_rounded),
                label: Text(actionLabel),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Swipe-to-delete wrapper.
  static Widget dismissible({
    required Key key,
    required Widget child,
    required VoidCallback onDismissed,
    String? confirmText,
  }) {
    return Dismissible(
      key: key,
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onDismissed(),
      confirmDismiss: confirmText != null
          ? (_) async {
              // Would show confirmation dialog, but simplified here
              return true;
            }
          : null,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: AppColors.error,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(Icons.delete_rounded, color: Colors.white),
      ),
      child: child,
    );
  }

  /// Date range picker dialog.
  static Future<({DateTime from, DateTime to})?> showDateRangePicker({
    required BuildContext context,
    required DateTime initialFrom,
    required DateTime initialTo,
  }) async {
    DateTime from = initialFrom;
    DateTime to = initialTo;
    
    final result = await showDialog<({DateTime from, DateTime to})>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialog) {
            return AlertDialog(
              backgroundColor: AppColors.surface,
              title: Text('Select Date Range', style: AppTextStyles.heading3),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    title: Text('From', style: AppTextStyles.caption),
                    subtitle: Text(
                      '${from.year}-${from.month.toString().padLeft(2, '0')}-${from.day.toString().padLeft(2, '0')}',
                      style: AppTextStyles.body,
                    ),
                    trailing: const Icon(Icons.calendar_today_rounded, color: AppColors.primary),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: from,
                        firstDate: DateTime(2000),
                        lastDate: DateTime.now(),
                        builder: (context, child) => Theme(
                          data: Theme.of(context).copyWith(
                            colorScheme: const ColorScheme.dark(primary: AppColors.primary, surface: AppColors.surface),
                          ),
                          child: child!,
                        ),
                      );
                      if (picked != null) setDialog(() => from = picked);
                    },
                  ),
                  ListTile(
                    title: Text('To', style: AppTextStyles.caption),
                    subtitle: Text(
                      '${to.year}-${to.month.toString().padLeft(2, '0')}-${to.day.toString().padLeft(2, '0')}',
                      style: AppTextStyles.body,
                    ),
                    trailing: const Icon(Icons.calendar_today_rounded, color: AppColors.primary),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: to,
                        firstDate: DateTime(2000),
                        lastDate: DateTime.now(),
                        builder: (context, child) => Theme(
                          data: Theme.of(context).copyWith(
                            colorScheme: const ColorScheme.dark(primary: AppColors.primary, surface: AppColors.surface),
                          ),
                          child: child!,
                        ),
                      );
                      if (picked != null) setDialog(() => to = picked);
                    },
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text('Cancel', style: AppTextStyles.body),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.pop(context, (from: from, to: to)),
                  child: const Text('Apply'),
                ),
              ],
            );
          },
        );
      },
    );
    return result;
  }
}
