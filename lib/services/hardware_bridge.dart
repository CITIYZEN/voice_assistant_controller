// Imports asynchronous tools for handling timers and future callbacks.
import 'dart:async';
// Imports Flutter material library for Color classes and ChangeNotifier base class.
import 'package:flutter/material.dart';
// Imports Flutter services for MethodChannel communication with native Android Bluetooth SPP.
import 'package:flutter/services.dart';
// Imports the HTTP client package for transmitting commands to ESP32 Wi-Fi bridge.
import 'package:http/http.dart' as http;

// Enumeration defining the operational mode of the hardware bridge.
enum BridgeMode {
  // Standalone simulation mode with zero physical hardware dependencies.
  simulation,
  // Hardware transmission mode for real Arduino / ESP32 modules.
  hardware,
}

// Enumeration defining the physical communication transport used in Hardware Mode.
enum HardwareTransport {
  // Bluetooth Classic SPP (Serial Port Profile) for HC-05 / HC-06 modules.
  bluetooth,
  // Local Wi-Fi HTTP REST API for ESP32 microcontrollers.
  wifiHttp,
}

// Enumeration representing the active color or animated pattern of the RGB LED.
enum RgbMode {
  // LED extinguished (black).
  off,
  // Solid vibrant Red.
  red,
  // Solid vibrant Green.
  green,
  // Solid vibrant Blue.
  blue,
  // Solid ambient White.
  white,
  // Dynamic color cycling rainbow party mode.
  cycle,
}

// Model representing a single serial communication entry for the live monitor.
class SerialLogEntry {
  // Timestamp when the communication event occurred.
  final DateTime timestamp;

  // Transmission direction: 'TX' (outgoing), 'RX' (incoming), or 'SYS' (system message).
  final String direction;

  // The actual serial string payload sent or received.
  final String message;

  // Constructor initializing all fields of the serial log entry.
  SerialLogEntry({
    // Sets timestamp.
    required this.timestamp,
    // Sets direction.
    required this.direction,
    // Sets message content.
    required this.message,
  });

  // Formats time into a clean HH:mm:ss.SSS timestamp string.
  String get formattedTime {
    // Extracts hour string padded with leading zero.
    final h = timestamp.hour.toString().padLeft(2, '0');
    // Extracts minute string padded with leading zero.
    final m = timestamp.minute.toString().padLeft(2, '0');
    // Extracts second string padded with leading zero.
    final s = timestamp.second.toString().padLeft(2, '0');
    // Extracts millisecond string padded with three digits.
    final ms = timestamp.millisecond.toString().padLeft(3, '0');
    // Combines parts into standard serial console timestamp format.
    return '$h:$m:$s.$ms';
  }
}

// Model representing a bonded Classic Bluetooth device (such as HC-05 or HC-06).
class BluetoothDeviceInfo {
  // Display name advertised by the Bluetooth device.
  final String name;

  // Hardware MAC address of the Bluetooth device.
  final String address;

  // True when the device name identifies an HC-05 or HC-06 SPP module.
  final bool isHcModule;

  const BluetoothDeviceInfo({
    required this.name,
    required this.address,
    this.isHcModule = false,
  });

  factory BluetoothDeviceInfo.fromMap(Map<dynamic, dynamic> map) {
    final rawName = map['name']?.toString().trim();
    final safeName =
        (rawName != null && rawName.isNotEmpty) ? rawName : 'Unknown Device';
    final safeAddress = map['address']?.toString().trim() ?? '';
    return BluetoothDeviceInfo(
      name: safeName,
      address: safeAddress,
      isHcModule: map['isHcModule'] == true,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BluetoothDeviceInfo &&
        other.name == name &&
        other.address == address &&
        other.isHcModule == isHcModule;
  }

  @override
  int get hashCode => Object.hash(name, address, isHcModule);
}

// Snapshot of last-active hardware state reported by the Arduino STATUS command.
class HardwareStateSnapshot {
  final bool relay1On;
  final bool relay2On;
  final bool relay3On;
  final RgbMode rgbMode;

  const HardwareStateSnapshot({
    required this.relay1On,
    required this.relay2On,
    required this.relay3On,
    required this.rgbMode,
  });

