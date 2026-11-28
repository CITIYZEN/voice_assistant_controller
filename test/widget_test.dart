import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:voice_assistant_controller/main.dart';
import 'package:voice_assistant_controller/models/custom_scene.dart';
import 'package:voice_assistant_controller/services/command_parser.dart';
import 'package:voice_assistant_controller/services/hardware_bridge.dart';
import 'package:voice_assistant_controller/services/settings_service.dart';
import 'package:voice_assistant_controller/services/voice_feedback_service.dart';
import 'package:voice_assistant_controller/widgets/virtual_arduino_board.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('CommandParser & HardwareBridge Integrity', () {
    test('Arabic and English voice commands parse accurately', () {
      final res1 = CommandParser.parse('شغل النور');
      expect(res1?.token, 'R1_ON');
      expect(res1?.resolvedTokens, ['R1_ON']);

      final res2 = CommandParser.parse('turn off fan');
      expect(res2?.token, 'R2_OFF');

      final res3 = CommandParser.parse('شغل المروحة');
      expect(res3?.token, 'R2_ON');

      final res4 = CommandParser.parse('party mode');
      expect(res4?.token, 'RGB_CYCLE');
    });

    test('Custom aliases and multi-device scenes parse in EN and Arabic', () {
      const customScenes = [
        CustomScene(
          id: 'scene-1',
          name: 'Movie Night',
          triggerPhrases: ['movie mode', 'وضع الفيلم'],
          tokens: ['R1_OFF', 'R3_ON', 'RGB_BLUE'],
        ),
        CustomScene(
          id: 'alias-1',
          name: 'Desk Lamp',
          triggerPhrases: ['desk light'],
          tokens: ['R1_ON'],
        ),
      ];

      final movieEn = CommandParser.parse('start movie mode', customScenes: customScenes);
      expect(movieEn, isNotNull);
      expect(movieEn?.category, 'Scene');
      expect(movieEn?.description, 'Movie Night');
      expect(movieEn?.resolvedTokens, ['R1_OFF', 'R3_ON', 'RGB_BLUE']);

      final movieAr = CommandParser.parse('شغل وضع الفيلم', customScenes: customScenes);
      expect(movieAr?.resolvedTokens, ['R1_OFF', 'R3_ON', 'RGB_BLUE']);

      final desk = CommandParser.parse('turn on desk light', customScenes: customScenes);
      expect(desk?.resolvedTokens, ['R1_ON']);
    });

    test('HardwareBridge state updates correctly on commands', () async {
      final bridge = HardwareBridge();
      expect(bridge.relay2On, isFalse);

      await bridge.sendCommand('R2_ON');
      expect(bridge.relay2On, isTrue);

      await bridge.sendCommand('R2_OFF');
      expect(bridge.relay2On, isFalse);
    });
  });

  group('SettingsService & VoiceFeedbackService', () {
    test('Persists and reloads preferences and custom scenes', () async {
      SharedPreferences.setMockInitialValues({});
      final service = SettingsService();

      const scene = CustomScene(
        id: 's1',
        name: 'Focus',
        triggerPhrases: ['focus mode'],
        tokens: ['R1_ON', 'RGB_WHITE'],
      );

      await service.saveLocale('en-US');
      await service.saveBridgeMode(BridgeMode.hardware);
      await service.saveTransport(HardwareTransport.bluetooth);
      await service.saveEsp32Endpoint('192.168.1.50', 8080);
      await service.saveVoiceReplyEnabled(true);
      await service.saveCustomScenes([scene]);

      final loaded = await service.loadSettings();
      expect(loaded.locale, 'en-US');
      expect(loaded.bridgeMode, BridgeMode.hardware);
      expect(loaded.transport, HardwareTransport.bluetooth);
      expect(loaded.esp32Ip, '192.168.1.50');
      expect(loaded.esp32Port, 8080);
      expect(loaded.voiceReplyEnabled, isTrue);
      expect(loaded.customScenes.length, 1);
      expect(loaded.customScenes.first.name, 'Focus');
      expect(loaded.customScenes.first.tokens, ['R1_ON', 'RGB_WHITE']);
    });

    test('VoiceFeedbackService formats concise EN and AR confirmation phrases', () {
      expect(
        VoiceFeedbackService.buildConfirmationPhrase(['R1_ON'], isArabic: false),
        'Light on',
      );
      expect(
        VoiceFeedbackService.buildConfirmationPhrase(['R1_ON'], isArabic: true),
        'تم تشغيل النور',
      );
      expect(
        VoiceFeedbackService.buildConfirmationPhrase(
          ['R1_OFF', 'R3_ON'],
          isArabic: false,
          customLabel: 'Movie Night',
        ),
        'Movie Night activated',
      );
      expect(
        VoiceFeedbackService.buildConfirmationPhrase(
          ['R1_OFF', 'R3_ON'],
          isArabic: true,
          customLabel: 'وضع الفيلم',
        ),
        'تم تفعيل وضع الفيلم',
      );
    });
  });

  group('CoolingFanRotorPainter & VirtualArduinoBoard', () {
    testWidgets('Smart-Home 2x2 grid displays Light, Fan, Plug / TV, RGB Mood Light and toggles cleanly', (tester) async {
      final bridge = HardwareBridge();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: VirtualArduinoBoard(bridge: bridge),
            ),
          ),
        ),
      );

      expect(find.byIcon(Icons.toys), findsNothing);
      expect(find.text('Light'), findsOneWidget);
      expect(find.text('Fan'), findsOneWidget);
      expect(find.text('Plug / TV'), findsOneWidget);
      expect(find.text('RGB Mood Light'), findsOneWidget);

      final fanRotorFinder = find.byWidgetPredicate(
        (widget) => widget is CustomPaint && widget.painter is CoolingFanRotorPainter,
      );
      expect(fanRotorFinder, findsOneWidget);

      final initialPainter = tester.widget<CustomPaint>(fanRotorFinder).painter as CoolingFanRotorPainter;
      expect(initialPainter.color, const Color(0xFF71717A));

      await tester.tap(find.text('Fan'));
      await tester.pump(const Duration(milliseconds: 220));

      expect(bridge.relay2On, isTrue);
      final activePainter = tester.widget<CustomPaint>(fanRotorFinder).painter as CoolingFanRotorPainter;
      expect(activePainter.color, const Color(0xFF06B6D4));
    });

    test('CoolingFanRotorPainter paints 3-blade rotor without errors', () {
      final recorder = PictureRecorder();
      final canvas = Canvas(recorder);
      const painter = CoolingFanRotorPainter(color: Color(0xFF06B6D4));

      painter.paint(canvas, const Size(52.0, 52.0));
      final picture = recorder.endRecording();
      expect(picture, isNotNull);
    });
  });

  group('Sleek Smart-Home Hub 2-Page Flow & Voice Orb', () {
    testWidgets('Renders Page 1 Hub, navigates to Page 2 Lab & Commands, and keeps Voice Orb anchored', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(const VoiceAssistantApp());
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('HVASSI'), findsOneWidget);
      expect(find.text('Simulation Mode'), findsOneWidget);
      expect(find.text('EN'), findsOneWidget);
      expect(find.text('AR'), findsOneWidget);
      expect(find.text('Ready'), findsOneWidget);
      expect(find.text('Light'), findsOneWidget);

      final auraFinder = find.byWidgetPredicate(
        (widget) => widget is CustomPaint && widget.painter is SoundWaveAuraPainter,
      );
      expect(auraFinder, findsOneWidget);

      // Tap the second page indicator dot to switch to Lab & Commands page.
      await tester.tap(find.byTooltip('Lab & Commands'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));

      expect(find.text('Scenes & Voice Aliases'), findsOneWidget);
      expect(find.text('Voice Command Guide'), findsOneWidget);
      expect(find.text('Serial Console'), findsOneWidget);
      // Voice orb remains anchored at the bottom on Page 2.
      expect(auraFinder, findsOneWidget);
    });

    test('SoundWaveAuraPainter paints concentric ripple rings cleanly', () {
      final recorder = PictureRecorder();
      final canvas = Canvas(recorder);
      const painter = SoundWaveAuraPainter(
        pulse: 0.5,
        soundLevel: 4.2,
        isListening: true,
      );

      painter.paint(canvas, const Size(82.0, 82.0));
      final picture = recorder.endRecording();
      expect(picture, isNotNull);
    });
  });
}
