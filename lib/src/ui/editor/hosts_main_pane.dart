import 'package:material_ui/material_ui.dart';

import '../state/switch_hosts_scope.dart';
import '../state/switch_hosts_state.dart';
import 'hosts_editor_pane.dart';
import 'hosts_viewer_pane.dart';

typedef _MainPaneViewState = ({bool loading, bool isReadOnly});

final class HostsMainPane extends StatelessWidget {
  const HostsMainPane({
    super.key = const Key('hosts_main_pane'),
    this.saveDebounce = const Duration(milliseconds: 300),
  });

  final Duration saveDebounce;

  @override
  Widget build(BuildContext context) {
    return SwitchHostsSelector<_MainPaneViewState>(
      selector: (SwitchHostsState s) => (
        loading: s.loading,
        isReadOnly: s.isReadOnly,
      ),
      builder: (
        BuildContext context,
        _MainPaneViewState viewState,
        Widget? child,
      ) {
        if (viewState.loading) {
          return const Center(child: CircularProgressIndicator());
        }

        if (viewState.isReadOnly) {
          return const HostsViewerPane(key: Key('hosts_viewer_pane'));
        }

        return HostsEditorPane(
          key: const Key('hosts_editor_pane'),
          saveDebounce: saveDebounce,
        );
      },
    );
  }
}
