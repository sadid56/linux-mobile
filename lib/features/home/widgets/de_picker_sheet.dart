import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../core/models/display_config.dart';
import '../../../core/models/distro_profile.dart';

Future<DesktopEnvironment?> showDesktopEnvironmentPicker(
  BuildContext context, {
  required DistroProfile distro,
  required DesktopEnvironment current,
}) {
  return showModalBottomSheet<DesktopEnvironment>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => _DePickerSheet(distro: distro, initial: current),
  );
}

class _DePickerSheet extends StatefulWidget {
  const _DePickerSheet({required this.distro, required this.initial});

  final DistroProfile distro;
  final DesktopEnvironment initial;

  @override
  State<_DePickerSheet> createState() => _DePickerSheetState();
}

class _DePickerSheetState extends State<_DePickerSheet> {
  late DesktopEnvironment _selected = widget.initial;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final options = <(DesktopEnvironment, String, String, String, Color, IconData)>[
      (
        DesktopEnvironment.xfce4,
        'XFCE4',
        'Full desktop with taskbar, app menu & settings.',
        'Best for mobile',
        const Color(0xFF2EC27E),
        Icons.desktop_windows_rounded,
      ),
      (
        DesktopEnvironment.openbox,
        'Minimal (Openbox)',
        'Fastest & lightest window manager with essential apps.',
        'Lightest',
        const Color(0xFF3584E4),
        Icons.apps_rounded,
      ),
      (
        DesktopEnvironment.kde,
        'KDE Plasma',
        'Rich modern desktop. Needs more RAM & storage.',
        'Heavy',
        const Color(0xFFE66100),
        Icons.auto_awesome_rounded,
      ),
      (
        DesktopEnvironment.gnome,
        'GNOME',
        'GNOME Shell session. Experimental on PRoot/X11.',
        'Beta',
        scheme.tertiary,
        Icons.dashboard_rounded,
      ),
    ];

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Choose Desktop Environment',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              'Pick how ${widget.distro.name} should look & feel. You can change this anytime.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 16),
            Container(
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(22),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var i = 0; i < options.length; i++) ...[
                    Builder(
                      builder: (context) {
                        final (de, title, desc, badge, badgeColor, icon) =
                            options[i];
                        final selected = de == _selected;
                        return InkWell(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => _selected = de);
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            color: selected
                                ? scheme.primaryContainer
                                    .withValues(alpha: 0.45)
                                : Colors.transparent,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: badgeColor.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(icon, size: 20, color: badgeColor),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleSmall
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: badgeColor.withValues(
                                                alpha: 0.14,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              badge,
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w700,
                                                color: badgeColor,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        desc,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: scheme.onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Icon(
                                  selected
                                      ? Icons.check_circle_rounded
                                      : Icons.radio_button_unchecked_rounded,
                                  color: selected
                                      ? scheme.primary
                                      : scheme.outlineVariant,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                    if (i < options.length - 1)
                      Divider(
                        height: 1,
                        indent: 66,
                        endIndent: 14,
                        color: scheme.outlineVariant.withValues(alpha: 0.25),
                      ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  shape: const StadiumBorder(),
                ),
                onPressed: () {
                  HapticFeedback.mediumImpact();
                  Navigator.pop(context, _selected);
                },
                child: Text(
                  'Use ${_selected.label}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
