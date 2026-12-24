import 'package:flutter/services.dart';

import '../models/display_config.dart';
import '../models/runtime_state.dart';
import '../models/system_stats.dart';

class LinuxBridge {
  static const _methodChannel = MethodChannel('dev.linuxmobile.app/engine');
  static const _logChannel = EventChannel('dev.linuxmobile.app/logs');

  Stream<Map<String, dynamic>> get events => _logChannel
      .receiveBroadcastStream()
      .map((event) => Map<String, dynamic>.from(event as Map));

  Future<RuntimeSnapshot> getRuntimeSnapshot(String distroId) async {
    final raw = await _methodChannel.invokeMethod<Map<dynamic, dynamic>>(
      'getRuntimeSnapshot',
      {'distroId': distroId},
    );
    return RuntimeSnapshot.fromMap(raw ?? const {});
  }

  Future<SystemStats> getSystemStats(String distroId) async {
    final raw = await _methodChannel.invokeMethod<Map<dynamic, dynamic>>(
      'getSystemStats',
      {'distroId': distroId},
    );
    return SystemStats.fromMap(raw ?? const {});
  }

  Future<void> installDistro({
    required String distroId,
    required String rootfsUrl,
    required String bootstrapAsset,
  }) async {
    await _methodChannel.invokeMethod<void>('installDistro', {
      'distroId': distroId,
      'rootfsUrl': rootfsUrl,
      'bootstrapAsset': bootstrapAsset,
    });
  }

  Future<void> startSession({
    required String distroId,
    required DisplayConfig config,
  }) async {
    await _methodChannel.invokeMethod<void>('startSession', {
      'distroId': distroId,
      'config': config.toMap(),
    });
  }

  Future<void> stopSession() async {
    await _methodChannel.invokeMethod<void>('stopSession');
  }

  Future<void> launchApp({
    required String distroId,
    required String appName,
    required String command,
    required DisplayConfig config,
  }) async {
    await _methodChannel.invokeMethod<void>('launchApp', {
      'distroId': distroId,
      'appName': appName,
      'command': command,
      'config': config.toMap(),
    });
  }

  Future<void> openX11Display() async {
    await _methodChannel.invokeMethod<void>('openX11Display');
  }

  Future<void> openX11Install() async {
    await _methodChannel.invokeMethod<void>('openX11Install');
  }

  Future<String?> installTermuxX11() async {
    return _methodChannel.invokeMethod<String>('installTermuxX11');
  }

  Future<void> openBatterySettings() async {
    await _methodChannel.invokeMethod<void>('openBatterySettings');
  }

  Future<void> uninstallApp() async {
    await _methodChannel.invokeMethod<void>('uninstallApp');
  }

  Future<void> applyPointerPrefs(DisplayConfig config) async {
    await _methodChannel.invokeMethod<void>('applyPointerPrefs', {
      'config': config.toMap(),
    });
  }

  Future<void> runShellCommand({
    required String distroId,
    required String command,
  }) async {
    await _methodChannel.invokeMethod<void>('runShellCommand', {
      'distroId': distroId,
      'command': command,
    });
  }

  Future<void> removeDistro(String distroId) async {
    await _methodChannel.invokeMethod<void>('removeDistro', {
      'distroId': distroId,
    });
  }
}
