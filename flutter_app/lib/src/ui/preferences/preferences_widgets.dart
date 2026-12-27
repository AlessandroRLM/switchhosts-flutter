import 'package:material_ui/material_ui.dart';

import '../theme/switch_hosts_theme.dart';

final class PrefSectionLabel extends StatelessWidget {
  const PrefSectionLabel({required this.text, super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    return Text(
      text,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: colors.fontColor,
      ),
    );
  }
}

final class PrefHelpText extends StatelessWidget {
  const PrefHelpText({required this.text, super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    return Text(
      text,
      style: TextStyle(
        fontSize: 12,
        color: colors.fontWeak,
      ),
    );
  }
}

final class PrefDropdownBox<T> extends StatelessWidget {
  const PrefDropdownBox({
    required this.dropdownKey,
    required this.value,
    required this.items,
    required this.onChanged,
    super.key,
  });

  final Key dropdownKey;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.mainBg,
        border: Border.all(color: colors.border0),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<T>(
            key: dropdownKey,
            value: value,
            isDense: true,
            dropdownColor: colors.mainBg,
            style: TextStyle(fontSize: 13, color: colors.fontColor),
            items: items,
            onChanged: onChanged,
          ),
        ),
      ),
    );
  }
}

final class PrefChoiceChipButton extends StatelessWidget {
  const PrefChoiceChipButton({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    final bgColor = selected ? colors.selectedBg : colors.mainBg;
    final borderColor = selected ? colors.primary : colors.border0;
    final textColor = selected ? colors.primary : colors.fontColor;

    return Material(
      color: bgColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: BorderSide(color: borderColor, width: selected ? 1.5 : 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Icon(
                selected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                size: 16,
                color: selected ? colors.primary : colors.fontWeak,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    color: textColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

final class PrefCheckboxRow extends StatelessWidget {
  const PrefCheckboxRow({
    required this.checkboxKey,
    required this.value,
    required this.label,
    required this.onChanged,
    this.subtitle,
    this.indent = 0,
    super.key,
  });

  final Key checkboxKey;
  final bool value;
  final String label;
  final String? subtitle;
  final ValueChanged<bool>? onChanged;
  final double indent;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    final enabled = onChanged != null;
    final handleToggle = enabled ? () => onChanged?.call(!value) : null;

    return Padding(
      padding: EdgeInsets.only(left: indent, top: 2, bottom: 2),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: handleToggle,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              SizedBox(
                width: 24,
                height: 24,
                child: Checkbox(
                  key: checkboxKey,
                  value: value,
                  onChanged: enabled
                      ? (bool? next) {
                          if (next != null) {
                            onChanged?.call(next);
                          }
                        }
                      : null,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 13,
                        color: enabled ? colors.fontColor : colors.fontWeak,
                      ),
                    ),
                    if (subtitle case final sub? when sub.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 2),
                      Text(
                        sub,
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.fontWeak,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

final class PrefStatusBanner extends StatelessWidget {
  const PrefStatusBanner({
    required this.bannerKey,
    required this.message,
    required this.isError,
    super.key,
  });

  final Key bannerKey;
  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    final accent = isError ? colors.editorError : colors.switchOn;
    return DecoratedBox(
      key: bannerKey,
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        border: Border.all(color: accent.withValues(alpha: 0.5)),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          children: <Widget>[
            Icon(
              isError ? Icons.error_outline : Icons.check_circle_outline,
              size: 16,
              color: accent,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  fontSize: 12,
                  color: colors.fontColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
