import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/distro_profile.dart';
import '../../core/models/system_stats.dart';
import '../../core/state/linux_controller.dart';

class ResourceScreen extends StatefulWidget {
  const ResourceScreen({
    super.key,
    required this.controller,
    this.active = false,
  });

  final LinuxController controller;
  final bool active;

  @override
  State<ResourceScreen> createState() => _ResourceScreenState();
}

class _ResourceScreenState extends State<ResourceScreen>
    with AutomaticKeepAliveClientMixin<ResourceScreen> {
  SystemStats? _stats;
  String? _error;
  Timer? _timer;
  bool _polling = false;
  DateTime? _updatedAt;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    if (widget.active) _startPolling();
  }

  @override
  void didUpdateWidget(covariant ResourceScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) {
      _startPolling();
    } else if (!widget.active && oldWidget.active) {
      _stopPolling();
    }
  }

  @override
  void dispose() {
    _stopPolling();
    super.dispose();
  }

  void _startPolling() {
    _timer?.cancel();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _refresh());
  }

  void _stopPolling() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _refresh() async {
    if (_polling) return;
    _polling = true;
    try {
      final stats = await widget.controller.fetchSystemStats();
      if (!mounted) return;
      setState(() {
        _stats = stats;
        _error = null;
        _updatedAt = DateTime.now();
      });
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message ?? 'Could not read system stats');
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Could not read system stats');
    } finally {
      _polling = false;
    }
  }

  Future<void> _confirmUninstallApp() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Uninstall Linux Mobile?'),
        content: const Text(
          'This opens Android\'s uninstall confirmation. Installed Linux files inside the app will be removed too.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await widget.controller.uninstallApp();
    }
  }

  Future<void> _confirmRemoveDistro(
    DistroProfile profile,
    bool sessionRunning,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Uninstall ${profile.name}?'),
        content: Text(
          sessionRunning
              ? 'This stops the running session and deletes the root filesystem and all files inside it.'
              : 'This deletes the root filesystem and all files inside it.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Uninstall'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await widget.controller.removeDistro(profile.id);
      await _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final scheme = Theme.of(context).colorScheme;
    final stats = _stats;

    return Scaffold(
      appBar: AppBar(
        title: const Text('System Resources'),
        actions: [
          IconButton(
            onPressed: _refresh,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 32),
          children: [
            if (_error != null) ...[
              _ErrorCard(message: _error!),
              const SizedBox(height: 12),
            ],
            if (stats == null)
              const Padding(
                padding: EdgeInsets.only(top: 80),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              _OverviewStrip(stats: stats),
              const SizedBox(height: 14),
              _DeviceCard(stats: stats),
              const SizedBox(height: 14),
              _AppCard(
                stats: stats,
                onUninstall: _confirmUninstallApp,
              ),
              const SizedBox(height: 14),
              _LinuxCard(stats: stats),
              const SizedBox(height: 14),
              _DistrosCard(
                stats: stats,
                removingDistroId: widget.controller.removingDistroId,
                onRemove: (profile) =>
                    _confirmRemoveDistro(profile, stats.linux.running),
              ),
              const SizedBox(height: 16),
              Center(
                child: Text(
                  _updatedAt == null
                      ? 'Auto-refreshing every 2s'
                      : 'Auto-refreshing every 2s · last update ${_formatTime(_updatedAt!)}',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _formatTime(DateTime time) {
    final h = time.hour.toString().padLeft(2, '0');
    final m = time.minute.toString().padLeft(2, '0');
    final s = time.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }
}

class _DeviceCard extends StatelessWidget {
  const _DeviceCard({required this.stats});

  final SystemStats stats;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final device = stats.device;
    final battery = device.batteryPercent >= 0
        ? '${device.batteryPercent}%${device.batteryCharging ? ' · charging' : ''}'
        : 'N/A';

    return _ResourceCard(
      icon: Icons.smartphone_rounded,
      title: 'Device',
      subtitle: '${device.cores} cores · load ${device.load1.toStringAsFixed(2)}',
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _Gauge(
                  label: 'CPU',
                  percent: device.cpuPercent,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _Gauge(
                  label: 'RAM',
                  percent: device.ramPercent,
                  color: const Color(0xFF2EC27E),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _MetricBar(
            label: 'Memory used',
            value:
                '${_formatMemoryMb(device.ramUsedMb)} of ${_formatMemoryMb(device.ramTotalMb)}',
            percent: device.ramPercent,
            color: const Color(0xFF2EC27E),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _Tag(
                icon: Icons.battery_charging_full_rounded,
                text: 'Battery $battery',
              ),
              _Tag(
                icon: Icons.storage_rounded,
                text:
                    '${device.storageFreeGb.toStringAsFixed(1)} GB free of ${device.storageTotalGb.toStringAsFixed(0)} GB',
              ),
              _Tag(
                icon: Icons.speed_rounded,
                text:
                    'Load ${device.load1.toStringAsFixed(2)} · ${device.load5.toStringAsFixed(2)} · ${device.load15.toStringAsFixed(2)}',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AppCard extends StatelessWidget {
  const _AppCard({required this.stats, required this.onUninstall});

  final SystemStats stats;
  final VoidCallback onUninstall;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final app = stats.app;
    final device = stats.device;
    final ramShare = device.ramTotalMb > 0
        ? ((app.ramMb / device.ramTotalMb) * 100).clamp(0.0, 100.0).toDouble()
        : 0.0;

    return _ResourceCard(
      icon: Icons.memory_rounded,
      title: 'Linux Mobile App',
      subtitle: 'Process ${app.pid} · ${app.threads} threads',
      child: Column(
        children: [
          Row(
            children: [
              _Gauge(
                label: 'CPU',
                percent: app.cpuPercent,
                color: scheme.tertiary,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  children: [
                    _MetricBar(
                      label: 'Memory used',
                      value: _formatMemoryMb(app.ramMb),
                      percent: ramShare,
                      color: scheme.tertiary,
                    ),
                    const SizedBox(height: 10),
                    _MetricBar(
                      label: 'Device memory share',
                      value: '${ramShare.toStringAsFixed(1)}%',
                      percent: ramShare,
                      color: scheme.tertiary,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              _Tag(
                icon: Icons.android_rounded,
                text: 'Installed size ${_formatSizeMb(app.apkSizeMb)}',
              ),
              OutlinedButton.icon(
                onPressed: onUninstall,
                style: OutlinedButton.styleFrom(
                  foregroundColor: scheme.error,
                  side: BorderSide(
                    color: scheme.error.withValues(alpha: 0.5),
                  ),
                ),
                icon: const Icon(Icons.delete_forever_rounded, size: 18),
                label: const Text('Uninstall app'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DistrosCard extends StatelessWidget {
  const _DistrosCard({
    required this.stats,
    required this.onRemove,
    required this.removingDistroId,
  });

  final SystemStats stats;
  final ValueChanged<DistroProfile> onRemove;
  final String? removingDistroId;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final installed = DistroProfile.catalog
        .where((profile) => stats.storage.distroSizesMb.containsKey(profile.id))
        .toList();
    final totalMb = installed.fold<double>(
      0,
      (sum, profile) => sum + (stats.storage.distroSizesMb[profile.id] ?? 0),
    );

    return _ResourceCard(
      icon: Icons.inventory_2_rounded,
      title: 'Installed Distros',
      subtitle: installed.isEmpty
          ? 'Nothing installed yet'
          : '${installed.length} installed · ${_formatSizeMb(totalMb)} total',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (installed.isEmpty)
            Text(
              'Install Debian from the Workspace tab to see it here.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            )
          else
            ...installed.map((profile) {
              final sizeMb = stats.storage.distroSizesMb[profile.id] ?? 0;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.computer_rounded,
                        color: scheme.onSurfaceVariant,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              profile.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .labelMedium
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _formatSizeMb(sizeMb),
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: removingDistroId != null
                            ? null
                            : () => onRemove(profile),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: scheme.error,
                          side: BorderSide(
                            color: scheme.error.withValues(alpha: 0.45),
                          ),
                          shape: const StadiumBorder(),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                        ),
                        icon: removingDistroId == profile.id
                            ? SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: scheme.error,
                                ),
                              )
                            : const Icon(Icons.delete_outline_rounded, size: 18),
                        label: Text(
                          removingDistroId == profile.id
                              ? 'Removing...'
                              : 'Uninstall',
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          if (stats.storage.downloadsMb > 0) ...[
            const SizedBox(height: 2),
            _Tag(
              icon: Icons.download_rounded,
              text: 'Download cache ${_formatSizeMb(stats.storage.downloadsMb)}',
            ),
          ],
        ],
      ),
    );
  }
}

String _formatSizeMb(double mb) {
  if (mb >= 1024) return '${(mb / 1024).toStringAsFixed(2)} GB';
  if (mb >= 10 || mb == 0) return '${mb.toStringAsFixed(0)} MB';
  return '${mb.toStringAsFixed(1)} MB';
}

String _formatMemoryMb(double mb) {
  if (mb >= 1024) return '${(mb / 1024).toStringAsFixed(1)} GB';
  return '${mb.toStringAsFixed(0)} MB';
}

class _LinuxCard extends StatelessWidget {
  const _LinuxCard({required this.stats});

  final SystemStats stats;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final linux = stats.linux;
    final device = stats.device;
    final ramShare = device.ramTotalMb > 0
        ? ((linux.ramMb / device.ramTotalMb) * 100).clamp(0.0, 100.0).toDouble()
        : 0.0;
    final pressure = _pressureFor(linux, ramShare);

    return _ResourceCard(
      icon: Icons.terminal_rounded,
      title: 'Linux Desktop',
      subtitle: linux.running
          ? (linux.activeApp == null
              ? 'Session running'
              : 'Running · ${linux.activeApp}')
          : (linux.installed ? 'Installed · stopped' : 'Not installed'),
      trailing: _PressureBadge(
        label: pressure.label,
        color: pressure.color,
        icon: pressure.icon,
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: pressure.color.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: pressure.color.withValues(alpha: 0.30),
              ),
            ),
            child: Row(
              children: [
                Icon(pressure.icon, color: pressure.color, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'System pressure',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        pressure.detail,
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _Gauge(
                  label: 'CPU share',
                  percent: linux.cpuPercent,
                  color: scheme.primary,
                  caption: '${linux.cpuPercent.toStringAsFixed(1)}% of device',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _Gauge(
                  label: 'Memory share',
                  percent: ramShare,
                  color: const Color(0xFF2EC27E),
                  caption: _formatMemoryMb(linux.ramMb),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _Tag(
                icon: linux.running
                    ? Icons.play_circle_rounded
                    : Icons.pause_circle_outline_rounded,
                text: linux.running ? 'Session active' : 'Session stopped',
              ),
              _Tag(
                icon: Icons.account_tree_rounded,
                text:
                    '${linux.processes} Linux process${linux.processes == 1 ? '' : 'es'}',
              ),
              _Tag(
                icon: Icons.inventory_2_rounded,
                text: linux.installed ? 'Rootfs ready' : 'Rootfs not installed',
              ),
            ],
          ),
        ],
      ),
    );
  }

  _PressureInfo _pressureFor(LinuxStats linux, double ramShare) {
    if (!linux.running) {
      return const _PressureInfo(
        label: 'Idle',
        detail: 'Linux session is not running',
        color: Color(0xFF8B949E),
        icon: Icons.pause_circle_outline_rounded,
      );
    }
    final peak = linux.cpuPercent > ramShare ? linux.cpuPercent : ramShare;
    if (peak >= 65) {
      return const _PressureInfo(
        label: 'High',
        detail: 'Linux desktop is using a lot of resources',
        color: Color(0xFFE01B24),
        icon: Icons.warning_amber_rounded,
      );
    }
    if (peak >= 30) {
      return const _PressureInfo(
        label: 'Moderate',
        detail: 'Linux desktop is under moderate load',
        color: Color(0xFFE5A50A),
        icon: Icons.error_outline_rounded,
      );
    }
    return const _PressureInfo(
      label: 'Low',
      detail: 'Linux desktop is running comfortably',
      color: Color(0xFF2EC27E),
      icon: Icons.check_circle_outline_rounded,
    );
  }
}

class _PressureInfo {
  const _PressureInfo({
    required this.label,
    required this.detail,
    required this.color,
    required this.icon,
  });

  final String label;
  final String detail;
  final Color color;
  final IconData icon;
}

class _OverviewStrip extends StatelessWidget {
  const _OverviewStrip({required this.stats});

  final SystemStats stats;

  @override
  Widget build(BuildContext context) {
    final device = stats.device;
    final ramPct = device.ramTotalMb > 0
        ? '${((device.ramUsedMb / device.ramTotalMb) * 100).round()}%'
        : '—';
    final storageFree = '${device.storageFreeGb.toStringAsFixed(1)} GB';
    final battery = device.batteryPercent >= 0
        ? '${device.batteryPercent}%${device.batteryCharging ? '⚡' : ''}'
        : 'N/A';

    return Row(
      children: [
        Expanded(
          child: _SummaryPill(
            icon: Icons.memory_rounded,
            label: 'RAM Used',
            value: ramPct,
            accent: const Color(0xFF3584E4),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _SummaryPill(
            icon: Icons.storage_rounded,
            label: 'Free Space',
            value: storageFree,
            accent: const Color(0xFF2EC27E),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _SummaryPill(
            icon: Icons.battery_std_rounded,
            label: 'Battery',
            value: battery,
            accent: const Color(0xFFE66100),
          ),
        ),
      ],
    );
  }
}

class _SummaryPill extends StatelessWidget {
  const _SummaryPill({
    required this.icon,
    required this.label,
    required this.value,
    required this.accent,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: accent),
          const SizedBox(height: 8),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 1),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
          ),
        ],
      ),
    );
  }
}

class _ResourceCard extends StatelessWidget {
  const _ResourceCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.child,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer.withValues(alpha: 0.7),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: scheme.onPrimaryContainer, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                      ),
                    ],
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 8),
                  trailing!,
                ],
              ],
            ),
            const SizedBox(height: 14),
            child,
          ],
        ),
      ),
    );
  }
}

class _Gauge extends StatelessWidget {
  const _Gauge({
    required this.label,
    required this.percent,
    required this.color,
    this.caption,
  });

  final String label;
  final double percent;
  final Color color;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final value = percent.clamp(0.0, 100.0).toDouble();
    return Column(
      children: [
        SizedBox(
          width: 72,
          height: 72,
          child: Stack(
            alignment: Alignment.center,
            children: [
              SizedBox.expand(
                child: CircularProgressIndicator(
                  value: value / 100,
                  strokeWidth: 7,
                  backgroundColor: scheme.surfaceContainerHighest,
                  color: color,
                ),
              ),
              Text(
                '${value.round()}%',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
        ),
        if (caption != null)
          Text(
            caption!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
          ),
      ],
    );
  }
}

class _MetricBar extends StatelessWidget {
  const _MetricBar({
    required this.label,
    required this.value,
    required this.percent,
    required this.color,
  });

  final String label;
  final String value;
  final double percent;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
            ),
            Text(
              value,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            minHeight: 7,
            value: (percent / 100).clamp(0.0, 1.0).toDouble(),
            backgroundColor: scheme.surfaceContainerHighest,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _PressureBadge extends StatelessWidget {
  const _PressureBadge({
    required this.label,
    required this.color,
    required this.icon,
  });

  final String label;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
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
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
          ),
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: scheme.onSurfaceVariant),
          const SizedBox(width: 5),
          Text(
            text,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
          ),
        ],
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, color: scheme.onErrorContainer),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onErrorContainer,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
