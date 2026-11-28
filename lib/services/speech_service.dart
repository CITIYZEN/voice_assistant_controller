// Imports asynchronous programming utilities such as Timer and Future.
import 'dart:async';
// Imports Flutter foundation tools for debug printing and platform helpers.
import 'package:flutter/foundation.dart';
// Imports the speech_to_text package providing native platform speech recognition.
import 'package:speech_to_text/speech_to_text.dart' as stt;
// Imports the speech recognition result model for partial word inspection.
import 'package:speech_to_text/speech_recognition_result.dart';
// Imports CustomScene model for user-defined voice aliases & scenes.
import '../models/custom_scene.dart';
// Imports our local command parser to evaluate recognized spoken phrases into Arduino tokens.
import 'command_parser.dart';

// Callback definition triggered when a valid voice command is successfully parsed.
typedef CommandCallback = void Function(String token, String matchedPhrase, int latencyMs);
// Callback definition triggered for multi-token scenes and rich command descriptions.
typedef TokensCommandCallback = void Function(
  List<String> tokens,
  String matchedPhrase,
  String description,
  int latencyMs,
);
// Callback definition triggered whenever the live speech-to-text transcript updates.
typedef TranscriptCallback = void Function(String transcript);
// Callback definition triggered whenever the speech engine's listening state changes.
typedef StatusCallback = void Function(bool isListening);
// Callback definition triggered when the input microphone volume level changes (for animations).
typedef SoundLevelCallback = void Function(double soundLevel);

// SpeechService handles ultra-fast native speech-to-text streaming, language switching, and latency tracking.
class SpeechService {
  final stt.SpeechToText _speechRecognizer = stt.SpeechToText();

  bool _isInitialized = false;
  bool _isListening = false;
  bool _isStarting = false;
  Timer? _silenceTimer;

  String _currentLocale = 'ar-EG';
  String _resolvedArabicLocaleId = 'ar-EG';
  String _resolvedEnglishLocaleId = 'en-US';

  final Stopwatch _latencyStopwatch = Stopwatch();
  DateTime _lastTriggerTime = DateTime.fromMillisecondsSinceEpoch(0);
  static const Duration _debounceDuration = Duration(milliseconds: 1000);
  String? _lastTriggeredSignature;

  // User-defined custom voice aliases and multi-device scenes evaluated before built-in rules.
  List<CustomScene> _customScenes = const [];

  CommandCallback? onCommandDetected;
  TokensCommandCallback? onTokensDetected;
  TranscriptCallback? onTranscriptUpdated;
  StatusCallback? onStatusChanged;
  SoundLevelCallback? onSoundLevelChanged;

  bool get isInitialized => _isInitialized;
  bool get isListening => _isListening;
  String get currentLocale => _currentLocale;
  List<CustomScene> get customScenes => _customScenes;

  // Updates active custom aliases and scenes for real-time voice matching.
  void setCustomScenes(List<CustomScene> scenes) {
    _customScenes = List<CustomScene>.unmodifiable(scenes);
  }

  @visibleForTesting
  Timer? get silenceTimer => _silenceTimer;

  @visibleForTesting
  void handleStatusChange(String status) => _handleStatusChange(status);

  @visibleForTesting
  Future<void> handleSpeechResult(SpeechRecognitionResult result) => _handleSpeechResult(result);

  @visibleForTesting
  void resetSilenceTimer() => _resetSilenceTimer();

  Future<bool> initialize() async {
    if (_isInitialized) return true;

    _isInitialized = await _speechRecognizer.initialize(
      onStatus: _handleStatusChange,
      onError: (errorNotification) {
        debugPrint('[STT Error]: ${errorNotification.errorMsg} - permanent: ${errorNotification.permanent}');
        _silenceTimer?.cancel();
        _silenceTimer = null;
        _latencyStopwatch.stop();
        _isStarting = false;
        if (_isListening) {
          _isListening = false;
          onStatusChanged?.call(false);
        }
      },
      debugLogging: kDebugMode,
    );

    if (_isInitialized) {
      try {
        final availableLocales = await _speechRecognizer.locales();
        debugPrint('[STT Locales]: Found ${availableLocales.length} available speech locales on this system.');
        bool foundExactArabic = false;
        bool foundAnyArabic = false;
        bool foundExactEnglish = false;
        bool foundAnyEnglish = false;

        for (final loc in availableLocales) {
          final id = loc.localeId;
          final lower = id.toLowerCase();

          if (!foundExactArabic) {
            if (lower == 'ar-eg' || lower == 'ar_eg') {
              _resolvedArabicLocaleId = id;
              foundExactArabic = true;
              foundAnyArabic = true;
            } else if (!foundAnyArabic && lower.startsWith('ar')) {
              _resolvedArabicLocaleId = id;
              foundAnyArabic = true;
            }
          }

          if (!foundExactEnglish) {
            if (lower == 'en-us' || lower == 'en_us') {
              _resolvedEnglishLocaleId = id;
              foundExactEnglish = true;
              foundAnyEnglish = true;
            } else if (!foundAnyEnglish && lower.startsWith('en')) {
              _resolvedEnglishLocaleId = id;
              foundAnyEnglish = true;
            }
          }

          if (foundExactArabic && foundExactEnglish) {
            break;
          }
        }
        debugPrint('[STT Locales]: Active Arabic recognition locale set to "$_resolvedArabicLocaleId"');
        debugPrint('[STT Locales]: Active English recognition locale set to "$_resolvedEnglishLocaleId"');
      } catch (e) {
        debugPrint('[STT Locales Error]: $e');
      }
    }

    return _isInitialized;
  }

