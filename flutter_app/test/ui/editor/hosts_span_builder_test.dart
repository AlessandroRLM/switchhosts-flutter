import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:re_editor/re_editor.dart';
import 'package:switchhosts_flutter/src/ui/editor/hosts_span_builder.dart';
import 'package:switchhosts_flutter/src/ui/theme/switch_hosts_theme.dart';

void _collectColoredTexts(
  InlineSpan span,
  Color? inheritedColor,
  List<(String text, Color? color)> out,
) {
  if (span is TextSpan) {
    final effectiveColor = span.style?.color ?? inheritedColor;
    final text = span.text;
    if (text != null && text.isNotEmpty) {
      out.add((text, effectiveColor));
    }
    final children = span.children;
    if (children != null) {
      for (final child in children) {
        _collectColoredTexts(child, effectiveColor, out);
      }
    }
  }
}

void _expectHighlights(SwitchHostsColors colors) {
  final baseStyle = TextStyle(color: colors.editorText, fontSize: 14);

  final emptySpan = buildHostsLineSpan(
    line: '',
    baseStyle: baseStyle,
    colors: colors,
  );
  expect(emptySpan.text, equals(''));
  expect(emptySpan.style, equals(baseStyle));

  final commentSpan = buildHostsLineSpan(
    line: '  # indented comment',
    baseStyle: baseStyle,
    colors: colors,
  );
  expect(commentSpan.text, equals('  # indented comment'));
  expect(commentSpan.style?.color, equals(colors.editorComment));

  final ipv4Span = buildHostsLineSpan(
    line: '127.0.0.1 localhost # inline',
    baseStyle: baseStyle,
    colors: colors,
  );
  final ipv4Segments = <(String text, Color? color)>[];
  _collectColoredTexts(ipv4Span, ipv4Span.style?.color, ipv4Segments);
  expect(
    ipv4Segments,
    equals(<(String text, Color? color)>[
      ('127.0.0.1', colors.editorIp),
      (' localhost # inline', colors.editorText),
    ]),
  );

  final indentedIpv4Span = buildHostsLineSpan(
    line: '  10.0.0.5 api.local',
    baseStyle: baseStyle,
    colors: colors,
  );
  final indentedSegments = <(String text, Color? color)>[];
  _collectColoredTexts(
    indentedIpv4Span,
    indentedIpv4Span.style?.color,
    indentedSegments,
  );
  expect(
    indentedSegments,
    equals(<(String text, Color? color)>[
      ('  ', colors.editorText),
      ('10.0.0.5', colors.editorIp),
      (' api.local', colors.editorText),
    ]),
  );

  final ipv6Span = buildHostsLineSpan(
    line: '::1 ip6-localhost',
    baseStyle: baseStyle,
    colors: colors,
  );
  final ipv6Segments = <(String text, Color? color)>[];
  _collectColoredTexts(ipv6Span, ipv6Span.style?.color, ipv6Segments);
  expect(
    ipv6Segments,
    equals(<(String text, Color? color)>[
      ('::1', colors.editorIp),
      (' ip6-localhost', colors.editorText),
    ]),
  );

  final scopedIpv6Span = buildHostsLineSpan(
    line: 'fe80::1%lo0 link.local',
    baseStyle: baseStyle,
    colors: colors,
  );
  final scopedSegments = <(String text, Color? color)>[];
  _collectColoredTexts(
    scopedIpv6Span,
    scopedIpv6Span.style?.color,
    scopedSegments,
  );
  expect(
    scopedSegments,
    equals(<(String text, Color? color)>[
      ('fe80::1%lo0', colors.editorIp),
      (' link.local', colors.editorText),
    ]),
  );

  final errorSpan = buildHostsLineSpan(
    line: 'not-an-ip invalid.local',
    baseStyle: baseStyle,
    colors: colors,
  );
  expect(errorSpan.text, equals('not-an-ip invalid.local'));
  expect(errorSpan.style?.color, equals(colors.editorError));

  final danglingIpSpan = buildHostsLineSpan(
    line: '127.0.0.1',
    baseStyle: baseStyle,
    colors: colors,
  );
  expect(danglingIpSpan.text, equals('127.0.0.1'));
  expect(danglingIpSpan.style?.color, equals(colors.editorError));
}

void main() {
  group('buildHostsLineSpan', () {
    test('highlights lines using light palette colors', () {
      _expectHighlights(SwitchHostsColors.light);
    });

    test('highlights lines using dark palette colors', () {
      _expectHighlights(SwitchHostsColors.dark);
    });
  });

  testWidgets('hostsCodeLineSpanBuilder resolves colors from active theme', (
    WidgetTester tester,
  ) async {
    TextSpan? builtLight;
    TextSpan? builtDark;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildSwitchHostsTheme(Brightness.dark),
        home: Builder(
          builder: (BuildContext context) {
            builtDark = hostsCodeLineSpanBuilder(
              context: context,
              index: 0,
              codeLine: const CodeLine('# dark comment'),
              textSpan: const TextSpan(text: '# dark comment'),
              style: TextStyle(color: SwitchHostsColors.dark.editorText),
            );
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    expect(builtDark?.style?.color, equals(SwitchHostsColors.dark.editorComment));

    await tester.pumpWidget(
      MaterialApp(
        theme: buildSwitchHostsTheme(Brightness.light),
        themeAnimationDuration: Duration.zero,
        home: Builder(
          builder: (BuildContext context) {
            builtLight = hostsCodeLineSpanBuilder(
              context: context,
              index: 0,
              codeLine: const CodeLine('127.0.0.1 localhost'),
              textSpan: const TextSpan(text: '127.0.0.1 localhost'),
              style: TextStyle(color: SwitchHostsColors.light.editorText),
            );
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    final segments = <(String text, Color? color)>[];
    final span = builtLight;
    expect(span, isNotNull);
    if (span != null) {
      _collectColoredTexts(span, span.style?.color, segments);
    }
    expect(
      segments,
      equals(<(String text, Color? color)>[
        ('127.0.0.1', SwitchHostsColors.light.editorIp),
        (' localhost', SwitchHostsColors.light.editorText),
      ]),
    );
  });
}
