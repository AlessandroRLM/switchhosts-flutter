import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:switchhosts_flutter/src/domain/find/find_positions.dart';
import 'package:switchhosts_flutter/src/domain/find/split_content.dart';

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

  static _OracleCase? tryParseForFind(String line) {
    final Object? decoded = jsonDecode(line);
    if (decoded case {
      'id': final String id,
      'fn': final String fn,
      'args': final List<Object?> args,
      'status': 'ok',
      'output': final Object? output,
    }) {
      if (fn == 'findPositionsInContent' || fn == 'splitContent') {
        return _OracleCase(id: id, fn: fn, args: args, output: output);
      }
      return null;
    }
    fail('Invalid W1-4 oracle case: $line');
  }
}

FindPosition _parseFindPosition(Object? raw) {
  if (raw case {
    'start': final num start,
    'end': final num end,
    'before': final String before,
    'match': final String match,
    'after': final String after,
    'line': final num line,
    'line_pos': final num linePos,
    'end_line': final num endLine,
    'end_line_pos': final num endLinePos,
  }) {
    return FindPosition(
      start: start.toInt(),
      end: end.toInt(),
      before: before,
      match: match,
      after: after,
      line: line.toInt(),
      linePos: linePos.toInt(),
      endLine: endLine.toInt(),
      endLinePos: endLinePos.toInt(),
    );
  }
  fail('Invalid FindPosition object: $raw');
}

(RegExp, bool) _parseRegExpSpec(Object? raw) {
  if (raw case {
    'pattern': final String pattern,
    'flags': final String flags,
  }) {
    return (
      RegExp(
        pattern,
        caseSensitive: !flags.contains('i'),
        multiLine: flags.contains('m'),
        dotAll: flags.contains('s'),
        unicode: flags.contains('u'),
      ),
      flags.contains('g'),
    );
  }
  fail('Invalid RegExp spec: $raw');
}

List<_OracleCase> _loadFindCases() {
  final file = File('../port/oracle/W1-4/cases.jsonl');
  if (!file.existsSync()) {
    throw StateError('Missing W1-4 oracle fixture file: ${file.path}');
  }
  final cases = <_OracleCase>[];
  for (final line in file.readAsLinesSync()) {
    if (line.trim().isEmpty) {
      continue;
    }
    final parsed = _OracleCase.tryParseForFind(line);
    if (parsed != null) {
      cases.add(parsed);
    }
  }
  return cases;
}

void main() {
  group('W1-4 find oracle replay', () {
    final cases = _loadFindCases();

    test('contains all 8 find/split golden cases', () {
      expect(cases.length, 8);
    });

    for (final oracle in cases) {
      test('${oracle.id} (${oracle.fn})', () {
        switch (oracle.fn) {
          case 'findPositionsInContent':
            if (oracle.args case [
              final String content,
              final Object? rawSpec,
            ]) {
              final (pattern, isGlobal) = _parseRegExpSpec(rawSpec);
              final actual = findPositionsInContent(
                content,
                pattern,
                global: isGlobal,
              ).map((item) => item.toJson()).toList();
              expect(actual, equals(oracle.output));
              return;
            }
            fail('Unexpected findPositionsInContent args: ${oracle.args}');

          case 'splitContent':
            if (oracle.args case [
              final String content,
              final List<Object?> rawMatches,
            ]) {
              final matches = [
                for (final item in rawMatches) _parseFindPosition(item),
              ];
              final actual = splitContent(
                content,
                matches,
              ).map((part) => part.toJson()).toList();
              expect(actual, equals(oracle.output));
              return;
            }
            fail('Unexpected splitContent args: ${oracle.args}');

          default:
            fail('Unhandled find oracle function: ${oracle.fn}');
        }
      });
    }
  });

  group('find domain invariants', () {
    test('returns unmodifiable lists and supports value equality', () {
      final positions = findPositionsInContent('alpha alpha', RegExp('alpha'));
      expect(() => positions.add(positions.first), throwsUnsupportedError);
      expect(positions[0], isNot(equals(positions[1])));
      const positionCopy = FindPosition(
        start: 0,
        end: 5,
        before: '',
        match: 'alpha',
        after: ' alpha',
        line: 1,
        linePos: 0,
        endLine: 1,
        endLinePos: 5,
      );
      expect(positions[0], equals(positionCopy));
      expect(positions[0].hashCode, equals(positionCopy.hashCode));

      final parts = splitContent('alpha alpha', positions);
      expect(() => parts.add(parts.first), throwsUnsupportedError);
      expect(
        parts.first,
        equals(
          const ContentSplitPart(before: '', match: 'alpha', after: ''),
        ),
      );
      expect(
        parts.first.hashCode,
        equals(
          const ContentSplitPart(
            before: '',
            match: 'alpha',
            after: '',
          ).hashCode,
        ),
      );
    });

    test('non-global search returns only first match', () {
      final positions = findPositionsInContent(
        'foo bar foo',
        RegExp('foo'),
        global: false,
      );
      expect(positions.length, 1);
      expect(positions.first.start, 0);
      expect(positions.first.end, 3);
    });

    test('tracks same-line and post-multiline boundaries accurately', () {
      final sameLine = findPositionsInContent(
        'aa x bb x cc\nsecond x line',
        RegExp('x'),
      );
      expect(sameLine.length, 3);
      expect(sameLine[0].before, 'aa ');
      expect(sameLine[0].after, ' bb x cc');
      expect(sameLine[0].line, 1);
      expect(sameLine[1].before, 'aa x bb ');
      expect(sameLine[1].after, ' cc');
      expect(sameLine[1].line, 1);
      expect(sameLine[2].before, 'second ');
      expect(sameLine[2].after, ' line');
      expect(sameLine[2].line, 2);

      final afterMultiline = findPositionsInContent(
        'start\nmid tail end',
        RegExp(r'start\nmid|end'),
      );
      expect(afterMultiline.length, 2);
      expect(afterMultiline[0].before, '');
      expect(afterMultiline[0].after, ' tail end');
      expect(afterMultiline[0].endLine, 2);
      expect(afterMultiline[0].endLinePos, 3);
      expect(afterMultiline[1].before, 'mid tail ');
      expect(afterMultiline[1].after, '');
    });
  });
}
