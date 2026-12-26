import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/display_config.dart';
import '../models/distro_profile.dart';
import '../models/linux_app.dart';
import '../models/runtime_state.dart';
import '../models/system_stats.dart';
import '../services/linux_bridge.dart';

class LinuxController extends ChangeNotifier {
  LinuxController(this._bridge);

  final LinuxBridge _bridge;
  StreamSubscription<Map<String, dynamic>>? _eventSub;

  DistroProfile activeProfile = DistroProfile.debianGnome;
  RuntimeSnapshot snapshot = const RuntimeSnapshot();
  DisplayConfig displayConfig = const DisplayConfig();
  DistroInstallState installState = DistroInstallState.notInstalled;
  ThemeMode themeMode = ThemeMode.system;

  double progress = 0;
  double x11Progress = 0;
  String statusMessage = 'Ready to set up Debian + GNOME Mobile';
  String? errorMessage;
  bool busy = false;
  bool x11Installing = false;
  String? removingDistroId;

  final List<String> _logs = <String>[];
  List<String> get logs => List.unmodifiable(_logs);
  int _logVersion = 0;
  int get logVersion => _logVersion;

  bool get isReady =>
      snapshot.distroInstalled && installState == DistroInstallState.ready;

  bool get isInstalling =>
      snapshot.installInProgress ||
      installState == DistroInstallState.downloading ||
      installState == DistroInstallState.extracting ||
      installState == DistroInstallState.bootstrapping;

  DistroInstallState _stateForStage(String? stage) {
    return switch (stage) {
      'downloading' => DistroInstallState.downloading,
      'extracting' => DistroInstallState.extracting,
      'bootstrapping' => DistroInstallState.bootstrapping,
      'ready' => DistroInstallState.ready,
      'error' => DistroInstallState.error,
      _ => DistroInstallState.downloading,
    };
  }

  Future<void> initialize() async {
    await _loadPrefs();
    _eventSub = _bridge.events.listen(_handleNativeEvent);
    await refreshStatus();
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    displayConfig = DisplayConfig(
      scalePercent: prefs.getInt('scalePercent') ?? 200,
      touchMode: TouchInputMode.fromCode(prefs.getString('touchMode')),
      gpuMode: GpuMode.fromCode(prefs.getString('gpuMode')),
      desktopEnvironment:
          DesktopEnvironment.fromCode(prefs.getString('desktopEnvironment')),
      audioEnabled: prefs.getBool('audioEnabled') ?? true,
      borderlessApps: prefs.getBool('borderlessApps') ?? true,
      displayTarget: prefs.getString('displayTarget') ?? ':0',
      mouseHelper: prefs.getBool('mouseHelper') ?? false,
      tapToMove: prefs.getBool('tapToMove') ?? true,
      invertScrolling: prefs.getBool('invertScrolling') ?? false,
      pointerCapture: prefs.getBool('pointerCapture') ?? false,
      scaleTouchpad: prefs.getBool('scaleTouchpad') ?? true,
    );
    final savedTheme = prefs.getString('themeMode');
    themeMode = switch (savedTheme) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    activeProfile = DistroProfile.byId(prefs.getString('activeDistroId'));
  }

  Future<void> selectDistro(DistroProfile profile) async {
    if (isInstalling || busy) return;
    if (activeProfile.id == profile.id) return;
    activeProfile = profile;
    progress = 0;
    errorMessage = null;
    installState = DistroInstallState.notInstalled;
    statusMessage = 'Ready to set up ${profile.name} + GNOME Mobile';
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('activeDistroId', profile.id);
    await refreshStatus();
  }

  Future<void> selectAndInstallDistro(DistroProfile profile) async {
    if (isInstalling || busy) return;
    await selectDistro(profile);
    if (!snapshot.distroInstalled) {
      await installActiveDistro();
    }
  }

