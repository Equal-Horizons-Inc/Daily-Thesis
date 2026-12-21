import 'package:daily_thesis/services/paper_speech_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('cleans citations, links and common math for speech', () {
    expect(
      paperSpeechChunks(
        'A study',
        r'We measured $\alpha$ [12]. See https://example.com. '
            r'The ratio is $\frac{a}{b}$ and x^{2}.',
      ),
      [
        'A study',
        'We measured alpha. See. The ratio is a divided by b and x to the power of 2.',
      ],
    );
  });

  test('keeps paragraphs separate and limits utterance length', () {
    final chunks = paperSpeechChunks(
      'Title',
      ['First paragraph.', List.filled(300, 'word').join(' ')].join('\n\n'),
    );
    expect(chunks.first, 'Title');
    expect(chunks[1], 'First paragraph.');
    expect(chunks.every((chunk) => chunk.length <= 500), isTrue);
  });
}
