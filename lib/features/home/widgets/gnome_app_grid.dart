import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/models/linux_app.dart';

class GnomeAppGrid extends StatelessWidget {
  const GnomeAppGrid({
    super.key,
    required this.apps,
    required this.enabled,
    required this.onLaunch,
  });

  final List<LinuxApp> apps;
  final bool enabled;
  final ValueChanged<LinuxApp> onLaunch;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: apps.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 0.94,
      ),
      itemBuilder: (context, index) {
        final app = apps[index];
        return Opacity(
          opacity: enabled ? 1.0 : 0.45,
          child: Material(
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(22),
            child: InkWell(
              borderRadius: BorderRadius.circular(22),
              onTap: enabled
                  ? () {
                      HapticFeedback.lightImpact();
                      onLaunch(app);
                    }
                  : null,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: scheme.outlineVariant.withValues(alpha: 0.4),
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: scheme.secondaryContainer.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                        app.icon,
                        color: scheme.onSecondaryContainer,
                        size: 24,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      app.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      app.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
