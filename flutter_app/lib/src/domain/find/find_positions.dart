import 'package:meta/meta.dart';

/// Match coordinates and surrounding line context returned by
/// [findPositionsInContent].
@immutable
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
/// positions matching the reference line-tracking algorithm in O(N) time.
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
  var cursor = 0;

  for (final matched in matchedTexts) {
    final matchStart = content.indexOf(matched, cursor);
    if (matchStart == -1) {
      continue;
    }

    line += _countNewlines(content, cursor, matchStart);
    final matchEnd = matchStart + matched.length;

    final prevNl = matchStart == 0 ? -1 : content.lastIndexOf('\n', matchStart - 1);
    final before = content.substring(prevNl + 1, matchStart);

    final nextNl = content.indexOf('\n', matchEnd);
    final after = nextNl == -1
        ? content.substring(matchEnd)
        : content.substring(matchEnd, nextNl);

    final lastMatchNl = matched.lastIndexOf('\n');
    final int endLine;
    final int endLinePos;
    if (lastMatchNl == -1) {
      endLine = line;
      endLinePos = before.length + matched.length;
    } else {
      endLine = line + _countNewlines(matched, 0, matched.length);
      endLinePos = matched.length - lastMatchNl - 1;
    }

    resultItems.add(
      FindPosition(
        start: matchStart,
        end: matchEnd,
        before: before,
        match: matched,
        after: after,
        line: line,
        linePos: before.length,
        endLine: endLine,
        endLinePos: endLinePos,
      ),
    );

    // Reference behavior intentionally advances only the offset cursor, leaving
    // `line` unadjusted for multi-line matches.
    cursor = matchEnd;
  }

  return List.unmodifiable(resultItems);
}

int _countNewlines(String text, int start, int end) {
  var count = 0;
  for (var i = start; i < end; i += 1) {
    if (text.codeUnitAt(i) == 0x0A) {
      count += 1;
    }
  }
  return count;
}