  // Parses "STATE:R1=<0|1>,R2=<0|1>,R3=<0|1>,RGB=<OFF|RED|GREEN|BLUE|WHITE|CYCLE>".
  static HardwareStateSnapshot? tryParse(String line) {
    final trimmed = line.trim();
    if (!trimmed.toUpperCase().startsWith('STATE:')) {
      return null;
    }

    final payload = trimmed.substring(6).trim();
    if (payload.isEmpty) return null;

    bool? r1;
    bool? r2;
    bool? r3;
    RgbMode? rgb;

    for (final rawPair in payload.split(',')) {
      final pair = rawPair.trim();
      final eqIndex = pair.indexOf('=');
      if (eqIndex <= 0 || eqIndex == pair.length - 1) {
        return null;
      }

      final key = pair.substring(0, eqIndex).trim().toUpperCase();
      final value = pair.substring(eqIndex + 1).trim().toUpperCase();

      switch (key) {
        case 'R1':
          if (value == '1') {
            r1 = true;
          } else if (value == '0') {
            r1 = false;
          } else {
            return null;
          }
          break;
        case 'R2':
          if (value == '1') {
            r2 = true;
          } else if (value == '0') {
            r2 = false;
          } else {
            return null;
          }
          break;
        case 'R3':
          if (value == '1') {
            r3 = true;
          } else if (value == '0') {
            r3 = false;
          } else {
            return null;
          }
          break;
        case 'RGB':
          switch (value) {
            case 'OFF':
              rgb = RgbMode.off;
              break;
            case 'RED':
              rgb = RgbMode.red;
              break;
            case 'GREEN':
              rgb = RgbMode.green;
              break;
            case 'BLUE':
              rgb = RgbMode.blue;
              break;
            case 'WHITE':
              rgb = RgbMode.white;
              break;
            case 'CYCLE':
              rgb = RgbMode.cycle;
              break;
            default:
              return null;
          }
          break;
        default:
          break;
      }
    }

    if (r1 == null || r2 == null || r3 == null || rgb == null) {
      return null;
    }

    return HardwareStateSnapshot(
      relay1On: r1,
      relay2On: r2,
      relay3On: r3,
      rgbMode: rgb,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is HardwareStateSnapshot &&
        other.relay1On == relay1On &&
        other.relay2On == relay2On &&
        other.relay3On == relay3On &&
        other.rgbMode == rgbMode;
  }

  @override
  int get hashCode => Object.hash(relay1On, relay2On, relay3On, rgbMode);
}

// HardwareBridge manages state synchronization, serial logging, and communication routing.
class HardwareBridge extends ChangeNotifier {
  // Native Android MethodChannel name for Classic Bluetooth SPP.
  static const String bluetoothChannelName =
      'com.citiyzen.voice_assistant_controller/bluetooth';

  // Shared MethodChannel instance communicating with MainActivity.kt.
  static const MethodChannel _bluetoothChannel =
      MethodChannel(bluetoothChannelName);

  // Tracks the latest HardwareBridge instance owning the incoming MethodChannel handler.
  static HardwareBridge? _activeHandlerOwner;

  // Active operational mode (defaults to simulation mode for out-of-the-box operation).
  BridgeMode _mode = BridgeMode.simulation;

  // Active hardware transport for hardware mode (defaults to Wi-Fi HTTP).
  HardwareTransport _transport = HardwareTransport.wifiHttp;

  // Configurable IP address of the target ESP32 Wi-Fi smart controller.
  String _esp32IpAddress = '192.168.4.1';

  // Configurable port number for the ESP32 HTTP server.
  int _esp32Port = 80;

  // Bonded Classic Bluetooth devices returned by native Android.
  List<BluetoothDeviceInfo> _pairedDevices = const [];

  // Native Classic Bluetooth SPP link state.
  bool _isBluetoothConnected = false;
  bool _isBluetoothConnecting = false;
  bool _isLoadingPairedDevices = false;
  bool _isRequestingPermissions = false;
  int _connectGeneration = 0;
  String? _connectedDeviceName;
  String? _connectedDeviceAddress;
  String? _bluetoothError;

  // Current power state of Relay 1 (Living Room Light - Pin D7).
  bool _relay1On = false;

  // Current power state of Relay 2 (Cooling Fan - Pin D8).
  bool _relay2On = false;

  // Current power state of Relay 3 (Smart Plug / TV - Pin D9).
  bool _relay3On = false;

  // Current color state of the virtual RGB LED.
  RgbMode _rgbMode = RgbMode.off;

  // Transient TX LED blink indicator flag for the virtual Arduino board.
  bool _txBlinking = false;

  // Transient RX LED blink indicator flag for the virtual Arduino board.
  bool _rxBlinking = false;

  // Active timers for TX/RX LED pulse indicators.
  Timer? _txPulseTimer;
  Timer? _rxPulseTimer;

  // Tracks whether dispose() has been called to guard async continuations.
  bool _disposed = false;

  // History list of serial monitor log entries.
  final List<SerialLogEntry> _serialLogs = [];

  // Broadcast stream emitting parsed Arduino STATE snapshots for UI synchronization.
  final StreamController<HardwareStateSnapshot> _stateUpdateController =
      StreamController<HardwareStateSnapshot>.broadcast();

  // Most recently parsed hardware state snapshot from an Arduino STATE: line.
  HardwareStateSnapshot? _lastSyncedState;

