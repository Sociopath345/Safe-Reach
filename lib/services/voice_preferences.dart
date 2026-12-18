import 'package:flutter_tts/flutter_tts.dart';

Future<void> configureBritishFemaleVoice(FlutterTts tts) async {
  try {
    await tts.setLanguage('en-GB');
    await tts.setSpeechRate(0.62);
    await tts.setPitch(1.08);
    await tts.awaitSpeakCompletion(false);
    // Android voice names vary by installed TTS engine. Prefer a natural
    // British voice, then gracefully keep the en-GB locale if unavailable.
    await tts.setVoice(<String, String>{
      'name': 'en-gb-x-rjs-local',
      'locale': 'en-GB',
    });
  } catch (_) {
    // Voice availability is device-specific; locale and pitch remain best effort.
  }
}
