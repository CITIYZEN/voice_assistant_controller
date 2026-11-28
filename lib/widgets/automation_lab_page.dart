import 'package:flutter/material.dart';
import '../models/custom_scene.dart';
import '../services/command_parser.dart';
import '../services/hardware_bridge.dart';
import 'serial_monitor.dart';

// Page 2 of the Swipeable Hub: Custom Aliases & Scenes, Voice Command Guide, and Serial Console.
class AutomationLabPage extends StatefulWidget {
  final HardwareBridge bridge;
  final List<CustomScene> customScenes;
  final Future<void> Function(CustomScene scene) onSaveScene;
  final Future<void> Function(String sceneId) onDeleteScene;
  final Future<void> Function(List<String> tokens, String label) onRunTokens;

  const AutomationLabPage({
    super.key,
    required this.bridge,
    required this.customScenes,
    required this.onSaveScene,
    required this.onDeleteScene,
    required this.onRunTokens,
  });

  @override
  State<AutomationLabPage> createState() => _AutomationLabPageState();
}

class _AutomationLabPageState extends State<AutomationLabPage> {
  String _guideCategory = 'All';
  bool _guideExpanded = true;

  static const List<Map<String, String>> _availableActions = [
    {'token': 'R1_ON', 'label': 'Light ON'},
    {'token': 'R1_OFF', 'label': 'Light OFF'},
    {'token': 'R2_ON', 'label': 'Fan ON'},
    {'token': 'R2_OFF', 'label': 'Fan OFF'},
    {'token': 'R3_ON', 'label': 'TV / Plug ON'},
    {'token': 'R3_OFF', 'label': 'TV / Plug OFF'},
    {'token': 'RGB_RED', 'label': 'RGB Red'},
    {'token': 'RGB_GREEN', 'label': 'RGB Green'},
    {'token': 'RGB_BLUE', 'label': 'RGB Blue'},
    {'token': 'RGB_WHITE', 'label': 'RGB White'},
    {'token': 'RGB_CYCLE', 'label': 'RGB Party'},
    {'token': 'RGB_OFF', 'label': 'RGB Off'},
    {'token': 'ALL_ON', 'label': 'All ON'},
    {'token': 'ALL_OFF', 'label': 'All OFF'},
  ];

