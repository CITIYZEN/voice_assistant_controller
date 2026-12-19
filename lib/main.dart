// Imports core Flutter framework for material design components.
import 'package:flutter/material.dart';
// Imports asynchronous helpers such as unawaited for one-shot Bluetooth triggers.
import 'dart:async';
// Imports math library for sine wave calculations in the audio visualizer.
import 'dart:math' as math;
// Imports CustomScene model for user-defined voice aliases & scenes.
import 'models/custom_scene.dart';
// Imports SpeechService for native speech recognition and streaming.
import 'services/speech_service.dart';
// Imports HardwareBridge for state synchronization and serial communication.
import 'services/hardware_bridge.dart';
// Imports SettingsService for persisting preferences and custom scenes locally.
import 'services/settings_service.dart';
// Imports VoiceFeedbackService for tactile haptics and optional TTS confirmations.
import 'services/voice_feedback_service.dart';
// Imports VirtualArduinoBoard 2x2 glassmorphic Smart-Home Hub grid (Page 1).
import 'widgets/virtual_arduino_board.dart';
// Imports AutomationLabPage for Custom Scenes, Command Guide, and Serial Console (Page 2).
import 'widgets/automation_lab_page.dart';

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

// Primary stateful screen hosting the Swipeable 2-Page Hub and floating Voice Orb.
class VoiceAssistantHomeScreen extends StatefulWidget {
  const VoiceAssistantHomeScreen({super.key});

  @override
  State<VoiceAssistantHomeScreen> createState() => _VoiceAssistantHomeScreenState();
}

