// Imports core Flutter framework for material design components.
import 'package:flutter/material.dart';
// Imports math library for sine wave calculations in the audio visualizer.
import 'dart:math' as math;
// Imports SpeechService for native speech recognition and streaming.
import 'services/speech_service.dart';
// Imports HardwareBridge for state synchronization and serial communication.
import 'services/hardware_bridge.dart';
// Imports VirtualArduinoBoard 2x2 glassmorphic Smart-Home Hub grid.
import 'widgets/virtual_arduino_board.dart';
// Imports SerialMonitor terminal console widget.
import 'widgets/serial_monitor.dart';

// Application main entry point executed on startup.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const VoiceAssistantApp());
}

// Root application widget setting up the Sleek Smart-Home Hub theme.
class VoiceAssistantApp extends StatelessWidget {
  const VoiceAssistantApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'HVASSI Voice Controller',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFF131720),
        primaryColor: const Color(0xFFF8FAFC),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF5CE1E6),
          secondary: Color(0xFF8B5CF6),
          surface: Color(0xFF1F2430),
        ),
        fontFamily: 'Roboto',
      ),
      home: const VoiceAssistantHomeScreen(),
    );
  }
}

// Primary stateful screen matching the Sleek Smart-Home Hub design.
class VoiceAssistantHomeScreen extends StatefulWidget {
  const VoiceAssistantHomeScreen({super.key});

  @override
  State<VoiceAssistantHomeScreen> createState() => _VoiceAssistantHomeScreenState();
}

