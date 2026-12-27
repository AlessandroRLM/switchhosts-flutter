import 'dart:math' as math;

import 'package:meta/meta.dart';

import '../hosts_text/newlines.dart';

final RegExp _hostsLinePattern = RegExp(
  r'^\s*([\d.]+|[\da-f:.%lo]+)\s+\w',
  caseSensitive: false,
);
final RegExp _commentLineTestPattern = RegExp(r'^\s*#');
final RegExp _commentLinePrefixPattern = RegExp(r'^(\s*)#\s*');
final RegExp _ipExtractPattern = RegExp(r'^(\s*)([\w.:%]+)');
final RegExp _blankLinePattern = RegExp(r'^\s*$');

/// Closed token classification for a single hosts file line.
sealed class HostsLineToken {
  const HostsLineToken();
}

@immutable
final class EmptyLineToken extends HostsLineToken {
  const EmptyLineToken();

  @override
  bool operator ==(Object other) => other is EmptyLineToken;

  @override
  int get hashCode => runtimeType.hashCode;
}

@immutable
final class CommentLineToken extends HostsLineToken {
  const CommentLineToken(this.text);

  final String text;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CommentLineToken && other.text == text);

  @override
  int get hashCode => Object.hash(runtimeType, text);
}

@immutable
final class IpEntryLineToken extends HostsLineToken {
  const IpEntryLineToken({
    required this.indent,
    required this.ip,
    required this.rest,
  });

  final String indent;
  final String ip;
  final String rest;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is IpEntryLineToken &&
          other.indent == indent &&
          other.ip == ip &&
          other.rest == rest);

  @override
  int get hashCode => Object.hash(runtimeType, indent, ip, rest);
}

@immutable
final class ErrorLineToken extends HostsLineToken {
  const ErrorLineToken(this.text);

  final String text;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is ErrorLineToken && other.text == text);

  @override
  int get hashCode => Object.hash(runtimeType, text);
}

/// Escapes HTML metacharacters using the reference entity mapping.
String escapeHtml(String text) => text
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#039;');

/// Returns whether [line] begins with optional whitespace followed by `#`.
bool isHostsCommentLine(String line) => _commentLineTestPattern.hasMatch(line);

/// Returns whether [line] starts with a valid IPv4/IPv6 token and hostname.
bool isValidHostsLine(String line) => _hostsLinePattern.hasMatch(line);

/// Tokenizes a single hosts line into a structured [HostsLineToken].
HostsLineToken tokenizeHostsLine(String line) {
  if (line.isEmpty) {
    return const EmptyLineToken();
  }

  var index = 0;
  while (index < line.length) {
    final codeUnit = line.codeUnitAt(index);
    if (codeUnit != 0x20 &&
        codeUnit != 0x09 &&
        codeUnit != 0x0D &&
        codeUnit != 0x0A &&
        codeUnit != 0x0B &&
        codeUnit != 0x0C) {
      break;
    }
    index += 1;
  }
  if (index < line.length && line.codeUnitAt(index) == 0x23 /* '#' */) {
    return CommentLineToken(line);
  }
  if (index == line.length) {
    return ErrorLineToken(line);
  }

  if (!isValidHostsLine(line)) {
    return ErrorLineToken(line);
  }

  final match = _ipExtractPattern.firstMatch(line);
  if (match == null) {
    return ErrorLineToken(line);
  }

  final indent = match.group(1) ?? '';
  final ip = match.group(2) ?? '';
  final rest = line.substring(indent.length + ip.length);
  return IpEntryLineToken(indent: indent, ip: ip, rest: rest);
}

/// Renders syntax-highlighted HTML for a single hosts line.
String highlightHostsLine(String line) => switch (tokenizeHostsLine(line)) {
  EmptyLineToken() => '',
  CommentLineToken(:final text) =>
    '<span class="hl-comment">${escapeHtml(text)}</span>',
  ErrorLineToken(:final text) =>
    '<span class="hl-error">${escapeHtml(text)}</span>',
  IpEntryLineToken(:final indent, :final ip, :final rest) =>
    '${escapeHtml(indent)}<span class="hl-ip">${escapeHtml(ip)}</span>${escapeHtml(rest)}',
};

/// Normalizes line endings and highlights every line in [code].
String highlightHostsText(String code) => normalizeLineEndings(code)
    .split('\n')
    .map(highlightHostsLine)
    .join('\n');

/// Updated document content and cursor selection after a comment toggle.
@immutable
final class CommentToggleResult {
  const CommentToggleResult({
    required this.content,
    required this.selectionStart,
    required this.selectionEnd,
    required this.changed,
  });

  final String content;
  final int selectionStart;
  final int selectionEnd;
  final bool changed;

  Map<String, Object?> toJson() => {
    'content': content,
    'selectionStart': selectionStart,
    'selectionEnd': selectionEnd,
    'changed': changed,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CommentToggleResult &&
          other.content == content &&
          other.selectionStart == selectionStart &&
          other.selectionEnd == selectionEnd &&
          other.changed == changed);

  @override
  int get hashCode =>
      Object.hash(content, selectionStart, selectionEnd, changed);

  @override
  String toString() =>
      'CommentToggleResult(selectionStart: $selectionStart, '
      'selectionEnd: $selectionEnd, changed: $changed, content: $content)';
}

final class _LineInfo {
  const _LineInfo({
    required this.start,
    required this.text,
  });

  final int start;
  final String text;
}

sealed class _TextTransform {
  const _TextTransform();
}

final class _InsertTransform extends _TextTransform {
  const _InsertTransform({
    required this.at,
    required this.length,
  });

  final int at;
  final int length;
}

