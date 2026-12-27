import 'package:meta/meta.dart';

import 'find_positions.dart';

/// A single segmented match chunk produced by [splitContent].
@immutable
final class ContentSplitPart {
  const ContentSplitPart({
    required this.before,
    required this.match,
    required this.after,
  });

  final String before;
  final String match;
  final String after;

  Map<String, Object?> toJson() => {
    'before': before,
    'match': match,
    'after': after,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ContentSplitPart &&
          other.before == before &&
          other.match == match &&
          other.after == after);

  @override
  int get hashCode => Object.hash(before, match, after);

  @override
  String toString() =>
      'ContentSplitPart(before: $before, match: $match, after: $after)';
}

/// Splits [content] into before/match/after segments aligned with [matches].
List<ContentSplitPart> splitContent(
  String content,
  List<FindPosition> matches,
) {
  final parts = <ContentSplitPart>[];
  var lastEnd = 0;

  for (var idx = 0; idx < matches.length; idx += 1) {
    final result = matches[idx];
    final clampedLastEnd = lastEnd.clamp(0, content.length);
    final clampedStart = result.start.clamp(0, content.length);
    final before = clampedStart > clampedLastEnd
        ? content.substring(clampedLastEnd, clampedStart)
        : '';
    var after = '';

    lastEnd += before.length + result.match.length;
    if (idx == matches.length - 1) {
      final tailStart = lastEnd.clamp(0, content.length);
      after = content.substring(tailStart);
    }

    parts.add(
      ContentSplitPart(
        before: before,
        match: result.match,
        after: after,
      ),
    );
  }

  return List.unmodifiable(parts);
}