  // Maximum number of entries kept in memory to prevent performance degradation.
  static const int _maxLogHistory = 300;

  // Constructor adding initial startup greeting to the serial monitor log.
  HardwareBridge() {
    try {
      _activeHandlerOwner = this;
      _bluetoothChannel.setMethodCallHandler(_handleBluetoothMethodCall);
    } catch (_) {
      // Safe fallback when instantiated before a Flutter binding is initialized.
    }
    // Appends initial system announcement log.
    _addLog('SYS', 'HVASSI Hardware Bridge initialized. Simulation Mode ACTIVE (9600 Baud).');
  }

  // Getter for current operating mode.
  BridgeMode get mode => _mode;

  // Getter for current hardware transport protocol.
  HardwareTransport get transport => _transport;

  // Getter for ESP32 IP address.
  String get esp32IpAddress => _esp32IpAddress;

  // Getter for ESP32 Port.
  int get esp32Port => _esp32Port;

  // Getter for Relay 1 (Light) power state.
  bool get relay1On => _relay1On;

  // Getter for Relay 2 (Fan) power state.
  bool get relay2On => _relay2On;

  // Getter for Relay 3 (Plug/TV) power state.
  bool get relay3On => _relay3On;

  // Getter for active RGB mode.
  RgbMode get rgbMode => _rgbMode;

  // Getter for TX activity LED state.
  bool get txBlinking => _txBlinking;

  // Getter for RX activity LED state.
  bool get rxBlinking => _rxBlinking;

  // Getter providing unmodifiable view of serial log entries.
  List<SerialLogEntry> get serialLogs => List.unmodifiable(_serialLogs);

  // Getter providing unmodifiable view of bonded Classic Bluetooth devices.
  List<BluetoothDeviceInfo> get pairedDevices => List.unmodifiable(_pairedDevices);

  // Getter for active Bluetooth SPP connection state.
  bool get isBluetoothConnected => _isBluetoothConnected;

  // Getter indicating an active Bluetooth connection attempt.
  bool get isBluetoothConnecting => _isBluetoothConnecting;

  // Getter indicating bonded Bluetooth device discovery is in progress.
  bool get isLoadingPairedDevices => _isLoadingPairedDevices;

  // Getter for currently connected Bluetooth device name.
  String? get connectedDeviceName => _connectedDeviceName;

  // Getter for currently connected Bluetooth device MAC address.
  String? get connectedDeviceAddress => _connectedDeviceAddress;

  // Getter for the latest Bluetooth error or permission message.
  String? get bluetoothError => _bluetoothError;

  // Broadcast stream emitting parsed Arduino STATE:... updates on reconnect or STATUS response.
  Stream<HardwareStateSnapshot> get stateUpdates => _stateUpdateController.stream;

  // Getter for the most recently parsed Arduino STATE snapshot.
  HardwareStateSnapshot? get lastSyncedState => _lastSyncedState;

  // Syncs local relay and RGB states from an Arduino STATE snapshot without sending commands back.
  void applySyncedState(HardwareStateSnapshot state) {
    if (_disposed) return;

    final changed = _relay1On != state.relay1On ||
        _relay2On != state.relay2On ||
        _relay3On != state.relay3On ||
        _rgbMode != state.rgbMode;

    _relay1On = state.relay1On;
    _relay2On = state.relay2On;
    _relay3On = state.relay3On;
    _rgbMode = state.rgbMode;
    _lastSyncedState = state;

    if (changed) {
      notifyListeners();
    }
  }

  // Handles incoming MethodChannel callbacks from MainActivity.kt.
  Future<dynamic> _handleBluetoothMethodCall(MethodCall call) async {
    if (_disposed) return null;

    switch (call.method) {
      case 'onBluetoothRx':
        final args = call.arguments;
        final line = args is Map ? (args['line']?.toString().trim() ?? '') : '';
        if (line.isNotEmpty) {
          _triggerRxPulse();
          _addLog('RX', '[RX <- Arduino]: "$line"');
          final parsedState = HardwareStateSnapshot.tryParse(line);
          if (parsedState != null) {
            applySyncedState(parsedState);
            if (!_stateUpdateController.isClosed) {
              _stateUpdateController.add(parsedState);
            }
          }
        }
        return null;

      case 'onBluetoothDisconnected':
        final args = call.arguments;
        final rawName = args is Map ? args['name']?.toString().trim() : null;
        final name = (rawName != null && rawName.isNotEmpty) ? rawName : null;
        final rawReason = args is Map ? args['reason']?.toString().trim() : null;
        final reason = (rawReason != null && rawReason.isNotEmpty)
            ? rawReason
            : 'Connection lost';

        if (!_isBluetoothConnected &&
            !_isBluetoothConnecting &&
            _connectedDeviceAddress == null) {
          return null;
        }

        _isBluetoothConnected = false;
        _isBluetoothConnecting = false;
        _connectedDeviceName = null;
        _connectedDeviceAddress = null;
        _bluetoothError = reason;
        _addLog(
          'SYS',
          '[Bluetooth Bridge]: Disconnected${name != null ? " from $name" : ""} ($reason).',
        );
        notifyListeners();
        return null;

      default:
        return null;
    }
  }

