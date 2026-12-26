import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../core/models/runtime_state.dart';
import '../../../core/state/linux_controller.dart';
import 'de_picker_sheet.dart';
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
    final brand = DistroLogo.brandColorFor(profile.id);

    final (statusLabel, statusColor) = running
        ? ('Running', const Color(0xFF2EC27E))
        : installing
            ? ('Installing', brand)
            : snapshot.distroInstalled
                ? ('Ready', scheme.primary)
                : resumable
                    ? ('Paused', scheme.tertiary)
                    : ('Not installed', scheme.onSurfaceVariant);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            brand.withValues(alpha: running ? 0.16 : 0.10),
            scheme.surfaceContainerLow,
          ],
        ),
        border: Border.all(
          color: running
              ? statusColor.withValues(alpha: 0.45)
              : brand.withValues(alpha: 0.25),
          width: running ? 1.4 : 1.0,
        ),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: DistroLogo(
                  key: ValueKey(profile.id),
                  distroId: profile.id,
                  size: 52,
                  highlighted: running,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            profile.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: scheme.onSurface,
                                ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _StatusPill(label: statusLabel, color: statusColor),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      running
                          ? 'Active desktop session on Termux:X11'
                          : resumable
                              ? (snapshot.rootfsExtracted
                                  ? 'Rootfs extracted — tap Continue Setup'
                                  : 'Install interrupted — tap Resume Install')
                              : (!snapshot.x11Installed
                                  ? 'Install Termux:X11 to launch desktop'
                                  : profile.tagline),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: (!snapshot.x11Installed && !running)
                                ? scheme.error
                                : scheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _MetaPill(
                icon: Icons.desktop_windows_rounded,
                label: '${controller.displayConfig.desktopEnvironment.label} ▾',
                accent: brand,
                onTap: installing || controller.busy
                    ? null
                    : () async {
                        HapticFeedback.selectionClick();
                        final picked = await showDesktopEnvironmentPicker(
                          context,
                          distro: profile,
                          current: controller.displayConfig.desktopEnvironment,
                        );
                        if (picked == null) return;
                        await controller.updateDisplayConfig(
                          controller.displayConfig.copyWith(
                            desktopEnvironment: picked,
                          ),
                        );
                      },
              ),
              _MetaPill(
                icon: Icons.aspect_ratio_rounded,
                label: '${controller.displayConfig.scalePercent}%',
                accent: scheme.onSurfaceVariant,
              ),
              _MetaPill(
                icon: snapshot.x11Installed
                    ? Icons.check_circle_rounded
                    : Icons.warning_amber_rounded,
                label: snapshot.x11Installed ? 'X11 Ready' : 'X11 Missing',
                accent: snapshot.x11Installed
                    ? const Color(0xFF2EC27E)
                    : scheme.error,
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
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  minHeight: 6,
                  value: controller.x11Progress > 0
                      ? controller.x11Progress
                      : null,
                ),
              ),
              const SizedBox(height: 6),
              _StatusLine(text: controller.statusMessage),
            ],
          ],
          if (installing) ...[
            const SizedBox(height: 16),
            _InstallStepper(
              stage: controller.installState,
              accent: brand,
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                minHeight: 6,
                color: brand,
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
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                    backgroundColor: running ? scheme.error : brand,
                    foregroundColor: Colors.white,
                    shape: const StadiumBorder(),
                  ),
                  onPressed: controller.busy || installing
                      ? null
                      : () async {
                          HapticFeedback.mediumImpact();
                          if (snapshot.distroInstalled) {
                            controller.toggleSession();
                          } else if (resumable) {
                            controller.installActiveDistro();
                          } else {
                            final picked = await showDesktopEnvironmentPicker(
                              context,
                              distro: profile,
                              current:
                                  controller.displayConfig.desktopEnvironment,
                            );
                            if (picked == null) return;
                            await controller.updateDisplayConfig(
                              controller.displayConfig.copyWith(
                                desktopEnvironment: picked,
                              ),
                            );
                            await controller.installActiveDistro();
                          }
                        },
                  icon: installing
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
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
                                : 'Install ${profile.name}'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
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
                ),
              if (running) const SizedBox(width: 8),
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

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({
    required this.icon,
    required this.label,
    required this.accent,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final Color accent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final content = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: accent),
          const SizedBox(width: 5),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                ),
          ),
        ],
      ),
    );
    if (onTap == null) return content;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: content,
    );
  }
}

class _InstallStepper extends StatelessWidget {
  const _InstallStepper({required this.stage, required this.accent});

  final DistroInstallState stage;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final activeIndex = switch (stage) {
      DistroInstallState.downloading => 0,
      DistroInstallState.extracting => 1,
      DistroInstallState.bootstrapping => 2,
      DistroInstallState.ready => 3,
      _ => 0,
    };
    const steps = ['Download', 'Extract', 'Setup'];

    return Row(
      children: [
        for (var i = 0; i < steps.length; i++) ...[
          Expanded(
            child: Row(
              children: [
                Icon(
                  i < activeIndex
                      ? Icons.check_circle_rounded
                      : i == activeIndex
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_unchecked_rounded,
                  size: 15,
                  color: i <= activeIndex ? accent : scheme.outlineVariant,
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    steps[i],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          fontWeight: i == activeIndex
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: i <= activeIndex
                              ? scheme.onSurface
                              : scheme.onSurfaceVariant,
                        ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
    );
  }
}
