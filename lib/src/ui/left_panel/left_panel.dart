import 'package:material_ui/material_ui.dart';

import '../../domain/models/host_item.dart';
import '../theme/switch_hosts_theme.dart';
import 'hosts_tree_view.dart';
import 'system_hosts_tile.dart';
import 'trashcan_drawer.dart';

export 'host_switch_button.dart';
export 'host_type_icon.dart';
export 'hosts_tree_view.dart';
export 'system_hosts_tile.dart';
export 'trashcan_drawer.dart';

final class LeftPanel extends StatelessWidget {
  const LeftPanel({this.onEditHost, super.key});

  final ValueChanged<HostItem>? onEditHost;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    return DecoratedBox(
      key: const Key('left_panel'),
      decoration: BoxDecoration(
        color: colors.leftPanelBg,
        border: Border(right: BorderSide(color: colors.border1)),
      ),
      child: Column(
        children: [
          const SystemHostsTile(),
          Divider(height: 1, thickness: 1, color: colors.border1),
          Expanded(child: HostsTreeView(onEditHost: onEditHost)),
          const TrashcanTriggerButton(),
        ],
      ),
    );
  }
}
