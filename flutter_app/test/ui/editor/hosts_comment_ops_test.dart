import 'package:flutter_test/flutter_test.dart';
import 'package:switchhosts_flutter/src/ui/editor/hosts_comment_ops.dart';

void main() {
  group('toggleHostsComments', () {
    test('returns empty string for empty content', () {
      expect(toggleHostsComments('', startLine: 0, endLine: 0), equals(''));
      expect(toggleHostsComments('', startLine: -2, endLine: 5), equals(''));
    });

    test('comments and uncomments a single line', () {
      const original = '127.0.0.1 localhost\n10.0.0.1 api.local';

      final commented = toggleHostsComments(
        original,
        startLine: 0,
        endLine: 0,
      );
      expect(commented, equals('# 127.0.0.1 localhost\n10.0.0.1 api.local'));

      final uncommented = toggleHostsComments(
        commented,
        startLine: 0,
        endLine: 0,
      );
      expect(uncommented, equals(original));
    });

    test('comments and uncomments a multi-line range', () {
      const original = '127.0.0.1 a\n127.0.0.1 b\n127.0.0.1 c';

      final commented = toggleHostsComments(
        original,
        startLine: 0,
        endLine: 1,
      );
      expect(commented, equals('# 127.0.0.1 a\n# 127.0.0.1 b\n127.0.0.1 c'));

      final uncommented = toggleHostsComments(
        commented,
        startLine: 0,
        endLine: 1,
      );
      expect(uncommented, equals(original));
    });

    test('comments all non-empty lines when selection is mixed', () {
      const mixed = '# 127.0.0.1 a\n127.0.0.1 b';

      final commented = toggleHostsComments(mixed, startLine: 0, endLine: 1);
      expect(commented, equals('# # 127.0.0.1 a\n# 127.0.0.1 b'));

      final toggledBack = toggleHostsComments(
        commented,
        startLine: 0,
        endLine: 1,
      );
      expect(toggledBack, equals(mixed));
    });

    test('handles indented comments and comments without trailing space', () {
      const input = '  # 127.0.0.1 a\n#127.0.0.1 b';

      expect(
        toggleHostsComments(input, startLine: 0, endLine: 1),
        equals('  127.0.0.1 a\n127.0.0.1 b'),
      );
    });

    test('round-trips indented uncommented lines cleanly', () {
      const original = '  127.0.0.1 indented.local';

      final commented = toggleHostsComments(
        original,
        startLine: 0,
        endLine: 0,
      );
      expect(commented, equals('#   127.0.0.1 indented.local'));

      final uncommented = toggleHostsComments(
        commented,
        startLine: 0,
        endLine: 0,
      );
      expect(uncommented, equals(original));
    });

    test('ignores empty and whitespace-only lines', () {
      const withBlanks = '# 127.0.0.1 a\n\n   \n# 127.0.0.1 b';
      expect(
        toggleHostsComments(withBlanks, startLine: 0, endLine: 3),
        equals('127.0.0.1 a\n\n   \n127.0.0.1 b'),
      );

      const onlyBlanks = '\n   \n';
      expect(
        toggleHostsComments(onlyBlanks, startLine: 0, endLine: 2),
        equals('\n   \n'),
      );
    });

    test('swaps reversed bounds and clamps out-of-bounds indices', () {
      const input = '127.0.0.1 a\n127.0.0.1 b';

      expect(
        toggleHostsComments(input, startLine: 10, endLine: -3),
        equals('# 127.0.0.1 a\n# 127.0.0.1 b'),
      );
    });

    test('normalizes CRLF line endings to LF and preserves trailing newline', () {
      const crlf = '127.0.0.1 a\r\n127.0.0.1 b\r\n';

      expect(
        toggleHostsComments(crlf, startLine: 0, endLine: 1),
        equals('# 127.0.0.1 a\n# 127.0.0.1 b\n'),
      );
    });
  });
}
