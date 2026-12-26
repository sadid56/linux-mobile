import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../core/models/display_config.dart';
import '../../../core/state/linux_controller.dart';

class QuickControlsBar extends StatelessWidget {
  const QuickControlsBar({super.key, required this.controller});

  final LinuxController controller;

  @override
  Widget build(BuildContext context) {
    final config = controller.displayConfig;
    final isDirect = config.touchMode == TouchInputMode.directTouch;

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _ControlTile(
                icon: isDirect ? Icons.touch_app_rounded : Icons.mouse_rounded,
                title: 'Input',
                value: isDirect ? 'Direct Touch' : 'Trackpad',
                active: isDirect,
                onTap: () {
                  HapticFeedback.selectionClick();
                  controller.updateDisplayConfig(
                    config.copyWith(
                      touchMode: isDirect
                          ? TouchInputMode.trackpad
                          : TouchInputMode.directTouch,
                    ),
                  );
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _ControlTile(
                icon: Icons.aspect_ratio_rounded,
                title: 'Scale',
                value: '${config.scalePercent}%',
                active: config.scalePercent == 100,
                onTap: () {
                  HapticFeedback.selectionClick();
                  final next = switch (config.scalePercent) {
                    100 => 150,
                    150 => 200,
                    _ => 100,
                  };
                  controller.updateDisplayConfig(
                    config.copyWith(scalePercent: next),
                  );
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _ControlTile(
                icon: config.audioEnabled
                    ? Icons.volume_up_rounded
                    : Icons.volume_off_rounded,
                title: 'Audio',
                value: config.audioEnabled ? 'On' : 'Muted',
                active: config.audioEnabled,
                onTap: () {
                  HapticFeedback.selectionClick();
                  controller.updateDisplayConfig(
                    config.copyWith(audioEnabled: !config.audioEnabled),
                  );
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _ControlTile(
                icon: Icons.crop_free_rounded,
                title: 'Window',
                value: config.borderlessApps ? 'Borderless' : 'Decorated',
                active: config.borderlessApps,
                onTap: () {
                  HapticFeedback.selectionClick();
                  controller.updateDisplayConfig(
                    config.copyWith(borderlessApps: !config.borderlessApps),
                  );
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ControlTile extends StatelessWidget {
  const _ControlTile({
    required this.icon,
    required this.title,
    required this.value,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String value;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: active
            ? scheme.primaryContainer.withValues(alpha: 0.72)
            : scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: active
                      ? scheme.primary.withValues(alpha: 0.16)
                      : scheme.surfaceContainerHighest.withValues(alpha: 0.7),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  size: 18,
                  color: active
                      ? scheme.onPrimaryContainer
                      : scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: active
                                ? scheme.onPrimaryContainer
                                    .withValues(alpha: 0.75)
                                : scheme.onSurfaceVariant,
                          ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: active
                                ? scheme.onPrimaryContainer
                                : scheme.onSurface,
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
