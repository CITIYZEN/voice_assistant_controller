// Imports core Flutter framework components.
import 'package:flutter/material.dart';
// Imports clipboard service so user can copy serial logs with one tap.
import 'package:flutter/services.dart';
// Imports HardwareBridge models and serial log data structures.
import '../services/hardware_bridge.dart';

// SerialMonitor renders a sleek, collapsible glassmorphic 9600 Baud UART serial console.
class SerialMonitor extends StatefulWidget {
  final HardwareBridge bridge;
  final bool initiallyExpanded;
  final EdgeInsetsGeometry margin;

  const SerialMonitor({
    super.key,
    required this.bridge,
    this.initiallyExpanded = false,
    this.margin = EdgeInsets.zero,
  });

  @override
  State<SerialMonitor> createState() => _SerialMonitorState();
}

// State class managing expansion, auto-scrolling, and terminal rendering.
class _SerialMonitorState extends State<SerialMonitor> {
  final ScrollController _scrollController = ScrollController();
  late bool _isExpanded;
  bool _autoScroll = true;

  @override
  void initState() {
    super.initState();
    _isExpanded = widget.initiallyExpanded;
    widget.bridge.addListener(_onBridgeUpdated);
  }

  @override
  void didUpdateWidget(covariant SerialMonitor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bridge != widget.bridge) {
      oldWidget.bridge.removeListener(_onBridgeUpdated);
      widget.bridge.addListener(_onBridgeUpdated);
    }
  }

  void _onBridgeUpdated() {
    if (mounted) {
      setState(() {});
      if (_autoScroll && _isExpanded) {
        _scrollToBottom();
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
    });
  }

  @override
  void dispose() {
    widget.bridge.removeListener(_onBridgeUpdated);
    _scrollController.dispose();
    super.dispose();
  }

  void _copyAllLogs() {
    final allLogs = widget.bridge.serialLogs
        .map((entry) => '[${entry.formattedTime}] ${entry.message}')
        .join('\n');

    Clipboard.setData(ClipboardData(text: allLogs));

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Serial logs copied to clipboard'),
        duration: Duration(seconds: 2),
        backgroundColor: Color(0xFF1E293B),
      ),
    );
  }

  Color _resolveLogColor(String direction) {
    switch (direction) {
      case 'TX':
        return const Color(0xFF34D399);
      case 'RX':
        return const Color(0xFFFBBF24);
      case 'SYS':
      default:
        return const Color(0xFF38BDF8);
    }
  }

  @override
  Widget build(BuildContext context) {
    final logs = widget.bridge.serialLogs;
    final latestLog = logs.isNotEmpty ? logs.last : null;

    return Container(
      margin: widget.margin,
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(20.0),
        border: Border.all(color: Colors.white.withOpacity(0.09)),
      ),
      child: Column(
        children: [
          // Collapsible Header Bar.
          InkWell(
            onTap: () {
              setState(() {
                _isExpanded = !_isExpanded;
              });
              if (_isExpanded) {
                _scrollToBottom();
              }
            },
            borderRadius: BorderRadius.circular(20.0),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 11.0),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6.0),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.06),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.terminal_rounded,
                      color: Color(0xFF94A3B8),
                      size: 14.0,
                    ),
                  ),
                  const SizedBox(width: 9.0),
                  const Flexible(
                    fit: FlexFit.loose,
                    child: Text(
                      'Serial Console',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Color(0xFFF8FAFC),
                        fontSize: 13.0,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6.0),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6.0, vertical: 2.0),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.06),
                      borderRadius: BorderRadius.circular(999.0),
                    ),
                    child: const Text(
                      '9600 8-N-1',
                      style: TextStyle(
                        color: Color(0xFF94A3B8),
                        fontSize: 9.0,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8.0),
                  if (!_isExpanded && latestLog != null)
                    Expanded(
                      child: Text(
                        latestLog.message,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          color: _resolveLogColor(latestLog.direction),
                          fontSize: 10.5,
                          fontFamily: 'monospace',
                        ),
                      ),
                    )
                  else
                    const Spacer(),
                  const SizedBox(width: 6.0),
                  Icon(
                    _isExpanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                    color: const Color(0xFF94A3B8),
                    size: 18.0,
                  ),
                ],
              ),
            ),
          ),

          // Expanded Monospaced Terminal View.
          if (_isExpanded) ...[
            Divider(color: Colors.white.withOpacity(0.08), height: 1.0),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 6.0),
              color: Colors.black.withOpacity(0.18),
              child: Row(
                children: [
                  InkWell(
                    onTap: () {
                      setState(() {
                        _autoScroll = !_autoScroll;
                      });
                    },
                    borderRadius: BorderRadius.circular(6.0),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4.0, vertical: 2.0),
                      child: Row(
                        children: [
                          Icon(
                            _autoScroll ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
                            color: _autoScroll ? const Color(0xFF34D399) : const Color(0xFF64748B),
                            size: 14.0,
                          ),
                          const SizedBox(width: 5.0),
                          const Text(
                            'Autoscroll',
                            style: TextStyle(
                              color: Color(0xFF94A3B8),
                              fontSize: 11.0,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.copy_rounded, size: 15.0),
                    color: const Color(0xFF94A3B8),
                    tooltip: 'Copy logs',
                    splashRadius: 14.0,
                    constraints: const BoxConstraints(),
                    padding: const EdgeInsets.all(4.0),
                    onPressed: _copyAllLogs,
                  ),
                  const SizedBox(width: 8.0),
                  IconButton(
                    icon: const Icon(Icons.delete_outline_rounded, size: 16.0),
                    color: const Color(0xFF64748B),
                    tooltip: 'Clear console',
                    splashRadius: 14.0,
                    constraints: const BoxConstraints(),
                    padding: const EdgeInsets.all(4.0),
                    onPressed: () => widget.bridge.clearLogs(),
                  ),
                ],
              ),
            ),
            ClipRRect(
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(20.0)),
              child: Container(
                height: 180.0,
                width: double.infinity,
                color: Colors.black.withOpacity(0.32),
                child: logs.isEmpty
                    ? const Center(
                        child: Text(
                          'Awaiting serial transmission...',
                          style: TextStyle(
                            color: Color(0xFF64748B),
                            fontFamily: 'monospace',
                            fontSize: 11.5,
                          ),
                        ),
                      )
                    : ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.all(10.0),
                        itemCount: logs.length,
                        itemBuilder: (context, index) {
                          final entry = logs[index];
                          final color = _resolveLogColor(entry.direction);

                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2.0),
                            child: RichText(
                              text: TextSpan(
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 11.0,
                                  height: 1.4,
                                ),
                                children: [
                                  TextSpan(
                                    text: '${entry.formattedTime} ',
                                    style: const TextStyle(color: Color(0xFF64748B)),
                                  ),
                                  TextSpan(
                                    text: entry.direction == 'TX'
                                        ? '➔ '
                                        : entry.direction == 'RX'
                                            ? '⬅ '
                                            : '⚙ ',
                                    style: TextStyle(color: color, fontWeight: FontWeight.bold),
                                  ),
                                  TextSpan(
                                    text: entry.message,
                                    style: TextStyle(color: color),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
