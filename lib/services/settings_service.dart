import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/custom_scene.dart';
import 'hardware_bridge.dart';

// Snapshot of persisted user preferences and custom scenes.
class AppSettings {
  final String locale;
  final BridgeMode bridgeMode;
  final HardwareTransport transport;
  final String esp32Ip;
  final int esp32Port;
  final bool voiceReplyEnabled;
  final List<CustomScene> customScenes;

  const AppSettings({
    this.locale = 'ar-EG',
    this.bridgeMode = BridgeMode.simulation,
    this.transport = HardwareTransport.wifiHttp,
    this.esp32Ip = '192.168.4.1',
    this.esp32Port = 80,
    this.voiceReplyEnabled = false,
    this.customScenes = const [],
  });
}

// Persists app preferences, hardware endpoint config, and custom voice scenes locally.
class SettingsService {
  static const _kLocale = 'hvassi_locale';
  static const _kBridgeMode = 'hvassi_bridge_mode';
  static const _kTransport = 'hvassi_transport';
  static const _kEsp32Ip = 'hvassi_esp32_ip';
  static const _kEsp32Port = 'hvassi_esp32_port';
  static const _kVoiceReply = 'hvassi_voice_reply';
  static const _kCustomScenes = 'hvassi_custom_scenes';

  Future<SharedPreferences?> _prefs() async {
    try {
      return await SharedPreferences.getInstance();
    } catch (e) {
      debugPrint('[SettingsService]: SharedPreferences unavailable ($e)');
      return null;
    }
  }

  // Loads all persisted settings, falling back safely to defaults on first run or tests.
  Future<AppSettings> loadSettings() async {
    final prefs = await _prefs();
    if (prefs == null) return const AppSettings();

    final locale = prefs.getString(_kLocale) ?? 'ar-EG';
    final modeStr = prefs.getString(_kBridgeMode);
    final bridgeMode = modeStr == 'hardware' ? BridgeMode.hardware : BridgeMode.simulation;
    final transportStr = prefs.getString(_kTransport);
    final transport =
        transportStr == 'bluetooth' ? HardwareTransport.bluetooth : HardwareTransport.wifiHttp;
    final esp32Ip = prefs.getString(_kEsp32Ip) ?? '192.168.4.1';
    final esp32Port = prefs.getInt(_kEsp32Port) ?? 80;
    final voiceReplyEnabled = prefs.getBool(_kVoiceReply) ?? false;

    final rawScenes = prefs.getString(_kCustomScenes);
    final customScenes = <CustomScene>[];
    if (rawScenes != null && rawScenes.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawScenes) as List<dynamic>;
        for (final item in decoded) {
          if (item is Map<String, dynamic>) {
            customScenes.add(CustomScene.fromJson(item));
          } else if (item is Map) {
            customScenes.add(CustomScene.fromJson(Map<String, dynamic>.from(item)));
          }
        }
      } catch (e) {
        debugPrint('[SettingsService]: Failed to decode custom scenes ($e)');
      }
    }

    return AppSettings(
      locale: locale,
      bridgeMode: bridgeMode,
      transport: transport,
      esp32Ip: esp32Ip,
      esp32Port: esp32Port,
      voiceReplyEnabled: voiceReplyEnabled,
      customScenes: customScenes,
    );
  }

  Future<void> saveLocale(String locale) async {
    final prefs = await _prefs();
    await prefs?.setString(_kLocale, locale);
  }

  Future<void> saveBridgeMode(BridgeMode mode) async {
    final prefs = await _prefs();
    await prefs?.setString(
      _kBridgeMode,
      mode == BridgeMode.hardware ? 'hardware' : 'simulation',
    );
  }

  Future<void> saveTransport(HardwareTransport transport) async {
    final prefs = await _prefs();
    await prefs?.setString(
      _kTransport,
      transport == HardwareTransport.bluetooth ? 'bluetooth' : 'wifiHttp',
    );
  }

  Future<void> saveEsp32Endpoint(String ip, int port) async {
    final prefs = await _prefs();
    await prefs?.setString(_kEsp32Ip, ip.trim());
    await prefs?.setInt(_kEsp32Port, port);
  }

  Future<void> saveVoiceReplyEnabled(bool enabled) async {
    final prefs = await _prefs();
    await prefs?.setBool(_kVoiceReply, enabled);
  }

  Future<void> saveCustomScenes(List<CustomScene> scenes) async {
    final prefs = await _prefs();
    if (prefs == null) return;
    final encoded = jsonEncode(scenes.map((s) => s.toJson()).toList());
    await prefs.setString(_kCustomScenes, encoded);
  }
}
