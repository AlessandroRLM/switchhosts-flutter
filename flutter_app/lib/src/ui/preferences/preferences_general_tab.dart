import 'package:material_ui/material_ui.dart';

import '../../domain/i18n/app_locale.dart';
import '../../domain/i18n/switch_hosts_i18n.dart';
import '../../domain/models/app_configs.dart';
import '../../domain/models/constants.dart';
import '../../domain/models/host_item.dart';
import '../theme/switch_hosts_theme.dart';
import 'preferences_widgets.dart';

String _themeModeLabel(SwitchHostsI18n i18n, AppThemeMode mode) =>
    switch (mode) {
      AppThemeMode.light => i18n.trans('theme_light'),
      AppThemeMode.dark => i18n.trans('theme_dark'),
      AppThemeMode.system => 'System',
    };

String _localeDisplayName(AppLocale locale) =>
    SwitchHostsI18n.dictionaryFor(locale)['_name'] ?? locale.wireName;

final class PreferencesGeneralTab extends StatelessWidget {
  const PreferencesGeneralTab({
    required this.configs,
    required this.i18n,
    required this.onUpdateConfig,
    super.key,
  });

  final AppConfigs configs;
  final SwitchHostsI18n i18n;
  final void Function(AppConfigs Function(AppConfigs current)) onUpdateConfig;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    final activeLocale = resolveLocale(configs.locale);
    final writeMode = configs.writeMode ?? WriteMode.append;
    final writeModeHelp = switch (writeMode) {
      WriteMode.append => i18n.trans('write_mode_append_help'),
      WriteMode.overwrite => i18n.trans('write_mode_overwrite_help'),
    };
    final effectiveChoiceMode = configs.choiceMode == FolderMode.single
        ? FolderMode.single
        : FolderMode.multiple;

