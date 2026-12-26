/// Platform line-ending representation and normalization helpers.
enum LineEnding {
  lf('\n'),
  crlf('\r\n');

  const LineEnding(this.value);

  final String value;

  static LineEnding? tryFromValue(String raw) {
    for (final ending in values) {
      if (ending.value == raw) {
        return ending;
      }
    }
    return null;
  }
}

final RegExp _lineEndingPattern = RegExp(r'\r\n?');

/// Converts CRLF (`\r\n`) and lone CR (`\r`) sequences into LF (`\n`).
String normalizeLineEndings(String content) =>
    content.replaceAll(_lineEndingPattern, '\n');

/// Returns the default line ending for a Node-style platform identifier.
LineEnding getLineEndingForPlatform(String platform) =>
    platform == 'win32' ? LineEnding.crlf : LineEnding.lf;

/// Normalizes all line endings in [content] and then applies [lineEnding].
String restoreLineEndings(String content, LineEnding lineEnding) {
  final normalized = normalizeLineEndings(content);
  return switch (lineEnding) {
    LineEnding.crlf => normalized.replaceAll('\n', '\r\n'),
    LineEnding.lf => normalized,
  };
}
