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

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          FilterChip(
            showCheckmark: false,
            avatar: Icon(
              isDirect ? Icons.touch_app_rounded : Icons.mouse_rounded,
              size: 18,
            ),
            label: Text(config.touchMode.label),
            selected: isDirect,
            onSelected: (_) {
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
          const SizedBox(width: 8),
          ActionChip(
            avatar: const Icon(Icons.aspect_ratio_rounded, size: 18),
            label: Text('Scale ${config.scalePercent}%'),
            onPressed: () {
              HapticFeedback.selectionClick();
              final next = switch (config.scalePercent) {
                150 => 200,
                200 => 250,
                _ => 150,
              };
              controller.updateDisplayConfig(
                config.copyWith(scalePercent: next),
              );
            },
          ),
          const SizedBox(width: 8),
          FilterChip(
            showCheckmark: false,
            avatar: Icon(
              config.audioEnabled
                  ? Icons.volume_up_rounded
                  : Icons.volume_off_rounded,
              size: 18,
            ),
            label: const Text('Audio'),
            selected: config.audioEnabled,
            onSelected: (enabled) {
              HapticFeedback.selectionClick();
              controller.updateDisplayConfig(
                config.copyWith(audioEnabled: enabled),
              );
            },
          ),
          const SizedBox(width: 8),
          FilterChip(
            showCheckmark: false,
            avatar: const Icon(Icons.crop_free_rounded, size: 18),
            label: const Text('Borderless'),
            selected: config.borderlessApps,
            onSelected: (enabled) {
              HapticFeedback.selectionClick();
              controller.updateDisplayConfig(
                config.copyWith(borderlessApps: enabled),
              );
            },
          ),
        ],
      ),
    );
  }
}
