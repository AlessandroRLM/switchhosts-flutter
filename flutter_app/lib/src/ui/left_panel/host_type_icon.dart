import 'package:material_ui/material_ui.dart';

import '../../domain/models/host_item.dart';
import '../theme/switch_hosts_theme.dart';

final class HostTypeIcon extends StatelessWidget {
  const HostTypeIcon({
    required this.item,
    this.size = 16,
    this.color,
    super.key,
  }) : isSystem = false;

  const HostTypeIcon.system({
    this.size = 16,
    this.color,
    super.key,
  }) : item = null,
       isSystem = true;

  final HostItem? item;
  final bool isSystem;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    final effectiveColor = color ?? colors.fontWeak;
    if (isSystem) {
      return Icon(Icons.dns_outlined, size: size, color: effectiveColor);
    }
    final currentItem = item;
    if (currentItem == null) {
      return Icon(Icons.description_outlined, size: size, color: effectiveColor);
    }
    final iconData = switch (currentItem) {
      LocalHostItem() => Icons.description_outlined,
      RemoteHostItem() => Icons.cloud_outlined,
      GroupHostItem() => Icons.layers_outlined,
      FolderHostItem(:final folderOpen) =>
        (folderOpen ?? true) ? Icons.folder_open_outlined : Icons.folder_outlined,
    };
    return Icon(iconData, size: size, color: effectiveColor);
  }
}
