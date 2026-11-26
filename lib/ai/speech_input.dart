import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

class SpeechInput {
  SpeechInput._();

  static final instance = SpeechInput._();

  final _speech = SpeechToText();
  bool? _available;
  final listening = ValueNotifier(false);
  String? lastError;

  Future<bool> ensureAvailable() async {
    if (_available != null) return _available!;
    try {
      _available = await _speech.initialize(
        onStatus: (status) {
          if (status == SpeechToText.doneStatus ||
              status == SpeechToText.notListeningStatus) {
            listening.value = false;
          }
        },
        onError: (error) {
          lastError = error.errorMsg;
          listening.value = false;
        },
      );
    } catch (e) {
      lastError = '$e';
      _available = false;
    }
    return _available!;
  }

  Future<bool> start(void Function(String words, bool isFinal) onWords) async {
    if (!await ensureAvailable()) return false;
    lastError = null;
    listening.value = true;
    try {
      await _speech.listen(
        onResult: (SpeechRecognitionResult r) =>
            onWords(r.recognizedWords, r.finalResult),
        listenOptions: SpeechListenOptions(
          partialResults: true,
          cancelOnError: true,
          listenMode: ListenMode.dictation,
        ),
      );
    } catch (e) {
      lastError = '$e';
      listening.value = false;
      return false;
    }
    return true;
  }

  Future<void> stop() async {
    listening.value = false;
    try {
      await _speech.stop();
    } catch (_) {}
  }
}
