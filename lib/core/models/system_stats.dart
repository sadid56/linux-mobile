Map<dynamic, dynamic> _asMap(dynamic value) {
  if (value is Map) return value;
  return const <dynamic, dynamic>{};
}

double _asDouble(dynamic value) => value is num ? value.toDouble() : 0;

int _asInt(dynamic value) => value is num ? value.toInt() : 0;

bool _asBool(dynamic value) => value == true;

class DeviceStats {
  const DeviceStats({
    this.cpuPercent = 0,
    this.ramUsedMb = 0,
    this.ramTotalMb = 0,
    this.ramPercent = 0,
    this.load1 = 0,
    this.load5 = 0,
    this.load15 = 0,
    this.cores = 1,
    this.batteryPercent = -1,
    this.batteryCharging = false,
    this.storageFreeGb = 0,
    this.storageTotalGb = 0,
  });

  final double cpuPercent;
  final double ramUsedMb;
  final double ramTotalMb;
  final double ramPercent;
  final double load1;
  final double load5;
  final double load15;
  final int cores;
  final int batteryPercent;
  final bool batteryCharging;
  final double storageFreeGb;
  final double storageTotalGb;

  factory DeviceStats.fromMap(Map<dynamic, dynamic> map) {
    return DeviceStats(
      cpuPercent: _asDouble(map['cpuPercent']),
      ramUsedMb: _asDouble(map['ramUsedMb']),
      ramTotalMb: _asDouble(map['ramTotalMb']),
      ramPercent: _asDouble(map['ramPercent']),
      load1: _asDouble(map['load1']),
      load5: _asDouble(map['load5']),
      load15: _asDouble(map['load15']),
      cores: _asInt(map['cores']).clamp(1, 64).toInt(),
      batteryPercent: _asInt(map['batteryPercent']),
      batteryCharging: _asBool(map['batteryCharging']),
      storageFreeGb: _asDouble(map['storageFreeGb']),
      storageTotalGb: _asDouble(map['storageTotalGb']),
    );
  }
}

class AppStats {
  const AppStats({
    this.cpuPercent = 0,
    this.ramMb = 0,
    this.threads = 0,
    this.pid = 0,
    this.apkSizeMb = 0,
  });

  final double cpuPercent;
  final double ramMb;
  final int threads;
  final int pid;
  final double apkSizeMb;

  factory AppStats.fromMap(Map<dynamic, dynamic> map) {
    return AppStats(
      cpuPercent: _asDouble(map['cpuPercent']),
      ramMb: _asDouble(map['ramMb']),
      threads: _asInt(map['threads']),
      pid: _asInt(map['pid']),
      apkSizeMb: _asDouble(map['apkSizeMb']),
    );
  }
}

class LinuxStats {
  const LinuxStats({
    this.running = false,
    this.installed = false,
    this.activeApp,
    this.processes = 0,
    this.cpuPercent = 0,
    this.ramMb = 0,
  });

  final bool running;
  final bool installed;
  final String? activeApp;
  final int processes;
  final double cpuPercent;
  final double ramMb;

  factory LinuxStats.fromMap(Map<dynamic, dynamic> map) {
    return LinuxStats(
      running: _asBool(map['running']),
      installed: _asBool(map['installed']),
      activeApp: map['activeApp'] as String?,
      processes: _asInt(map['processes']),
      cpuPercent: _asDouble(map['cpuPercent']),
      ramMb: _asDouble(map['ramMb']),
    );
  }
}

class StorageStats {
  const StorageStats({
    this.distroSizesMb = const <String, double>{},
    this.downloadsMb = 0,
  });

  final Map<String, double> distroSizesMb;
  final double downloadsMb;

  factory StorageStats.fromMap(Map<dynamic, dynamic> map) {
    final distrosRaw = _asMap(map['distros']);
    final sizes = <String, double>{};
    distrosRaw.forEach((key, value) {
      if (key != null && value is num) {
        sizes[key.toString()] = value.toDouble();
      }
    });
    return StorageStats(
      distroSizesMb: sizes,
      downloadsMb: _asDouble(map['downloadsMb']),
    );
  }
}

class SystemStats {
  const SystemStats({
    this.device = const DeviceStats(),
    this.app = const AppStats(),
    this.linux = const LinuxStats(),
    this.storage = const StorageStats(),
  });

  final DeviceStats device;
  final AppStats app;
  final LinuxStats linux;
  final StorageStats storage;

  factory SystemStats.fromMap(Map<dynamic, dynamic> map) {
    return SystemStats(
      device: DeviceStats.fromMap(_asMap(map['device'])),
      app: AppStats.fromMap(_asMap(map['app'])),
      linux: LinuxStats.fromMap(_asMap(map['linux'])),
      storage: StorageStats.fromMap(_asMap(map['storage'])),
    );
  }
}