  // Opens modal editor to create or update a custom voice alias or multi-device scene.
  void _openSceneEditor({CustomScene? existing}) {
    final nameController = TextEditingController(text: existing?.name ?? '');
    final phrasesController = TextEditingController(
      text: existing != null ? existing.triggerPhrases.join(', ') : '',
    );
    final selectedTokens = List<String>.from(existing?.tokens ?? const <String>[]);
    Future<void>? routeCompleted;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1A1F2B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24.0)),
      ),
      builder: (context) {
        routeCompleted ??= ModalRoute.of(context)?.completed;
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final parsedPhrases = phrasesController.text
                .split(RegExp(r'[,،\n]+'))
                .map((p) => p.trim())
                .where((p) => p.isNotEmpty)
                .toList();
            final canSave = nameController.text.trim().isNotEmpty &&
                parsedPhrases.isNotEmpty &&
                selectedTokens.isNotEmpty;

            return Padding(
              padding: EdgeInsets.fromLTRB(
                20.0,
                14.0,
                20.0,
                20.0 + MediaQuery.of(context).viewInsets.bottom,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40.0,
                        height: 4.0,
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.18),
                          borderRadius: BorderRadius.circular(2.0),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14.0),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          existing == null ? 'New Alias / Scene' : 'Edit Alias / Scene',
                          style: const TextStyle(
                            color: Color(0xFFF8FAFC),
                            fontSize: 17.0,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, color: Color(0xFF94A3B8), size: 20.0),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10.0),
                    TextField(
                      controller: nameController,
                      onChanged: (_) => setSheetState(() {}),
                      style: const TextStyle(color: Color(0xFFF8FAFC), fontSize: 13.5),
                      decoration: _inputDecoration('Scene Name (e.g. Movie Night)'),
                    ),
                    const SizedBox(height: 10.0),
                    TextField(
                      controller: phrasesController,
                      minLines: 1,
                      maxLines: 3,
                      onChanged: (_) => setSheetState(() {}),
                      style: const TextStyle(color: Color(0xFFF8FAFC), fontSize: 13.5),
                      decoration: _inputDecoration(
                        'Voice Phrases (comma-separated, e.g. movie mode, وضع الفيلم)',
                      ),
                    ),
                    const SizedBox(height: 14.0),
                    const Text(
                      'Select 1 or more Device Actions',
                      style: TextStyle(
                        color: Color(0xFF94A3B8),
                        fontSize: 12.0,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8.0),
                    Wrap(
                      spacing: 7.0,
                      runSpacing: 7.0,
                      children: _availableActions.map((action) {
                        final token = action['token']!;
                        final label = action['label']!;
                        final isSelected = selectedTokens.contains(token);

                        return InkWell(
                          onTap: () {
                            setSheetState(() {
                              if (isSelected) {
                                selectedTokens.remove(token);
                              } else if (token == 'ALL_ON' || token == 'ALL_OFF') {
                                selectedTokens
                                  ..clear()
                                  ..add(token);
                              } else {
                                selectedTokens.remove('ALL_ON');
                                selectedTokens.remove('ALL_OFF');
                                if (token.startsWith('RGB_')) {
                                  selectedTokens.removeWhere((t) => t.startsWith('RGB_'));
                                } else {
                                  const opposites = {
                                    'R1_ON': 'R1_OFF',
                                    'R1_OFF': 'R1_ON',
                                    'R2_ON': 'R2_OFF',
                                    'R2_OFF': 'R2_ON',
                                    'R3_ON': 'R3_OFF',
                                    'R3_OFF': 'R3_ON',
                                  };
                                  final opposite = opposites[token];
                                  if (opposite != null) {
                                    selectedTokens.remove(opposite);
                                  }
                                }
                                selectedTokens.add(token);
                              }
                            });
                          },
                          borderRadius: BorderRadius.circular(999.0),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 11.0, vertical: 6.5),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? const Color(0xFF5CE1E6).withOpacity(0.18)
                                  : Colors.white.withOpacity(0.05),
                              borderRadius: BorderRadius.circular(999.0),
                              border: Border.all(
                                color: isSelected
                                    ? const Color(0xFF5CE1E6).withOpacity(0.75)
                                    : Colors.white.withOpacity(0.12),
                              ),
                            ),
                            child: Text(
                              label,
                              style: TextStyle(
                                color: isSelected
                                    ? const Color(0xFFF8FAFC)
                                    : const Color(0xFFCBD5E1),
                                fontSize: 12.0,
                                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 18.0),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: canSave
                              ? const Color(0xFF5CE1E6)
                              : Colors.white.withOpacity(0.10),
                          foregroundColor:
                              canSave ? const Color(0xFF0F131C) : const Color(0xFF64748B),
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 14.0),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16.0),
                          ),
                        ),
                        onPressed: !canSave
                            ? null
                            : () async {
                                final scene = CustomScene(
                                  id: existing?.id ??
                                      DateTime.now().microsecondsSinceEpoch.toString(),
                                  name: nameController.text.trim(),
                                  triggerPhrases: parsedPhrases,
                                  tokens: selectedTokens,
                                );
                                await widget.onSaveScene(scene);
                                if (context.mounted) Navigator.pop(context);
                              },
                        child: Text(
                          existing == null ? 'Save Alias / Scene' : 'Update Alias / Scene',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(() {
      final completed = routeCompleted;
      if (completed != null) {
        completed.whenComplete(() {
          nameController.dispose();
          phrasesController.dispose();
        });
      } else {
        nameController.dispose();
        phrasesController.dispose();
      }
    });
  }

  InputDecoration _inputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF64748B), fontSize: 12.5),
      filled: true,
      fillColor: Colors.white.withOpacity(0.05),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14.0),
        borderSide: BorderSide(color: Colors.white.withOpacity(0.12)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14.0),
        borderSide: BorderSide(color: Colors.white.withOpacity(0.12)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14.0),
        borderSide: const BorderSide(color: Color(0xFF5CE1E6)),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 12.0),
    );
  }

  @override
  Widget build(BuildContext context) {
    final guideItems = CommandParser.builtInGuideItems.where((item) {
      if (_guideCategory == 'All') return true;
      return item.category == _guideCategory;
    }).toList();

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 18.0, vertical: 6.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // -----------------------------------------------------------------
          // SECTION 1: QUICK SCENES & CUSTOM VOICE ALIASES
          // -----------------------------------------------------------------
          _buildGlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Row(
                        children: [
                          Icon(Icons.auto_awesome_rounded, color: Color(0xFF5CE1E6), size: 17.0),
                          SizedBox(width: 8.0),
                          Flexible(
                            child: Text(
                              'Scenes & Voice Aliases',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Color(0xFFF8FAFC),
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8.0),
                    InkWell(
                      onTap: () => _openSceneEditor(),
                      borderRadius: BorderRadius.circular(999.0),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 5.0),
                        decoration: BoxDecoration(
                          color: const Color(0xFF5CE1E6).withOpacity(0.15),
                          borderRadius: BorderRadius.circular(999.0),
                          border: Border.all(color: const Color(0xFF5CE1E6).withOpacity(0.45)),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.add_rounded, size: 14.0, color: Color(0xFF5CE1E6)),
                            SizedBox(width: 4.0),
                            Text(
                              'New',
                              style: TextStyle(
                                color: Color(0xFFF8FAFC),
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12.0),
                Row(
                  children: [
                    Expanded(
                      child: _buildBuiltInSceneBtn(
                        label: 'All On',
                        icon: Icons.wb_sunny_rounded,
                        accent: const Color(0xFF34D399),
                        onTap: () => widget.onRunTokens(['ALL_ON'], 'All Devices'),
                      ),
                    ),
                    const SizedBox(width: 10.0),
                    Expanded(
                      child: _buildBuiltInSceneBtn(
                        label: 'Goodnight',
                        icon: Icons.nightlight_round,
                        accent: const Color(0xFFA78BFA),
                        onTap: () => widget.onRunTokens(['ALL_OFF'], 'Goodnight'),
                      ),
                    ),
                  ],
                ),
                if (widget.customScenes.isEmpty) ...[
                  const SizedBox(height: 12.0),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12.0),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.20),
                      borderRadius: BorderRadius.circular(14.0),
                      border: Border.all(color: Colors.white.withOpacity(0.06)),
                    ),
                    child: const Text(
                      'No custom scenes yet. Tap "+ New" to map a custom voice phrase (e.g. "movie mode") to one or more devices.',
                      style: TextStyle(
                        color: Color(0xFF94A3B8),
                        fontSize: 12.0,
                        height: 1.4,
                      ),
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: 12.0),
                  ...widget.customScenes.map((scene) => _buildCustomSceneTile(scene)),
                ],
              ],
            ),
          ),

          const SizedBox(height: 12.0),

          // -----------------------------------------------------------------
          // SECTION 2: BUILT-IN VOICE COMMAND GUIDE (EN / AR / FRANCO)
          // -----------------------------------------------------------------
          _buildGlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkWell(
                  onTap: () => setState(() => _guideExpanded = !_guideExpanded),
                  borderRadius: BorderRadius.circular(12.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Row(
                          children: [
                            Icon(Icons.menu_book_rounded, color: Color(0xFFA78BFA), size: 17.0),
                            SizedBox(width: 8.0),
                            Flexible(
                              child: Text(
                                'Voice Command Guide',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Color(0xFFF8FAFC),
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8.0),
                      Icon(
                        _guideExpanded
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        color: const Color(0xFF94A3B8),
                        size: 20.0,
                      ),
                    ],
                  ),
                ),
                if (_guideExpanded) ...[
                  const SizedBox(height: 10.0),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: ['All', 'Relay', 'RGB', 'Master'].map((cat) {
                        final selected = _guideCategory == cat;
                        return Padding(
                          padding: const EdgeInsets.only(right: 6.0),
                          child: InkWell(
                            onTap: () => setState(() => _guideCategory = cat),
                            borderRadius: BorderRadius.circular(999.0),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 11.0, vertical: 5.0),
                              decoration: BoxDecoration(
                                color: selected
                                    ? const Color(0xFFA78BFA).withOpacity(0.20)
                                    : Colors.white.withOpacity(0.05),
                                borderRadius: BorderRadius.circular(999.0),
                                border: Border.all(
                                  color: selected
                                      ? const Color(0xFFA78BFA).withOpacity(0.65)
                                      : Colors.white.withOpacity(0.10),
                                ),
                              ),
                              child: Text(
                                cat,
                                style: TextStyle(
                                  color: selected
                                      ? const Color(0xFFF8FAFC)
                                      : const Color(0xFF94A3B8),
                                  fontSize: 11.5,
                                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 10.0),
                  ...guideItems.map((item) => _buildGuideRow(item)),
                ],
              ],
            ),
          ),

          const SizedBox(height: 12.0),

          // -----------------------------------------------------------------
          // SECTION 3: 9600-BAUD SERIAL CONSOLE
          // -----------------------------------------------------------------
          SerialMonitor(bridge: widget.bridge),
          const SizedBox(height: 8.0),
        ],
      ),
    );
  }

  Widget _buildGlassCard({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14.0),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFF252A36).withOpacity(0.68),
            const Color(0xFF1A1E28).withOpacity(0.78),
          ],
        ),
        borderRadius: BorderRadius.circular(22.0),
        border: Border.all(color: Colors.white.withOpacity(0.12)),
      ),
      child: child,
    );
  }

  Widget _buildBuiltInSceneBtn({
    required String label,
    required IconData icon,
    required Color accent,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14.0),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10.0),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.22),
          borderRadius: BorderRadius.circular(14.0),
          border: Border.all(color: Colors.white.withOpacity(0.09)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 15.0, color: accent),
            const SizedBox(width: 7.0),
            Text(
              label,
              style: const TextStyle(
                color: Color(0xFFF8FAFC),
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCustomSceneTile(CustomScene scene) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8.0),
      padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 10.0),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.22),
        borderRadius: BorderRadius.circular(16.0),
        border: Border.all(color: Colors.white.withOpacity(0.09)),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: () => widget.onRunTokens(scene.tokens, scene.name),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    scene.name,
                    style: const TextStyle(
                      color: Color(0xFFF8FAFC),
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3.0),
                  Text(
                    'Say: "${scene.triggerPhrases.join(' / ')}" · ${scene.tokens.join(', ')}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF94A3B8),
                      fontSize: 11.0,
                    ),
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.play_arrow_rounded, size: 19.0, color: Color(0xFF5CE1E6)),
            tooltip: 'Run scene',
            constraints: const BoxConstraints(),
            padding: const EdgeInsets.all(6.0),
            onPressed: () => widget.onRunTokens(scene.tokens, scene.name),
          ),
          IconButton(
            icon: const Icon(Icons.edit_outlined, size: 16.0, color: Color(0xFF94A3B8)),
            tooltip: 'Edit',
            constraints: const BoxConstraints(),
            padding: const EdgeInsets.all(6.0),
            onPressed: () => _openSceneEditor(existing: scene),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline_rounded, size: 16.0, color: Color(0xFFEF4444)),
            tooltip: 'Delete',
            constraints: const BoxConstraints(),
            padding: const EdgeInsets.all(6.0),
            onPressed: () => widget.onDeleteScene(scene.id),
          ),
        ],
      ),
    );
  }

  Widget _buildGuideRow(CommandGuideItem item) {
    final enSamples = item.englishPhrases.take(2).join(' · ');
    final arSamples = item.arabicPhrases.take(2).join(' · ');

    return Container(
      margin: const EdgeInsets.only(bottom: 7.0),
      padding: const EdgeInsets.symmetric(horizontal: 11.0, vertical: 9.0),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.20),
        borderRadius: BorderRadius.circular(14.0),
        border: Border.all(color: Colors.white.withOpacity(0.07)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6.0, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.07),
                        borderRadius: BorderRadius.circular(6.0),
                      ),
                      child: Text(
                        item.token,
                        style: const TextStyle(
                          color: Color(0xFF5CE1E6),
                          fontSize: 10.0,
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 7.0),
                    Expanded(
                      child: Text(
                        item.description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFFE2E8F0),
                          fontSize: 12.0,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4.0),
                Text(
                  '$enSamples  |  $arSamples',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF94A3B8),
                    fontSize: 11.0,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6.0),
          InkWell(
            onTap: () => widget.onRunTokens([item.token], item.description),
            borderRadius: BorderRadius.circular(999.0),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9.0, vertical: 4.5),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.07),
                borderRadius: BorderRadius.circular(999.0),
              ),
              child: const Text(
                'Test',
                style: TextStyle(
                  color: Color(0xFFF8FAFC),
                  fontSize: 11.0,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