final class _RemoveTransform extends _TextTransform {
  const _RemoveTransform({
    required this.start,
    required this.end,
  });

  final int start;
  final int end;
}

final class _ToggleLineResult {
  const _ToggleLineResult({
    required this.nextText,
    required this.changed,
    this.transform,
  });

  final String nextText;
  final bool changed;
  final _TextTransform? transform;
}

List<_LineInfo> _getLines(String code) {
  final parts = normalizeLineEndings(code).split('\n');
  final lines = <_LineInfo>[];
  var start = 0;

  for (final text in parts) {
    lines.add(_LineInfo(start: start, text: text));
    start += text.length + 1;
  }

  return lines;
}

int _getLineIndexAtOffset(List<_LineInfo> lines, int offset) {
  if (lines.isEmpty) {
    return 0;
  }

  for (var i = lines.length - 1; i >= 0; i -= 1) {
    if (offset >= lines[i].start) {
      return i;
    }
  }

  return 0;
}

_ToggleLineResult _toggleLine(String line, int lineStart) {
  if (_blankLinePattern.hasMatch(line)) {
    return _ToggleLineResult(nextText: line, changed: false);
  }

  final commentMatch = _commentLinePrefixPattern.firstMatch(line);
  if (commentMatch != null) {
    final indent = commentMatch.group(1) ?? '';
    final fullMatch = commentMatch.group(0) ?? '';
    return _ToggleLineResult(
      nextText: line.replaceFirst(_commentLinePrefixPattern, indent),
      changed: true,
      transform: _RemoveTransform(
        start: lineStart + indent.length,
        end: lineStart + fullMatch.length,
      ),
    );
  }

  return _ToggleLineResult(
    nextText: '# $line',
    changed: true,
    transform: _InsertTransform(at: lineStart, length: 2),
  );
}

int _mapOffset(int offset, List<_TextTransform> transforms) {
  var mapped = offset;

  for (final transform in transforms) {
    switch (transform) {
      case _InsertTransform(:final at, :final length):
        if (offset >= at) {
          mapped += length;
        }
      case _RemoveTransform(:final start, :final end):
        if (offset <= start) {
          continue;
        }
        if (offset < end) {
          mapped -= offset - start;
          continue;
        }
        mapped -= end - start;
    }
  }

  return mapped;
}

List<int> _getLineStartOffsets(List<String> lines) {
  final starts = <int>[];
  var start = 0;

  for (final line in lines) {
    starts.add(start);
    start += line.length + 1;
  }

  return starts;
}

CommentToggleResult _toggleCommentLines(
  String code,
  int selectionStart,
  int selectionEnd,
  int startLineIndex,
  int endLineIndex, {
  required bool moveToNextLine,
}) {
  final lines = _getLines(code);
  final nextLines = [for (final line in lines) line.text];
  final transforms = <_TextTransform>[];
  var changed = false;

  for (var i = startLineIndex; i <= endLineIndex; i += 1) {
    final line = lines[i];
    final result = _toggleLine(line.text, line.start);
    nextLines[i] = result.nextText;
    changed = changed || result.changed;
    final transform = result.transform;
    if (transform != null) {
      transforms.add(transform);
    }
  }

  if (!changed) {
    return CommentToggleResult(
      content: code,
      selectionStart: selectionStart,
      selectionEnd: selectionEnd,
      changed: false,
    );
  }

  final nextContent = nextLines.join('\n');
  if (moveToNextLine && selectionStart == selectionEnd) {
    final nextStarts = _getLineStartOffsets(nextLines);
    final nextLineIndex = startLineIndex + 1;
    final nextOffset = nextLineIndex < nextStarts.length
        ? nextStarts[nextLineIndex]
        : nextContent.length;
    return CommentToggleResult(
      content: nextContent,
      selectionStart: nextOffset,
      selectionEnd: nextOffset,
      changed: true,
    );
  }

  return CommentToggleResult(
    content: nextContent,
    selectionStart: _mapOffset(selectionStart, transforms),
    selectionEnd: _mapOffset(selectionEnd, transforms),
    changed: true,
  );
}

/// Toggles comments on all lines touched by `[selectionStart, selectionEnd]`.
CommentToggleResult toggleCommentBySelection(
  String code,
  int selectionStart,
  int selectionEnd, {
  bool moveToNextLine = false,
}) {
  final normalizedCode = normalizeLineEndings(code);
  final lines = _getLines(normalizedCode);
  final start = math.min(selectionStart, selectionEnd);
  final end = math.max(selectionStart, selectionEnd);
  final startLineIndex = _getLineIndexAtOffset(lines, start);
  final endLineIndex = start == end
      ? startLineIndex
      : _getLineIndexAtOffset(lines, math.max(start, end - 1));

  return _toggleCommentLines(
    normalizedCode,
    selectionStart,
    selectionEnd,
    startLineIndex,
    endLineIndex,
    moveToNextLine: moveToNextLine,
  );
}

/// Toggles comment state on a single zero-based [lineIndex].
CommentToggleResult toggleCommentByLine(
  String code,
  int lineIndex,
  int selectionStart,
  int selectionEnd,
) {
  final normalizedCode = normalizeLineEndings(code);
  final lines = _getLines(normalizedCode);
  if (lineIndex < 0 || lineIndex >= lines.length) {
    return CommentToggleResult(
      content: normalizedCode,
      selectionStart: selectionStart,
      selectionEnd: selectionEnd,
      changed: false,
    );
  }

  return _toggleCommentLines(
    normalizedCode,
    selectionStart,
    selectionEnd,
    lineIndex,
    lineIndex,
    moveToNextLine: false,
  );
}
