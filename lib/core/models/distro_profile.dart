class DistroProfile {
  const DistroProfile({
    required this.id,
    required this.name,
    required this.environmentName,
    required this.tagline,
    required this.rootfsUrl,
    required this.bootstrapAsset,
    required this.available,
  });

  final String id;
  final String name;
  final String environmentName;
  final String tagline;
  final String rootfsUrl;
  final String bootstrapAsset;
  final bool available;

  static const archGnome = DistroProfile(
    id: 'arch-gnome',
    name: 'Arch Linux',
    environmentName: 'GNOME Mobile',
    tagline: 'Rolling release with GTK4 & Libadwaita touch apps',
    rootfsUrl:
        'http://sg.mirror.archlinuxarm.org/os/ArchLinuxARM-aarch64-latest.tar.gz',
    bootstrapAsset: 'assets/scripts/bootstrap_arch_gnome.sh',
    available: true,
  );

  static const catalog = <DistroProfile>[
    archGnome,
    DistroProfile(
      id: 'debian-gnome',
      name: 'Debian',
      environmentName: 'GNOME Mobile',
      tagline: 'Stable base planned after Arch verification',
      rootfsUrl: '',
      bootstrapAsset: '',
      available: false,
    ),
    DistroProfile(
      id: 'ubuntu-gnome',
      name: 'Ubuntu',
      environmentName: 'GNOME Mobile',
      tagline: 'LTS support planned for next milestone',
      rootfsUrl: '',
      bootstrapAsset: '',
      available: false,
    ),
  ];
}
