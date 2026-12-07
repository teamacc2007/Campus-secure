import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';
import '../l10n/app_strings.dart';

enum SpeechLanguage {
  tamil('ta-IN', 'தமிழ்', 'ta-IN'),
  english('en-IN', 'EN', 'en-IN');

  final String localeId;
  final String shortLabel;
  final String badgeCode;

  const SpeechLanguage(this.localeId, this.shortLabel, this.badgeCode);
}

enum VoiceErrorType {
  unavailable,
  permissionDenied,
  noSpeech,
  network,
  audioCapture,
  failed,
}

String mergeDictatedText(String baseText, String recognizedWords) {
  final incoming = recognizedWords.trim();
  if (incoming.isEmpty) return baseText;
  if (baseText.trim().isEmpty) return incoming;
  if (baseText.endsWith(' ') || baseText.endsWith('\n')) {
    return '$baseText$incoming';
  }
  return '$baseText $incoming';
}

abstract class SpeechEngineAdapter {
  Future<bool> initialize({
    required void Function(String errorMsg, bool permanent) onError,
    required void Function(String status) onStatus,
  });

  Future<List<String>> availableLocales();

  Future<void> listen({
    required String localeId,
    required void Function(String recognizedWords, bool finalResult) onResult,
  });

  Future<void> stop();

  Future<void> cancel();
}

class _SpeechToTextAdapter implements SpeechEngineAdapter {
  final SpeechToText _speech = SpeechToText();

  @override
  Future<bool> initialize({
    required void Function(String errorMsg, bool permanent) onError,
    required void Function(String status) onStatus,
  }) async {
    try {
      return await _speech.initialize(
        onError: (SpeechRecognitionError err) => onError(err.errorMsg, err.permanent),
        onStatus: onStatus,
      );
    } catch (_) {
      return false;
    }
  }

