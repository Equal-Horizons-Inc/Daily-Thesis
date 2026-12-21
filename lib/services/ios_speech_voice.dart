import 'package:flutter_tts/flutter_tts.dart';

/// Picks the best installed US English voice using Apple's quality field.
String? bestUsEnglishVoiceIdentifier(Iterable<dynamic> voices) {
  String? bestIdentifier;
  var bestQuality = 0;
  for (final voice in voices) {
    if (voice is! Map) continue;
    final locale = voice['locale']
        ?.toString()
        .replaceAll('_', '-')
        .toLowerCase();
    final identifier = voice['identifier']?.toString();
    if (locale != 'en-us' || identifier == null || identifier.isEmpty) continue;
    final quality = switch (voice['quality']?.toString().toLowerCase()) {
      'premium' => 2,
      'enhanced' => 1,
      _ => 0,
    };
    if (quality > bestQuality) {
      bestQuality = quality;
      bestIdentifier = identifier;
    }
  }
  return bestIdentifier;
}

Future<void> configureIosSpeechVoice(FlutterTts speech) async {
  await speech.setSharedInstance(true);
  await speech.setIosAudioCategory(
    IosTextToSpeechAudioCategory.playback,
    [],
    IosTextToSpeechAudioMode.spokenAudio,
  );
  var selected = 0;
  try {
    final voices = await speech.getVoices;
    final identifier = voices is Iterable
        ? bestUsEnglishVoiceIdentifier(voices)
        : null;
    if (identifier != null) {
      selected = await speech.setVoice({'identifier': identifier});
    }
  } on Exception {
    // Fall back to the system voice if the installed voice cannot be selected.
  }
  if (selected != 1) await speech.setLanguage('en-US');
  await speech.setSpeechRate(0.5);
  await speech.setPitch(1.0);
}
