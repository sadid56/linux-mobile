import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/state/linux_controller.dart';
import '../features/shell/navigation_shell.dart';
import 'theme.dart';

class LinuxMobileApp extends StatelessWidget {
  const LinuxMobileApp({super.key, required this.controller});

  final LinuxController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        return MaterialApp(
          title: 'Linux Mobile',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: controller.themeMode,
          builder: (context, child) {
            final scheme = Theme.of(context).colorScheme;
            final isDark = scheme.brightness == Brightness.dark;
            final overlay = SystemUiOverlayStyle(
              statusBarColor: scheme.surface,
              statusBarIconBrightness:
                  isDark ? Brightness.light : Brightness.dark,
              statusBarBrightness:
                  isDark ? Brightness.dark : Brightness.light,
              systemNavigationBarColor: scheme.surfaceContainerLow,
              systemNavigationBarIconBrightness:
                  isDark ? Brightness.light : Brightness.dark,
              systemNavigationBarContrastEnforced: false,
            );
            SystemChrome.setSystemUIOverlayStyle(overlay);
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: overlay,
              child: child ?? const SizedBox.shrink(),
            );
          },
          home: NavigationShell(controller: controller),
        );
      },
    );
  }
}
