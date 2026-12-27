import 'package:material_ui/material_ui.dart';

import '../theme/switch_hosts_theme.dart';

final class HostSwitchButton extends StatelessWidget {
  const HostSwitchButton({
    required this.value,
    this.onChanged,
    this.disabled = false,
    this.semanticLabel,
    super.key,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool disabled;
  final String? semanticLabel;

  void _handleTap() {
    if (disabled) return;
    final callback = onChanged;
    if (callback == null) return;
    callback(!value);
  }

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    final interactive = !disabled && onChanged != null;
    final trackColor = disabled
        ? colors.switchTrackOff.withValues(alpha: 0.5)
        : (value ? colors.switchOn : colors.switchTrackOff);
    final thumbColor = disabled
        ? colors.switchOff.withValues(alpha: 0.7)
        : Colors.white;

    return Semantics(
      button: true,
      enabled: interactive,
      toggled: value,
      label: semanticLabel,
      child: MouseRegion(
        cursor: interactive
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: interactive ? _handleTap : null,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            curve: Curves.easeOut,
            width: 30,
            height: 16,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: trackColor,
              borderRadius: BorderRadius.circular(8),
            ),
            child: AnimatedAlign(
              duration: const Duration(milliseconds: 140),
              curve: Curves.easeOut,
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: thumbColor,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: colors.border0.withValues(alpha: 0.4),
                    width: 0.5,
                  ),
                ),
                child: const SizedBox(width: 12, height: 12),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