class _VoiceAssistantHomeScreenState extends State<VoiceAssistantHomeScreen>
    with TickerProviderStateMixin {
  final SpeechService _speechService = SpeechService();
  final HardwareBridge _hardwareBridge = HardwareBridge();
  final SettingsService _settingsService = SettingsService();
  final VoiceFeedbackService _feedbackService = VoiceFeedbackService();
  final PageController _pageController = PageController();
  StreamSubscription<HardwareStateSnapshot>? _stateSyncSubscription;

  late AnimationController _pulseController;
  late AnimationController _waveformController;

  String _liveTranscript = 'Tap orb to speak';
  String _lastDetectedCommand = '';
  int _lastLatencyMs = 0;
  double _soundLevel = 0.0;
  int _currentPage = 0;
  List<CustomScene> _customScenes = [];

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
    );

    _hardwareBridge.addListener(_onBridgeStateChanged);
    _stateSyncSubscription = _hardwareBridge.stateUpdates.listen(_onHardwareStateSynced);
    _setupSpeechCallbacks();
    _loadPersistedSettings();
    _speechService.initialize();
  }

  Future<void> _loadPersistedSettings() async {
    final settings = await _settingsService.loadSettings();
    if (!mounted) return;

    await _speechService.setLocale(settings.locale);
    _hardwareBridge.setMode(settings.bridgeMode);
    _hardwareBridge.setTransport(settings.transport);
    _hardwareBridge.setEsp32Ip(settings.esp32Ip, settings.esp32Port);
    _feedbackService.setVoiceReplyEnabled(settings.voiceReplyEnabled);
    _speechService.setCustomScenes(settings.customScenes);

    if (mounted) {
      setState(() {
        _customScenes = List<CustomScene>.from(settings.customScenes);
      });
    }
  }

  void _onBridgeStateChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _onHardwareStateSynced(HardwareStateSnapshot state) {
    _hardwareBridge.applySyncedState(state);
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

    _speechService.onTokensDetected = (tokens, matchedPhrase, description, latencyMs) async {
      if (!mounted) return;
      setState(() {
        _lastDetectedCommand = '${tokens.join(' + ')} · "$matchedPhrase"';
        _lastLatencyMs = latencyMs;
      });

      await _feedbackService.triggerHaptic(strong: true);
      for (final token in tokens) {
        await _hardwareBridge.sendCommand(token);
      }
      await _feedbackService.speakConfirmation(
        tokens,
        locale: _speechService.currentLocale,
        customLabel: description,
      );
    };

    _speechService.onStatusChanged = (isListening) {
      if (mounted) {
        setState(() {});
        if (isListening) {
          _pulseController.repeat(reverse: true);
          _waveformController.repeat(reverse: true);
        } else {
          _pulseController.stop();
          _pulseController.reset();
          _waveformController.stop();
          _waveformController.reset();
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
    _stateSyncSubscription?.cancel();
    _stateSyncSubscription = null;
    _hardwareBridge.removeListener(_onBridgeStateChanged);
    _pageController.dispose();
    _pulseController.dispose();
    _waveformController.dispose();
    _speechService.dispose();
    _hardwareBridge.dispose();
    super.dispose();
  }

  Future<void> _setLanguage(bool arabic) async {
    final target = arabic ? 'ar-EG' : 'en-US';
    if (_speechService.currentLocale == target) return;
    await _speechService.setLocale(target);
    await _settingsService.saveLocale(target);
    if (mounted) {
      setState(() {
        _liveTranscript = arabic ? 'تحدث الآن باللهجة المصرية...' : 'Speak a command...';
      });
    }
  }

  Future<void> _runSceneTokens(List<String> tokens, String label) async {
    await _feedbackService.triggerHaptic();
    for (final token in tokens) {
      await _hardwareBridge.sendCommand(token);
    }
    if (mounted) {
      setState(() {
        _lastDetectedCommand = '${tokens.join(' + ')} · $label';
      });
    }
    await _feedbackService.speakConfirmation(
      tokens,
      locale: _speechService.currentLocale,
      customLabel: label,
    );
  }

  Future<void> _saveCustomScene(CustomScene scene) async {
    final updated = List<CustomScene>.from(_customScenes);
    final idx = updated.indexWhere((s) => s.id == scene.id);
    if (idx >= 0) {
      updated[idx] = scene;
    } else {
      updated.add(scene);
    }
    _speechService.setCustomScenes(updated);
    await _settingsService.saveCustomScenes(updated);
    if (mounted) {
      setState(() {
        _customScenes = updated;
      });
    }
  }

  Future<void> _deleteCustomScene(String sceneId) async {
    final updated = _customScenes.where((s) => s.id != sceneId).toList();
    _speechService.setCustomScenes(updated);
    await _settingsService.saveCustomScenes(updated);
    if (mounted) {
      setState(() {
        _customScenes = updated;
      });
    }
  }

  // Opens modal sheet to toggle Simulation/Hardware mode, ESP32/Bluetooth settings, and Voice Reply (TTS).
  void _showModeSettingsDialog() {
    final ipController = TextEditingController(text: _hardwareBridge.esp32IpAddress);
    final portController = TextEditingController(text: _hardwareBridge.esp32Port.toString());
    Future<void>? routeCompleted;

    if (_hardwareBridge.mode == BridgeMode.hardware &&
        _hardwareBridge.transport == HardwareTransport.bluetooth) {
      unawaited(_hardwareBridge.syncBluetoothStatus());
      unawaited(_hardwareBridge.refreshPairedDevices());
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1A1F2B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24.0)),
      ),
      builder: (sheetContext) {
        routeCompleted ??= ModalRoute.of(sheetContext)?.completed;
        return Padding(
          padding: EdgeInsets.fromLTRB(
            20.0,
            14.0,
            20.0,
            20.0 + MediaQuery.of(sheetContext).viewInsets.bottom,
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
                      'Hub Settings',
                      style: TextStyle(
                        color: Color(0xFFF8FAFC),
                        fontSize: 17.0,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Color(0xFF94A3B8), size: 20.0),
                      onPressed: () => Navigator.pop(sheetContext),
                    ),
                  ],
                ),
                const SizedBox(height: 8.0),

                // Voice Reply (TTS) Toggle Card (OFF by default).
                StatefulBuilder(
                  builder: (ttsContext, setSheetState) {
                    final ttsEnabled = _feedbackService.voiceReplyEnabled;
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 10.0),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.05),
                        borderRadius: BorderRadius.circular(16.0),
                        border: Border.all(color: Colors.white.withOpacity(0.10)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8.0),
                            decoration: BoxDecoration(
                              color: (ttsEnabled
                                      ? const Color(0xFF5CE1E6)
                                      : const Color(0xFF64748B))
                                  .withOpacity(0.18),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              ttsEnabled ? Icons.volume_up_rounded : Icons.volume_off_rounded,
                              color: ttsEnabled
                                  ? const Color(0xFF5CE1E6)
                                  : const Color(0xFF94A3B8),
                              size: 18.0,
                            ),
                          ),
                          const SizedBox(width: 12.0),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Voice Reply (TTS)',
                                  style: TextStyle(
                                    color: Color(0xFFF8FAFC),
                                    fontSize: 14.0,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                SizedBox(height: 2.0),
                                Text(
                                  'Speak short confirmations in AR/EN after commands',
                                  style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5),
                                ),
                              ],
                            ),
                          ),
                          Switch.adaptive(
                            value: ttsEnabled,
                            activeColor: const Color(0xFF5CE1E6),
                            onChanged: (val) async {
                              _feedbackService.setVoiceReplyEnabled(val);
                              await _settingsService.saveVoiceReplyEnabled(val);
                              if (ttsContext.mounted) {
                                setSheetState(() {});
                              }
                              if (mounted) {
                                setState(() {});
                              }
                            },
                          ),
                        ],
                      ),
                    );
                  },
                ),

                const SizedBox(height: 12.0),
                AnimatedBuilder(
                  animation: _hardwareBridge,
                  builder: (context, _) {
                    final isHardware = _hardwareBridge.mode == BridgeMode.hardware;
                    final isBluetooth =
                        _hardwareBridge.transport == HardwareTransport.bluetooth;

                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildModeOptionCard(
                          title: 'Simulation Mode',
                          subtitle: 'No physical hardware required, instant virtual response',
                          icon: Icons.memory_rounded,
                          accentColor: const Color(0xFF38BDF8),
                          selected: _hardwareBridge.mode == BridgeMode.simulation,
                          onTap: () async {
                            _hardwareBridge.setMode(BridgeMode.simulation);
                            await _settingsService.saveBridgeMode(BridgeMode.simulation);
                          },
                        ),
                        const SizedBox(height: 10.0),
                        _buildModeOptionCard(
                          title: 'Hardware Mode',
                          subtitle: 'Sends commands via ESP32 Wi-Fi HTTP or HC-05 Bluetooth',
                          icon: Icons.router_rounded,
                          accentColor: const Color(0xFF10B981),
                          selected: isHardware,
                          onTap: () async {
                            _hardwareBridge.setMode(BridgeMode.hardware);
                            await _settingsService.saveBridgeMode(BridgeMode.hardware);
                            if (_hardwareBridge.transport == HardwareTransport.bluetooth) {
                              unawaited(_hardwareBridge.syncBluetoothStatus());
                              unawaited(_hardwareBridge.refreshPairedDevices());
                            }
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
                                  selected: !isBluetooth,
                                  onTap: () async {
                                    _hardwareBridge.setTransport(HardwareTransport.wifiHttp);
                                    await _settingsService.saveTransport(HardwareTransport.wifiHttp);
                                  },
                                ),
                              ),
                              const SizedBox(width: 8.0),
                              Expanded(
                                child: _buildTransportChip(
                                  label: 'Bluetooth HC-05/06',
                                  icon: Icons.bluetooth,
                                  selected: isBluetooth,
                                  onTap: () async {
                                    _hardwareBridge.setTransport(HardwareTransport.bluetooth);
                                    await _settingsService.saveTransport(HardwareTransport.bluetooth);
                                    unawaited(_hardwareBridge.syncBluetoothStatus());
                                    unawaited(_hardwareBridge.refreshPairedDevices());
                                  },
                                ),
                              ),
                            ],
                          ),
                          if (!isBluetooth) ...[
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
                          ] else ...[
                            const SizedBox(height: 12.0),
                            _buildBluetoothControlsSection(),
                          ],
                        ],
                      ],
                    );
                  },
                ),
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
                    onPressed: () async {
                      if (_hardwareBridge.mode == BridgeMode.hardware &&
                          _hardwareBridge.transport == HardwareTransport.wifiHttp) {
                        final parsedPort = int.tryParse(portController.text.trim()) ?? 80;
                        _hardwareBridge.setEsp32Ip(ipController.text, parsedPort);
                        await _settingsService.saveEsp32Endpoint(
                          ipController.text,
                          parsedPort,
                        );
                      }
                      if (sheetContext.mounted) Navigator.pop(sheetContext);
                    },
                    child: const Text('Save & Apply', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ).whenComplete(() {
      final completed = routeCompleted;
      if (completed != null) {
        completed.whenComplete(() {
          ipController.dispose();
          portController.dispose();
        });
      } else {
        ipController.dispose();
        portController.dispose();
      }
    });
  }

  Widget _buildBluetoothControlsSection() {
    final isConnected = _hardwareBridge.isBluetoothConnected;
    final isConnecting = _hardwareBridge.isBluetoothConnecting;
    final isLoading = _hardwareBridge.isLoadingPairedDevices;
    final error = _hardwareBridge.bluetoothError;
    final devices = _hardwareBridge.pairedDevices;
    final connectedName = _hardwareBridge.connectedDeviceName;
    final connectedAddress = _hardwareBridge.connectedDeviceAddress;
    final isBusy = isConnecting || isLoading;

    return Container(
      padding: const EdgeInsets.all(12.0),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.04),
        borderRadius: BorderRadius.circular(16.0),
        border: Border.all(color: Colors.white.withOpacity(0.10)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Connection Status Row
          Row(
            children: [
              if (isConnecting)
                const SizedBox(
                  width: 14.0,
                  height: 14.0,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.0,
                    color: Color(0xFF5CE1E6),
                  ),
                )
              else
                Container(
                  width: 9.0,
                  height: 9.0,
                  decoration: BoxDecoration(
                    color: isConnected
                        ? const Color(0xFF10B981)
                        : const Color(0xFF64748B),
                    shape: BoxShape.circle,
                  ),
                ),
              const SizedBox(width: 10.0),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isConnecting
                          ? 'Connecting to Bluetooth device...'
                          : isConnected
                              ? 'Connected: ${connectedName ?? connectedAddress ?? 'Bluetooth Device'}'
                              : 'Not connected',
                      style: const TextStyle(
                        color: Color(0xFFF8FAFC),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2.0),
                    Text(
                      isConnecting
                          ? 'Opening RFCOMM SPP channel...'
                          : isConnected
                              ? (connectedAddress ?? '')
                              : 'Select a paired HC-05 / HC-06 module',
                      style: const TextStyle(
                        color: Color(0xFF94A3B8),
                        fontSize: 11.0,
                      ),
                    ),
                  ],
                ),
              ),
              if (isConnected) ...[
                const SizedBox(width: 8.0),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFF87171),
                    side: BorderSide(color: const Color(0xFFF87171).withOpacity(0.45)),
                    padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 6.0),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10.0),
                    ),
                  ),
                  onPressed: isConnecting
                      ? null
                      : () => unawaited(_hardwareBridge.disconnectBluetooth()),
                  child: const Text(
                    'Disconnect',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ],
          ),

          if (error != null) ...[
            const SizedBox(height: 10.0),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 8.0),
              decoration: BoxDecoration(
                color: const Color(0xFFF59E0B).withOpacity(0.12),
                borderRadius: BorderRadius.circular(12.0),
                border: Border.all(color: const Color(0xFFF59E0B).withOpacity(0.40)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    color: Color(0xFFFBBF24),
                    size: 16.0,
                  ),
                  const SizedBox(width: 8.0),
                  Expanded(
                    child: Text(
                      error,
                      style: const TextStyle(
                        color: Color(0xFFFDE68A),
                        fontSize: 11.5,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6.0),
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFFFBBF24),
                      padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: isBusy
                        ? null
                        : () => unawaited(_hardwareBridge.refreshPairedDevices()),
                    child: Text(
                      error.toLowerCase().contains('permission') ? 'Allow' : 'Retry',
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 10.0),
          // Bonded Device Picker Header
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Paired Bluetooth Devices',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Color(0xFFCBD5E1),
                    fontSize: 12.0,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8.0),
              IconButton(
                tooltip: 'Refresh',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32.0, minHeight: 32.0),
                icon: const Icon(
                  Icons.refresh_rounded,
                  color: Color(0xFF94A3B8),
                  size: 18.0,
                ),
                onPressed: isBusy
                    ? null
                    : () => unawaited(_hardwareBridge.refreshPairedDevices()),
              ),
            ],
          ),
          const SizedBox(height: 6.0),

          if (isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10.0),
              child: Row(
                children: [
                  SizedBox(
                    width: 14.0,
                    height: 14.0,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.0,
                      color: Color(0xFF5CE1E6),
                    ),
                  ),
                  SizedBox(width: 10.0),
                  Flexible(
                    child: Text(
                      'Scanning paired devices...',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12.0),
                    ),
                  ),
                ],
              ),
            )
          else if (devices.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 6.0),
              child: Text(
                'No paired devices found. Pair HC-05 or HC-06 in Android Bluetooth settings, then tap Refresh.',
                style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5),
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 200.0),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: devices.length,
                separatorBuilder: (_, __) => const SizedBox(height: 6.0),
                itemBuilder: (context, index) => _buildBluetoothDeviceRow(devices[index]),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBluetoothDeviceRow(BluetoothDeviceInfo device) {
    final isConnecting = _hardwareBridge.isBluetoothConnecting;
    final isLoading = _hardwareBridge.isLoadingPairedDevices;
    final isThisConnected = _hardwareBridge.isBluetoothConnected &&
        _hardwareBridge.connectedDeviceAddress == device.address;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 8.0),
      decoration: BoxDecoration(
        color: isThisConnected
            ? const Color(0xFF10B981).withOpacity(0.10)
            : Colors.white.withOpacity(0.03),
        borderRadius: BorderRadius.circular(12.0),
        border: Border.all(
          color: isThisConnected
              ? const Color(0xFF10B981).withOpacity(0.45)
              : Colors.white.withOpacity(0.08),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        device.name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFFF8FAFC),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (device.isHcModule) ...[
                      const SizedBox(width: 6.0),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6.0, vertical: 2.0),
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981).withOpacity(0.18),
                          borderRadius: BorderRadius.circular(6.0),
                          border: Border.all(color: const Color(0xFF10B981).withOpacity(0.45)),
                        ),
                        child: const Text(
                          'HC',
                          style: TextStyle(
                            color: Color(0xFF34D399),
                            fontSize: 10.0,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2.0),
                Text(
                  device.address,
                  style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11.0),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8.0),
          if (isThisConnected)
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFF87171),
                side: BorderSide(color: const Color(0xFFF87171).withOpacity(0.45)),
                padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 6.0),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10.0),
                ),
              ),
              onPressed: isConnecting
                  ? null
                  : () => unawaited(_hardwareBridge.disconnectBluetooth()),
              child: const Text(
                'Disconnect',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
              ),
            )
          else
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF10B981).withOpacity(0.20),
                foregroundColor: const Color(0xFF34D399),
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 6.0),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10.0),
                  side: BorderSide(color: const Color(0xFF10B981).withOpacity(0.45)),
                ),
              ),
              onPressed: (isConnecting || isLoading)
                  ? null
                  : () => unawaited(
                        _hardwareBridge.connectBluetooth(
                          device.address,
                          name: device.name,
                        ),
                      ),
              child: const Text(
                'Connect',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
              ),
            ),
        ],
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

          SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 430.0),
                child: Column(
                  children: [
                    // -------------------------------------------------------------
                    // HEADER: "HVASSI" + "Simulation Mode" + "EN | AR" + Latency
                    // -------------------------------------------------------------
                    _buildTopHeader(isArabic),

                    // -------------------------------------------------------------
                    // SWIPEABLE 2-PAGE HUB:
                    //   Page 0: Clean 2x2 Glassmorphic Appliance Grid
                    //   Page 1: Custom Scenes, Voice Command Guide & Serial Console
                    // -------------------------------------------------------------
                    Expanded(
                      child: PageView(
                        controller: _pageController,
                        physics: const BouncingScrollPhysics(),
                        onPageChanged: (index) {
                          setState(() {
                            _currentPage = index;
                          });
                        },
                        children: [
                          SingleChildScrollView(
                            physics: const BouncingScrollPhysics(),
                            padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 8.0),
                            child: Column(
                              children: [
                                const SizedBox(height: 6.0),
                                VirtualArduinoBoard(
                                  bridge: _hardwareBridge,
                                  onInteraction: () => _feedbackService.triggerHaptic(),
                                ),
                              ],
                            ),
                          ),
                          AutomationLabPage(
                            bridge: _hardwareBridge,
                            customScenes: _customScenes,
                            onSaveScene: _saveCustomScene,
                            onDeleteScene: _deleteCustomScene,
                            onRunTokens: _runSceneTokens,
                          ),
                        ],
                      ),
                    ),

                    // Subtle 2-dot page indicator (tappable for desktop mouse users too).
                    _buildPageIndicator(),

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

  Widget _buildPageIndicator() {
    return Padding(
      padding: const EdgeInsets.only(top: 4.0, bottom: 2.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _buildPageDot(0, 'Home'),
          const SizedBox(width: 8.0),
          _buildPageDot(1, 'Lab & Commands'),
        ],
      ),
    );
  }

  Widget _buildPageDot(int index, String tooltip) {
    final active = _currentPage == index;
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: () {
          _pageController.animateToPage(
            index,
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
          );
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: active ? 20.0 : 7.0,
          height: 7.0,
          decoration: BoxDecoration(
            color: active ? const Color(0xFF5CE1E6) : Colors.white.withOpacity(0.22),
            borderRadius: BorderRadius.circular(999.0),
          ),
        ),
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
          const SizedBox(height: 8.0),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (_feedbackService.voiceReplyEnabled) ...[
                Container(
                  margin: const EdgeInsets.only(right: 6.0),
                  padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
                  decoration: BoxDecoration(
                    color: const Color(0xFF5CE1E6).withOpacity(0.10),
                    borderRadius: BorderRadius.circular(999.0),
                    border: Border.all(color: const Color(0xFF5CE1E6).withOpacity(0.35)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.volume_up_rounded, size: 12.0, color: Color(0xFF5CE1E6)),
                      SizedBox(width: 4.0),
                      Text(
                        'TTS',
                        style: TextStyle(
                          color: Color(0xFFCBD5E1),
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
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

  Widget _buildBottomVoiceHero(bool isListening, bool isArabic) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16.0, 4.0, 16.0, 16.0),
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
            height: 116.0,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: _buildSideWaveform(isListening, reverse: true),
                  ),
                ),
                const SizedBox(width: 8.0),
                GestureDetector(
                  onTap: () async {
                    if (!_speechService.isListening) {
                      await _feedbackService.stopSpeaking();
                    }
                    await _speechService.toggleListening();
                  },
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
                          child: const Center(
                            child: Icon(
                              Icons.mic_rounded,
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
