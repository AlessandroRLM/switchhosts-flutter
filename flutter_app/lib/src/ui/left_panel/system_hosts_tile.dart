import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../state/switch_hosts_scope.dart';
import '../state/switch_hosts_state.dart';
import '../theme/switch_hosts_theme.dart';
import 'host_type_icon.dart';

typedef _SystemHostsTileSlice = ({bool isSelected, String label});

final class SystemHostsTile extends StatelessWidget {
  const SystemHostsTile({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);

    return SwitchHostsSelector<_SystemHostsTileSlice>(
      selector: (SwitchHostsState s) => (
        isSelected: s.selectedTarget is SystemHostsTarget,
        label: s.i18n.trans('system_hosts'),
      ),
      builder:
          (BuildContext context, _SystemHostsTileSlice slice, Widget? child) {
            return Material(
              color: slice.isSelected ? colors.selectedBg : Colors.transparent,
              child: InkWell(
                key: const Key('system_hosts_tile'),
                hoverColor: colors.hoverBg,
                onTap: () {
                  unawaited(SwitchHostsScope.read(context).selectSystemHosts());
                },
                child: SizedBox(
                  height: 36,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: [
                        HostTypeIcon.system(
                          size: 16,
                          color: slice.isSelected
                              ? colors.primary
                              : colors.fontWeak,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            slice.label.isEmpty ? 'System Hosts' : slice.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: slice.isSelected
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: colors.fontColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
    );
  }
}
