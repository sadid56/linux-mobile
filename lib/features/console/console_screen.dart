import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/state/linux_controller.dart';
import '../home/widgets/distro_logo.dart';

class ConsoleScreen extends StatefulWidget {
  const ConsoleScreen({
    super.key,
    required this.controller,
    this.active = false,
  });

  final LinuxController controller;
  final bool active;

  @override
  State<ConsoleScreen> createState() => _ConsoleScreenState();
}

class _ConsoleScreenState extends State<ConsoleScreen>
    with AutomaticKeepAliveClientMixin<ConsoleScreen> {
  final _inputController = TextEditingController();
  final _scrollController = ScrollController();
  late int _lastLogVersion;

  List<(String, String)> get _quickCommands {
    final id = widget.controller.activeProfile.id;
    final pkgCmd = id.startsWith('fedora')
        ? ('dnf', 'dnf list --installed | head -n 20')
        : id.startsWith('arch')
            ? ('pacman', 'pacman -Q | head -n 20')
            : ('apt', 'dpkg -l | tail -n 20');
    return <(String, String)>[
      ('uname', 'uname -a'),
      pkgCmd,
      ('storage', 'df -h'),
      ('mem', 'free -h'),
      ('clear', ''),
    ];
  }

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _lastLogVersion = widget.controller.logVersion;
    widget.controller.addListener(_onControllerChanged);
    if (widget.active) _scrollToBottom();
  }

  @override
  void didUpdateWidget(covariant ConsoleScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
      _lastLogVersion = widget.controller.logVersion;
    }
    if (widget.active && !oldWidget.active) {
      _scrollToBottom();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    final version = widget.controller.logVersion;
    if (version == _lastLogVersion) return;
    _lastLogVersion = version;
    if (!mounted) return;
    setState(() {});
    if (widget.active) _scrollToBottom();
  }

  void _submit() {
    final text = _inputController.text.trim();
    if (text.isEmpty) return;
    HapticFeedback.lightImpact();
    _inputController.clear();
    widget.controller.runCommand(text);
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
    });
  }

  Color _lineColor(String line) {
    final lower = line.toLowerCase();
    if (line.startsWith(r'$ ')) return const Color(0xFF79C0FF);
    if (lower.contains('[error]') ||
        lower.contains('failed') ||
        lower.contains('aborted') ||
        lower.contains('cannot link')) {
      return const Color(0xFFF28B82);
    }
    if (lower.contains('warning')) return const Color(0xFFFDD663);
    if (lower.contains('complete') ||
        lower.contains('socket ready') ||
        lower.contains('already installed') ||
        lower.contains('started ')) {
      return const Color(0xFF81C995);
    }
    if (line.startsWith('[x11]') ||
        line.startsWith('[session]') ||
        line.startsWith('[de]') ||
        line.startsWith('[bootstrap]')) {
      return const Color(0xFFB39DDB);
    }
    return const Color(0xFFD8DEE9);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final scheme = Theme.of(context).colorScheme;
    final logs = widget.controller.logs;
    final profile = widget.controller.activeProfile;
    final brand = DistroLogo.brandColorFor(profile.id);
    final running = widget.controller.snapshot.sessionRunning;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Console',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            onPressed: logs.isEmpty
                ? null
                : () {
                    HapticFeedback.lightImpact();
                    Clipboard.setData(ClipboardData(text: logs.join('\n')));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Logs copied')),
                    );
                  },
            icon: const Icon(Icons.copy_rounded),
            tooltip: 'Copy logs',
          ),
          IconButton(
            onPressed: logs.isEmpty
                ? null
                : () {
                    HapticFeedback.lightImpact();
                    widget.controller.clearLogs();
                  },
            icon: const Icon(Icons.delete_sweep_rounded),
            tooltip: 'Clear',
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              decoration: BoxDecoration(
                color: const Color(0xFF0D1117),
                borderRadius: BorderRadius.circular(24),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    color: const Color(0xFF161B22),
                    child: Row(
                      children: [
                        for (final c in const [
                          Color(0xFFFF5F56),
                          Color(0xFFFFBD2E),
                          Color(0xFF27C93F),
                        ]) ...[
                          Container(
                            width: 9,
                            height: 9,
                            decoration: BoxDecoration(
                              color: c,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'mobile@${profile.name.toLowerCase().replaceAll(' ', '')}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFF8B949E),
                              fontFamily: 'monospace',
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: running
                                ? const Color(0xFF2EC27E)
                                : const Color(0xFF484F58),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '${logs.length} lines',
                          style: const TextStyle(
                            color: Color(0xFF8B949E),
                            fontFamily: 'monospace',
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: logs.isEmpty
                          ? const Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.terminal_rounded,
                                    size: 32,
                                    color: Color(0xFF484F58),
                                  ),
                                  SizedBox(height: 8),
                                  Text(
                                    'Ready for commands & session logs',
                                    style: TextStyle(
                                      color: Color(0xFF8B949E),
                                      fontFamily: 'monospace',
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : ListView.builder(
                              controller: _scrollController,
                              itemCount: logs.length,
                              itemBuilder: (_, index) {
                                final line = logs[index];
                                return SelectableText(
                                  line,
                                  style: TextStyle(
                                    color: _lineColor(line),
                                    fontFamily: 'monospace',
                                    fontSize: 12.5,
                                    height: 1.5,
                                  ),
                                );
                              },
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(
            height: 38,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: _quickCommands.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, index) {
                final (label, cmd) = _quickCommands[index];
                final isClear = cmd.isEmpty;
                return ActionChip(
                  shape: const StadiumBorder(),
                  side: BorderSide.none,
                  backgroundColor: isClear
                      ? scheme.surfaceContainerHighest.withValues(alpha: 0.65)
                      : scheme.surfaceContainerLow,
                  label: Text(
                    label,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isClear
                          ? scheme.error
                          : scheme.onSurface,
                    ),
                  ),
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    if (isClear) {
                      widget.controller.clearLogs();
                    } else {
                      widget.controller.runCommand(cmd);
                      _scrollToBottom();
                    }
                  },
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _inputController,
                    enabled: widget.controller.snapshot.distroInstalled,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _submit(),
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 13.5,
                    ),
                    decoration: InputDecoration(
                      prefixIcon: Icon(
                        Icons.chevron_right_rounded,
                        color: widget.controller.snapshot.distroInstalled
                            ? brand
                            : scheme.outlineVariant,
                      ),
                      hintText: widget.controller.snapshot.distroInstalled
                          ? 'Run command...'
                          : 'Install ${profile.name} first',
                      filled: true,
                      fillColor: scheme.surfaceContainerLow,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(999),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 13,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                IconButton.filled(
                  onPressed: widget.controller.snapshot.distroInstalled
                      ? _submit
                      : null,
                  style: IconButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    backgroundColor: brand,
                    foregroundColor: Colors.white,
                    shape: const CircleBorder(),
                  ),
                  icon: const Icon(Icons.arrow_upward_rounded),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
