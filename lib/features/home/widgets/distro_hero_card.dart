import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/models/runtime_state.dart';
import '../../../core/state/linux_controller.dart';

class DistroHeroCard extends StatelessWidget {
  const DistroHeroCard({
    super.key,
    required this.controller,
    required this.onOpenConsole,
  });

  final LinuxController controller;
  final VoidCallback onOpenConsole;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final profile = controller.activeProfile;
    final snapshot = controller.snapshot;
    final running = snapshot.sessionRunning;
    final installing = controller.busy &&
        controller.installState != DistroInstallState.ready &&
        !snapshot.distroInstalled;

    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: running
                      ? scheme.primaryContainer
                      : scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.layers_rounded,
                  color: running
                      ? scheme.onPrimaryContainer
                      : scheme.onSurfaceVariant,
                  size: 24,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${profile.name} · ${profile.environmentName}',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: scheme.onSurface,
                          ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      running
                          ? 'Session running'
                          : (!snapshot.x11Installed
                              ? 'Install Termux:X11 to display apps'
                              : profile.tagline),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: running
                                ? scheme.primary
                                : (!snapshot.x11Installed
                                    ? scheme.error
                                    : scheme.onSurfaceVariant),
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (installing) ...[
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                minHeight: 6,
                value: controller.progress > 0 ? controller.progress : null,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              controller.statusMessage,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
            ),
          ],
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: controller.busy
                      ? null
                      : () {
                          HapticFeedback.mediumImpact();
                          if (snapshot.distroInstalled) {
                            controller.toggleSession();
                          } else {
                            controller.installArchGnome();
                          }
                        },
                  icon: Icon(
                    snapshot.distroInstalled
                        ? (running
                            ? Icons.stop_rounded
                            : Icons.play_arrow_rounded)
                        : Icons.download_rounded,
                  ),
                  label: Text(
                    snapshot.distroInstalled
                        ? (running ? 'Stop Session' : 'Start Session')
                        : 'Install Arch + GNOME',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              if (running)
                IconButton.filledTonal(
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    controller.openDisplay();
                  },
                  tooltip: 'Open Display',
                  style: IconButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  icon: const Icon(Icons.open_in_full_rounded),
                )
              else
                IconButton.filledTonal(
                  onPressed: onOpenConsole,
                  tooltip: 'View Logs',
                  style: IconButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  icon: const Icon(Icons.terminal_rounded),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
