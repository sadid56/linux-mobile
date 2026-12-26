import 'package:material_ui/material_ui.dart';

import '../../core/models/display_config.dart';
import '../../core/models/distro_profile.dart';
import '../../core/models/linux_app.dart';
import '../../core/state/linux_controller.dart';
import 'widgets/distro_hero_card.dart';
import 'widgets/distro_logo.dart';
import 'widgets/gnome_app_grid.dart';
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
        title: const Text('Linux Mobile'),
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
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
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
          const SizedBox(height: 18),
          Text(
            'Desktop Environment',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<DesktopEnvironment>(
              segments: const [
                ButtonSegment(
                  value: DesktopEnvironment.xfce4,
                  label: Text('XFCE4'),
                  icon: Icon(Icons.desktop_windows_rounded, size: 18),
                ),
                ButtonSegment(
                  value: DesktopEnvironment.kde,
                  label: Text('KDE'),
                  icon: Icon(Icons.auto_awesome_rounded, size: 18),
                ),
                ButtonSegment(
                  value: DesktopEnvironment.openbox,
                  label: Text('Minimal'),
                  icon: Icon(Icons.apps_rounded, size: 18),
                ),
              ],
              selected: {controller.displayConfig.desktopEnvironment},
              onSelectionChanged: (selection) {
                controller.updateDisplayConfig(
                  controller.displayConfig.copyWith(
                    desktopEnvironment: selection.first,
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 22),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'GNOME Mobile Apps',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              Text(
                snapshot.distroInstalled ? '1-tap full-screen' : 'Install first',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          GnomeAppGrid(
            apps: LinuxApp.gnomeMobileApps,
            enabled: snapshot.distroInstalled && !controller.busy,
            onLaunch: controller.launchApp,
          ),
          const SizedBox(height: 24),
          Text(
            'Distributions',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 10),
          ...DistroProfile.catalog.map((distro) {
            final isActive = distro.id == controller.activeProfile.id;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: isActive
                      ? BorderSide(
                          color: DistroLogo.brandColorFor(distro.id)
                              .withValues(alpha: 0.45),
                          width: 1.2,
                        )
                      : BorderSide.none,
                ),
                child: ListTile(
                  onTap: controller.isInstalling || controller.busy
                      ? null
                      : () => controller.selectDistro(distro),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  leading: DistroLogo(
                    distroId: distro.id,
                    size: 42,
                    highlighted: isActive && snapshot.sessionRunning,
                  ),
                  title: Text(
                    '${distro.name} · ${distro.environmentName}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(distro.tagline),
                  trailing: isActive
                      ? Chip(
                          label: const Text('Active'),
                          visualDensity: VisualDensity.compact,
                          backgroundColor: scheme.primaryContainer,
                        )
                      : FilledButton.tonal(
                          onPressed: controller.isInstalling || controller.busy
                              ? null
                              : () => controller.selectAndInstallDistro(distro),
                          style: FilledButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 0,
                            ),
                          ),
                          child: const Text('Install'),
                        ),
                ),
              ),
            );
          }),
        ],
        ),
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
        borderRadius: BorderRadius.circular(18),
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
