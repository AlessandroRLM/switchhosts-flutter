import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:re_editor/re_editor.dart';

import '../../domain/highlight/hosts_highlight.dart';
import '../state/switch_hosts_controller.dart';
import '../state/switch_hosts_scope.dart';
import '../state/switch_hosts_state.dart';
import '../theme/switch_hosts_theme.dart';
import 'hosts_span_builder.dart';

typedef _EditorToolbarInfo = ({
  String title,
  String untitledLabel,
  String commentLabel,
});

final class HostsEditorPane extends StatefulWidget {
  const HostsEditorPane({
    super.key,
    this.saveDebounce = const Duration(milliseconds: 300),
  });

  final Duration saveDebounce;

  @override
  State<HostsEditorPane> createState() => _HostsEditorPaneState();
}

final class _HostsEditorPaneState extends State<HostsEditorPane> {
  final FocusNode _focusNode = FocusNode();
  SwitchHostsController? _controller;
  CodeLineEditingController? _codeController;
  Timer? _saveTimer;
  int _lastRevision = -1;
  String _lastSyncedText = '';
  CodeLines? _lastSyncedCodeLines;
  bool _isDirty = false;
  bool _suppressOnChange = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_handleFocusChange);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextController = SwitchHostsScope.read(context);
    if (!identical(_controller, nextController)) {
      _controller?.removeListener(_handleControllerChanged);
      _controller = nextController;
      nextController.addListener(_handleControllerChanged);
      final initial = nextController.state;
      _saveTimer?.cancel();
      _isDirty = false;
      _lastRevision = initial.editorRevision;
      _lastSyncedText = initial.editorContent;
      final existingCodeController = _codeController;
      if (existingCodeController == null) {
        final created = CodeLineEditingController(
          codeLines: CodeLines.fromText(initial.editorContent),
          spanBuilder: hostsCodeLineSpanBuilder,
        );
        _codeController = created;
        _lastSyncedCodeLines = created.codeLines;
      } else {
        _syncControllerText(existingCodeController, initial.editorContent);
      }
    }
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    _controller?.removeListener(_handleControllerChanged);
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    _codeController?.dispose();
    super.dispose();
  }

  void _handleControllerChanged() {
    final controller = _controller;
    final codeController = _codeController;
    if (controller == null || codeController == null || !mounted) {
      return;
    }
    final state = controller.state;
    if (state.editorRevision != _lastRevision) {
      _saveTimer?.cancel();
      _isDirty = false;
      _lastRevision = state.editorRevision;
      _syncControllerText(codeController, state.editorContent);
    }
  }

  void _syncControllerText(
    CodeLineEditingController codeController,
    String content,
  ) {
    if (_lastSyncedText == content &&
        identical(codeController.codeLines, _lastSyncedCodeLines)) {
      return;
    }
    _lastSyncedText = content;
    _suppressOnChange = true;
    try {
      codeController.text = content;
      _lastSyncedCodeLines = codeController.codeLines;
    } finally {
      _suppressOnChange = false;
    }
  }

  void _handleFocusChange() {
    if (!_focusNode.hasFocus) {
      _flushPendingSave();
    }
  }

  void _handleCodeChanged(CodeLineEditingValue value) {
    if (_suppressOnChange) {
      return;
    }
    if (!_isDirty && identical(value.codeLines, _lastSyncedCodeLines)) {
      return;
    }
    _isDirty = true;
    _scheduleSave();
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(widget.saveDebounce, _flushPendingSave);
  }

  void _flushPendingSave() {
    _saveTimer?.cancel();
    if (!_isDirty) {
      return;
    }
    final controller = _controller;
    final codeController = _codeController;
    if (controller == null || codeController == null) {
      return;
    }
    _isDirty = false;
    final text = codeController.text;
    _lastSyncedText = text;
    _lastSyncedCodeLines = codeController.codeLines;
    unawaited(controller.saveCurrentContent(text));
  }

  void _handleSaveNow() {
    _saveTimer?.cancel();
    final controller = _controller;
    final codeController = _codeController;
    if (controller == null || codeController == null) {
      return;
    }
    _isDirty = false;
    final text = codeController.text;
    _lastSyncedText = text;
    _lastSyncedCodeLines = codeController.codeLines;
    unawaited(controller.saveCurrentContent(text));
  }

  void _handleToggleComments() {
    final codeController = _codeController;
    if (codeController == null) {
      return;
    }
    final currentText = codeController.text;
    final selection = codeController.selection;
    final currentLines = currentText.split('\n');
    final baseOffset = _lineColToOffset(
      currentLines,
      selection.baseIndex,
      selection.baseOffset,
    );
    final extentOffset = _lineColToOffset(
      currentLines,
      selection.extentIndex,
      selection.extentOffset,
    );
    final toggled = toggleCommentBySelection(
      currentText,
      baseOffset,
      extentOffset,
    );
    if (!toggled.changed) {
      return;
    }

    _suppressOnChange = true;
    try {
      codeController.text = toggled.content;
      final nextLines = toggled.content.split('\n');
      final (baseLine, baseCol) = _offsetToLineCol(
        nextLines,
        toggled.selectionStart,
      );
      final (extentLine, extentCol) = _offsetToLineCol(
        nextLines,
        toggled.selectionEnd,
      );
      codeController.selection = CodeLineSelection(
        baseIndex: baseLine,
        baseOffset: baseCol,
        extentIndex: extentLine,
        extentOffset: extentCol,
      );
    } finally {
      _suppressOnChange = false;
    }
    _isDirty = true;
    _scheduleSave();
  }

  static int _lineColToOffset(List<String> lines, int lineIndex, int col) {
    if (lines.isEmpty) return 0;
    final clampedLine = lineIndex.clamp(0, lines.length - 1);
    var offset = 0;
    for (var i = 0; i < clampedLine; i += 1) {
      offset += lines[i].length + 1;
    }
    return offset + col.clamp(0, lines[clampedLine].length);
  }

  static (int, int) _offsetToLineCol(List<String> lines, int targetOffset) {
    if (lines.isEmpty) return (0, 0);
    var remaining = targetOffset < 0 ? 0 : targetOffset;
    for (var i = 0; i < lines.length; i += 1) {
      final len = lines[i].length;
      if (remaining <= len || i == lines.length - 1) {
        return (i, remaining.clamp(0, len));
      }
      remaining -= len + 1;
    }
    return (lines.length - 1, lines.last.length);
  }

  @override
  Widget build(BuildContext context) {
    final codeController = _codeController;
    if (codeController == null) {
      return const SizedBox.shrink();
    }
    final colors = SwitchHostsColors.of(context);
    return ColoredBox(
      color: colors.editorBg,
      child: Column(
        children: <Widget>[
          _EditorToolbar(
            onToggleComments: _handleToggleComments,
            onSave: _handleSaveNow,
          ),
          Expanded(
            child: CodeEditor(
              key: const Key('hosts_code_editor'),
              controller: codeController,
              focusNode: _focusNode,
              readOnly: false,
              showCursorWhenReadOnly: false,
              wordWrap: false,
              onChanged: _handleCodeChanged,
              commentFormatter: DefaultCodeCommentFormatter(
                singleLinePrefix: '#',
              ),
              style: CodeEditorStyle(
                fontSize: 14,
                fontFamily: 'monospace',
                fontHeight: 1.5,
                textColor: colors.editorText,
                backgroundColor: colors.editorBg,
                selectionColor: colors.selectedBg,
                cursorColor: colors.primary,
              ),
              indicatorBuilder: (
                BuildContext context,
                CodeLineEditingController editingController,
                CodeChunkController chunkController,
                CodeIndicatorValueNotifier notifier,
              ) {
                return _LineNumberGutter(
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

final class _EditorToolbar extends StatelessWidget {
  const _EditorToolbar({
    required this.onToggleComments,
    required this.onSave,
  });

  final VoidCallback onToggleComments;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    return SwitchHostsSelector<_EditorToolbarInfo>(
      selector: (SwitchHostsState s) => (
        title: s.selectedHostItem?.title ?? '',
        untitledLabel: s.i18n.trans('untitled'),
        commentLabel: s.i18n.trans('comment_current_line'),
      ),
      builder: (BuildContext context, _EditorToolbarInfo info, Widget? child) {
        final displayTitle =
            info.title.isEmpty ? info.untitledLabel : info.title;
        final commentTooltip =
            info.commentLabel.isEmpty ? 'Toggle comment' : info.commentLabel;

        return DecoratedBox(
          decoration: BoxDecoration(
            color: colors.topBarBg,
            border: Border(bottom: BorderSide(color: colors.border1)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    displayTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: colors.fontColor,
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('editor_comment_toggle_button'),
                  onPressed: onToggleComments,
                  tooltip: commentTooltip,
                  iconSize: 18,
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.tag, color: colors.fontColor),
                ),
                const SizedBox(width: 4),
                TextButton.icon(
                  key: const Key('editor_save_button'),
                  onPressed: onSave,
                  icon: const Icon(Icons.save_outlined, size: 16),
                  label: const Text('Save'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

final class _LineNumberGutter extends StatelessWidget {
  const _LineNumberGutter({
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
