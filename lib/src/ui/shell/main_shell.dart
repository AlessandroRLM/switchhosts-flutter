import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../domain/models/host_item.dart';
import '../left_panel/left_panel.dart';
import '../state/switch_hosts_scope.dart';
import '../state/switch_hosts_state.dart';
import '../theme/switch_hosts_theme.dart';
import 'status_bar.dart';
import 'top_bar.dart';

typedef _ShellLayoutSlice = ({
  bool leftPanelVisible,
  double leftPanelWidth,
  bool trashcanDrawerOpen,
});

final class MainShell extends StatefulWidget {
  const MainShell({
    required this.editorPane,
    this.onAddHost,
    this.onEditHost,
    this.onOpenFind,
    this.onOpenHistory,
    this.onOpenPreferences,
    this.onOpenAbout,
    super.key,
  });

  final Widget editorPane;
  final VoidCallback? onAddHost;
  final ValueChanged<HostItem>? onEditHost;
  final VoidCallback? onOpenFind;
  final VoidCallback? onOpenHistory;
  final VoidCallback? onOpenPreferences;
  final VoidCallback? onOpenAbout;

  @override
  State<MainShell> createState() => _MainShellState();
}

final class _MainShellState extends State<MainShell> {
  static const double _kHandleWidth = 4;
  static const double _kMinLeftWidth = 180;
  static const double _kMaxLeftWidth = 520;
  static const double _kMinEditorWidth = 160;
  static const double _kMaxDrawerWidth = 320;

  double? _dragWidth;

  void _handleDragUpdate(
    DragUpdateDetails details,
    double currentEffectiveWidth,
    double minAllowed,
    double maxAllowed,
  ) {
    final base = _dragWidth ?? currentEffectiveWidth;
    final next = (base + details.delta.dx).clamp(minAllowed, maxAllowed);
    setState(() {
      _dragWidth = next;
    });
  }

  void _handleDragEnd() {
    final committed = _dragWidth;
    setState(() {
      _dragWidth = null;
    });
    if (committed == null) return;
    unawaited(SwitchHostsScope.read(context).setLeftPanelWidth(committed));
  }

  void _handleDragCancel() {
    if (_dragWidth == null) return;
    setState(() {
      _dragWidth = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);

    return Scaffold(
      backgroundColor: colors.mainBg,
      body: Column(
        children: [
          TopBar(
            onAddHost: widget.onAddHost,
            onOpenFind: widget.onOpenFind,
            onOpenHistory: widget.onOpenHistory,
            onOpenPreferences: widget.onOpenPreferences,
            onOpenAbout: widget.onOpenAbout,
          ),
          Expanded(
            child: SwitchHostsSelector<_ShellLayoutSlice>(
              selector: (SwitchHostsState s) => (
                leftPanelVisible: s.leftPanelVisible,
                leftPanelWidth: s.leftPanelWidth,
                trashcanDrawerOpen: s.trashcanDrawerOpen,
              ),
              child: widget.editorPane,
              builder:
                  (
                    BuildContext context,
                    _ShellLayoutSlice slice,
                    Widget? child,
                  ) {
                    return LayoutBuilder(
                      builder:
                          (BuildContext context, BoxConstraints constraints) {
                            final available = constraints.maxWidth;
                            final maxAllowed =
                                (available - _kMinEditorWidth - _kHandleWidth)
                                    .clamp(0.0, _kMaxLeftWidth);
                            final minAllowed = maxAllowed < _kMinLeftWidth
                                ? maxAllowed
                                : _kMinLeftWidth;
                            final rawWidth = _dragWidth ?? slice.leftPanelWidth;
                            final effectiveLeftWidth = rawWidth.clamp(
                              minAllowed,
                              maxAllowed,
                            );
                            final editorWidth = slice.leftPanelVisible
                                ? (available -
                                          effectiveLeftWidth -
                                          _kHandleWidth)
                                      .clamp(0.0, available)
                                : available;
                            final drawerWidth = editorWidth < _kMaxDrawerWidth
                                ? editorWidth
                                : _kMaxDrawerWidth;

                            return Row(
                              children: [
                                if (slice.leftPanelVisible) ...[
                                  SizedBox(
                                    width: effectiveLeftWidth,
                                    child: RepaintBoundary(
                                      child: LeftPanel(
                                        onEditHost: widget.onEditHost,
                                      ),
                                    ),
                                  ),
                                  MouseRegion(
                                    cursor: SystemMouseCursors.resizeColumn,
                                    child: GestureDetector(
                                      key: const Key(
                                        'left_panel_resize_handle',
                                      ),
                                      behavior: HitTestBehavior.opaque,
                                      onHorizontalDragUpdate:
                                          (DragUpdateDetails details) =>
                                              _handleDragUpdate(
                                                details,
                                                effectiveLeftWidth,
                                                minAllowed,
                                                maxAllowed,
                                              ),
                                      onHorizontalDragEnd: (_) =>
                                          _handleDragEnd(),
                                      onHorizontalDragCancel: _handleDragCancel,
                                      child: const SizedBox(
                                        width: _kHandleWidth,
                                        height: double.infinity,
                                      ),
                                    ),
                                  ),
                                ],
                                Expanded(
                                  child: Stack(
                                    children: [
                                      Positioned.fill(
                                        child: RepaintBoundary(
                                          child: child ?? widget.editorPane,
                                        ),
                                      ),
                                      if (slice.trashcanDrawerOpen)
                                        Positioned(
                                          left: 0,
                                          top: 0,
                                          bottom: 0,
                                          width: drawerWidth,
                                          child: const TrashcanDrawer(),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            );
                          },
                    );
                  },
            ),
          ),
          const StatusBar(),
        ],
      ),
    );
  }
}
