import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../core/models/distro_profile.dart';
import 'distro_logo.dart';

Future<DistroProfile?> showDistroPicker(
  BuildContext context, {
  required DistroProfile current,
}) {
  return showModalBottomSheet<DistroProfile>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => _DistroPickerSheet(initial: current),
  );
}

class _DistroPickerSheet extends StatefulWidget {
  const _DistroPickerSheet({required this.initial});

  final DistroProfile initial;

  @override
  State<_DistroPickerSheet> createState() => _DistroPickerSheetState();
}

class _DistroPickerSheetState extends State<_DistroPickerSheet> {
  late DistroProfile _selected = widget.initial;

  static String _versionBadge(String id) {
    if (id.startsWith('debian')) return 'Trixie 13';
    if (id.startsWith('ubuntu')) return 'Noble 24.04';
    if (id.startsWith('fedora')) return 'Fedora 43';
    return 'Rolling';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Select Distribution',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              'Choose the Linux base for your workspace.',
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
                  for (var i = 0; i < DistroProfile.catalog.length; i++) ...[
                    Builder(
                      builder: (context) {
                        final distro = DistroProfile.catalog[i];
                        final selected = distro.id == _selected.id;
                        final brand = DistroLogo.brandColorFor(distro.id);

                        return InkWell(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => _selected = distro);
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            color: selected
                                ? brand.withValues(alpha: 0.12)
                                : Colors.transparent,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            child: Row(
                              children: [
                                DistroLogo(
                                  distroId: distro.id,
                                  size: 40,
                                  highlighted: selected,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Text(
                                            distro.name,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleSmall
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                          ),
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: scheme
                                                  .surfaceContainerHighest
                                                  .withValues(alpha: 0.8),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              _versionBadge(distro.id),
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelSmall
                                                  ?.copyWith(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w600,
                                                    color: scheme
                                                        .onSurfaceVariant,
                                                  ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        distro.tagline,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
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
                                  color:
                                      selected ? brand : scheme.outlineVariant,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                    if (i < DistroProfile.catalog.length - 1)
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
                  backgroundColor: DistroLogo.brandColorFor(_selected.id),
                  foregroundColor: Colors.white,
                  shape: const StadiumBorder(),
                ),
                onPressed: () {
                  HapticFeedback.mediumImpact();
                  Navigator.pop(context, _selected);
                },
                child: Text(
                  'Select ${_selected.name}',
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
