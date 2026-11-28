import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voice_assistant_controller/main.dart';
import 'package:voice_assistant_controller/services/command_parser.dart';
import 'package:voice_assistant_controller/services/hardware_bridge.dart';
import 'package:voice_assistant_controller/widgets/virtual_arduino_board.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('CommandParser & HardwareBridge Integrity', () {
    test('Arabic and English voice commands parse accurately', () {
      final res1 = CommandParser.parse('شغل النور');
      expect(res1?.token, 'R1_ON');

      final res2 = CommandParser.parse('turn off fan');
      expect(res2?.token, 'R2_OFF');

      final res3 = CommandParser.parse('شغل المروحة');
      expect(res3?.token, 'R2_ON');

      final res4 = CommandParser.parse('party mode');
      expect(res4?.token, 'RGB_CYCLE');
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

  group('Sleek Smart-Home Hub Hero & Voice Orb', () {
    testWidgets('Renders HVASSI header, Simulation Mode pill, EN/AR toggle, and glowing Voice Orb', (tester) async {
      await tester.pumpWidget(const VoiceAssistantApp());

      expect(find.text('HVASSI'), findsOneWidget);
      expect(find.text('Simulation Mode'), findsOneWidget);
      expect(find.text('EN'), findsOneWidget);
      expect(find.text('AR'), findsOneWidget);
      expect(find.text('Ready'), findsOneWidget);

      final auraFinder = find.byWidgetPredicate(
        (widget) => widget is CustomPaint && widget.painter is SoundWaveAuraPainter,
      );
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
