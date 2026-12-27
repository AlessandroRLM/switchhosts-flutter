import 'package:material_ui/material_ui.dart';
import 'package:re_editor/re_editor.dart';

import '../../domain/highlight/hosts_highlight.dart';
import '../theme/switch_hosts_theme.dart';

/// Builds a syntax-highlighted [TextSpan] for a single hosts file [line] using
/// [tokenizeHostsLine] and semantic colors from [colors].
TextSpan buildHostsLineSpan({
  required String line,
  required TextStyle baseStyle,
  required SwitchHostsColors colors,
}) {
  return switch (tokenizeHostsLine(line)) {
    EmptyLineToken() => TextSpan(text: '', style: baseStyle),
    CommentLineToken(:final text) => TextSpan(
      text: text,
      style: baseStyle.copyWith(color: colors.editorComment),
    ),
    ErrorLineToken(:final text) => TextSpan(
      text: text,
      style: baseStyle.copyWith(color: colors.editorError),
    ),
    IpEntryLineToken(:final indent, :final ip, :final rest) => TextSpan(
      style: baseStyle,
      children: <InlineSpan>[
        if (indent.isNotEmpty) TextSpan(text: indent),
        TextSpan(
          text: ip,
          style: baseStyle.copyWith(color: colors.editorIp),
        ),
        if (rest.isNotEmpty) TextSpan(text: rest),
      ],
    ),
  };
}

/// Top-level `CodeLineSpanBuilder` callback for `re_editor`'s
/// `CodeLineEditingController(spanBuilder: ...)`.
TextSpan hostsCodeLineSpanBuilder({
  required BuildContext context,
  required int index,
  required CodeLine codeLine,
  required TextSpan textSpan,
  required TextStyle style,
}) {
  return buildHostsLineSpan(
    line: codeLine.text,
    baseStyle: style,
    colors: SwitchHostsColors.of(context),
  );
}