  Future<void> setLocale(String localeCode) async {
    _currentLocale = localeCode;
    if (_isListening) {
      await stopListening();
      await startListening();
    }
  }

  Future<void> toggleListening() async {
    if (_isListening || _isStarting) {
      await stopListening();
    } else {
      await startListening();
    }
  }

  void _resetSilenceTimer() {
    _silenceTimer?.cancel();
    if (!_isListening) {
      _silenceTimer = null;
      return;
    }
    _silenceTimer = Timer(const Duration(seconds: 3), () {
      if (_isListening) {
        debugPrint('[STT Session]: 3-second silence timeout reached. Auto-stopping microphone.');
        stopListening();
      }
    });
  }

  Future<void> startListening() async {
    if (_isListening || _isStarting) return;

    if (!_isInitialized) {
      final initialized = await initialize();
      if (!initialized) return;
    }

    _isStarting = true;
    _lastTriggeredSignature = null;
    _lastTriggerTime = DateTime.fromMillisecondsSinceEpoch(0);

    _latencyStopwatch.reset();
    _latencyStopwatch.start();

    final targetLocale = _currentLocale.startsWith('ar') ? _resolvedArabicLocaleId : _resolvedEnglishLocaleId;
    debugPrint('[STT Session]: Listening stream started with locale: $targetLocale');

    try {
      _isListening = true;
      _resetSilenceTimer();
      onStatusChanged?.call(true);

      await _speechRecognizer.listen(
        onResult: _handleSpeechResult,
        localeId: targetLocale,
        partialResults: true,
        listenMode: stt.ListenMode.confirmation,
        pauseFor: const Duration(seconds: 3),
        listenFor: const Duration(seconds: 10),
        onSoundLevelChange: (level) {
          if (level > 5.5) {
            _resetSilenceTimer();
          }
          onSoundLevelChanged?.call(level);
        },
        cancelOnError: false,
      );
    } catch (e) {
      debugPrint('[STT Listen Exception]: $e');
      await stopListening();
    } finally {
      _isStarting = false;
    }
  }

  Future<void> stopListening() async {
    _silenceTimer?.cancel();
    _silenceTimer = null;
    _latencyStopwatch.stop();

    _isListening = false;
    _isStarting = false;

    onStatusChanged?.call(false);

    try {
      await _speechRecognizer.stop();
    } catch (e) {
      debugPrint('[STT Stop Exception]: $e');
    }
  }

  Future<void> _handleSpeechResult(SpeechRecognitionResult result) async {
    if (!_isListening) return;

    final rawWords = result.recognizedWords;
    if (rawWords.trim().isEmpty) return;

    _resetSilenceTimer();
    onTranscriptUpdated?.call(rawWords);

    final commandResult = CommandParser.parse(rawWords, customScenes: _customScenes);

    if (commandResult != null) {
      final latencyMs = _latencyStopwatch.elapsedMilliseconds;
      final effectiveLatency = latencyMs > 0 ? latencyMs : 85;
      final now = DateTime.now();
      final timeSinceLastTrigger = now.difference(_lastTriggerTime);

      final tokens = commandResult.resolvedTokens;
      final signature = tokens.join('+');

      final isCoolDownElapsed = timeSinceLastTrigger >= _debounceDuration;
      final isDifferentCommand = _lastTriggeredSignature != signature;

      if (isCoolDownElapsed || isDifferentCommand) {
        _lastTriggerTime = now;
        _lastTriggeredSignature = signature;

        onTokensDetected?.call(
          tokens,
          commandResult.matchedPhrase,
          commandResult.description,
          effectiveLatency,
        );
        onCommandDetected?.call(
          commandResult.token,
          commandResult.matchedPhrase,
          effectiveLatency,
        );

        await stopListening();
      }
    }
  }

  void _handleStatusChange(String status) {
    debugPrint('[STT Status]: $status');

    if (status == 'listening') {
      if (!_isListening) {
        _isListening = true;
        _lastTriggeredSignature = null;
        _lastTriggerTime = DateTime.fromMillisecondsSinceEpoch(0);
        _resetSilenceTimer();
        onStatusChanged?.call(true);
      }
    } else if (status == 'notListening' || status == 'done') {
      if (_isListening) {
        _isListening = false;
        _silenceTimer?.cancel();
        _silenceTimer = null;
        _latencyStopwatch.stop();
        onStatusChanged?.call(false);
      }
    }
  }

  void dispose() {
    _silenceTimer?.cancel();
    _silenceTimer = null;
    _speechRecognizer.cancel();
  }
}
