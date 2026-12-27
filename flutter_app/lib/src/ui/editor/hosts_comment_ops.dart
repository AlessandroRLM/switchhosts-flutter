import '../../domain/hosts_text/newlines.dart';

final RegExp _commentTestPattern = RegExp(r'^\s*#');
final RegExp _commentPrefixPattern = RegExp(r'^(\s*)# ?');

/// Toggles `# ` line comments across the inclusive `[startLine..endLine]` range.
///
/// Rules:
/// - Line endings are normalized to `\n`.
/// - Empty input returns `''`.
/// - Reversed bounds are swapped and clamped to valid zero-based line indices.
/// - Blank/whitespace-only lines are ignored when choosing comment vs. uncomment
///   and left unchanged.
/// - If every non-empty line in range starts with optional whitespace followed
///   by `#`, removes one `# ` or `#` after that leading whitespace.
/// - Otherwise, prefixes every non-empty line in range with `# ` at line start.
String toggleHostsComments(
  String content, {
  required int startLine,
  required int endLine,
}) {
  final normalized = normalizeLineEndings(content);
  if (normalized.isEmpty) {
    return '';
  }

  final lines = normalized.split('\n');
  final rawStart = startLine <= endLine ? startLine : endLine;
  final rawEnd = startLine <= endLine ? endLine : startLine;
  final lastIndex = lines.length - 1;
  final from = rawStart.clamp(0, lastIndex);
  final to = rawEnd.clamp(0, lastIndex);

  var hasNonEmptyLine = false;
  var allCommented = true;
  for (var i = from; i <= to; i++) {
    final line = lines[i];
    if (line.trim().isEmpty) {
      continue;
    }
    hasNonEmptyLine = true;
    if (!_commentTestPattern.hasMatch(line)) {
      allCommented = false;
      break;
    }
  }

  if (!hasNonEmptyLine) {
    return normalized;
  }

  for (var i = from; i <= to; i++) {
    final line = lines[i];
    if (line.trim().isEmpty) {
      continue;
    }
    if (allCommented) {
      final match = _commentPrefixPattern.firstMatch(line);
      if (match != null) {
        final indent = match.group(1) ?? '';
        lines[i] = line.replaceFirst(_commentPrefixPattern, indent);
      }
    } else {
      lines[i] = '# $line';
    }
  }

  return lines.join('\n');
}