  // Requests Android runtime Bluetooth permissions via MainActivity.kt.
  Future<bool> requestBluetoothPermissions() async {
    if (_disposed ||
        _isRequestingPermissions ||
        _isLoadingPairedDevices ||
        _isBluetoothConnecting) {
      return false;
    }

    _isRequestingPermissions = true;
    try {
      final granted =
          await _bluetoothChannel.invokeMethod<bool>('requestPermissions') ==
              true;
      if (_disposed) return false;

      if (granted) {
        _bluetoothError = null;
        notifyListeners();
        return true;
      } else {
        _bluetoothError = 'Bluetooth permission denied.';
        _addLog('SYS', '[Bluetooth Bridge]: $_bluetoothError');
        notifyListeners();
        return false;
      }
    } on PlatformException catch (e) {
      if (_disposed) return false;
      final msg = e.message?.trim();
      _bluetoothError = (msg != null && msg.isNotEmpty)
          ? msg
          : 'Bluetooth permission denied.';
      _addLog('SYS', '[Bluetooth Bridge]: $_bluetoothError');
      notifyListeners();
      return false;
    } on MissingPluginException {
      if (_disposed) return false;
      _bluetoothError = null;
      _addLog(
        'SYS',
        '[Bluetooth Bridge]: Native Bluetooth channel unavailable.',
      );
      notifyListeners();
      return false;
    } finally {
      _isRequestingPermissions = false;
    }
  }

  // Loads bonded Classic Bluetooth devices (HC-05 / HC-06 prioritized) from native Android.
  Future<List<BluetoothDeviceInfo>> refreshPairedDevices() async {
    if (_disposed) return const [];
    if (_isLoadingPairedDevices ||
        _isRequestingPermissions ||
        _isBluetoothConnecting) {
      return pairedDevices;
    }

    _isLoadingPairedDevices = true;
    _bluetoothError = null;
    notifyListeners();

    try {
      final rawList =
          await _bluetoothChannel.invokeMethod<List<dynamic>>('getPairedDevices');
      if (_disposed) return const [];

      final devices = <BluetoothDeviceInfo>[];
      if (rawList != null) {
        for (final item in rawList) {
          if (item is Map) {
            final info = BluetoothDeviceInfo.fromMap(item);
            if (info.address.isNotEmpty) {
              devices.add(info);
            }
          }
        }
      }
      _pairedDevices = devices;
      _bluetoothError = null;
      _addLog(
        'SYS',
        '[Bluetooth Bridge]: Found ${_pairedDevices.length} paired Bluetooth device(s).',
      );
    } on PlatformException catch (e) {
      if (_disposed) return const [];
      _pairedDevices = const [];
      final msg = e.message?.trim();
      _bluetoothError = (msg != null && msg.isNotEmpty)
          ? msg
          : 'Failed to load paired Bluetooth devices.';
      _addLog('SYS', '[Bluetooth Bridge Error]: $_bluetoothError');
    } on MissingPluginException {
      if (_disposed) return const [];
      _pairedDevices = const [];
      _bluetoothError = null;
      _addLog(
        'SYS',
        '[Bluetooth Bridge]: Native Bluetooth channel unavailable.',
      );
    } finally {
      if (!_disposed) {
        _isLoadingPairedDevices = false;
        notifyListeners();
      }
    }

    return _disposed ? const [] : pairedDevices;
  }

