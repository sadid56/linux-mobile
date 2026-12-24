import 'package:material_ui/material_ui.dart';

class LinuxApp {
  const LinuxApp({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.command,
    required this.icon,
    required this.accent,
  });

  final String id;
  final String name;
  final String subtitle;
  final String command;
  final IconData icon;
  final Color accent;

  static const gnomeMobileApps = <LinuxApp>[
    LinuxApp(
      id: 'files',
      name: 'Files',
      subtitle: 'Nautilus',
      command: 'nautilus --new-window',
      icon: Icons.folder_rounded,
      accent: Color(0xFF3584E4),
    ),
    LinuxApp(
      id: 'console',
      name: 'Console',
      subtitle: 'GNOME Terminal',
      command: 'kgx',
      icon: Icons.terminal_rounded,
      accent: Color(0xFF2EC27E),
    ),
    LinuxApp(
      id: 'web',
      name: 'Web',
      subtitle: 'Epiphany',
      command: 'epiphany',
      icon: Icons.public_rounded,
      accent: Color(0xFF1C71D8),
    ),
    LinuxApp(
      id: 'editor',
      name: 'Text Editor',
      subtitle: 'Libadwaita',
      command: 'gnome-text-editor',
      icon: Icons.edit_note_rounded,
      accent: Color(0xFFE66100),
    ),
    LinuxApp(
      id: 'loupe',
      name: 'Images',
      subtitle: 'Loupe',
      command: 'loupe',
      icon: Icons.photo_library_rounded,
      accent: Color(0xFF9141AC),
    ),
    LinuxApp(
      id: 'calculator',
      name: 'Calculator',
      subtitle: 'GNOME Calc',
      command: 'gnome-calculator',
      icon: Icons.calculate_rounded,
      accent: Color(0xFF26A269),
    ),
  ];
}