  Future<void> updateDisplayConfig(DisplayConfig updated) async {
    final pointerChanged = updated.touchMode != displayConfig.touchMode ||
        updated.mouseHelper != displayConfig.mouseHelper ||
        updated.tapToMove != displayConfig.tapToMove ||
        updated.invertScrolling != displayConfig.invertScrolling ||
        updated.pointerCapture != displayConfig.pointerCapture ||
        updated.scaleTouchpad != displayConfig.scaleTouchpad;
    displayConfig = updated;
    notifyListeners();
    if (pointerChanged) {
      await _bridge.applyPointerPrefs(updated);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('scalePercent', updated.scalePercent);
    await prefs.setString('touchMode', updated.touchMode.code);
    await prefs.setString('gpuMode', updated.gpuMode.code);
    await prefs.setString(
      'desktopEnvironment',
      updated.desktopEnvironment.code,
    );
    await prefs.setBool('audioEnabled', updated.audioEnabled);
    await prefs.setBool('borderlessApps', updated.borderlessApps);
    await prefs.setString('displayTarget', updated.displayTarget);
    await prefs.setBool('mouseHelper', updated.mouseHelper);
    await prefs.setBool('tapToMove', updated.tapToMove);
    await prefs.setBool('invertScrolling', updated.invertScrolling);
    await prefs.setBool('pointerCapture', updated.pointerCapture);
    await prefs.setBool('scaleTouchpad', updated.scaleTouchpad);
  }

  Future<void> updateThemeMode(ThemeMode mode) async {
    themeMode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('themeMode', mode.name);
  }

  Future<void> refreshStatus() async {
    try {
      snapshot = await _bridge.getRuntimeSnapshot(activeProfile.id);
      if (snapshot.x11Installed) {
        x11Installing = false;
      }
      if (snapshot.distroInstalled) {
        installState = DistroInstallState.ready;
        statusMessage = snapshot.sessionRunning
            ? '${activeProfile.name} + GNOME Mobile running'
            : '${activeProfile.name} + GNOME Mobile installed';
      } else if (snapshot.installInProgress) {
        installState = _stateForStage(snapshot.installStage);
        progress = snapshot.installProgress;
        statusMessage = snapshot.installMessage ??
            'Installing ${activeProfile.name} + GNOME Mobile...';
      } else if (snapshot.installResumable) {
        if (installState == DistroInstallState.ready) {
          installState = DistroInstallState.notInstalled;
        }
        if (installState != DistroInstallState.error) {
          statusMessage = snapshot.rootfsExtracted
              ? 'Rootfs extracted — tap Continue Setup'
              : 'Install interrupted — tap Resume Install';
        }
      } else if (installState == DistroInstallState.ready ||
          installState == DistroInstallState.downloading ||
          installState == DistroInstallState.extracting ||
          installState == DistroInstallState.bootstrapping) {
        installState = DistroInstallState.notInstalled;
        statusMessage = 'Ready to set up ${activeProfile.name} + GNOME Mobile';
      }
      errorMessage = null;
    } on PlatformException catch (e) {
      errorMessage = e.message ?? 'Failed to inspect Android runtime';
    } on MissingPluginException {
      errorMessage = 'Native Android bridge unavailable on this platform';
    }
    notifyListeners();
  }

  Future<SystemStats> fetchSystemStats() {
    return _bridge.getSystemStats(activeProfile.id);
  }

  Future<void> installActiveDistro() async {
    if (busy || isInstalling) return;
    if (snapshot.distroInstalled || installState == DistroInstallState.ready) {
      await refreshStatus();
      return;
    }
    busy = true;
    errorMessage = null;
    progress = 0;
    installState = DistroInstallState.downloading;
    statusMessage = 'Preparing ${activeProfile.name} installation...';
    notifyListeners();

    try {
      await _bridge.installDistro(
        distroId: activeProfile.id,
        rootfsUrl: activeProfile.rootfsUrl,
        bootstrapAsset: activeProfile.bootstrapAsset,
      );
      await refreshStatus();
    } on PlatformException catch (e) {
      installState = DistroInstallState.error;
      errorMessage = e.message ?? 'Installation failed';
      _appendLog('[error] ${errorMessage!}');
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> toggleSession() async {
    if (busy) return;
    busy = true;
    errorMessage = null;
    notifyListeners();

    try {
      if (snapshot.sessionRunning) {
        await _bridge.stopSession();
      } else {
        await _bridge.startSession(
          distroId: activeProfile.id,
          config: displayConfig,
        );
        if (snapshot.x11Installed) {
          await _bridge.openX11Display();
        }
      }
      await refreshStatus();
    } on PlatformException catch (e) {
      errorMessage = e.message ?? 'Session action failed';
      _appendLog('[error] ${errorMessage!}');
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> launchApp(LinuxApp app) async {
    if (busy) return;
    errorMessage = null;
    try {
      await _bridge.launchApp(
        distroId: activeProfile.id,
        appName: app.name,
        command: app.command,
        config: displayConfig,
      );
      await refreshStatus();
    } on PlatformException catch (e) {
      errorMessage = e.message ?? 'Could not launch ${app.name}';
      _appendLog('[error] ${errorMessage!}');
      notifyListeners();
    }
  }

  Future<void> openDisplay() async {
    try {
      await _bridge.openX11Display();
    } on PlatformException catch (e) {
      errorMessage = e.message ?? 'Could not open display surface';
      notifyListeners();
    }
  }

  Future<void> openX11Install() async {
    try {
      await _bridge.openX11Install();
    } on PlatformException catch (e) {
      errorMessage = e.message ?? 'Could not open Termux:X11 download page';
      notifyListeners();
    }
  }

  Future<void> openBatterySettings() async {
    try {
      await _bridge.openBatterySettings();
    } on PlatformException catch (e) {
      errorMessage = e.message ?? 'Could not open battery settings';
      notifyListeners();
    }
  }

  Future<void> uninstallApp() async {
    try {
      await _bridge.uninstallApp();
    } on PlatformException catch (e) {
      errorMessage = e.message ?? 'Could not open app uninstaller';
      notifyListeners();
    }
  }

  Future<void> removeDistro(String distroId) async {
    if (busy) return;
    busy = true;
    removingDistroId = distroId;
    statusMessage = 'Removing ${DistroProfile.byId(distroId).name}...';
    _appendLog('Removing ${DistroProfile.byId(distroId).name} rootfs...');
    notifyListeners();
    try {
      await _bridge.removeDistro(distroId);
      if (distroId == activeProfile.id) {
        installState = DistroInstallState.notInstalled;
        progress = 0;
        statusMessage = '${activeProfile.name} removed';
      }
      _appendLog('Removed ${DistroProfile.byId(distroId).name} rootfs');
      await refreshStatus();
    } on PlatformException catch (e) {
      errorMessage = e.message ?? 'Failed to remove distro';
      _appendLog('[error] ${errorMessage!}');
    } finally {
      busy = false;
      removingDistroId = null;
      notifyListeners();
    }
  }

  Future<void> installTermuxX11() async {
    if (x11Installing) return;
    errorMessage = null;
    x11Installing = true;
    x11Progress = 0;
    statusMessage = 'Fetching latest Termux:X11 release...';
    notifyListeners();
    try {
      final outcome = await _bridge.installTermuxX11();
      if (outcome == 'already') {
        x11Installing = false;
        statusMessage = 'Termux:X11 is already installed';
        await refreshStatus();
      } else if (outcome == 'permission') {
        x11Installing = false;
        statusMessage =
            'Allow "Install unknown apps" for Linux Mobile, then tap again';
      } else {
        statusMessage = 'Downloading Termux:X11...';
      }
    } on PlatformException catch (e) {
      x11Installing = false;
      errorMessage = e.message ?? 'Could not install Termux:X11';
      _appendLog('[error] ${errorMessage!}');
    }
    notifyListeners();
  }

  Future<void> runCommand(String command) async {
    final trimmed = command.trim();
    if (trimmed.isEmpty) return;
    _appendLog('\$ $trimmed');
    try {
      await _bridge.runShellCommand(
        distroId: activeProfile.id,
        command: trimmed,
      );
    } on PlatformException catch (e) {
      _appendLog('[error] ${e.message ?? 'Command failed'}');
    }
  }

  Future<void> removeActiveDistro() async {
    await removeDistro(activeProfile.id);
  }

  void clearLogs() {
    _logs.clear();
    _logVersion++;
    notifyListeners();
  }

  void _handleNativeEvent(Map<String, dynamic> event) {
    final type = event['type'] as String?;
    switch (type) {
      case 'log':
        final line = event['message'] as String?;
        if (line != null && line.isNotEmpty) {
          _appendLog(line);
        }
      case 'progress':
        final stage = event['stage'] as String?;
        final value = (event['value'] as num?)?.toDouble() ?? progress;
        final message = event['message'] as String?;
        if (stage == 'x11') {
          x11Progress = value.clamp(0.0, 1.0);
          if (message != null) statusMessage = message;
          if (value >= 1.0 || (message?.contains('failed') ?? false)) {
            x11Installing = false;
          }
          notifyListeners();
          return;
        }
        progress = value.clamp(0.0, 1.0);
        statusMessage = message ?? statusMessage;
        installState = switch (stage) {
          'downloading' => DistroInstallState.downloading,
          'extracting' => DistroInstallState.extracting,
          'bootstrapping' => DistroInstallState.bootstrapping,
          'ready' => DistroInstallState.ready,
          'error' => DistroInstallState.error,
          _ => installState,
        };
        notifyListeners();
      case 'state':
        refreshStatus();
    }
  }

  void _appendLog(String line) {
    _logs.add(line);
    if (_logs.length > 600) {
      _logs.removeRange(0, _logs.length - 600);
    }
    _logVersion++;
    notifyListeners();
  }

  @override
  void dispose() {
    _eventSub?.cancel();
    super.dispose();
  }
}