  // Connects to a bonded Classic Bluetooth device over RFCOMM SPP.
  Future<bool> connectBluetooth(String address, {String? name}) async {
    if (_disposed) return false;

    final trimmedAddress = address.trim();
    if (trimmedAddress.isEmpty) {
      _bluetoothError = 'Missing Bluetooth device MAC address.';
      notifyListeners();
      return false;
    }

    if (_isBluetoothConnecting ||
        _isLoadingPairedDevices ||
        _isRequestingPermissions) {
      return false;
    }

    final generation = ++_connectGeneration;
    _isBluetoothConnecting = true;
    _bluetoothError = null;
    notifyListeners();

    try {
      final result = await _bluetoothChannel.invokeMethod<Map<dynamic, dynamic>>(
        'connect',
        {'address': trimmedAddress},
      );

      if (_disposed || generation != _connectGeneration) {
        if (result != null && result['connected'] == true) {
          try {
            unawaited(
              _bluetoothChannel
                  .invokeMethod<bool>('disconnect')
                  .then<bool>((value) => value ?? false)
                  .catchError((_) => false),
            );
          } catch (_) {}
        }
        return false;
      }

      if (result != null && result['connected'] == true) {
        _isBluetoothConnected = true;
        final resName = result['name']?.toString().trim();
        final fallbackName = name?.trim();
        _connectedDeviceName = (resName != null && resName.isNotEmpty)
            ? resName
            : ((fallbackName != null && fallbackName.isNotEmpty)
                ? fallbackName
                : trimmedAddress);
        final resAddress = result['address']?.toString().trim();
        _connectedDeviceAddress = (resAddress != null && resAddress.isNotEmpty)
            ? resAddress
            : trimmedAddress;
        _bluetoothError = null;
        _addLog(
          'SYS',
          '[Bluetooth Bridge]: Connected to $_connectedDeviceName ($_connectedDeviceAddress) via SPP.',
        );
        await _sendStatusQuery(generation);
        return true;
      } else {
        _isBluetoothConnected = false;
        _connectedDeviceName = null;
        _connectedDeviceAddress = null;
        _bluetoothError = 'Bluetooth connection failed.';
        _addLog('SYS', '[Bluetooth Bridge Error]: $_bluetoothError');
        return false;
      }
    } on PlatformException catch (e) {
      if (!_disposed && generation == _connectGeneration) {
        _isBluetoothConnected = false;
        _connectedDeviceName = null;
        _connectedDeviceAddress = null;
        final msg = e.message?.trim();
        _bluetoothError = (msg != null && msg.isNotEmpty)
            ? msg
            : 'Failed to connect to $trimmedAddress.';
        _addLog('SYS', '[Bluetooth Bridge Error]: $_bluetoothError');
      }
      return false;
    } on MissingPluginException {
      if (!_disposed && generation == _connectGeneration) {
        _isBluetoothConnected = false;
        _connectedDeviceName = null;
        _connectedDeviceAddress = null;
        _bluetoothError = null;
        _addLog(
          'SYS',
          '[Bluetooth Bridge]: Native Bluetooth channel unavailable.',
        );
      }
      return false;
    } finally {
      if (!_disposed && generation == _connectGeneration) {
        _isBluetoothConnecting = false;
        notifyListeners();
      }
    }
  }

  // Closes any active Classic Bluetooth SPP connection.
  Future<void> disconnectBluetooth() async {
    if (_disposed) return;

    ++_connectGeneration;
    try {
      await _bluetoothChannel.invokeMethod<bool>('disconnect');
    } on MissingPluginException {
      // Safe no-op in unit/widget tests without native plugin handler.
    } on PlatformException {
      // Ensure local connection state still clears cleanly.
    }

    if (_disposed) return;
    _isBluetoothConnected = false;
    _isBluetoothConnecting = false;
    _connectedDeviceName = null;
    _connectedDeviceAddress = null;
    _bluetoothError = null;
    _addLog('SYS', '[Bluetooth Bridge]: Disconnected.');
    notifyListeners();
  }

  // Synchronizes local connection state with the native Android RFCOMM socket.
  Future<bool> syncBluetoothStatus() async {
    if (_disposed || _isBluetoothConnecting) {
      return _isBluetoothConnected;
    }

    final generation = _connectGeneration;
    try {
      final result = await _bluetoothChannel
          .invokeMethod<Map<dynamic, dynamic>>('getConnectionStatus');
      if (_disposed ||
          _isBluetoothConnecting ||
          generation != _connectGeneration) {
        return _isBluetoothConnected;
      }

      if (result != null) {
        final wasConnected = _isBluetoothConnected;
        final connected = result['connected'] == true;
        _isBluetoothConnected = connected;
        if (connected) {
          final resName = result['name']?.toString().trim();
          final resAddress = result['address']?.toString().trim();
          _connectedDeviceName = (resName != null && resName.isNotEmpty)
              ? resName
              : resAddress;
          _connectedDeviceAddress =
              (resAddress != null && resAddress.isNotEmpty) ? resAddress : null;
          _bluetoothError = null;
        } else {
          _connectedDeviceName = null;
          _connectedDeviceAddress = null;
        }
        notifyListeners();
        if (!wasConnected && connected) {
          await _sendStatusQuery(generation);
        }
      }
    } on MissingPluginException {
      // Safe no-op in unit/widget tests without native plugin handler.
    } on PlatformException {
      // Safe no-op if native query fails transiently.
    }

    return _isBluetoothConnected;
  }

