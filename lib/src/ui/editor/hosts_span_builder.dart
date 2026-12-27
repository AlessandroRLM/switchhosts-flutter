import 'package:material_ui/material_ui.dart';
import 'package:re_editor/re_editor.dart';

import '../../domain/highlight/hosts_highlight.dart';
import '../theme/switch_hosts_theme.dart';

TextStyle? _cachedBaseStyle;
SwitchHostsColors? _cachedColors;
TextStyle? _cachedCommentStyle;
TextStyle? _cachedErrorStyle;
TextStyle? _cachedIpStyle;

({TextStyle comment, TextStyle error, TextStyle ip}) _resolveHighlightStyles(
  TextStyle baseStyle,
  SwitchHostsColors colors,
) {
  if (_cachedBaseStyle == baseStyle && _cachedColors == colors) {
    final comment = _cachedCommentStyle;
    final error = _cachedErrorStyle;
    final ip = _cachedIpStyle;
    if (comment != null && error != null && ip != null) {
      return (comment: comment, error: error, ip: ip);
    }
  }
  final comment = baseStyle.copyWith(color: colors.editorComment);
  final error = baseStyle.copyWith(color: colors.editorError);
  final ip = baseStyle.copyWith(color: colors.editorIp);
  _cachedBaseStyle = baseStyle;
  _cachedColors = colors;
  _cachedCommentStyle = comment;
  _cachedErrorStyle = error;
  _cachedIpStyle = ip;
  return (comment: comment, error: error, ip: ip);
}

/// Builds a syntax-highlighted [TextSpan] for a single hosts file [line] using
/// [tokenizeHostsLine] and semantic colors from [colors].
TextSpan buildHostsLineSpan({
  required String line,
  required TextStyle baseStyle,
  required SwitchHostsColors colors,
}) {
  final styles = _resolveHighlightStyles(baseStyle, colors);
  return switch (tokenizeHostsLine(line)) {
    EmptyLineToken() => TextSpan(text: '', style: baseStyle),
    CommentLineToken(:final text) => TextSpan(
      text: text,
      style: styles.comment,
    ),
    ErrorLineToken(:final text) => TextSpan(
      text: text,
      style: styles.error,
    ),
    IpEntryLineToken(:final indent, :final ip, :final rest) => TextSpan(
      style: baseStyle,
      children: <InlineSpan>[
        if (indent.isNotEmpty) TextSpan(text: indent),
        TextSpan(text: ip, style: styles.ip),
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
