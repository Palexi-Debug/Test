import 'package:flutter/material.dart';
import 'package:lanis/widgets/app_kit.dart';

class PressTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final void Function()? onPressed;
  final Color? foregroundColor;
  final BorderRadius? borderRadius;
  final bool selected;

  const PressTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    this.onPressed,
    this.foregroundColor,
    this.borderRadius,
    this.selected = false,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? Theme.of(context).colorScheme.primaryContainer
          : foregroundColor ??
                Theme.of(context).colorScheme.surfaceContainerLow,
      borderRadius: borderRadius ?? BorderRadius.circular(AppSpacing.radius),
      child: InkWell(
        onTap: onPressed,
        borderRadius: borderRadius ?? BorderRadius.circular(AppSpacing.radius),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 14.0),
          child: Row(
            children: [
              AppIconBadge(icon),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.bodyLarge!.copyWith(
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall!.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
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
