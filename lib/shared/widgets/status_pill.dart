import 'package:flutter/material.dart';
import 'package:simpleshare/app/theme/app_colors.dart';

enum StatusTone { active, warning, error, neutral }

/// Compact status pill for LAN readiness, discovery, and transfer states.
class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.label, required this.tone});

  final String label;
  final StatusTone tone;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final (bg, fg) = switch (tone) {
      StatusTone.active => (palette.successSoft, palette.success),
      StatusTone.warning => (palette.warningSoft, palette.warning),
      StatusTone.error => (palette.errorSoft, palette.error),
      StatusTone.neutral => (palette.surfaceSubtle, palette.textSecondary),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
