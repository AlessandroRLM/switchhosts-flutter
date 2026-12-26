/// Match coordinates and surrounding line context returned by
/// [findPositionsInContent].
final class FindPosition {
  const FindPosition({
    required this.start,
    required this.end,
    required this.before,
    required this.match,
    required this.after,
    required this.line,
    required this.linePos,
    required this.endLine,
    required this.endLinePos,
  });

  final int start;
  final int end;
  final String before;
  final String match;
  final String after;
  final int line;
  final int linePos;
  final int endLine;
  final int endLinePos;

  Map<String, Object?> toJson() => {
    'start': start,
    'end': end,
    'before': before,
    'match': match,
    'after': after,
    'line': line,
    'line_pos': linePos,
    'end_line': endLine,
    'end_line_pos': endLinePos,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is FindPosition &&
          other.start == start &&
          other.end == end &&
          other.before == before &&
          other.match == match &&
          other.after == after &&
          other.line == line &&
          other.linePos == linePos &&
          other.endLine == endLine &&
          other.endLinePos == endLinePos);

  @override
  int get hashCode => Object.hash(
    start,
    end,
    before,
    match,
    after,
    line,
    linePos,
    endLine,
    endLinePos,
  );

  @override
  String toString() =>
      'FindPosition(start: $start, end: $end, line: $line:$linePos-'
      '$endLine:$endLinePos, match: $match)';
}

/// Finds all matches of [pattern] in [content] and computes line/column
/// positions matching the reference line-tracking algorithm.
List<FindPosition> findPositionsInContent(
  String content,
  RegExp pattern, {
  bool global = true,
}) {
  final matchedTexts = <String>[];
  if (global) {
    for (final m in pattern.allMatches(content)) {
      final text = m.group(0);
      if (text != null) {
        matchedTexts.add(text);
      }
    }
  } else {
    final first = pattern.firstMatch(content);
    final text = first?.group(0);
    if (text != null) {
      matchedTexts.add(text);
    }
  }

  if (matchedTexts.isEmpty) {
    return const [];
  }

  final resultItems = <FindPosition>[];
  var line = 1;
  var start = 0;
  var remaining = content;

  for (final matched in matchedTexts) {
    final idx = remaining.indexOf(matched);
    if (idx == -1) {
      continue;
    }

    final head = remaining.substring(0, idx);
    remaining = remaining.substring(idx + matched.length);

    final headLines = head.split('\n');
    line += headLines.length - 1;
    start += head.length;

    final beforeLines = content.substring(0, start).split('\n');
    final before = switch (beforeLines) {
      [..., final last] => last,
      [] => '',
    };
    final after = switch (remaining.split('\n')) {
      [final first, ...] => first,
      [] => '',
    };

    final matchLines = matched.split('\n');
    final endLine = line + matchLines.length - 1;
    final endLinePos = switch (matchLines) {
      [final single] => before.length + single.length,
      [..., final lastLine] => lastLine.length,
      [] => before.length,
    };

    resultItems.add(
      FindPosition(
        start: start,
        end: start + matched.length,
        before: before,
        match: matched,
        after: after,
        line: line,
        linePos: before.length,
        endLine: endLine,
        endLinePos: endLinePos,
      ),
    );

    // Reference behavior intentionally advances only `start`, leaving `line`
    // unadjusted for multi-line matches.
    start += matched.length;
  }

  return List.unmodifiable(resultItems);
}
