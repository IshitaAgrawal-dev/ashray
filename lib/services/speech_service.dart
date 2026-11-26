import "package:flutter_tts/flutter_tts.dart";
import "package:speech_to_text/speech_to_text.dart" as stt;

/// Thin wrapper around speech_to_text and flutter_tts so screens never talk
/// to either plugin directly. Spoken confirmations in the Raise Request flow
/// go through [speak] and transcripts come from [listen], which keeps locale
/// and error handling in one place.
class SpeechService {
  final stt.SpeechToText _speechToText = stt.SpeechToText();
  final FlutterTts _tts = FlutterTts();

  bool _initialized = false;

  Future<bool> initialize() async {
    if (_initialized) return true;
    _initialized = await _speechToText.initialize();
    await _tts.setSpeechRate(0.48);
    await _tts.setPitch(1.0);
    return _initialized;
  }

  /// Streams partial and final transcripts through [onResult]. The caller decides
  /// when to stop (a pause or a manual "done" tap), since exam candidates may
  /// speak slowly or pause mid-sentence.
  Future<void> listen({
    required void Function(String transcript, bool isFinal) onResult,
  }) async {
    if (!_initialized) {
      final ok = await initialize();
      if (!ok) return;
    }
    await _speechToText.listen(
      onResult: (result) {
        onResult(result.recognizedWords, result.finalResult);
      },
      listenOptions: stt.SpeechListenOptions(partialResults: true),
    );
  }

  Future<void> stopListening() => _speechToText.stop();

  bool get isListening => _speechToText.isListening;

  Future<void> speak(String text) => _tts.speak(text);

  Future<void> stopSpeaking() => _tts.stop();
}
