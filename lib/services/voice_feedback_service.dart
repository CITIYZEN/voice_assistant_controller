import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

// Provides instant tactile haptics and optional short spoken TTS confirmations in AR/EN.
class VoiceFeedbackService {
  final FlutterTts _tts = FlutterTts();
  bool _voiceReplyEnabled = false;
  bool _ttsInitialized = false;
  String? _resolvedArabicLocale;

  bool get voiceReplyEnabled => _voiceReplyEnabled;

  void setVoiceReplyEnabled(bool enabled) {
    _voiceReplyEnabled = enabled;
    if (!enabled) {
      stopSpeaking();
    }
  }

  // Triggers a crisp haptic vibration on device interaction or voice detection.
  Future<void> triggerHaptic({bool strong = false}) async {
    try {
      if (strong) {
        await HapticFeedback.mediumImpact();
      } else {
        await HapticFeedback.lightImpact();
      }
    } catch (_) {
      // Safely ignore on platforms without haptic hardware.
    }
  }

  Future<bool> _isTtsLanguageAvailable(String locale) async {
    try {
      final available = await _tts.isLanguageAvailable(locale);
      return available == true || available == 1;
    } catch (_) {
      return false;
    }
  }

  Future<String> _resolveArabicLocale() async {
    for (final candidate in const ['ar-EG', 'ar-SA', 'ar']) {
      if (await _isTtsLanguageAvailable(candidate)) {
        return candidate;
      }
    }
    try {
      final languages = await _tts.getLanguages;
      if (languages is List) {
        for (final lang in languages) {
          final value = lang?.toString().trim() ?? '';
          if (value.toLowerCase().startsWith('ar')) {
            return value;
          }
        }
      }
    } catch (_) {
      // Safely ignore on platforms without TTS language listing support.
    }
    return 'ar-EG';
  }

  Future<void> _ensureTtsInitialized() async {
    if (_ttsInitialized) return;
    try {
      await _tts.setSpeechRate(0.54);
      await _tts.setVolume(1.0);
      await _tts.setPitch(1.0);
      _resolvedArabicLocale ??= await _resolveArabicLocale();
      _ttsInitialized = true;
    } catch (e) {
      debugPrint('[TTS Init]: $e');
    }
  }

  // Speaks a short confirmation in the active language when voiceReplyEnabled is true.
  Future<void> speakConfirmation(
    List<String> tokens, {
    required String locale,
    String? customLabel,
  }) async {
    if (!_voiceReplyEnabled || tokens.isEmpty) return;

    final isArabic = locale.startsWith('ar');
    final text = _buildPhrase(tokens, isArabic: isArabic, customLabel: customLabel);
    if (text.isEmpty) return;

    try {
      await _ensureTtsInitialized();
      if (isArabic) {
        _resolvedArabicLocale ??= await _resolveArabicLocale();
      }
      await _tts.setLanguage(isArabic ? (_resolvedArabicLocale ?? 'ar-EG') : 'en-US');
      await _tts.stop();
      await _tts.speak(text);
    } catch (e) {
      debugPrint('[TTS Speak]: $e');
    }
  }

  Future<void> stopSpeaking() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }

  // Formats concise spoken confirmation text for single tokens or multi-device scenes.
  @visibleForTesting
  static String buildConfirmationPhrase(
    List<String> tokens, {
    required bool isArabic,
    String? customLabel,
  }) {
    return _buildPhrase(tokens, isArabic: isArabic, customLabel: customLabel);
  }

  static String _buildPhrase(
    List<String> tokens, {
    required bool isArabic,
    String? customLabel,
  }) {
    if (tokens.length > 1) {
      final label = (customLabel != null && customLabel.trim().isNotEmpty)
          ? customLabel.trim()
          : (isArabic ? 'الوضع' : 'Scene');
      return isArabic ? 'تم تفعيل $label' : '$label activated';
    }

    final token = tokens.first;
    switch (token) {
      case 'R1_ON':
        return isArabic ? 'تم تشغيل النور' : 'Light on';
      case 'R1_OFF':
        return isArabic ? 'تم اطفاء النور' : 'Light off';
      case 'R2_ON':
        return isArabic ? 'تم تشغيل المروحة' : 'Fan on';
      case 'R2_OFF':
        return isArabic ? 'تم اطفاء المروحة' : 'Fan off';
      case 'R3_ON':
        return isArabic ? 'تم تشغيل التلفزيون' : 'TV on';
      case 'R3_OFF':
        return isArabic ? 'تم اطفاء التلفزيون' : 'TV off';
      case 'RGB_RED':
        return isArabic ? 'تم تشغيل النور الاحمر' : 'Red mood light';
      case 'RGB_GREEN':
        return isArabic ? 'تم تشغيل النور الاخضر' : 'Green mood light';
      case 'RGB_BLUE':
        return isArabic ? 'تم تشغيل النور الازرق' : 'Blue mood light';
      case 'RGB_WHITE':
        return isArabic ? 'تم تشغيل النور الابيض' : 'White ambient light';
      case 'RGB_CYCLE':
        return isArabic ? 'تم تشغيل وضع الحفلة' : 'Party mode';
      case 'RGB_OFF':
        return isArabic ? 'تم اطفاء الالوان' : 'Mood light off';
      case 'ALL_ON':
        return isArabic ? 'تم تشغيل كل الاجهزة' : 'All devices on';
      case 'ALL_OFF':
        return isArabic ? 'تصبح على خير' : 'Goodnight';
      default:
        return isArabic ? 'تم التنفيذ' : 'Done';
    }
  }
}
