enum TouchInputMode {
  directTouch('direct', 'Direct Touch'),
  trackpad('trackpad', 'Trackpad');

  const TouchInputMode(this.code, this.label);
  final String code;
  final String label;

  static TouchInputMode fromCode(String? value) {
    return TouchInputMode.values.firstWhere(
      (mode) => mode.code == value,
      orElse: () => TouchInputMode.directTouch,
    );
  }
}

enum GpuMode {
  auto('auto', 'Auto'),
  software('software', 'CPU (llvmpipe)'),
  turnip('turnip', 'Turnip + Zink'),
  virgl('virgl', 'VirGL');

  const GpuMode(this.code, this.label);
  final String code;
  final String label;

  static GpuMode fromCode(String? value) {
    return GpuMode.values.firstWhere(
      (mode) => mode.code == value,
      orElse: () => GpuMode.auto,
    );
  }
}

class DisplayConfig {
  const DisplayConfig({
    this.scalePercent = 200,
    this.touchMode = TouchInputMode.directTouch,
    this.gpuMode = GpuMode.auto,
    this.audioEnabled = true,
    this.borderlessApps = true,
    this.displayTarget = ':0',
  });

  final int scalePercent;
  final TouchInputMode touchMode;
  final GpuMode gpuMode;
  final bool audioEnabled;
  final bool borderlessApps;
  final String displayTarget;

  int get gdkScale => scalePercent >= 250 ? 3 : (scalePercent >= 175 ? 2 : 1);

  DisplayConfig copyWith({
    int? scalePercent,
    TouchInputMode? touchMode,
    GpuMode? gpuMode,
    bool? audioEnabled,
    bool? borderlessApps,
    String? displayTarget,
  }) {
    return DisplayConfig(
      scalePercent: scalePercent ?? this.scalePercent,
      touchMode: touchMode ?? this.touchMode,
      gpuMode: gpuMode ?? this.gpuMode,
      audioEnabled: audioEnabled ?? this.audioEnabled,
      borderlessApps: borderlessApps ?? this.borderlessApps,
      displayTarget: displayTarget ?? this.displayTarget,
    );
  }

  Map<String, dynamic> toMap() => {
        'scalePercent': scalePercent,
        'gdkScale': gdkScale,
        'touchMode': touchMode.code,
        'gpuMode': gpuMode.code,
        'audioEnabled': audioEnabled,
        'borderlessApps': borderlessApps,
        'displayTarget': displayTarget,
      };
}
