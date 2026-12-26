import 'app_locale.dart';
import 'locales/de.dart';
import 'locales/en.dart';
import 'locales/fr.dart';
import 'locales/ja.dart';
import 'locales/ko.dart';
import 'locales/pl.dart';
import 'locales/tr.dart';
import 'locales/zh.dart';
import 'locales/zh_hant.dart';

final class SwitchHostsI18n {
  const SwitchHostsI18n(this.locale);

  final AppLocale locale;

  static final Map<String, String> _en = Map.unmodifiable(kLocaleEn);
  static final Map<String, String> _zh = Map.unmodifiable(kLocaleZh);
  static final Map<String, String> _zhHant = Map.unmodifiable(kLocaleZhHant);
  static final Map<String, String> _fr = Map.unmodifiable(kLocaleFr);
  static final Map<String, String> _de = Map.unmodifiable(kLocaleDe);
  static final Map<String, String> _ja = Map.unmodifiable(kLocaleJa);
  static final Map<String, String> _tr = Map.unmodifiable(kLocaleTr);
  static final Map<String, String> _ko = Map.unmodifiable(kLocaleKo);
  static final Map<String, String> _pl = Map.unmodifiable(kLocalePl);

  static const Set<String> canonicalKeys = <String>{
    '_app_name',
    '_key',
    '_name',
    'about',
    'acknowledgement',
    'advanced',
    'all',
    'append',
    'auto_refresh',
    'btn_cancel',
    'btn_ok',
    'change',
    'check_update',
    'choice_mode',
    'choice_mode_default',
    'choice_mode_desc',
    'choice_mode_multiple',
    'choice_mode_single',
    'choices',
    'chosen',
    'clear_history',
    'click_to_open',
    'close',
    'colon',
    'commands',
    'commands_help',
    'commands_title',
    'comment_current_line',
    'content',
    'copy',
    'cut',
    'day',
    'days',
    'delete',
    'download',
    'edit',
    'export',
    'export_done',
    'fail',
    'feedback',
    'file',
    'find',
    'find_all',
    'find_and_replace',
    'find_history',
    'folder',
    'front',
    'general',
    'group',
    'help',
    'hide',
    'hide_at_launch',
    'hide_dock_icon',
    'hide_history',
    'hide_others',
    'homepage',
    'host',
    'hosts_add',
    'hosts_delete',
    'hosts_delete_confirm',
    'hosts_edit',
    'hosts_title',
    'hosts_type',
    'hosts_updated',
    'hour',
    'hours',
    'http_api_on',
    'http_api_on_desc',
    'http_api_only_local',
    'ignore_case',
    'import',
    'import_done',
    'import_fail',
    'import_from_url',
    'is_latest_version_inform',
    'check_update_failed',
    'update_download_now',
    'update_install_now',
    'update_downloading_desc',
    'update_ready_desc',
    'item_found',
    'items',
    'items_found',
    'language',
    'last_refresh',
    'latest_version_desc',
    'line',
    'lines',
    'loading',
    'local',
    'match',
    'migrate_confirm',
    'migrate_data',
    'minimize',
    'minute',
    'minutes',
    'move_items_to_trashcan',
    'move_to_trashcan',
    'multi_chose_folder_switch_all',
    'need_to_relaunch',
    'need_to_relaunch_after_setting_changed',
    'never',
    'new',
    'new_version_found',
    'next',
    'no_access_to_hosts',
    'no_record',
    'overwrite',
    'password',
    'paste',
    'port',
    'preferences',
    'previous',
    'protocol',
    'proxy',
    'quit',
    'read_only',
    'redo',
    'refresh',
    'regexp',
    'reload',
    'remote',
    'remove_duplicate_records',
    'remove_duplicate_records_desc',
    'replace',
    'replace_all',
    'replace_history',
    'reset',
    'reset_data_dir_confirm',
    'reset_zoom',
    'search',
    'select_all',
    'selected',
    'show_dock_icon',
    'show_history',
    'show_main_window',
    'show_title_on_tray',
    'source_code',
    'success',
    'sudo_prompt_title',
    'system_hosts',
    'system_hosts_history',
    'system_hosts_history_delete_confirm',
    'system_hosts_history_help',
    'system_hosts_history_limit',
    'test',
    'theme',
    'theme_dark',
    'theme_light',
    'title',
    'to_show_source',
    'toggle_developer_tools',
    'toggle_dock_icon',
    'toggle_full_screen',
    'trashcan',
    'trashcan_clear',
    'trashcan_clear_confirm',
    'trashcan_delete_confirm',
    'trashcan_restore',
    'tray_mini_window',
    'undo',
    'unhide',
    'untitled',
    'url_placeholder',
    'usage_data_agree',
    'usage_data_help',
    'usage_data_title',
    'use_proxy',
    'use_system_window_frame',
    'view',
    'where_is_my_data',
    'where_is_my_hosts',
    'window',
    'write_mode',
    'write_mode_append_help',
    'write_mode_overwrite_help',
    'write_mode_set',
    'your_data_is',
    'your_hosts_file_is',
    'zoom',
    'zoom_in',
    'zoom_out',
  };

  static Map<String, String> dictionaryFor(AppLocale locale) => switch (locale) {
    AppLocale.en => _en,
    AppLocale.zh => _zh,
    AppLocale.zhHant => _zhHant,
    AppLocale.fr => _fr,
    AppLocale.de => _de,
    AppLocale.ja => _ja,
    AppLocale.tr => _tr,
    AppLocale.ko => _ko,
    AppLocale.pl => _pl,
  };

  static String interpolate(
    String template, [
    List<String> words = const <String>[],
  ]) {
    var result = template;
    for (var idx = 0; idx < words.length; idx++) {
      final pattern = RegExp('\\{\\s*$idx\\s*\\}');
      result = result.replaceFirst(pattern, words[idx]);
    }
    return result;
  }

  String trans(String key, [List<String> words = const <String>[]]) {
    final dict = dictionaryFor(locale);
    final template = dict[key];
    if (template == null) return '';
    return interpolate(template, words);
  }
}
