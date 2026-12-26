import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/models/display_config.dart';
import '../../core/state/linux_controller.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.controller});

  final LinuxController controller;

  static const _phantomFixCommand =
      'adb shell "device_config set_sync_disabled_for_tests persistent; '
      'device_config put activity_manager max_phantom_processes 2147483647"';

  @override
  Widget build(BuildContext context) {
    final config = controller.displayConfig;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          const _SectionLabel('Mobile Display & Touch'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'UI Scale (HiDPI)',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        '${config.scalePercent}% (GDK ${config.gdkScale}x)',
                        style: TextStyle(
                          color: scheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: config.scalePercent.toDouble().clamp(100.0, 300.0),
                    min: 100,
                    max: 300,
                    divisions: 8,
                    label: '${config.scalePercent}%',
                    onChanged: (value) {
                      controller.updateDisplayConfig(
                        config.copyWith(scalePercent: value.round()),
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Input Mode',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<TouchInputMode>(
                      segments: TouchInputMode.values
                          .map(
                            (mode) => ButtonSegment(
                              value: mode,
                              label: Text(mode.label),
                            ),
                          )
                          .toList(),
                      selected: {config.touchMode},
                      onSelectionChanged: (selection) {
                        HapticFeedback.selectionClick();
                        controller.updateDisplayConfig(
                          config.copyWith(touchMode: selection.first),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const _SectionLabel('Trackpad & Gestures'),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Mouse Helper'),
                  subtitle: const Text(
                    'Show tap and right-click buttons in Trackpad mode',
                  ),
                  value: config.mouseHelper,
                  onChanged: (value) => controller.updateDisplayConfig(
                    config.copyWith(mouseHelper: value),
                  ),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Tap to Move'),
                  subtitle: const Text('Tap the touchpad to move the cursor'),
                  value: config.tapToMove,
                  onChanged: (value) => controller.updateDisplayConfig(
                    config.copyWith(tapToMove: value),
                  ),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Scale Touchpad'),
                  subtitle: const Text(
                    'Match touchpad sensitivity to display scaling',
                  ),
                  value: config.scaleTouchpad,
                  onChanged: (value) => controller.updateDisplayConfig(
                    config.copyWith(scaleTouchpad: value),
                  ),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Invert Scrolling'),
                  subtitle: const Text('Reverse two-finger scroll direction'),
                  value: config.invertScrolling,
                  onChanged: (value) => controller.updateDisplayConfig(
                    config.copyWith(invertScrolling: value),
                  ),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Pointer Capture'),
                  subtitle: const Text(
                    'Capture pointer for games and apps that request it',
                  ),
                  value: config.pointerCapture,
                  onChanged: (value) => controller.updateDisplayConfig(
                    config.copyWith(pointerCapture: value),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const _SectionLabel('Graphics & Audio'),
          Card(
            child: Column(
              children: [
                ListTile(
                  title: const Text('GPU Acceleration'),
                  subtitle: Text(config.gpuMode.label),
                  trailing: DropdownButton<GpuMode>(
                    value: config.gpuMode,
                    underline: const SizedBox.shrink(),
                    items: GpuMode.values
                        .map(
                          (mode) => DropdownMenuItem(
                            value: mode,
                            child: Text(mode.label),
                          ),
                        )
                        .toList(),
                    onChanged: (mode) {
                      if (mode == null) return;
                      controller.updateDisplayConfig(
                        config.copyWith(gpuMode: mode),
                      );
                    },
                  ),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Borderless Mobile Windows'),
                  subtitle: const Text('Maximize GTK4 apps without titlebars'),
                  value: config.borderlessApps,
                  onChanged: (value) => controller.updateDisplayConfig(
                    config.copyWith(borderlessApps: value),
                  ),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('PulseAudio Bridge'),
                  subtitle: const Text('Route Linux audio to Android output'),
                  value: config.audioEnabled,
                  onChanged: (value) => controller.updateDisplayConfig(
                    config.copyWith(audioEnabled: value),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const _SectionLabel('Appearance'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: SizedBox(
                width: double.infinity,
                child: SegmentedButton<ThemeMode>(
                  segments: const [
                    ButtonSegment(value: ThemeMode.system, label: Text('Auto')),
                    ButtonSegment(value: ThemeMode.light, label: Text('Light')),
                    ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
                  ],
                  selected: {controller.themeMode},
                  onSelectionChanged: (selection) {
                    controller.updateThemeMode(selection.first);
                  },
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          const _SectionLabel('Android 12+ Stability'),
          Card(
            child: Column(
              children: [
                ListTile(
                  contentPadding: const EdgeInsets.all(16),
                  title: const Text(
                    'Disable Phantom Process Killer',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                      'Prevents Android from terminating Linux with Signal 9 when more than 32 background processes spawn.',
                    ),
                  ),
                  trailing: IconButton.filledTonal(
                    onPressed: () {
                      Clipboard.setData(
                        const ClipboardData(text: _phantomFixCommand),
                      );
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('ADB command copied')),
                      );
                    },
                    icon: const Icon(Icons.copy_rounded),
                    tooltip: 'Copy ADB command',
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  contentPadding: const EdgeInsets.all(16),
                  title: const Text(
                    'Background Downloads',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                      'Set battery usage to Unrestricted so installs keep running when you switch apps.',
                    ),
                  ),
                  trailing: IconButton.filledTonal(
                    onPressed: controller.openBatterySettings,
                    icon: const Icon(Icons.battery_saver_rounded),
                    tooltip: 'Open battery settings',
                  ),
                ),
              ],
            ),
          ),
          if (controller.snapshot.distroInstalled ||
              controller.removingDistroId == controller.activeProfile.id) ...[
            const SizedBox(height: 20),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: scheme.error,
                side: BorderSide(color: scheme.error.withValues(alpha: 0.5)),
              ),
              onPressed: controller.removingDistroId != null
                  ? null
                  : () => _confirmReset(context),
              icon: controller.removingDistroId == controller.activeProfile.id
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: scheme.error,
                      ),
                    )
                  : const Icon(Icons.delete_outline_rounded),
              label: Text(
                controller.removingDistroId == controller.activeProfile.id
                    ? 'Removing ${controller.activeProfile.name}...'
                    : 'Remove ${controller.activeProfile.name} Rootfs',
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _confirmReset(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove ${controller.activeProfile.name}?'),
        content: Text(
          'This deletes the installed root filesystem and all files inside the ${controller.activeProfile.name} container.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await controller.removeActiveDistro();
    }
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}
