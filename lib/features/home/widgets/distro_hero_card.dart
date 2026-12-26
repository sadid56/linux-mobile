import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../core/models/runtime_state.dart';
import '../../../core/state/linux_controller.dart';
import 'distro_logo.dart';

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
    final installing = controller.isInstalling;
    final resumable = snapshot.installResumable && !snapshot.distroInstalled;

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
              DistroLogo(
                distroId: profile.id,
                size: 48,
                highlighted: running,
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
                          : (resumable
                              ? (snapshot.rootfsExtracted
                                  ? 'Rootfs extracted — setup incomplete'
                                  : 'Install interrupted — resume to continue')
                              : (!snapshot.x11Installed
                                  ? 'Install Termux:X11 to display apps'
                                  : profile.tagline)),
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
          if (!snapshot.x11Installed) ...[
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: controller.x11Installing
                    ? null
                    : () {
                        HapticFeedback.lightImpact();
                        controller.installTermuxX11();
                      },
                icon: controller.x11Installing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.download_rounded, size: 18),
                label: Text(
                  controller.x11Installing
                      ? 'Installing Termux:X11...'
                      : 'Install Termux:X11',
                ),
              ),
            ),
            if (controller.x11Installing) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  minHeight: 6,
                  value: controller.x11Progress > 0
                      ? controller.x11Progress
                      : null,
                ),
              ),
              const SizedBox(height: 8),
              _StatusLine(text: controller.statusMessage),
            ],
          ],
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
            _StatusLine(text: controller.statusMessage),
          ],
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: controller.busy || installing
                      ? null
                      : () {
                          HapticFeedback.mediumImpact();
                          if (snapshot.distroInstalled) {
                            controller.toggleSession();
                          } else {
                            controller.installActiveDistro();
                          }
                        },
                  icon: installing
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(
                          snapshot.distroInstalled
                              ? (running
                                  ? Icons.stop_rounded
                                  : Icons.play_arrow_rounded)
                              : (resumable && snapshot.rootfsExtracted
                                  ? Icons.play_arrow_rounded
                                  : Icons.download_rounded),
                        ),
                  label: Text(
                    installing
                        ? switch (controller.installState) {
                            DistroInstallState.downloading => 'Downloading...',
                            DistroInstallState.extracting => 'Extracting...',
                            DistroInstallState.bootstrapping => 'Setting up...',
                            _ => 'Installing...',
                          }
                        : snapshot.distroInstalled
                            ? (running ? 'Stop Session' : 'Start Session')
                            : (resumable
                                ? (snapshot.rootfsExtracted
                                    ? 'Continue Setup'
                                    : 'Resume Install')
                                : 'Install ${profile.name} + GNOME'),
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

class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: double.infinity,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(
          text,
          maxLines: 1,
          softWrap: false,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
        ),
      ),
    );
  }
}
