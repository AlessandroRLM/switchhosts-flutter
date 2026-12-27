import 'package:material_ui/material_ui.dart';

import '../state/switch_hosts_scope.dart';
import '../state/switch_hosts_state.dart';
import '../theme/switch_hosts_theme.dart';

typedef _StatusBarSlice = ({
  int lineCount,
  int byteLength,
  bool isReadOnly,
  bool applying,
  String? statusMessage,
  String? errorMessage,
  String lineLabel,
  String readOnlyLabel,
});

String formatByteSize(int bytes) {
  if (bytes < 1024) {
    return '$bytes B';
  }
  final kb = bytes / 1024;
  if (kb < 1024) {
    final fixed = kb.toStringAsFixed(kb >= 100 ? 0 : 1);
    return '$fixed KB';
  }
  final mb = kb / 1024;
  final fixed = mb.toStringAsFixed(mb >= 100 ? 0 : 1);
  return '$fixed MB';
}

final class StatusBar extends StatelessWidget {
  const StatusBar({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);

    return SwitchHostsSelector<_StatusBarSlice>(
      selector: (SwitchHostsState s) {
        final count = s.lineCount;
        return (
          lineCount: count,
          byteLength: s.byteLength,
          isReadOnly: s.isReadOnly,
          applying: s.applying,
          statusMessage: s.statusMessage,
          errorMessage: s.errorMessage,
          lineLabel: count > 1 ? s.i18n.trans('lines') : s.i18n.trans('line'),
          readOnlyLabel: s.i18n.trans('read_only'),
        );
      },
      builder: (BuildContext context, _StatusBarSlice slice, Widget? child) {
        final resolvedLineWord = slice.lineLabel.isEmpty
            ? (slice.lineCount > 1 ? 'lines' : 'line')
            : slice.lineLabel;
        final resolvedReadOnly = slice.readOnlyLabel.isEmpty
            ? 'Read only'
            : slice.readOnlyLabel;
        final errorMessage = slice.errorMessage;
        final statusMessage = slice.statusMessage;

        final String? trailingText;
        final Color trailingColor;
        if (errorMessage != null && errorMessage.isNotEmpty) {
          trailingText = errorMessage;
          trailingColor = colors.editorError;
        } else if (slice.applying) {
          trailingText = 'Applying...';
          trailingColor = colors.fontWeak;
        } else if (statusMessage != null && statusMessage.isNotEmpty) {
          trailingText = statusMessage;
          trailingColor = colors.fontWeak;
        } else {
          trailingText = null;
          trailingColor = colors.fontWeak;
        }

        return DecoratedBox(
          key: const Key('status_bar'),
          decoration: BoxDecoration(
            color: colors.statusBarBg,
            border: Border(top: BorderSide(color: colors.border1)),
          ),
          child: SizedBox(
            height: 24,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                children: [
                  Text(
                    '${slice.lineCount} $resolvedLineWord',
                    style: TextStyle(fontSize: 11, color: colors.fontWeak),
                  ),
                  const SizedBox(width: 16),
                  Text(
                    formatByteSize(slice.byteLength),
                    style: TextStyle(fontSize: 11, color: colors.fontWeak),
                  ),
                  if (slice.isReadOnly) ...[
                    const SizedBox(width: 16),
                    Text(
                      resolvedReadOnly,
                      style: TextStyle(fontSize: 11, color: colors.fontWeak),
                    ),
                  ],
                  const Spacer(),
                  if (trailingText != null)
                    Flexible(
                      child: Text(
                        trailingText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11, color: trailingColor),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
