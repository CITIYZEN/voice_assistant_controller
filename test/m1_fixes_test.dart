import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:voice_assistant_controller/main.dart';
import 'package:voice_assistant_controller/models/custom_scene.dart';
import 'package:voice_assistant_controller/services/command_parser.dart';
import 'package:voice_assistant_controller/services/hardware_bridge.dart';
import 'package:voice_assistant_controller/services/voice_feedback_service.dart';
import 'package:voice_assistant_controller/widgets/automation_lab_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('R2: CommandParser Collision & Scene Priority Fixes', () {
    test('Arabic room light OFF ("اطفي نور الاوضه") parses to R1_OFF, while ON parses to R1_ON', () {
      final offResult = CommandParser.parse('اطفي نور الاوضه');
      expect(offResult, isNotNull);
      expect(offResult?.token, 'R1_OFF');

      final offResult2 = CommandParser.parse('اقفل نور الاوضه');
      expect(offResult2?.token, 'R1_OFF');

      final onResult = CommandParser.parse('شغل نور الاوضه');
      expect(onResult, isNotNull);
      expect(onResult?.token, 'R1_ON');
    });

    test('Verb-qualified Arabic room light ON phrases ("افتح نور الاوضه", "أفتح نور الأوضة", "ولع نور الاوضه") parse to R1_ON while OFF stays R1_OFF', () {
      expect(CommandParser.parse('افتح نور الاوضه')?.token, 'R1_ON');
      expect(CommandParser.parse('أفتح نور الأوضة')?.token, 'R1_ON');
      expect(CommandParser.parse('ولع نور الاوضه')?.token, 'R1_ON');
      expect(CommandParser.parse('شغل نور الاوضه')?.token, 'R1_ON');
      expect(CommandParser.parse('اطفي نور الاوضه')?.token, 'R1_OFF');
      expect(CommandParser.parse('اقفل نور الاوضه')?.token, 'R1_OFF');
      expect(CommandParser.parse('نور الاوضه'), isNull);
    });

    test('Explicit English and Arabic color-off phrases parse to RGB_OFF, not color ON or R1_OFF', () {
      const colorOffCases = [
        'turn off the red light',
        'turn off red light',
        'turn off the green light',
        'turn off green light',
        'turn off the blue light',
        'turn off blue light',
        'turn off the white light',
        'turn off white light',
        'red light off',
        'green light off',
        'blue light off',
        'white light off',
        'اطفي النور الاحمر',
        'اقفل النور الاحمر',
        'اطفي النور الاخضر',
        'اقفل النور الاخضر',
        'اطفي النور الازرق',
        'اقفل النور الازرق',
        'اطفي النور الابيض',
        'اقفل النور الابيض',
      ];

      for (final phrase in colorOffCases) {
        final result = CommandParser.parse(phrase);
        expect(
          result?.token,
          'RGB_OFF',
          reason: 'Expected "$phrase" to parse to RGB_OFF, got ${result?.token}',
        );
      }

      // Color ON commands still work as expected
      expect(CommandParser.parse('turn on the red light')?.token, 'RGB_RED');
      expect(CommandParser.parse('نور احمر')?.token, 'RGB_RED');
      expect(CommandParser.parse('شغل النور الازرق')?.token, 'RGB_BLUE');
    });

    test('Custom scenes match globally longest phrase across all scenes', () {
      const scenes = [
        CustomScene(
          id: 'short-scene',
          name: 'Short Movie',
          triggerPhrases: ['movie', 'وضع'],
          tokens: ['R1_OFF'],
        ),
        CustomScene(
          id: 'long-scene',
          name: 'Movie Night',
          triggerPhrases: ['movie night', 'وضع الفيلم الليلي'],
          tokens: ['R1_OFF', 'R3_ON', 'RGB_BLUE'],
        ),
        CustomScene(
          id: 'empty-scene',
          name: 'Empty',
          triggerPhrases: ['', '   '],
          tokens: ['R2_ON'],
        ),
      ];

      final enResult = CommandParser.parse('start movie night', customScenes: scenes);
      expect(enResult?.category, 'Scene');
      expect(enResult?.description, 'Movie Night');
      expect(enResult?.resolvedTokens, ['R1_OFF', 'R3_ON', 'RGB_BLUE']);

      final arResult = CommandParser.parse('شغل وضع الفيلم الليلي', customScenes: scenes);
      expect(arResult?.category, 'Scene');
      expect(arResult?.description, 'Movie Night');
      expect(arResult?.resolvedTokens, ['R1_OFF', 'R3_ON', 'RGB_BLUE']);

      final shortOnlyResult = CommandParser.parse('movie', customScenes: scenes);
      expect(shortOnlyResult?.description, 'Short Movie');
      expect(shortOnlyResult?.resolvedTokens, ['R1_OFF']);
    });
  });

  group('R3: HardwareBridge Timer Disposal & VoiceFeedbackService Safety', () {
    test('HardwareBridge.dispose() cancels active TX/RX timers without throwing', () async {
      final bridge = HardwareBridge();
      // Trigger TX and RX pulse timers (90ms each) and overlap them
      await bridge.sendCommand('R1_ON');
      await bridge.sendCommand('R2_ON');
      expect(bridge.txBlinking, isTrue);
      expect(bridge.rxBlinking, isTrue);

      // Dispose immediately while 90ms pulse timers are still active
      bridge.dispose();

      // Advance past the 90ms timer window to verify timers were cancelled cleanly
      await Future<void>.delayed(const Duration(milliseconds: 150));
    });

    test('Unawaited HardwareBridge.sendCommand() followed immediately by dispose() completes with zero FlutterErrors', () async {
      final bridge = HardwareBridge();
      // Start simulation command without awaiting its 25ms delay
      unawaited(bridge.sendCommand('R1_ON'));
      bridge.toggleRelay(2);
      bridge.setRgb(RgbMode.blue);

      // Dispose immediately before the 25ms simulation continuation runs
      bridge.dispose();

      // Calling mutating command helpers post-dispose is also a safe no-op
      await bridge.sendCommand('R3_ON');
      bridge.toggleRelay(1);
      bridge.setRgb(RgbMode.red);

      // Advance past both the 25ms simulation delay and 90ms pulse timer window
      await Future<void>.delayed(const Duration(milliseconds: 150));

      expect(bridge.relay1On, isFalse);
      expect(bridge.relay2On, isFalse);
      expect(bridge.relay3On, isFalse);
      expect(bridge.rgbMode, RgbMode.off);
      expect(bridge.rxBlinking, isFalse);
    });

    test('VoiceFeedbackService speaks gracefully without platform channels', () async {
      final feedback = VoiceFeedbackService();
      feedback.setVoiceReplyEnabled(true);
      await feedback.speakConfirmation(['R1_ON'], locale: 'ar-EG');
      await feedback.speakConfirmation(['R1_OFF'], locale: 'en-US');
      await feedback.stopSpeaking();
    });
  });

  group('R4: Scene Editor Splitting, Mutual Exclusion & Modal Disposal', () {
    testWidgets('Scene editor splits Arabic commas, English commas, and newlines, and rejects delimiter-only phrases', (tester) async {
      final bridge = HardwareBridge();
      addTearDown(bridge.dispose);
      CustomScene? savedScene;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AutomationLabPage(
              bridge: bridge,
              customScenes: const [],
              onSaveScene: (scene) async {
                savedScene = scene;
              },
              onDeleteScene: (_) async {},
              onRunTokens: (_, __) async {},
            ),
          ),
        ),
      );

      // Open scene editor
      await tester.tap(find.text('New'));
      await tester.pumpAndSettle();

      final nameField = find.byType(TextField).at(0);
      final phrasesField = find.byType(TextField).at(1);

      await tester.enterText(nameField, 'Night Relax');
      await tester.enterText(phrasesField, ',,, ،،، \n , ');
      await tester.pump();

      // Save button must be disabled when phrases only contain delimiters
      final disabledBtn = tester.widget<ElevatedButton>(find.byType(ElevatedButton));
      expect(disabledBtn.onPressed, isNull);

      // Select a token — still disabled because phrases are delimiter-only
      await tester.tap(find.text('Light OFF'));
      await tester.pump();
      expect(
        tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
        isNull,
      );

      // Enter valid phrases separated by Arabic comma, English comma, and newline
      await tester.enterText(phrasesField, 'chill mode، وضع الاسترخاء, night\nsleep');
      await tester.pump();

      final enabledBtn = tester.widget<ElevatedButton>(find.byType(ElevatedButton));
      expect(enabledBtn.onPressed, isNotNull);

      await tester.tap(find.byType(ElevatedButton));
      await tester.pumpAndSettle();

      expect(savedScene, isNotNull);
      expect(savedScene!.name, 'Night Relax');
      expect(
        savedScene!.triggerPhrases,
        ['chill mode', 'وضع الاسترخاء', 'night', 'sleep'],
      );
      expect(savedScene!.tokens, ['R1_OFF']);
    });

    testWidgets('Scene editor enforces mutual exclusion on R1-R3, RGB_*, and ALL_ON/ALL_OFF chips', (tester) async {
      final bridge = HardwareBridge();
      addTearDown(bridge.dispose);
      CustomScene? savedScene;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AutomationLabPage(
              bridge: bridge,
              customScenes: const [],
              onSaveScene: (scene) async {
                savedScene = scene;
              },
              onDeleteScene: (_) async {},
              onRunTokens: (_, __) async {},
            ),
          ),
        ),
      );

      await tester.tap(find.text('New'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(0), 'Exclusion Test');
      await tester.enterText(find.byType(TextField).at(1), 'test scene');
      await tester.pump();

      // Select R1_ON then R1_OFF -> only R1_OFF remains
      await tester.tap(find.text('Light ON'));
      await tester.tap(find.text('Light OFF'));
      // Select R3_ON then R3_OFF -> only R3_OFF remains
      await tester.tap(find.text('TV / Plug ON'));
      await tester.tap(find.text('TV / Plug OFF'));
      // Select RGB Red then RGB Blue then RGB Off -> only RGB_OFF remains
      await tester.tap(find.text('RGB Red'));
      await tester.tap(find.text('RGB Blue'));
      await tester.tap(find.text('RGB Off'));
      // Select All ON -> clears R1_OFF, R3_OFF, RGB_OFF, keeps only ALL_ON
      await tester.tap(find.text('All ON'));
      // Select All OFF -> replaces ALL_ON with ALL_OFF
      await tester.tap(find.text('All OFF'));
      // Select Fan ON -> removes ALL_OFF, keeps R2_ON
      await tester.tap(find.text('Fan ON'));
      // Select RGB Green -> keeps R2_ON and RGB_GREEN
      await tester.tap(find.text('RGB Green'));
      await tester.pump();

      await tester.tap(find.byType(ElevatedButton));
      await tester.pumpAndSettle();

      expect(savedScene, isNotNull);
      expect(savedScene!.tokens, ['R2_ON', 'RGB_GREEN']);

      // Also verify opening and dismissing scene editor via Close button disposes controllers cleanly
      await tester.tap(find.text('New'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), 'Dismissed');
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(find.text('New Alias / Scene'), findsNothing);
    });

    testWidgets('Mode settings sheet opens, shows Hardware Wi-Fi fields, and closes without controller disposal errors', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(const VoiceAssistantApp());
      await tester.pumpAndSettle();

      // Open Hub Settings sheet
      await tester.tap(find.text('Simulation Mode'));
      await tester.pumpAndSettle();

      // Switch to Hardware Mode so IP & Port TextFields mount
      await tester.tap(find.text('Hardware Mode'));
      await tester.pumpAndSettle();

      expect(find.text('ESP32 IP Address'), findsOneWidget);
      expect(find.text('Port'), findsOneWidget);

      // Close sheet via Close icon button and settle exit animation
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      expect(find.text('Hub Settings'), findsNothing);
    });
  });
}
