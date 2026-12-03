import 'package:flutter/material.dart';
import 'package:simpleshare/app/theme/app_colors.dart';
import 'package:simpleshare/app/theme/app_spacing.dart';

/// Clean bordered container matching the unified SimpleShare surface language.
class AppSurface extends StatelessWidget {
  const AppSurface({
    super.key,
    required this.child,
    this.padding,
    this.color,
    this.borderColor,
    this.radius = AppSpacing.radiusMd,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final Color? color;
  final Color? borderColor;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    return Container(
      decoration: BoxDecoration(
        color: color ?? palette.surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor ?? palette.border),
      ),
      padding: padding,
      child: child,
    );
  }
}

/// Centered max-width scrollable page wrapper used consistently across screens.
class AppPageScrollView extends StatelessWidget {
  const AppPageScrollView({
    super.key,
    required this.child,
    this.maxWidth = AppSpacing.maxContentWidth,
    this.onRefresh,
  });

  final Widget child;
  final double maxWidth;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final content = SingleChildScrollView(
          physics: onRefresh != null
              ? const AlwaysScrollableScrollPhysics()
              : null,
          padding: AppSpacing.pagePadding(constraints.maxWidth),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: child,
            ),
          ),
        );
        if (onRefresh == null) return content;
        return RefreshIndicator(
          color: AppColors.of(context).primary,
          onRefresh: onRefresh!,
          child: content,
        );
      },
    );
  }
}

/// Compact rounded badge housing device/file/browser icons.
class AppIconBadge extends StatelessWidget {
  const AppIconBadge({
    super.key,
    required this.icon,
    this.size = 38,
    this.iconSize = 19,
    this.backgroundColor,
    this.iconColor,
  });

  final IconData icon;
  final double size;
  final double iconSize;
  final Color? backgroundColor;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: backgroundColor ?? palette.softMint,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, color: iconColor ?? palette.primary, size: iconSize),
    );
  }
}

/// Compact friendly empty state without excessive vertical blank space.
class AppEmptyState extends StatelessWidget {
  const AppEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actions,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return AppSurface(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      child: Column(
        children: [
          AppIconBadge(icon: icon, size: 40, iconSize: 20),
          const SizedBox(height: 10),
          Text(title, style: textTheme.titleSmall, textAlign: TextAlign.center),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
          if (actions != null && actions!.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: actions!,
            ),
          ],
        ],
      ),
    );
  }
}
