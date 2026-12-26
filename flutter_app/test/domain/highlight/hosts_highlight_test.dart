import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:switchhosts_flutter/src/domain/highlight/hosts_highlight.dart';

final class _OracleCase {
  const _OracleCase({
    required this.id,
    required this.fn,
    required this.args,
    required this.output,
  });

  final String id;
  final String fn;
  final List<Object?> args;
  final Object? output;

  static _OracleCase? tryParseForHighlight(String line) {
    final Object? decoded = jsonDecode(line);
    if (decoded case {
      'id': final String id,
      'fn': final String fn,
      'args': final List<Object?> args,
      'status': 'ok',
      'output': final Object? output,
    }) {
      if (fn == 'findPositionsInContent' || fn == 'splitContent') {
        return null;
      }
      return _OracleCase(id: id, fn: fn, args: args, output: output);
    }
    fail('Invalid W1-4 oracle case: $line');
  }
}

List<_OracleCase> _loadHighlightCases() {
  final file = File('../port/oracle/W1-4/cases.jsonl');
  if (!file.existsSync()) {
    throw StateError('Missing W1-4 oracle fixture file: ${file.path}');
  }
  final cases = <_OracleCase>[];
  for (final line in file.readAsLinesSync()) {
    if (line.trim().isEmpty) {
      continue;
    }
    final parsed = _OracleCase.tryParseForHighlight(line);
    if (parsed != null) {
      cases.add(parsed);
    }
  }
  return cases;
}

void main() {
  group('W1-4 highlight oracle replay', () {
    final cases = _loadHighlightCases();

    test('contains all 20 highlight/toggle golden cases', () {
      expect(cases.length, 20);
    });

    for (final oracle in cases) {
      test('${oracle.id} (${oracle.fn})', () {
        switch (oracle.fn) {
          case 'escapeHtml':
            if (oracle.args case [final String input]) {
              expect(escapeHtml(input), equals(oracle.output));
              return;
            }
            fail('Unexpected escapeHtml args: ${oracle.args}');

          case 'isHostsCommentLine':
            if (oracle.args case [final String input]) {
              expect(isHostsCommentLine(input), equals(oracle.output));
              return;
            }
            fail('Unexpected isHostsCommentLine args: ${oracle.args}');

          case 'isValidHostsLine':
            if (oracle.args case [final String input]) {
              expect(isValidHostsLine(input), equals(oracle.output));
              return;
            }
            fail('Unexpected isValidHostsLine args: ${oracle.args}');

          case 'highlightHostsLine':
            if (oracle.args case [final String input]) {
              expect(highlightHostsLine(input), equals(oracle.output));
              return;
            }
            fail('Unexpected highlightHostsLine args: ${oracle.args}');

          case 'highlightHostsText':
            if (oracle.args case [final String input]) {
              expect(highlightHostsText(input), equals(oracle.output));
              return;
            }
            fail('Unexpected highlightHostsText args: ${oracle.args}');

          case 'toggleCommentBySelection':
            if (oracle.args case [
              final String code,
              final num selectionStart,
              final num selectionEnd,
              final bool moveToNextLine,
            ]) {
              final actual = toggleCommentBySelection(
                code,
                selectionStart.toInt(),
                selectionEnd.toInt(),
                moveToNextLine: moveToNextLine,
              );
              expect(actual.toJson(), equals(oracle.output));
              return;
            }
            fail('Unexpected toggleCommentBySelection args: ${oracle.args}');

          case 'toggleCommentByLine':
            if (oracle.args case [
              final String code,
              final num lineIndex,
              final num selectionStart,
              final num selectionEnd,
            ]) {
              final actual = toggleCommentByLine(
                code,
                lineIndex.toInt(),
                selectionStart.toInt(),
                selectionEnd.toInt(),
              );
              expect(actual.toJson(), equals(oracle.output));
              return;
            }
            fail('Unexpected toggleCommentByLine args: ${oracle.args}');

          default:
            fail('Unhandled highlight oracle function: ${oracle.fn}');
        }
      });
    }
  });

  group('tokenizeHostsLine', () {
    test('classifies empty, comment, IP entry, and error lines', () {
      expect(tokenizeHostsLine(''), equals(const EmptyLineToken()));
      expect(
        tokenizeHostsLine('  # note'),
        equals(const CommentLineToken('  # note')),
      );
      expect(
        tokenizeHostsLine('  127.0.0.1 localhost # local'),
        equals(
          const IpEntryLineToken(
            indent: '  ',
            ip: '127.0.0.1',
            rest: ' localhost # local',
          ),
        ),
      );
      expect(
        tokenizeHostsLine('invalid line'),
        equals(const ErrorLineToken('invalid line')),
      );
      expect(
        tokenizeHostsLine('   '),
        equals(const ErrorLineToken('   ')),
      );
    });

    test('supports structural equality for CommentToggleResult', () {
      const a = CommentToggleResult(
        content: '# a',
        selectionStart: 2,
        selectionEnd: 3,
        changed: true,
      );
      const b = CommentToggleResult(
        content: '# a',
        selectionStart: 2,
        selectionEnd: 3,
        changed: true,
      );
      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
    });
  });

  group('toggleComment edge cases', () {
    test('reversed selection range toggles touched lines and maps offsets', () {
      final result = toggleCommentBySelection('alpha\nbeta', 10, 0);
      expect(
        result,
        equals(
          const CommentToggleResult(
            content: '# alpha\n# beta',
            selectionStart: 14,
            selectionEnd: 2,
            changed: true,
          ),
        ),
      );
    });

    test('cursor inside removed comment prefix clamps into indent boundary',
        () {
      final result = toggleCommentBySelection('  # foo', 3, 3);
      expect(
        result,
        equals(
          const CommentToggleResult(
            content: '  foo',
            selectionStart: 2,
            selectionEnd: 2,
            changed: true,
          ),
        ),
      );
    });

    test('moveToNextLine on last line jumps to end of content', () {
      final result = toggleCommentBySelection(
        'foo',
        0,
        0,
        moveToNextLine: true,
      );
      expect(
        result,
        equals(
          const CommentToggleResult(
            content: '# foo',
            selectionStart: 5,
            selectionEnd: 5,
            changed: true,
          ),
        ),
      );
    });

    test('negative line index in toggleCommentByLine is a no-op', () {
      final result = toggleCommentByLine('foo\r\nbar', -1, 1, 2);
      expect(
        result,
        equals(
          const CommentToggleResult(
            content: 'foo\nbar',
            selectionStart: 1,
            selectionEnd: 2,
            changed: false,
          ),
        ),
      );
    });
  });
}
