import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/models/distro_profile.dart';
import '../../core/state/linux_controller.dart';
import 'widgets/distro_hero_card.dart';
import 'widgets/distro_logo.dart';
import 'widgets/quick_controls_bar.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.controller,
    required this.onOpenConsole,
  });

  final LinuxController controller;
  final VoidCallback onOpenConsole;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final snapshot = controller.snapshot;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Linux Mobile',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            onPressed: controller.refreshStatus,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh status',
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: controller.refreshStatus,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 32),
          children: [
            if (!snapshot.binariesReady) ...[
              _BannerCard(
                icon: Icons.build_circle_outlined,
                color: scheme.tertiaryContainer,
                foreground: scheme.onTertiaryContainer,
                title: 'Native ARM64 binaries required',
                body: snapshot.missingBinaries.isEmpty
                    ? 'Run scripts/fetch_binaries.sh before building the APK.'
                    : 'Missing: ${snapshot.missingBinaries.join(', ')}',
              ),
              const SizedBox(height: 12),
            ],
            if (controller.errorMessage != null) ...[
              _BannerCard(
                icon: Icons.error_outline_rounded,
                color: scheme.errorContainer,
                foreground: scheme.onErrorContainer,
                title: 'Action needed',
                body: controller.errorMessage!,
              ),
              const SizedBox(height: 12),
            ],
            DistroHeroCard(
              controller: controller,
              onOpenConsole: onOpenConsole,
            ),
            const SizedBox(height: 16),
            QuickControlsBar(controller: controller),
            if (snapshot.distroInstalled) ...[
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: controller.busy
                          ? null
                          : () {
                              HapticFeedback.lightImpact();
                              final cmd = controller.activeProfile.id
                                      .startsWith('fedora')
                                  ? 'sudo dnf upgrade -y'
                                  : controller.activeProfile.id
                                          .startsWith('arch')
                                      ? 'sudo pacman -Syu --noconfirm'
                                      : 'sudo apt-get update && sudo apt-get upgrade -y';
                              controller.runCommand(cmd);
                              onOpenConsole();
                            },
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(46),
                        shape: const StadiumBorder(),
                      ),
                      icon: const Icon(Icons.system_update_alt_rounded, size: 18),
                      label: const Text('Update Apps'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: onOpenConsole,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(46),
                        shape: const StadiumBorder(),
                      ),
                      icon: const Icon(Icons.terminal_rounded, size: 18),
                      label: const Text('Open Console'),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 18),
            _TipStrip(
              icon: snapshot.sessionRunning
                  ? Icons.screen_rotation_rounded
                  : Icons.tips_and_updates_rounded,
              text: snapshot.sessionRunning
                  ? 'Tip: Rotate to landscape for full desktop view & use Direct Touch or Trackpad above.'
                  : 'Tip: Pick a distro card below or tap the DE pill above. XFCE4 + 100% scale is fastest.',
            ),
            const SizedBox(height: 22),
            Text(
              'Distributions',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 10),
            for (var row = 0; row < DistroProfile.catalog.length; row += 2) ...[
              if (row > 0) const SizedBox(height: 10),
              Row(
                children: [
                  for (var col = 0; col < 2; col++) ...[
                    if (col > 0) const SizedBox(width: 10),
                    Expanded(
                      child: Builder(
                        builder: (context) {
                          final index = row + col;
                          if (index >= DistroProfile.catalog.length) {
                            return const SizedBox.shrink();
                          }
                          final distro = DistroProfile.catalog[index];
                          final isActive =
                              distro.id == controller.activeProfile.id;
                          final brand = DistroLogo.brandColorFor(distro.id);
                          final version = distro.id.startsWith('debian')
                              ? 'Trixie 13'
                              : distro.id.startsWith('ubuntu')
                                  ? 'Noble 24.04'
                                  : distro.id.startsWith('fedora')
                                      ? 'Fedora 43'
                                      : 'Rolling';

                          return AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            curve: Curves.easeOutCubic,
                            decoration: BoxDecoration(
                              color: isActive
                                  ? brand.withValues(alpha: 0.12)
                                  : scheme.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(20),
                              onTap: controller.isInstalling || controller.busy
                                  ? null
                                  : () {
                                      HapticFeedback.selectionClick();
                                      controller.selectDistro(distro);
                                    },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 12,
                                ),
                                child: Row(
                                  children: [
                                    DistroLogo(
                                      distroId: distro.id,
                                      size: 38,
                                      highlighted: isActive,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            distro.id.startsWith('arch')
                                                ? 'Arch'
                                                : distro.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelLarge
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w700,
                                                  color: isActive
                                                      ? brand
                                                      : scheme.onSurface,
                                                ),
                                          ),
                                          const SizedBox(height: 1),
                                          Text(
                                            version,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelSmall
                                                ?.copyWith(
                                                  color: scheme
                                                      .onSurfaceVariant,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (isActive)
                                      Icon(
                                        Icons.check_circle_rounded,
                                        size: 18,
                                        color: brand,
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ],
            const SizedBox(height: 22),
            Text(
              'Environment',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 10),
            Container(
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(20),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  _EnvRow(
                    icon: Icons.memory_rounded,
                    title: 'ARM64 Runtime',
                    subtitle: snapshot.binariesReady
                        ? 'PRoot & BusyBox ready (${snapshot.archAbi})'
                        : 'Missing native binaries',
                    ok: snapshot.binariesReady,
                  ),
                  Divider(
                    height: 1,
                    indent: 52,
                    endIndent: 14,
                    color: scheme.outlineVariant.withValues(alpha: 0.25),
                  ),
                  _EnvRow(
                    icon: Icons.monitor_rounded,
                    title: 'Termux:X11 Display',
                    subtitle: snapshot.x11Installed
                        ? 'Installed & auto-connects on :0'
                        : 'Tap Hero card to install',
                    ok: snapshot.x11Installed,
                    onTap: snapshot.x11Installed
                        ? controller.openDisplay
                        : controller.installTermuxX11,
                  ),
                  Divider(
                    height: 1,
                    indent: 52,
                    endIndent: 14,
                    color: scheme.outlineVariant.withValues(alpha: 0.25),
                  ),
                  _EnvRow(
                    icon: Icons.battery_saver_rounded,
                    title: 'Background Access',
                    subtitle: 'Set battery to Unrestricted for smooth installs',
                    ok: null,
                    onTap: controller.openBatterySettings,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EnvRow extends StatelessWidget {
  const _EnvRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.ok,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool? ok;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = ok == true
        ? const Color(0xFF2EC27E)
        : ok == false
            ? scheme.error
            : scheme.onSurfaceVariant;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(icon, size: 20, color: scheme.onSurfaceVariant),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              ok == true
                  ? Icons.check_circle_rounded
                  : ok == false
                      ? Icons.error_rounded
                      : Icons.chevron_right_rounded,
              size: 18,
              color: color,
            ),
          ],
        ),
      ),
    );
  }
}

class _TipStrip extends StatelessWidget {
  const _TipStrip({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: scheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BannerCard extends StatelessWidget {
  const _BannerCard({
    required this.icon,
    required this.color,
    required this.foreground,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final Color color;
  final Color foreground;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: foreground, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: foreground,
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 2),
                Text(
                  body,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: foreground,
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