  // Sends STATUS\n over Bluetooth SPP to retrieve last-active relay/RGB states from Arduino.
  Future<void> _sendStatusQuery(int generation) async {
    if (_disposed || !_isBluetoothConnected || generation != _connectGeneration) {
      return;
    }

    try {
      _addLog('TX', '[TX -> Arduino]: "STATUS\\n"');
      _triggerTxPulse();
      await _bluetoothChannel.invokeMethod<int>(
        'send',
        {'payload': 'STATUS\n'},
      );
    } on PlatformException catch (e) {
      if (_disposed || generation != _connectGeneration) return;
      final msg = e.message?.trim();
      _addLog(
        'SYS',
        '[Bluetooth Bridge]: Status sync query failed${(msg != null && msg.isNotEmpty) ? " ($msg)" : ""}.',
      );
    } on MissingPluginException {
      // Safe no-op in unit/widget tests without native plugin handler.
    }
  }

  // Switches between Simulation Mode and Hardware Mode.
  void setMode(BridgeMode newMode) {
    // Checks if mode changed.
    if (_mode != newMode) {
      // Updates mode.
      _mode = newMode;
      // Logs the mode change event to the serial console.
      _addLog('SYS', 'Operating Mode switched to: ${_mode == BridgeMode.simulation ? "SIMULATION" : "HARDWARE"}');
      // Notifies listeners to update UI representations.
      notifyListeners();
    }
  }

  // Configures the active physical hardware communication transport.
  void setTransport(HardwareTransport newTransport) {
    // Updates transport selection.
    _transport = newTransport;
    // Logs transport selection.
    _addLog('SYS', 'Hardware Transport set to: ${_transport == HardwareTransport.wifiHttp ? "ESP32 Wi-Fi HTTP" : "Bluetooth Classic HC-05"}');
    // Notifies UI listeners.
    notifyListeners();
  }

  // Updates the target ESP32 Wi-Fi IP address.
  void setEsp32Ip(String ip, [int port = 80]) {
    // Updates IP.
    _esp32IpAddress = ip.trim();
    // Updates port.
    _esp32Port = port;
    // Logs configuration change.
    _addLog('SYS', 'ESP32 endpoint updated to http://$_esp32IpAddress:$_esp32Port/command');
    // Notifies listeners.
    notifyListeners();
  }

  // Main entry point to transmit a serial command token to the smart home system.
  Future<void> sendCommand(String token) async {
    if (_disposed) return;

    // Formats display payload with escaped newline symbol for visual console readability.
    final displayPayload = '$token\\n';

    // Logs outgoing TX message to serial monitor.
    _addLog('TX', '[TX -> Arduino]: "$displayPayload"');

    // Triggers visual TX LED pulse on the virtual Arduino board.
    _triggerTxPulse();

    // Routes command execution according to active operational mode.
    if (_mode == BridgeMode.simulation) {
      // Executes virtual command simulation.
      await _executeSimulation(token);
    } else {
      // Dispatches command to real hardware module with true UART newline byte.
      await _executeHardware(token);
    }
  }

  // Executes command simulation by updating virtual board state and issuing simulated ACK.
  Future<void> _executeSimulation(String token) async {
    if (_disposed) return;

    // Simulates realistic 25-millisecond microcontroller UART reception latency.
    await Future.delayed(const Duration(milliseconds: 25));
    if (_disposed) return;

    // String holding the simulated Arduino acknowledgment response.
    String ackResponse;

    // Evaluates token to update virtual hardware state and formulate response.
    switch (token) {
      // Relay 1 (Light) ON
      case 'R1_ON':
        _relay1On = true;
        ackResponse = 'ACK: Relay 1 ON';
        break;

      // Relay 1 (Light) OFF
      case 'R1_OFF':
        _relay1On = false;
        ackResponse = 'ACK: Relay 1 OFF';
        break;

      // Relay 2 (Fan) ON
      case 'R2_ON':
        _relay2On = true;
        ackResponse = 'ACK: Relay 2 ON';
        break;

      // Relay 2 (Fan) OFF
      case 'R2_OFF':
        _relay2On = false;
        ackResponse = 'ACK: Relay 2 OFF';
        break;

      // Relay 3 (Plug/TV) ON
      case 'R3_ON':
        _relay3On = true;
        ackResponse = 'ACK: Relay 3 ON';
        break;

      // Relay 3 (Plug/TV) OFF
      case 'R3_OFF':
        _relay3On = false;
        ackResponse = 'ACK: Relay 3 OFF';
        break;

      // RGB Red
      case 'RGB_RED':
        _rgbMode = RgbMode.red;
        ackResponse = 'ACK: RGB RED';
        break;

      // RGB Green
      case 'RGB_GREEN':
        _rgbMode = RgbMode.green;
        ackResponse = 'ACK: RGB GREEN';
        break;

      // RGB Blue
      case 'RGB_BLUE':
        _rgbMode = RgbMode.blue;
        ackResponse = 'ACK: RGB BLUE';
        break;

      // RGB White
      case 'RGB_WHITE':
        _rgbMode = RgbMode.white;
        ackResponse = 'ACK: RGB WHITE';
        break;

      // RGB Party Mode Cycle
      case 'RGB_CYCLE':
        _rgbMode = RgbMode.cycle;
        ackResponse = 'ACK: RGB CYCLE';
        break;

      // RGB Turn Off
      case 'RGB_OFF':
        _rgbMode = RgbMode.off;
        ackResponse = 'ACK: RGB OFF';
        break;

      // Master All Devices ON
      case 'ALL_ON':
        _relay1On = true;
        _relay2On = true;
        _relay3On = true;
        _rgbMode = RgbMode.white;
        ackResponse = 'ACK: ALL RELAYS ON';
        break;

      // Master All Devices OFF
      case 'ALL_OFF':
        _relay1On = false;
        _relay2On = false;
        _relay3On = false;
        _rgbMode = RgbMode.off;
        ackResponse = 'ACK: ALL RELAYS OFF';
        break;

      // Default handler for unrecognized commands
      default:
        ackResponse = 'ERR: Unknown Token "$token"';
        break;
    }

    // Triggers visual RX LED pulse on the virtual Arduino board.
    _triggerRxPulse();

    // Logs simulated Arduino acknowledgment to the live serial monitor.
    _addLog('RX', '[RX <- Arduino]: "$ackResponse"');

    // Notifies UI widgets to refresh their visual indicators immediately.
    notifyListeners();
  }