    return SingleChildScrollView(
      primary: false,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    PrefSectionLabel(text: i18n.trans('language')),
                    const SizedBox(height: 6),
                    PrefDropdownBox<AppLocale>(
                      dropdownKey: const Key('pref_locale_dropdown'),
                      value: activeLocale,
                      items: <DropdownMenuItem<AppLocale>>[
                        for (final locale in AppLocale.values)
                          DropdownMenuItem<AppLocale>(
                            value: locale,
                            child: Text(_localeDisplayName(locale)),
                          ),
                      ],
                      onChanged: (AppLocale? next) {
                        if (next == null) return;
                        onUpdateConfig(
                          (AppConfigs c) => c.copyWith(locale: next.wireName),
                        );
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    PrefSectionLabel(text: i18n.trans('theme')),
                    const SizedBox(height: 6),
                    PrefDropdownBox<AppThemeMode>(
                      dropdownKey: const Key('pref_theme_dropdown'),
                      value: configs.theme,
                      items: <DropdownMenuItem<AppThemeMode>>[
                        for (final mode in AppThemeMode.values)
                          DropdownMenuItem<AppThemeMode>(
                            value: mode,
                            child: Text(_themeModeLabel(i18n, mode)),
                          ),
                      ],
                      onChanged: (AppThemeMode? next) {
                        if (next == null) return;
                        onUpdateConfig((AppConfigs c) => c.copyWith(theme: next));
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          PrefSectionLabel(text: i18n.trans('write_mode')),
          const SizedBox(height: 6),
          Row(
            children: <Widget>[
              Expanded(
                child: PrefChoiceChipButton(
                  key: const Key('pref_write_mode_append'),
                  label: i18n.trans('append'),
                  selected: writeMode == WriteMode.append,
                  onTap: () => onUpdateConfig(
                    (AppConfigs c) => c.copyWith(writeMode: WriteMode.append),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: PrefChoiceChipButton(
                  key: const Key('pref_write_mode_overwrite'),
                  label: i18n.trans('overwrite'),
                  selected: writeMode == WriteMode.overwrite,
                  onTap: () => onUpdateConfig(
                    (AppConfigs c) => c.copyWith(writeMode: WriteMode.overwrite),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          PrefHelpText(text: writeModeHelp),
          const SizedBox(height: 16),
          PrefSectionLabel(text: i18n.trans('choice_mode')),
          const SizedBox(height: 6),
          Row(
            children: <Widget>[
              Expanded(
                child: PrefChoiceChipButton(
                  key: const Key('pref_choice_mode_single'),
                  label: i18n.trans('choice_mode_single'),
                  selected: effectiveChoiceMode == FolderMode.single,
                  onTap: () => onUpdateConfig(
                    (AppConfigs c) => c.copyWith(choiceMode: FolderMode.single),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: PrefChoiceChipButton(
                  key: const Key('pref_choice_mode_multiple'),
                  label: i18n.trans('choice_mode_multiple'),
                  selected: effectiveChoiceMode == FolderMode.multiple,
                  onTap: () => onUpdateConfig(
                    (AppConfigs c) => c.copyWith(choiceMode: FolderMode.multiple),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          PrefHelpText(text: i18n.trans('choice_mode_desc')),
          const SizedBox(height: 12),
          Divider(height: 16, thickness: 1, color: colors.border1),
          PrefCheckboxRow(
            checkboxKey: const Key('pref_show_title_on_tray'),
            value: configs.showTitleOnTray,
            label: i18n.trans('show_title_on_tray'),
            onChanged: (bool next) => onUpdateConfig(
              (AppConfigs c) => c.copyWith(showTitleOnTray: next),
            ),
          ),
          PrefCheckboxRow(
            checkboxKey: const Key('pref_hide_at_launch'),
            value: configs.hideAtLaunch,
            label: i18n.trans('hide_at_launch'),
            onChanged: (bool next) => onUpdateConfig(
              (AppConfigs c) => c.copyWith(hideAtLaunch: next),
            ),
          ),
          PrefCheckboxRow(
            checkboxKey: const Key('pref_remove_duplicate_records'),
            value: configs.removeDuplicateRecords,
            label: i18n.trans('remove_duplicate_records'),
            subtitle: i18n.trans('remove_duplicate_records_desc'),
            onChanged: (bool next) => onUpdateConfig(
              (AppConfigs c) => c.copyWith(removeDuplicateRecords: next),
            ),
          ),
          PrefCheckboxRow(
            checkboxKey: const Key('pref_tray_mini_window'),
            value: configs.trayMiniWindow,
            label: i18n.trans('tray_mini_window'),
            onChanged: (bool next) => onUpdateConfig(
              (AppConfigs c) => c.copyWith(trayMiniWindow: next),
            ),
          ),
          PrefCheckboxRow(
            checkboxKey: const Key('pref_multi_chose_folder_switch_all'),
            value: configs.multiChoseFolderSwitchAll,
            label: i18n.trans('multi_chose_folder_switch_all'),
            onChanged: (bool next) => onUpdateConfig(
              (AppConfigs c) => c.copyWith(multiChoseFolderSwitchAll: next),
            ),
          ),
          PrefCheckboxRow(
            checkboxKey: const Key('pref_http_api_on'),
            value: configs.httpApiOn,
            label: i18n.trans('http_api_on'),
            subtitle: i18n.trans('http_api_on_desc', <String>['$kHttpApiPort']),
            onChanged: (bool next) => onUpdateConfig(
              (AppConfigs c) => c.copyWith(httpApiOn: next),
            ),
          ),
          PrefCheckboxRow(
            checkboxKey: const Key('pref_http_api_only_local'),
            value: configs.httpApiOnlyLocal,
            label: i18n.trans('http_api_only_local'),
            indent: 24,
            onChanged: configs.httpApiOn
                ? (bool next) => onUpdateConfig(
                    (AppConfigs c) => c.copyWith(httpApiOnlyLocal: next),
                  )
                : null,
          ),
          PrefCheckboxRow(
            checkboxKey: const Key('pref_auto_download_update'),
            value: configs.autoDownloadUpdate,
            label: 'Auto download update',
            onChanged: (bool next) => onUpdateConfig(
              (AppConfigs c) => c.copyWith(autoDownloadUpdate: next),
            ),
          ),
        ],
      ),
    );
  }
}
