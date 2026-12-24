import 'package:flutter/material.dart';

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
          home: NavigationShell(controller: controller),
        );
      },
    );
  }
}