class _VoiceAssistantHomeScreenState extends State<VoiceAssistantHomeScreen>
    with TickerProviderStateMixin {
  final SpeechService _speechService = SpeechService();
  final HardwareBridge _hardwareBridge = HardwareBridge();

  late AnimationController _pulseController;
  late AnimationController _waveformController;

  String _liveTranscript = 'Tap orb to speak';
  String _lastDetectedCommand = '';
  int _lastLatencyMs = 0;
  double _soundLevel = 0.0;

  @override
  void initState() {
    super.initState();

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    );

    _waveformController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    )..repeat(reverse: true);

    _hardwareBridge.addListener(_onBridgeStateChanged);
    _setupSpeechCallbacks();
    _speechService.initialize();
  }

  void _onBridgeStateChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _setupSpeechCallbacks() {
    _speechService.onTranscriptUpdated = (transcript) {
      if (mounted) {
        setState(() {
          _liveTranscript = transcript;
        });
      }
    };

    _speechService.onCommandDetected = (token, matchedPhrase, latencyMs) {
      if (mounted) {
        setState(() {
          _lastDetectedCommand = '$token · "$matchedPhrase"';
          _lastLatencyMs = latencyMs;
        });
        _hardwareBridge.sendCommand(token);
      }
    };

    _speechService.onStatusChanged = (isListening) {
      if (mounted) {
        setState(() {});
        if (isListening) {
          _pulseController.repeat(reverse: true);
        } else {
          _pulseController.stop();
          _pulseController.reset();
        }
      }
    };

    _speechService.onSoundLevelChanged = (level) {
      if (mounted) {
        setState(() {
          _soundLevel = level.clamp(0.0, 10.0);
        });
      }
    };
  }

  @override
  void dispose() {
    _hardwareBridge.removeListener(_onBridgeStateChanged);
    _pulseController.dispose();
    _waveformController.dispose();
    _speechService.dispose();
    _hardwareBridge.dispose();
    super.dispose();
  }

  void _setLanguage(bool arabic) {
    final target = arabic ? 'ar-EG' : 'en-US';
    if (_speechService.currentLocale == target) return;
    _speechService.setLocale(target);
    setState(() {
      _liveTranscript = arabic ? 'تحدث الآن باللهجة المصرية...' : 'Speak a command...';
    });
  }

  // Opens modal sheet to toggle Simulation Mode vs Hardware Mode and ESP32 settings.
  void _showModeSettingsDialog() {
    final ipController = TextEditingController(text: _hardwareBridge.esp32IpAddress);
    final portController = TextEditingController(text: _hardwareBridge.esp32Port.toString());

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1A1F2B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24.0)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final isHardware = _hardwareBridge.mode == BridgeMode.hardware;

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
                    const SizedBox(height: 16.0),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Hardware Bridge Mode',
                          style: TextStyle(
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
                    const SizedBox(height: 8.0),
                    _buildModeOptionCard(
                      title: 'Simulation Mode',
                      subtitle: 'No physical hardware required, instant virtual response',
                      icon: Icons.memory_rounded,
                      accentColor: const Color(0xFF38BDF8),
                      selected: _hardwareBridge.mode == BridgeMode.simulation,
                      onTap: () {
                        _hardwareBridge.setMode(BridgeMode.simulation);
                        setSheetState(() {});
                        setState(() {});
                      },
                    ),
                    const SizedBox(height: 10.0),
                    _buildModeOptionCard(
                      title: 'Hardware Mode',
                      subtitle: 'Sends commands via ESP32 Wi-Fi HTTP or HC-05 Bluetooth',
                      icon: Icons.router_rounded,
                      accentColor: const Color(0xFF10B981),
                      selected: isHardware,
                      onTap: () {
                        _hardwareBridge.setMode(BridgeMode.hardware);
                        setSheetState(() {});
                        setState(() {});
                      },
                    ),
                    if (isHardware) ...[
                      const SizedBox(height: 16.0),
                      const Text(
                        'Transport & Endpoint',
                        style: TextStyle(
                          color: Color(0xFF94A3B8),
                          fontSize: 12.0,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8.0),
                      Row(
                        children: [
                          Expanded(
                            child: _buildTransportChip(
                              label: 'Wi-Fi HTTP',
                              icon: Icons.wifi,
                              selected: _hardwareBridge.transport == HardwareTransport.wifiHttp,
                              onTap: () {
                                _hardwareBridge.setTransport(HardwareTransport.wifiHttp);
                                setSheetState(() {});
                              },
                            ),
                          ),
                          const SizedBox(width: 8.0),
                          Expanded(
                            child: _buildTransportChip(
                              label: 'Bluetooth HC-05',
                              icon: Icons.bluetooth,
                              selected: _hardwareBridge.transport == HardwareTransport.bluetooth,
                              onTap: () {
                                _hardwareBridge.setTransport(HardwareTransport.bluetooth);
                                setSheetState(() {});
                              },
                            ),
                          ),
                        ],
                      ),
                      if (_hardwareBridge.transport == HardwareTransport.wifiHttp) ...[
                        const SizedBox(height: 12.0),
                        Row(
                          children: [
                            Expanded(
                              flex: 3,
                              child: TextField(
                                controller: ipController,
                                style: const TextStyle(color: Color(0xFFF8FAFC), fontSize: 13.0),
                                decoration: InputDecoration(
                                  labelText: 'ESP32 IP Address',
                                  labelStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12.0),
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
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 10.0),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8.0),
                            Expanded(
                              flex: 1,
                              child: TextField(
                                controller: portController,
                                keyboardType: TextInputType.number,
                                style: const TextStyle(color: Color(0xFFF8FAFC), fontSize: 13.0),
                                decoration: InputDecoration(
                                  labelText: 'Port',
                                  labelStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12.0),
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
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 10.0),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                    const SizedBox(height: 18.0),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF5CE1E6),
                          foregroundColor: const Color(0xFF0F131C),
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 14.0),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16.0),
                          ),
                        ),
                        onPressed: () {
                          if (_hardwareBridge.mode == BridgeMode.hardware &&
                              _hardwareBridge.transport == HardwareTransport.wifiHttp) {
                            final parsedPort = int.tryParse(portController.text.trim()) ?? 80;
                            _hardwareBridge.setEsp32Ip(ipController.text, parsedPort);
                          }
                          Navigator.pop(context);
                        },
                        child: const Text('Save & Apply', style: TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // Opens the Serial Monitor & Quick Scenes in a sleek glass bottom sheet.
  void _showConsoleSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF171B26),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24.0)),
      ),
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(16.0, 12.0, 16.0, 20.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40.0,
                height: 4.0,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.18),
                  borderRadius: BorderRadius.circular(2.0),
                ),
              ),
              const SizedBox(height: 14.0),
              Row(
                children: [
                  Expanded(
                    child: _buildSheetSceneButton(
                      label: 'All On',
                      icon: Icons.wb_sunny_rounded,
                      accent: const Color(0xFF34D399),
                      onTap: () => _hardwareBridge.sendCommand('ALL_ON'),
                    ),
                  ),
                  const SizedBox(width: 10.0),
                  Expanded(
                    child: _buildSheetSceneButton(
                      label: 'All Off',
                      icon: Icons.nightlight_round,
                      accent: const Color(0xFFA78BFA),
                      onTap: () => _hardwareBridge.sendCommand('ALL_OFF'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12.0),
              SerialMonitor(bridge: _hardwareBridge, initiallyExpanded: true),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSheetSceneButton({
    required String label,
    required IconData icon,
    required Color accent,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14.0),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11.0),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.06),
          borderRadius: BorderRadius.circular(14.0),
          border: Border.all(color: Colors.white.withOpacity(0.10)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 16.0, color: accent),
            const SizedBox(width: 7.0),
            Text(
              label,
              style: const TextStyle(
                color: Color(0xFFF8FAFC),
                fontSize: 13.0,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModeOptionCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color accentColor,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16.0),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(14.0),
        decoration: BoxDecoration(
          color: selected ? accentColor.withOpacity(0.12) : Colors.white.withOpacity(0.04),
          borderRadius: BorderRadius.circular(16.0),
          border: Border.all(
            color: selected ? accentColor.withOpacity(0.6) : Colors.white.withOpacity(0.08),
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10.0),
              decoration: BoxDecoration(
                color: selected ? accentColor.withOpacity(0.2) : Colors.white.withOpacity(0.06),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: selected ? accentColor : const Color(0xFF94A3B8), size: 20.0),
            ),
            const SizedBox(width: 12.0),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Color(0xFFF8FAFC),
                      fontSize: 14.0,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2.0),
                  Text(
                    subtitle,
                    style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5),
                  ),
                ],
              ),
            ),
            Icon(
              selected ? Icons.check_circle : Icons.radio_button_unchecked,
              color: selected ? accentColor : const Color(0xFF475569),
              size: 20.0,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTransportChip({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12.0),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10.0, horizontal: 10.0),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF10B981).withOpacity(0.15) : Colors.white.withOpacity(0.04),
          borderRadius: BorderRadius.circular(12.0),
          border: Border.all(
            color: selected ? const Color(0xFF10B981).withOpacity(0.55) : Colors.white.withOpacity(0.08),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 15.0, color: selected ? const Color(0xFF10B981) : const Color(0xFF94A3B8)),
            const SizedBox(width: 6.0),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selected ? const Color(0xFFF8FAFC) : const Color(0xFF94A3B8),
                  fontSize: 12.0,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isArabic = _speechService.currentLocale.startsWith('ar');
    final isListening = _speechService.isListening;

    return Scaffold(
      body: Stack(
        children: [
          // Soft slate ambient gradient matching the Sleek Smart-Home Hub aesthetic.
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFF1D2330),
                    Color(0xFF151922),
                    Color(0xFF11141C),
                  ],
                ),
              ),
            ),
          ),

          // Centered phone-proportioned container so desktop browsers also display the sleek mobile hub cleanly.
          SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 430.0),
                child: Column(
                  children: [
                    // -------------------------------------------------------------
                    // HEADER: "HVASSI" + "Simulation Mode" + "EN | AR" + Latency pill
                    // -------------------------------------------------------------
                    _buildTopHeader(isArabic),

                    // -------------------------------------------------------------
                    // CENTER 2x2 GLASSMORPHIC APPLIANCE GRID
                    // -------------------------------------------------------------
                    Expanded(
                      child: SingleChildScrollView(
                        physics: const BouncingScrollPhysics(),
                        padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 8.0),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const SizedBox(height: 8.0),
                            VirtualArduinoBoard(bridge: _hardwareBridge),
                          ],
                        ),
                      ),
                    ),

                    // -------------------------------------------------------------
                    // BOTTOM FLOATING GLOWING VOICE ORB + WAVEFORM + TRANSCRIPT
                    // -------------------------------------------------------------
                    _buildBottomVoiceHero(isListening, isArabic),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopHeader(bool isArabic) {
    final isSim = _hardwareBridge.mode == BridgeMode.simulation;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20.0, 14.0, 20.0, 6.0),
      child: Column(
        children: [
          Row(
            children: [
              const Text(
                'HVASSI',
                style: TextStyle(
                  color: Color(0xFFCBD5E1),
                  fontSize: 20.0,
                  fontWeight: FontWeight.w400,
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(width: 10.0),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Mode Pill ("Simulation Mode" / "Hardware Mode").
                        InkWell(
                          onTap: _showModeSettingsDialog,
                          borderRadius: BorderRadius.circular(999.0),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 11.0, vertical: 6.0),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.05),
                              borderRadius: BorderRadius.circular(999.0),
                              border: Border.all(color: Colors.white.withOpacity(0.22)),
                            ),
                            child: Text(
                              isSim ? 'Simulation Mode' : 'Hardware Mode',
                              style: const TextStyle(
                                color: Color(0xFFE2E8F0),
                                fontSize: 11.5,
                                fontWeight: FontWeight.w400,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6.0),
                        // Segmented EN | AR Language Pill.
                        Container(
                          padding: const EdgeInsets.all(2.5),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.05),
                            borderRadius: BorderRadius.circular(999.0),
                            border: Border.all(color: Colors.white.withOpacity(0.22)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _buildLangSegment('EN', !isArabic, () => _setLanguage(false)),
                              _buildLangSegment('AR', isArabic, () => _setLanguage(true)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10.0),
          // Second row: subtle Console/Scenes trigger on left + sleek latency pill on right.
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              InkWell(
                onTap: _showConsoleSheet,
                borderRadius: BorderRadius.circular(999.0),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 4.5),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.04),
                    borderRadius: BorderRadius.circular(999.0),
                    border: Border.all(color: Colors.white.withOpacity(0.12)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.terminal_rounded, size: 12.5, color: Color(0xFF94A3B8)),
                      SizedBox(width: 5.0),
                      Text(
                        'Console',
                        style: TextStyle(
                          color: Color(0xFF94A3B8),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 11.0, vertical: 4.5),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(999.0),
                  border: Border.all(color: Colors.white.withOpacity(0.18)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7.5,
                      height: 7.5,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFF4ADE80),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF4ADE80).withOpacity(0.65),
                            blurRadius: 6.0,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6.0),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      child: Text(
                        _lastLatencyMs > 0 ? '$_lastLatencyMs ms' : 'Ready',
                        key: ValueKey<int>(_lastLatencyMs),
                        style: const TextStyle(
                          color: Color(0xFFCBD5E1),
                          fontSize: 12.0,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLangSegment(String label, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 9.0, vertical: 4.0),
        decoration: BoxDecoration(
          color: active ? Colors.white.withOpacity(0.16) : Colors.transparent,
          borderRadius: BorderRadius.circular(999.0),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? const Color(0xFFF8FAFC) : const Color(0xFF94A3B8),
            fontSize: 11.5,
            fontWeight: active ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    );
  }

  // Builds the floating cyan-to-violet glowing Voice Orb with horizontal waveforms and transcript.
  Widget _buildBottomVoiceHero(bool isListening, bool isArabic) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16.0, 6.0, 16.0, 18.0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_lastDetectedCommand.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(bottom: 6.0),
              padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 3.5),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.06),
                borderRadius: BorderRadius.circular(999.0),
                border: Border.all(color: Colors.white.withOpacity(0.14)),
              ),
              child: Text(
                _lastDetectedCommand,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF94A3B8),
                  fontSize: 11.0,
                  fontFamily: 'monospace',
                ),
              ),
            ),

          SizedBox(
            height: 120.0,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Left delicate horizontal audio waveform mirroring the mockup.
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: _buildSideWaveform(isListening, reverse: true),
                  ),
                ),

                const SizedBox(width: 8.0),

                // Centered Glowing Cyan-to-Violet Voice Orb.
                GestureDetector(
                  onTap: () => _speechService.toggleListening(),
                  child: AnimatedBuilder(
                    animation: _pulseController,
                    builder: (context, child) {
                      return CustomPaint(
                        painter: SoundWaveAuraPainter(
                          pulse: _pulseController.value,
                          soundLevel: _soundLevel,
                          isListening: isListening,
                        ),
                        child: Container(
                          width: 82.0,
                          height: 82.0,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                Color(0xFF5CE1E6),
                                Color(0xFF7B6EF6),
                                Color(0xFFA855F7),
                              ],
                            ),
                            border: Border.all(
                              color: Colors.white.withOpacity(isListening ? 0.85 : 0.45),
                              width: 2.0,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF5CE1E6).withOpacity(isListening ? 0.55 : 0.30),
                                blurRadius: isListening ? 28.0 : 20.0,
                                spreadRadius: isListening ? 3.0 : 1.0,
                                offset: const Offset(-4.0, -2.0),
                              ),
                              BoxShadow(
                                color: const Color(0xFFA855F7).withOpacity(isListening ? 0.50 : 0.25),
                                blurRadius: isListening ? 28.0 : 20.0,
                                spreadRadius: isListening ? 2.0 : 0.0,
                                offset: const Offset(4.0, 4.0),
                              ),
                            ],
                          ),
                          child: Center(
                            child: Icon(
                              isListening ? Icons.mic_rounded : Icons.mic_rounded,
                              color: Colors.white,
                              size: 36.0,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),

                const SizedBox(width: 12.0),

                // Right Transcript Caption (e.g., "Turn on the light") directly beside the orb.
                Expanded(
                  child: Text(
                    _liveTranscript,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: isArabic ? TextAlign.right : TextAlign.left,
                    textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
                    style: TextStyle(
                      color: isListening ? const Color(0xFFF8FAFC) : const Color(0xFFCBD5E1),
                      fontSize: 13.5,
                      fontWeight: FontWeight.w400,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSideWaveform(bool isListening, {bool reverse = false}) {
    const barProfile = [0.22, 0.35, 0.55, 0.85, 0.65, 1.0, 0.72, 0.48, 0.30];
    final bars = reverse ? barProfile : barProfile.reversed.toList();

    return AnimatedBuilder(
      animation: _waveformController,
      builder: (context, child) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: List.generate(bars.length, (index) {
            final wavePhase = (_waveformController.value * 2 * math.pi) + (index * 0.6);
            final waveOffset = (math.sin(wavePhase) + 1.0) / 2.0;
            final base = bars[index];

            final height = isListening
                ? 4.0 + (base * 22.0 * (0.45 + 0.55 * waveOffset)) + ((_soundLevel / 10.0) * 10.0 * base)
                : 3.0 + (base * 18.0);

            return Container(
              width: 2.0,
              height: height.clamp(3.0, 38.0),
              margin: const EdgeInsets.symmetric(horizontal: 2.0),
              decoration: BoxDecoration(
                color: isListening
                    ? const Color(0xFF5CE1E6).withOpacity(0.55)
                    : Colors.white.withOpacity(0.14),
                borderRadius: BorderRadius.circular(999.0),
              ),
            );
          }),
        );
      },
    );
  }
}

// CustomPainter rendering smooth concentric animated ripple rings behind the glowing mic orb.
class SoundWaveAuraPainter extends CustomPainter {
  final double pulse;
  final double soundLevel;
  final bool isListening;

  const SoundWaveAuraPainter({
    required this.pulse,
    required this.soundLevel,
    required this.isListening,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (!isListening) return;

    final center = Offset(size.width / 2, size.height / 2);
    const baseRadius = 41.0;
    final normalizedSound = (soundLevel / 10.0).clamp(0.0, 1.0);

    final auraPaint = Paint()
      ..color = const Color(0xFF5CE1E6)
          .withOpacity((0.16 + (normalizedSound * 0.12) - (pulse * 0.04)).clamp(0.04, 0.28))
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, baseRadius + 6.0 + (pulse * 4.0), auraPaint);

    final ringConfigs = [
      _RippleRing(
        radius: baseRadius + 6.0 + (pulse * 4.0) + (normalizedSound * 3.0),
        alpha: ((0.42 - (pulse * 0.14)) * (0.65 + normalizedSound * 0.35)).clamp(0.06, 0.45),
        strokeWidth: 1.6,
      ),
      _RippleRing(
        radius: baseRadius + 12.0 + (pulse * 6.0) + (normalizedSound * 4.0),
        alpha: ((0.24 - (pulse * 0.10)) * (0.65 + normalizedSound * 0.35)).clamp(0.04, 0.30),
        strokeWidth: 1.3,
      ),
      _RippleRing(
        radius: baseRadius + 18.0 + (pulse * 8.0) + (normalizedSound * 5.0),
        alpha: ((0.14 - (pulse * 0.06)) * (0.65 + normalizedSound * 0.35)).clamp(0.02, 0.18),
        strokeWidth: 1.0,
      ),
    ];

    for (final ring in ringConfigs) {
      final strokePaint = Paint()
        ..color = const Color(0xFF5CE1E6).withOpacity(ring.alpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = ring.strokeWidth;
      canvas.drawCircle(center, ring.radius, strokePaint);
    }
  }

  @override
  bool shouldRepaint(covariant SoundWaveAuraPainter oldDelegate) {
    return oldDelegate.pulse != pulse ||
        oldDelegate.soundLevel != soundLevel ||
        oldDelegate.isListening != isListening;
  }
}

class _RippleRing {
  final double radius;
  final double alpha;
  final double strokeWidth;

  const _RippleRing({
    required this.radius,
    required this.alpha,
    required this.strokeWidth,
  });
}