  @override
  Future<List<String>> availableLocales() async {
    try {
      final list = await _speech.locales();
      return list.map((l) => l.localeId).toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> listen({
    required String localeId,
    required void Function(String recognizedWords, bool finalResult) onResult,
  }) async {
    await _speech.listen(
      onResult: (SpeechRecognitionResult res) {
        onResult(res.recognizedWords, res.finalResult);
      },
      listenOptions: SpeechListenOptions(
        localeId: localeId,
        listenMode: ListenMode.dictation,
        partialResults: true,
        autoPunctuation: true,
        cancelOnError: true,
        listenFor: const Duration(seconds: 60),
        pauseFor: const Duration(seconds: 5),
      ),
    );
  }

  @override
  Future<void> stop() async {
    try {
      await _speech.stop();
    } catch (_) {}
  }

  @override
  Future<void> cancel() async {
    try {
      await _speech.cancel();
    } catch (_) {}
  }
}

class VoiceSpeechService extends ChangeNotifier {
  VoiceSpeechService({SpeechEngineAdapter? adapter})
      : _adapter = adapter ?? _SpeechToTextAdapter();

  static final VoiceSpeechService instance = VoiceSpeechService();

  final SpeechEngineAdapter _adapter;

  bool _initialized = false;
  bool _available = false;
  String? _activeFieldId;
  SpeechLanguage _activeLanguage = SpeechLanguage.tamil;
  VoiceErrorType? _lastError;
  String? _errorFieldId;
  List<String> _cachedLocales = const [];

  void Function(String words, bool isFinal)? _activeOnResult;
  VoidCallback? _activeOnStopped;

  String? get activeFieldId => _activeFieldId;
  bool get isListening => _activeFieldId != null;
  SpeechLanguage get activeLanguage => _activeLanguage;

  bool isFieldListening(String fieldId) => _activeFieldId == fieldId;

  VoiceErrorType? errorForField(String fieldId) =>
      _errorFieldId == fieldId ? _lastError : null;

  static String localizedError(VoiceErrorType type) {
    switch (type) {
      case VoiceErrorType.permissionDenied:
        return AppStrings.tr(
          'Microphone permission denied. Please enable microphone access in browser or device settings.',
          'மைக்ரோஃபோன் அனுமதி மறுக்கப்பட்டது. உலாவி அல்லது சாதன அமைப்புகளில் மைக்ரோஃபோன் அணுகலை இயக்கவும்.',
        );
      case VoiceErrorType.unavailable:
        return AppStrings.tr(
          'Speech recognition is unavailable on this browser/device. You can continue typing manually.',
          'இந்த உலாவி/சாதனத்தில் குரல் அறிதல் வசதி இல்லை. கைமுறையாகத் தட்டச்சு செய்யலாம்.',
        );
      case VoiceErrorType.noSpeech:
        return AppStrings.tr(
          'No speech detected. Speak clearly and try again.',
          'குரல் எதுவும் கண்டறியப்படவில்லை. தெளிவாகப் பேசி மீண்டும் முயற்சிக்கவும்.',
        );
      case VoiceErrorType.network:
        return AppStrings.tr(
          'Speech recognition requires an active network connection.',
          'குரல் அறிதலுக்கு இணைய இணைப்பு தேவைப்படுகிறது.',
        );
      case VoiceErrorType.audioCapture:
        return AppStrings.tr(
          'Unable to access microphone audio. Check your audio input device.',
          'மைக்ரோஃபோன் ஒலியைப் பெற முடியவில்லை. ஒலி உள்ளீட்டு சாதனத்தைச் சரிபார்க்கவும்.',
        );
      case VoiceErrorType.failed:
        return AppStrings.tr(
          'Speech recognition failed. You can try again or type manually.',
          'குரல் அறிதல் தோல்வியடைந்தது. மீண்டும் முயற்சிக்கவும் அல்லது கைமுறையாகத் தட்டச்சு செய்யவும்.',
        );
    }
  }

  Future<bool> _ensureInitialized() async {
    if (_initialized && _available) return true;
    final ok = await _adapter.initialize(
      onError: _handleEngineError,
      onStatus: _handleEngineStatus,
    );
    _initialized = true;
    _available = ok;
    if (ok) {
      _cachedLocales = await _adapter.availableLocales();
    }
    return _available;
  }

  String _resolveLocaleId(SpeechLanguage lang) {
    if (_cachedLocales.isEmpty) return lang.localeId;
    final target = lang.localeId.toLowerCase();
    final targetUnderscore = target.replaceAll('-', '_');
    for (final loc in _cachedLocales) {
      final norm = loc.toLowerCase();
      if (norm == target || norm == targetUnderscore) {
        return loc;
      }
    }
    final prefix = lang == SpeechLanguage.tamil ? 'ta' : 'en';
    for (final loc in _cachedLocales) {
      if (loc.toLowerCase().startsWith(prefix)) {
        return loc;
      }
    }
    return lang.localeId;
  }

  Future<bool> startListening({
    required String fieldId,
    required SpeechLanguage language,
    required void Function(String words, bool isFinal) onResult,
    VoidCallback? onStopped,
  }) async {
    if (_activeFieldId != null && _activeFieldId != fieldId) {
      await stopListening();
    }

    _lastError = null;
    _errorFieldId = null;
    _activeLanguage = language;

    final ready = await _ensureInitialized();
    if (!ready) {
      _lastError = VoiceErrorType.unavailable;
      _errorFieldId = fieldId;
      notifyListeners();
      return false;
    }

    _activeFieldId = fieldId;
    _activeOnResult = onResult;
    _activeOnStopped = onStopped;
    notifyListeners();

    try {
      final localeId = _resolveLocaleId(language);
      await _adapter.listen(
        localeId: localeId,
        onResult: (words, isFinal) {
          if (_activeFieldId != fieldId) return;
          _activeOnResult?.call(words, isFinal);
          if (isFinal) {
            _finishSession();
          }
        },
      );
      return true;
    } catch (e) {
      final msg = e.toString().toLowerCase();
      _lastError = (msg.contains('permission') || msg.contains('not-allowed') || msg.contains('denied'))
          ? VoiceErrorType.permissionDenied
          : VoiceErrorType.failed;
      _errorFieldId = fieldId;
      _finishSession();
      return false;
    }
  }

  Future<void> stopListening() async {
    if (_activeFieldId == null) return;
    await _adapter.stop();
    _finishSession();
  }

  Future<void> stopForField(String fieldId) async {
    if (_activeFieldId == fieldId) {
      await stopListening();
    }
  }

  void clearError(String fieldId) {
    if (_errorFieldId == fieldId) {
      _errorFieldId = null;
      _lastError = null;
      notifyListeners();
    }
  }

  void _handleEngineError(String errorMsg, bool permanent) {
    final msg = errorMsg.toLowerCase();
    final targetField = _activeFieldId ?? _errorFieldId;
    if (msg.contains('permission') || msg.contains('not-allowed') || msg.contains('service-not-allowed')) {
      _lastError = VoiceErrorType.permissionDenied;
    } else if (msg.contains('no_match') || msg.contains('no-speech')) {
      _lastError = VoiceErrorType.noSpeech;
    } else if (msg.contains('network')) {
      _lastError = VoiceErrorType.network;
    } else if (msg.contains('audio')) {
      _lastError = VoiceErrorType.audioCapture;
    } else {
      _lastError = VoiceErrorType.failed;
    }
    _errorFieldId = targetField;
    if (permanent || _activeFieldId != null) {
      _finishSession();
    } else {
      notifyListeners();
    }
  }

  void _handleEngineStatus(String status) {
    final normalized = status.toLowerCase();
    if (normalized == 'done' || normalized == 'notlistening') {
      if (_activeFieldId != null) {
        _finishSession();
      }
    }
  }

  void _finishSession() {
    final stoppedCb = _activeOnStopped;
    _activeFieldId = null;
    _activeOnResult = null;
    _activeOnStopped = null;
    notifyListeners();
    stoppedCb?.call();
  }
}
