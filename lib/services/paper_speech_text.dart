/// Prepares paper text for speech and breaks it into short utterances.
List<String> paperSpeechChunks(String title, String abstract) {
  const maxChunkLength = 500;
  final chunks = <String>[];
  for (final paragraph in ('$title\n\n$abstract').split(RegExp(r'\n\s*\n'))) {
    final cleaned = _cleanSpeechText(paragraph);
    if (cleaned.isEmpty) continue;
    var chunk = '';
    for (var sentence in cleaned.split(RegExp(r'(?<=[.!?])\s+'))) {
      while (sentence.length > maxChunkLength) {
        if (chunk.isNotEmpty) {
          chunks.add(chunk);
          chunk = '';
        }
        var end = sentence.lastIndexOf(' ', maxChunkLength);
        if (end <= 0) end = maxChunkLength;
        chunks.add(sentence.substring(0, end));
        sentence = sentence.substring(end).trimLeft();
      }
      if (chunk.isNotEmpty &&
          chunk.length + 1 + sentence.length > maxChunkLength) {
        chunks.add(chunk);
        chunk = '';
      }
      chunk = chunk.isEmpty ? sentence : '$chunk $sentence';
    }
    if (chunk.isNotEmpty) chunks.add(chunk);
  }
  return chunks;
}

String _cleanSpeechText(String text) {
  const commands = {
    'alpha': 'alpha',
    'beta': 'beta',
    'gamma': 'gamma',
    'delta': 'delta',
    'mu': 'mu',
    'sigma': 'sigma',
    'theta': 'theta',
    'times': ' times ',
    'pm': ' plus or minus ',
    'leq': ' less than or equal to ',
    'geq': ' greater than or equal to ',
    'approx': ' approximately ',
    'infty': ' infinity ',
    'cdot': ' times ',
    'left': '',
    'right': '',
  };
  return text
      .replaceAllMapped(
        RegExp(r'https?://[^\s<>]+', caseSensitive: false),
        (m) => RegExp(r'[.!?,]+$').firstMatch(m[0]!)?.group(0) ?? '',
      )
      .replaceAll(RegExp(r'\[\s*\d+(?:\s*[,–-]\s*\d+)*\s*\]'), '')
      .replaceAll(RegExp(r'\\[\[\]()]'), '')
      .replaceAllMapped(
        RegExp(r'\\frac\{([^{}]+)\}\{([^{}]+)\}'),
        (m) => '${m[1]} divided by ${m[2]}',
      )
      .replaceAllMapped(
        RegExp(r'\\([a-zA-Z]+)'),
        (m) => commands[m[1]] ?? m[1]!,
      )
      .replaceAllMapped(
        RegExp(r'\^\{?(\w+)\}?'),
        (m) => ' to the power of ${m[1]}',
      )
      .replaceAllMapped(RegExp(r'_\{?(\w+)\}?'), (m) => ' subscript ${m[1]}')
      .replaceAll(RegExp(r'[$\{\}]'), '')
      .replaceAll('α', ' alpha ')
      .replaceAll('β', ' beta ')
      .replaceAll('γ', ' gamma ')
      .replaceAll('μ', ' mu ')
      .replaceAll('±', ' plus or minus ')
      .replaceAll('×', ' times ')
      .replaceAllMapped(RegExp(r'\s+([.,!?])'), (m) => m[1]!)
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}