  // Dispatches command to physical hardware module via Wi-Fi HTTP or Bluetooth SPP.
  Future<void> _executeHardware(String token) async {
    if (_disposed) return;

    // Optimistically mirrors state on virtual dashboard immediately so UI switches update instantaneously.
    _mirrorStateLocally(token);

    // True UART newline byte payload for physical microcontroller serial streams.
    final rawHardwarePayload = '$token\n';

    // If using Wi-Fi HTTP transport to talk with ESP32:
    if (_transport == HardwareTransport.wifiHttp) {
      // Constructs endpoint URI for the ESP32 REST server.
      final url = Uri.parse('http://$_esp32IpAddress:$_esp32Port/command');

      try {
        // Sends HTTP POST request with command payload with responsive 800ms timeout.
        final response = await http.post(
          url,
          headers: {'Content-Type': 'application/x-www-form-urlencoded'},
          body: {'cmd': token},
        ).timeout(const Duration(milliseconds: 800));
        if (_disposed) return;

        // Triggers RX LED pulse upon receiving response.
        _triggerRxPulse();

        // Checks if microcontroller returned successful 200 OK status.
        if (response.statusCode == 200) {
          // Logs hardware response body to serial monitor.
          _addLog('RX', '[RX <- ESP32]: "${response.body.trim()}"');
        } else {
          // Logs non-200 HTTP status response.
          _addLog('RX', '[RX <- ESP32]: "HTTP Error ${response.statusCode}"');
        }
      } catch (e) {
        if (_disposed) return;
        // Logs network connection or timeout exception.
        _addLog('SYS', '[Bridge Network Error]: Cannot reach $url ($e)');
      }
    } else {
      // Bluetooth Classic HC-05 / HC-06 SPP branch.
      if (!_isBluetoothConnected) {
        _addLog(
          'SYS',
          '[Bluetooth Bridge]: Not connected to HC-05 / HC-06. Connect in Hub Settings to send "$token".',
        );
        return;
      }

      try {
        await _bluetoothChannel.invokeMethod<int>(
          'send',
          {'payload': rawHardwarePayload},
        );
      } on PlatformException catch (e) {
        if (_disposed) return;
        if (e.code == 'NOT_CONNECTED' || e.code == 'SEND_FAILED') {
          _isBluetoothConnected = false;
          _connectedDeviceName = null;
          _connectedDeviceAddress = null;
        }
        final msg = e.message?.trim();
        _bluetoothError = (msg != null && msg.isNotEmpty)
            ? msg
            : 'Bluetooth send failed.';
        _addLog('SYS', '[Bluetooth Bridge Error]: $_bluetoothError');
        notifyListeners();
      } on MissingPluginException {
        if (_disposed) return;
        _addLog(
          'SYS',
          '[Bluetooth Bridge]: Native Bluetooth channel unavailable.',
        );
      }
    }
  }

