import 'package:material_ui/material_ui.dart';

import '../../domain/i18n/switch_hosts_i18n.dart';
import '../theme/switch_hosts_theme.dart';
import 'preferences_widgets.dart';

final class PreferencesAdvancedTab extends StatelessWidget {
  const PreferencesAdvancedTab({
    required this.i18n,
    required this.sendUsageData,
    required this.systemHostsPath,
    required this.dataDirPath,
    required this.exportPathController,
    required this.importFileController,
    required this.importUrlController,
    required this.isBusy,
    required this.backupStatusMessage,
    required this.backupStatusIsError,
    required this.onSendUsageDataChanged,
    required this.onExport,
    required this.onImportFile,
    required this.onImportUrl,
    super.key,
  });

  final SwitchHostsI18n i18n;
  final bool sendUsageData;
  final String systemHostsPath;
  final String dataDirPath;
  final TextEditingController exportPathController;
  final TextEditingController importFileController;
  final TextEditingController importUrlController;
  final bool isBusy;
  final String? backupStatusMessage;
  final bool backupStatusIsError;
  final ValueChanged<bool> onSendUsageDataChanged;
  final VoidCallback onExport;
  final VoidCallback onImportFile;
  final VoidCallback onImportUrl;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    return SingleChildScrollView(
      primary: false,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          PrefSectionLabel(text: i18n.trans('usage_data_title')),
          const SizedBox(height: 4),
          PrefHelpText(text: i18n.trans('usage_data_help')),
          const SizedBox(height: 4),
          PrefCheckboxRow(
            checkboxKey: const Key('pref_send_usage_data'),
            value: sendUsageData,
            label: i18n.trans('usage_data_agree'),
            onChanged: onSendUsageDataChanged,
          ),
          Divider(height: 20, thickness: 1, color: colors.border1),
          _ReadOnlyPathRow(
            title: i18n.trans('your_hosts_file_is'),
            path: systemHostsPath,
            pathKey: const Key('pref_hosts_path_text'),
          ),
          const SizedBox(height: 10),
          _ReadOnlyPathRow(
            title: i18n.trans('your_data_is'),
            path: dataDirPath,
            pathKey: const Key('pref_data_path_text'),
          ),
          Divider(height: 20, thickness: 1, color: colors.border1),
          _BackupActionRow(
            label: i18n.trans('export'),
            hintText: '/path/to/switchhosts-backup.json',
            fieldKey: const Key('pref_export_path_field'),
            buttonKey: const Key('pref_export_button'),
            buttonLabel: i18n.trans('export'),
            controller: exportPathController,
            enabled: !isBusy,
            onPressed: onExport,
          ),
          const SizedBox(height: 10),
          _BackupActionRow(
            label: i18n.trans('import'),
            hintText: '/path/to/switchhosts-backup.json',
            fieldKey: const Key('pref_import_file_field'),
            buttonKey: const Key('pref_import_file_button'),
            buttonLabel: i18n.trans('import'),
            controller: importFileController,
            enabled: !isBusy,
            onPressed: onImportFile,
          ),
          const SizedBox(height: 10),
          _BackupActionRow(
            label: i18n.trans('import_from_url'),
            hintText: i18n.trans('url_placeholder'),
            fieldKey: const Key('pref_import_url_field'),
            buttonKey: const Key('pref_import_url_button'),
            buttonLabel: i18n.trans('import'),
            controller: importUrlController,
            enabled: !isBusy,
            onPressed: onImportUrl,
          ),
          if (backupStatusMessage case final message?) ...<Widget>[
            const SizedBox(height: 12),
            PrefStatusBanner(
              bannerKey: const Key('pref_backup_status'),
              message: message,
              isError: backupStatusIsError,
            ),
          ],
        ],
      ),
    );
  }
}

final class _ReadOnlyPathRow extends StatelessWidget {
  const _ReadOnlyPathRow({
    required this.title,
    required this.path,
    required this.pathKey,
  });

  final String title;
  final String path;
  final Key pathKey;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        PrefSectionLabel(text: title),
        const SizedBox(height: 4),
        DecoratedBox(
          decoration: BoxDecoration(
            color: colors.leftPanelBg,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: colors.border1),
          ),
          child: SizedBox(
            width: double.infinity,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: SelectableText(
                path,
                key: pathKey,
                style: TextStyle(
                  fontSize: 12,
                  fontFamily: 'monospace',
                  color: colors.fontColor,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

final class _BackupActionRow extends StatelessWidget {
  const _BackupActionRow({
    required this.label,
    required this.hintText,
    required this.fieldKey,
    required this.buttonKey,
    required this.buttonLabel,
    required this.controller,
    required this.enabled,
    required this.onPressed,
  });

  final String label;
  final String hintText;
  final Key fieldKey;
  final Key buttonKey;
  final String buttonLabel;
  final TextEditingController controller;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        PrefSectionLabel(text: label),
        const SizedBox(height: 4),
        Row(
          children: <Widget>[
            Expanded(
              child: TextField(
                key: fieldKey,
                controller: controller,
                style: TextStyle(fontSize: 12, color: colors.fontColor),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: hintText,
                  hintStyle: TextStyle(fontSize: 12, color: colors.fontWeak),
                  filled: true,
                  fillColor: colors.mainBg,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 9,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                    borderSide: BorderSide(color: colors.border0),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                    borderSide: BorderSide(color: colors.primary),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              key: buttonKey,
              onPressed: enabled ? onPressed : null,
              child: Text(buttonLabel),
            ),
          ],
        ),
      ],
    );
  }
}
