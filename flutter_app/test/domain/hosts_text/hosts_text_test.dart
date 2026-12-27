import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:switchhosts_flutter/src/domain/hosts_text/hosts_normalize.dart';
import 'package:switchhosts_flutter/src/domain/hosts_text/newlines.dart';

final class _OracleCase {
  const _OracleCase({
    required this.id,
    required this.fn,
    required this.args,
    required this.output,
  });

  factory _OracleCase.parse(String line) {
    final Object? decoded = jsonDecode(line);
    if (decoded case {
      'id': final String id,
      'fn': final String fn,
      'args': final List<Object?> args,
      'status': 'ok',
      'output': final Object? output,
    }) {
      return _OracleCase(id: id, fn: fn, args: args, output: output);
    }
    fail('Invalid W1-2 oracle case: $line');
  }

  final String id;
  final String fn;
  final List<Object?> args;
  final Object? output;
}

HostsLine _parseHostsLineObject(Object? raw) {
  if (raw is! Map<String, Object?>) {
    fail('Expected object for HostsLine, got: $raw');
  }
  final ip = switch (raw['ip']) {
    final String value => value,
    null => '',
    final other => fail('Invalid ip: $other'),
  };
  final comment = switch (raw['comment']) {
    final String value => value,
    null => '',
    final other => fail('Invalid comment: $other'),
  };
  final domains = <String>[];
  switch (raw['domains']) {
    case final List<Object?> rawDomains:
      for (final item in rawDomains) {
        if (item is! String) {
          fail('Invalid domain entry: $item');
        }
        domains.add(item);
      }
    case null:
      break;
    case final other:
      fail('Invalid domains: $other');
  }
  return HostsLine(ip: ip, domains: domains, comment: comment);
}

NormalizeOptions _parseNormalizeOptions(Object? raw) {
  if (raw is! Map<String, Object?>) {
    fail('Expected object for NormalizeOptions, got: $raw');
  }
  final removeDuplicates = switch (raw['remove_duplicate_records']) {
    final bool value => value,
    null => false,
    final other => fail('Invalid remove_duplicate_records: $other'),
  };
  final eol = switch (raw['eol']) {
    final String value => value,
    null => null,
    final other => fail('Invalid eol: $other'),
  };
  return NormalizeOptions(removeDuplicateRecords: removeDuplicates, eol: eol);
}

List<_OracleCase> _loadOracleCases() {
  final file = File('../port/oracle/W1-2/cases.jsonl');
  if (!file.existsSync()) {
    throw StateError('Missing W1-2 oracle fixture file: ${file.path}');
  }
  final lines = file.readAsLinesSync();
  return [
    for (final line in lines)
      if (line.trim().isNotEmpty) _OracleCase.parse(line),
  ];
}

void main() {
  group('W1-2 oracle replay', () {
    final cases = _loadOracleCases();

    test('contains all 22 golden cases', () {
      expect(cases.length, 22);
    });

    for (final oracle in cases) {
      test('${oracle.id} (${oracle.fn})', () {
        switch (oracle.fn) {
          case 'parseLine':
            if (oracle.args case [final String input]) {
              expect(parseLine(input).toJson(), equals(oracle.output));
              return;
            }
            fail('Unexpected parseLine args: ${oracle.args}');

          case 'formatLine':
            if (oracle.args case [final Object? rawLine]) {
              final line = _parseHostsLineObject(rawLine);
              expect(formatLine(line), equals(oracle.output));
              return;
            }
            fail('Unexpected formatLine args: ${oracle.args}');

          case 'normalize':
            if (oracle.args case [
              final String input,
              final Object? rawOptions,
            ]) {
              final options = _parseNormalizeOptions(rawOptions);
              expect(
                normalizeHosts(input, options: options),
                equals(oracle.output),
              );
              return;
            }
            fail('Unexpected normalize args: ${oracle.args}');

          case 'normalizeLineEndings':
            if (oracle.args case [final String input]) {
              expect(normalizeLineEndings(input), equals(oracle.output));
              return;
            }
            fail('Unexpected normalizeLineEndings args: ${oracle.args}');

          case 'getLineEndingForPlatform':
            if (oracle.args case [final String platform]) {
              expect(
                getLineEndingForPlatform(platform).value,
                equals(oracle.output),
              );
              return;
            }
            fail('Unexpected getLineEndingForPlatform args: ${oracle.args}');

          case 'restoreLineEndings':
            if (oracle.args case [
              final String input,
              final String rawEnding,
            ]) {
              final ending = LineEnding.tryFromValue(rawEnding);
              if (ending == null) {
                fail('Unknown line ending: $rawEnding');
              }
              expect(restoreLineEndings(input, ending), equals(oracle.output));
              return;
            }
            fail('Unexpected restoreLineEndings args: ${oracle.args}');

          default:
            fail('Unhandled W1-2 oracle function: ${oracle.fn}');
        }
      });
    }
  });

  group('hosts_text domain invariants', () {
    test('HostsLine protects domains with an unmodifiable copy', () {
      final mutable = ['a.test'];
      final line = HostsLine(ip: '127.0.0.1', domains: mutable, comment: 'ok');
      mutable.add('b.test');

      expect(line.domains, equals(['a.test']));
      expect(() => line.domains.add('c.test'), throwsUnsupportedError);
    });

    test('HostsLine supports structural equality and hashCode', () {
      final a = HostsLine(
        ip: '127.0.0.1',
        domains: const ['a.test', 'b.test'],
        comment: 'note',
      );
      final b = HostsLine(
        ip: '127.0.0.1',
        domains: List<String>.of(const ['a.test', 'b.test']),
        comment: 'note',
      );
      final c = HostsLine(
        ip: '127.0.0.2',
        domains: const ['a.test', 'b.test'],
        comment: 'note',
      );

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
    });

    test('formatLine preserves double space when ip and comment lack domains',
        () {
      final line = HostsLine(ip: '127.0.0.1', comment: 'comment');
      expect(formatLine(line), '127.0.0.1  # comment');
    });

    test('normalizeHosts honors explicit eol override', () {
      const input = '127.0.0.1 a.test\n127.0.0.2 a.test';
      final result = normalizeHosts(
        input,
        options: const NormalizeOptions(
          removeDuplicateRecords: true,
          eol: '\r\n',
        ),
      );
      expect(
        result,
        '127.0.0.1 a.test\r\n# invalid hosts (repeated): 127.0.0.2 a.test',
      );
    });

    test('LineEnding.tryFromValue returns null for unsupported values', () {
      expect(LineEnding.tryFromValue('\n'), LineEnding.lf);
      expect(LineEnding.tryFromValue('\r\n'), LineEnding.crlf);
      expect(LineEnding.tryFromValue('\r'), isNull);
    });
  });
}