  // Internal helper to update dashboard state flags when hardware acknowledgment occurs.
  void _mirrorStateLocally(String token) {
    if (token == 'R1_ON') _relay1On = true;
    if (token == 'R1_OFF') _relay1On = false;
    if (token == 'R2_ON') _relay2On = true;
    if (token == 'R2_OFF') _relay2On = false;
    if (token == 'R3_ON') _relay3On = true;
    if (token == 'R3_OFF') _relay3On = false;
    if (token == 'RGB_RED') _rgbMode = RgbMode.red;
    if (token == 'RGB_GREEN') _rgbMode = RgbMode.green;
    if (token == 'RGB_BLUE') _rgbMode = RgbMode.blue;
    if (token == 'RGB_WHITE') _rgbMode = RgbMode.white;
    if (token == 'RGB_CYCLE') _rgbMode = RgbMode.cycle;
    if (token == 'RGB_OFF') _rgbMode = RgbMode.off;
    if (token == 'ALL_ON') {
      _relay1On = true;
      _relay2On = true;
      _relay3On = true;
      _rgbMode = RgbMode.white;
    }
    if (token == 'ALL_OFF') {
      _relay1On = false;
      _relay2On = false;
      _relay3On = false;
      _rgbMode = RgbMode.off;
    }
    notifyListeners();
  }

  // Manual interactive switch to toggle a specific relay from the UI dashboard.
  void toggleRelay(int relayNumber) {
    // Toggles Relay 1.
    if (relayNumber == 1) {
      sendCommand(_relay1On ? 'R1_OFF' : 'R1_ON');
    }
    // Toggles Relay 2.
    else if (relayNumber == 2) {
      sendCommand(_relay2On ? 'R2_OFF' : 'R2_ON');
    }
    // Toggles Relay 3.
    else if (relayNumber == 3) {
      sendCommand(_relay3On ? 'R3_OFF' : 'R3_ON');
    }
  }

  // Manual interactive selector to change the RGB LED mode from the UI.
  void setRgb(RgbMode mode) {
    // Maps selected enum to corresponding serial token.
    switch (mode) {
      case RgbMode.red:
        sendCommand('RGB_RED');
        break;
      case RgbMode.green:
        sendCommand('RGB_GREEN');
        break;
      case RgbMode.blue:
        sendCommand('RGB_BLUE');
        break;
      case RgbMode.white:
        sendCommand('RGB_WHITE');
        break;
      case RgbMode.cycle:
        sendCommand('RGB_CYCLE');
        break;
      case RgbMode.off:
        sendCommand('RGB_OFF');
        break;
    }
  }

  // Appends a new log entry to the live monitor history.
  void _addLog(String direction, String message) {
    if (_disposed) return;

    // Inserts new log at the end of the history list.
    _serialLogs.add(
      SerialLogEntry(
        timestamp: DateTime.now(),
        direction: direction,
        message: message,
      ),
    );

    // Trims oldest logs if history exceeds maximum capacity.
    if (_serialLogs.length > _maxLogHistory) {
      _serialLogs.removeAt(0);
    }

    // Notifies UI to re-render serial console.
    notifyListeners();
  }

  // Clears all log entries from the serial monitor display.
  void clearLogs() {
    // Clears the list.
    _serialLogs.clear();
    // Adds reset announcement.
    _addLog('SYS', 'Serial log cleared by user.');
    // Notifies UI listeners.
    notifyListeners();
  }

  // Pulses the virtual Arduino board TX LED briefly.
  void _triggerTxPulse() {
    if (_disposed) return;
    _txPulseTimer?.cancel();
    _txBlinking = true;
    notifyListeners();
    _txPulseTimer = Timer(const Duration(milliseconds: 90), () {
      if (_disposed) return;
      _txBlinking = false;
      notifyListeners();
    });
  }

  // Pulses the virtual Arduino board RX LED briefly.
  void _triggerRxPulse() {
    if (_disposed) return;
    _rxPulseTimer?.cancel();
    _rxBlinking = true;
    notifyListeners();
    _rxPulseTimer = Timer(const Duration(milliseconds: 90), () {
      if (_disposed) return;
      _rxBlinking = false;
      notifyListeners();
    });
  }

  @override
  void notifyListeners() {
    if (_disposed) return;
    super.notifyListeners();
  }

  @override
  void dispose() {
    ++_connectGeneration;
    _disposed = true;
    _txPulseTimer?.cancel();
    _txPulseTimer = null;
    _rxPulseTimer?.cancel();
    _rxPulseTimer = null;
    if (!_stateUpdateController.isClosed) {
      unawaited(_stateUpdateController.close());
    }
    if (identical(_activeHandlerOwner, this)) {
      _activeHandlerOwner = null;
      try {
        _bluetoothChannel.setMethodCallHandler(null);
      } catch (_) {}
    }
    if (_isBluetoothConnected || _isBluetoothConnecting) {
      try {
        unawaited(
          _bluetoothChannel
              .invokeMethod<bool>('disconnect')
              .then<bool>((value) => value ?? false)
              .catchError((_) => false),
        );
      } catch (_) {}
    }
    super.dispose();
  }
}
