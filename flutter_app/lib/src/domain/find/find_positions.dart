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

const int _newlineCodeUnit = 0x0A;

/// Finds all matches of [pattern] in [content] and computes line/column
/// positions matching the reference line-tracking algorithm in O(N) time.
List<FindPosition> findPositionsInContent(
  String content,
  RegExp pattern, {
  bool global = true,
}) {
  final matchedTexts = <String>[];
  if (global) {
    for (final match in pattern.allMatches(content)) {
      final text = match.group(0);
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
  var currentLineStart = 0;
  var currentLineEnd = -1;

  for (final matched in matchedTexts) {
    final matchStart = content.indexOf(matched, cursor);
    if (matchStart == -1) {
      continue;
    }

    for (var offset = cursor; offset < matchStart; offset += 1) {
      if (content.codeUnitAt(offset) == _newlineCodeUnit) {
        line += 1;
        currentLineStart = offset + 1;
        currentLineEnd = -1;
      }
    }

    final matchEnd = matchStart + matched.length;
    final before = content.substring(currentLineStart, matchStart);

    if (currentLineEnd == -1 || matchEnd > currentLineEnd) {
      final nextNewlineIndex = content.indexOf('\n', matchEnd);
      currentLineEnd =
          nextNewlineIndex == -1 ? content.length : nextNewlineIndex;
    }
    final after = content.substring(matchEnd, currentLineEnd);

    final lastMatchNewlineIndex = matched.lastIndexOf('\n');
    final int endLine;
    final int endLinePos;
    if (lastMatchNewlineIndex == -1) {
      endLine = line;
      endLinePos = before.length + matched.length;
    } else {
      endLine = line + _countNewlines(matched, 0, matched.length);
      endLinePos = matched.length - lastMatchNewlineIndex - 1;
      currentLineStart = matchStart + lastMatchNewlineIndex + 1;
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
  for (var offset = start; offset < end; offset += 1) {
    if (text.codeUnitAt(offset) == _newlineCodeUnit) {
      count += 1;
    }
  }
  return count;
}
