import 'package:daily_thesis/services/ios_speech_voice.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('prefers premium US English by quality and identifier', () {
    expect(
      bestUsEnglishVoiceIdentifier([
        {'locale': 'en-US', 'quality': 'default', 'identifier': 'basic'},
        {'locale': 'en-US', 'quality': 'enhanced', 'identifier': 'enhanced'},
        {'locale': 'en-GB', 'quality': 'premium', 'identifier': 'british'},
        {'locale': 'en_US', 'quality': 'premium', 'identifier': 'premium'},
      ]),
      'premium',
    );
  });

  test('returns null without an available high-quality US voice', () {
    expect(
      bestUsEnglishVoiceIdentifier([
        {'locale': 'en-US', 'quality': 'default', 'identifier': 'basic'},
        {'locale': 'en-US', 'quality': 'premium'},
        null,
      ]),
      isNull,
    );
  });
}
