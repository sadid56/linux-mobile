import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/state/linux_controller.dart';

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

  static const _quickCommands = <(String, String)>[
    ('uname', 'uname -a'),
    ('pacman', 'pacman -Q | head -n 20'),
    ('storage', 'df -h'),
    ('env', 'env | sort'),
    ('clear', ''),
  ];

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

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final scheme = Theme.of(context).colorScheme;
    final logs = widget.controller.logs;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Console'),
        actions: [
          IconButton(
            onPressed: logs.isEmpty
                ? null
                : () {
                    Clipboard.setData(ClipboardData(text: logs.join('\n')));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Logs copied')),
                    );
                  },
            icon: const Icon(Icons.copy_rounded),
            tooltip: 'Copy logs',
          ),
          IconButton(
            onPressed: logs.isEmpty ? null : widget.controller.clearLogs,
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
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF0E1116),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: scheme.outlineVariant.withValues(alpha: 0.35),
                ),
              ),
              child: logs.isEmpty
                  ? const Center(
                      child: Text(
                        'Linux output & session logs appear here.',
                        style: TextStyle(
                          color: Color(0xFF8B949E),
                          fontFamily: 'monospace',
                          fontSize: 13,
                        ),
                      ),
                    )
                  : ListView.builder(
                      controller: _scrollController,
                      itemCount: logs.length,
                      itemBuilder: (_, index) => SelectableText(
                        logs[index],
                        style: const TextStyle(
                          color: Color(0xFFE6EDF3),
                          fontFamily: 'monospace',
                          fontSize: 12.5,
                          height: 1.45,
                        ),
                      ),
                    ),
            ),
          ),
          SizedBox(
            height: 40,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: _quickCommands.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, index) {
                final (label, cmd) = _quickCommands[index];
                return ActionChip(
                  label: Text(
                    label,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                    ),
                  ),
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    if (cmd.isEmpty) {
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
                    style: const TextStyle(fontFamily: 'monospace'),
                    decoration: InputDecoration(
                      hintText: widget.controller.snapshot.distroInstalled
                          ? 'Run command inside ${widget.controller.activeProfile.name}...'
                          : 'Install ${widget.controller.activeProfile.name} first',
                      filled: true,
                      fillColor: scheme.surfaceContainerLow,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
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
                    minimumSize: const Size(50, 50),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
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
