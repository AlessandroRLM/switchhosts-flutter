import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:re_editor/re_editor.dart';

import '../../domain/models/models.dart';
import '../state/switch_hosts_controller.dart';
import '../state/switch_hosts_scope.dart';
import '../state/switch_hosts_state.dart';
import '../theme/switch_hosts_theme.dart';
import 'hosts_span_builder.dart';

typedef _ReadOnlyBannerInfo = ({
  SelectedTarget selectedTarget,
  HostItem? selectedHostItem,
  String readOnlyLabel,
  String systemHostsLabel,
  String remoteLabel,
  String lastRefreshLabel,
  String refreshLabel,
  String groupLabel,
  String folderLabel,
  String trashcanLabel,
  String untitledLabel,
});

final class HostsViewerPane extends StatefulWidget {
  const HostsViewerPane({super.key});

  @override
  State<HostsViewerPane> createState() => _HostsViewerPaneState();
}

final class _HostsViewerPaneState extends State<HostsViewerPane> {
  SwitchHostsController? _controller;
  CodeLineEditingController? _codeController;
  int _lastRevision = -1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextController = SwitchHostsScope.read(context);
    if (!identical(_controller, nextController)) {
      _controller?.removeListener(_handleControllerChanged);
      _controller = nextController;
      nextController.addListener(_handleControllerChanged);
      final initial = nextController.state;
      _lastRevision = initial.editorRevision;
      final existingCodeController = _codeController;
      if (existingCodeController == null) {
        _codeController = CodeLineEditingController(
          codeLines: CodeLines.fromText(initial.editorContent),
          spanBuilder: hostsCodeLineSpanBuilder,
        );
      } else if (existingCodeController.text != initial.editorContent) {
        existingCodeController.text = initial.editorContent;
      }
    }
  }

  void _handleControllerChanged() {
    final controller = _controller;
    final codeController = _codeController;
    if (controller == null || codeController == null || !mounted) {
      return;
    }
    final state = controller.state;
    if (state.editorRevision != _lastRevision) {
      _lastRevision = state.editorRevision;
      if (codeController.text != state.editorContent) {
        codeController.text = state.editorContent;
      }
    }
  }

  @override
  void dispose() {
    _controller?.removeListener(_handleControllerChanged);
    _codeController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final codeController = _codeController;
    if (codeController == null) {
      return const SizedBox.shrink();
    }
    final colors = SwitchHostsColors.of(context);
    return ColoredBox(
      color: colors.editorReadOnlyBg,
      child: Column(
        children: <Widget>[
          const _ReadOnlyBanner(),
          Expanded(
            child: CodeEditor(
              key: const Key('hosts_code_editor'),
              controller: codeController,
              readOnly: true,
              showCursorWhenReadOnly: false,
              wordWrap: false,
              style: CodeEditorStyle(
                fontSize: 14,
                fontFamily: 'monospace',
                fontHeight: 1.5,
                textColor: colors.editorText,
                backgroundColor: colors.editorReadOnlyBg,
                selectionColor: colors.selectedBg,
                cursorColor: colors.primary,
              ),
              indicatorBuilder: (
                BuildContext context,
                CodeLineEditingController editingController,
                CodeChunkController chunkController,
                CodeIndicatorValueNotifier notifier,
              ) {
                return _ViewerLineNumberGutter(
                  controller: editingController,
                  notifier: notifier,
                );
              },
              leadingDivider: VerticalDivider(
                width: 1,
                thickness: 1,
                color: colors.border1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

final class _ReadOnlyBanner extends StatelessWidget {
  const _ReadOnlyBanner();

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    return SwitchHostsSelector<_ReadOnlyBannerInfo>(
      selector: (SwitchHostsState s) => (
        selectedTarget: s.selectedTarget,
        selectedHostItem: s.selectedHostItem,
        readOnlyLabel: s.i18n.trans('read_only'),
        systemHostsLabel: s.i18n.trans('system_hosts'),
        remoteLabel: s.i18n.trans('remote'),
        lastRefreshLabel: s.i18n.trans('last_refresh'),
        refreshLabel: s.i18n.trans('refresh'),
        groupLabel: s.i18n.trans('group'),
        folderLabel: s.i18n.trans('folder'),
        trashcanLabel: s.i18n.trans('trashcan'),
        untitledLabel: s.i18n.trans('untitled'),
      ),
      builder: (
        BuildContext context,
        _ReadOnlyBannerInfo info,
        Widget? child,
      ) {
        final contextLabel = switch (info.selectedTarget) {
          SystemHostsTarget() => info.systemHostsLabel,
          TrashcanEntryTarget() => info.trashcanLabel,
          HostItemTarget() => switch (info.selectedHostItem) {
            final RemoteHostItem remote => _formatRemoteLabel(
              remote,
              remoteLabel: info.remoteLabel,
              lastRefreshLabel: info.lastRefreshLabel,
              untitledLabel: info.untitledLabel,
            ),
            final GroupHostItem group =>
              '${info.groupLabel}: ${_displayTitle(group.title, info.untitledLabel)}',
            final FolderHostItem folder =>
              '${info.folderLabel}: ${_displayTitle(folder.title, info.untitledLabel)}',
            final LocalHostItem local =>
              _displayTitle(local.title, info.untitledLabel),
            null => '',
          },
        };

        final HostId? remoteId = switch (info.selectedHostItem) {
          final RemoteHostItem remote => remote.id,
          LocalHostItem() || GroupHostItem() || FolderHostItem() || null => null,
        };

        final readOnlyText =
            info.readOnlyLabel.isEmpty ? 'Read only' : info.readOnlyLabel;
        final bannerText = contextLabel.isEmpty
            ? readOnlyText
            : '$readOnlyText — $contextLabel';

        return DecoratedBox(
          key: const Key('editor_readonly_banner'),
          decoration: BoxDecoration(
            color: colors.topBarReadOnlyBg,
            border: Border(bottom: BorderSide(color: colors.border1)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              children: <Widget>[
                Icon(Icons.lock_outline, size: 15, color: colors.fontWeak),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    bannerText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: colors.fontColor),
                  ),
                ),
                if (remoteId != null) ...<Widget>[
                  const SizedBox(width: 8),
                  TextButton.icon(
                    key: const Key('editor_refresh_remote_button'),
                    onPressed: () {
                      unawaited(
                        SwitchHostsScope.read(context)
                            .refreshRemoteHost(remoteId),
                      );
                    },
                    icon: const Icon(Icons.refresh, size: 16),
                    label: Text(
                      info.refreshLabel.isEmpty ? 'Refresh' : info.refreshLabel,
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  static String _displayTitle(String? title, String fallback) {
    if (title == null || title.isEmpty) {
      return fallback;
    }
    return title;
  }

  static String _formatRemoteLabel(
    RemoteHostItem item, {
    required String remoteLabel,
    required String lastRefreshLabel,
    required String untitledLabel,
  }) {
    final url = item.url;
    final source = (url != null && url.isNotEmpty)
        ? url
        : _displayTitle(item.title, untitledLabel);
    final lastRefresh = item.lastRefresh;
    if (lastRefresh != null && lastRefresh.isNotEmpty) {
      return '$remoteLabel: $source ($lastRefreshLabel$lastRefresh)';
    }
    return '$remoteLabel: $source';
  }
}

final class _ViewerLineNumberGutter extends StatelessWidget {
  const _ViewerLineNumberGutter({
    required this.controller,
    required this.notifier,
  });

  final CodeLineEditingController controller;
  final CodeIndicatorValueNotifier notifier;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    return ColoredBox(
      color: colors.editorGutterBg,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Row(
          children: <Widget>[
            DefaultCodeLineNumber(
              controller: controller,
              notifier: notifier,
              textStyle: TextStyle(
                color: colors.editorLineNumber,
                fontSize: 13,
                fontFamily: 'monospace',
              ),
              focusedTextStyle: TextStyle(
                color: colors.fontColor,
                fontSize: 13,
                fontFamily: 'monospace',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
