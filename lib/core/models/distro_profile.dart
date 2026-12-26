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

  static const debianGnome = DistroProfile(
    id: 'debian-gnome',
    name: 'Debian',
    environmentName: 'GNOME Mobile',
    tagline: 'Fast, stable Trixie base with GTK4 & Libadwaita touch apps',
    rootfsUrl:
        'https://images.linuxcontainers.org/images/debian/trixie/arm64/default/',
    bootstrapAsset: 'bootstrap_debian_gnome.sh',
    available: true,
  );

  static const ubuntuGnome = DistroProfile(
    id: 'ubuntu-gnome',
    name: 'Ubuntu',
    environmentName: 'GNOME Mobile',
    tagline: 'Popular Noble 24.04 LTS base with wide app compatibility',
    rootfsUrl:
        'https://images.linuxcontainers.org/images/ubuntu/noble/arm64/default/',
    bootstrapAsset: 'bootstrap_ubuntu_gnome.sh',
    available: true,
  );

  static const fedoraGnome = DistroProfile(
    id: 'fedora-gnome',
    name: 'Fedora',
    environmentName: 'GNOME Mobile',
    tagline: 'Modern Fedora 43 base with fresh GNOME & Wayland stack',
    rootfsUrl:
        'https://images.linuxcontainers.org/images/fedora/43/arm64/default/',
    bootstrapAsset: 'bootstrap_fedora_gnome.sh',
    available: true,
  );

  static const archGnome = DistroProfile(
    id: 'arch-gnome',
    name: 'Arch Linux',
    environmentName: 'GNOME Mobile',
    tagline: 'Rolling release with latest packages & minimal base',
    rootfsUrl:
        'http://os.archlinuxarm.org/os/ArchLinuxARM-aarch64-latest.tar.gz',
    bootstrapAsset: 'bootstrap_arch_gnome.sh',
    available: true,
  );

  static const catalog = <DistroProfile>[
    debianGnome,
    ubuntuGnome,
    fedoraGnome,
    archGnome,
  ];

  static DistroProfile byId(String? id) {
    return catalog.firstWhere(
      (profile) => profile.id == id,
      orElse: () => debianGnome,
    );
  }
}
