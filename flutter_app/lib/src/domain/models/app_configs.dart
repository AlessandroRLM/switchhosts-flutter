import 'package:meta/meta.dart';

import 'host_item.dart';

enum WriteMode {
  overwrite('overwrite'),
  append('append');

  const WriteMode(this.wireName);

  final String wireName;

  static WriteMode? tryFromWire(Object? raw) => switch (raw) {
    'overwrite' => WriteMode.overwrite,
    'append' => WriteMode.append,
    _ => null,
  };
}

enum AppThemeMode {
  light('light'),
  dark('dark'),
  system('system');

  const AppThemeMode(this.wireName);

  final String wireName;

  static AppThemeMode? tryFromWire(Object? raw) => switch (raw) {
    'light' => AppThemeMode.light,
    'dark' => AppThemeMode.dark,
    'system' => AppThemeMode.system,
    _ => null,
  };
}

enum ProxyProtocol {
  http('http'),
  https('https');

  const ProxyProtocol(this.wireName);

  final String wireName;

  static ProxyProtocol? tryFromWire(Object? raw) => switch (raw) {
    'http' => ProxyProtocol.http,
    'https' => ProxyProtocol.https,
    _ => null,
  };
}

enum AppEnv {
  prod('PROD'),
  dev('DEV');

  const AppEnv(this.wireName);

  final String wireName;

  static AppEnv? tryFromWire(Object? raw) => switch (raw) {
    'PROD' => AppEnv.prod,
    'DEV' => AppEnv.dev,
    _ => null,
  };
}

(bool, bool) _parseBoolOrDefault(
  Map<String, Object?> map,
  String key,
  bool fallback,
) {
  if (!map.containsKey(key)) return (true, fallback);
  return switch (map[key]) {
    final bool value => (true, value),
    _ => (false, fallback),
  };
}

(bool, int) _parseIntOrDefault(
  Map<String, Object?> map,
  String key,
  int fallback,
) {
  if (!map.containsKey(key)) return (true, fallback);
  return switch (map[key]) {
    final int value => (true, value),
    _ => (false, fallback),
  };
}

(bool, String) _parseStringOrDefault(
  Map<String, Object?> map,
  String key,
  String fallback,
) {
  if (!map.containsKey(key)) return (true, fallback);
  return switch (map[key]) {
    final String value => (true, value),
    _ => (false, fallback),
  };
}

@immutable
final class AppConfigs {
  const AppConfigs({
    this.leftPanelShow = true,
    this.leftPanelWidth = 270,
    this.useSystemWindowFrame = false,
    this.writeMode = WriteMode.append,
    this.historyLimit = 50,
    this.locale,
    this.theme = AppThemeMode.light,
    this.choiceMode = FolderMode.multiple,
    this.showTitleOnTray = false,
    this.hideAtLaunch = false,
    this.sendUsageData = false,
    this.cmdAfterHostsApply = '',
    this.removeDuplicateRecords = false,
    this.hideDockIcon = false,
    this.useProxy = false,
    this.proxyProtocol = ProxyProtocol.http,
    this.proxyHost = '',
    this.proxyPort = 0,
    this.httpApiOn = false,
    this.httpApiOnlyLocal = true,
    this.trayMiniWindow = true,
    this.multiChoseFolderSwitchAll = false,
    this.autoDownloadUpdate = true,
    this.env = AppEnv.prod,
  });

  final bool leftPanelShow;
  final int leftPanelWidth;
  final bool useSystemWindowFrame;
  final WriteMode? writeMode;
  final int historyLimit;
  final String? locale;
  final AppThemeMode theme;
  final FolderMode choiceMode;
  final bool showTitleOnTray;
  final bool hideAtLaunch;
  final bool sendUsageData;
  final String cmdAfterHostsApply;
  final bool removeDuplicateRecords;
  final bool hideDockIcon;
  final bool useProxy;
  final ProxyProtocol proxyProtocol;
  final String proxyHost;
  final int proxyPort;
  final bool httpApiOn;
  final bool httpApiOnlyLocal;
  final bool trayMiniWindow;
  final bool multiChoseFolderSwitchAll;
  final bool autoDownloadUpdate;
  final AppEnv env;

  AppConfigs copyWith({
    bool? leftPanelShow,
    int? leftPanelWidth,
    bool? useSystemWindowFrame,
    WriteMode? writeMode,
    bool clearWriteMode = false,
    int? historyLimit,
    String? locale,
    bool clearLocale = false,
    AppThemeMode? theme,
    FolderMode? choiceMode,
    bool? showTitleOnTray,
    bool? hideAtLaunch,
    bool? sendUsageData,
    String? cmdAfterHostsApply,
    bool? removeDuplicateRecords,
    bool? hideDockIcon,
    bool? useProxy,
    ProxyProtocol? proxyProtocol,
    String? proxyHost,
    int? proxyPort,
    bool? httpApiOn,
    bool? httpApiOnlyLocal,
    bool? trayMiniWindow,
    bool? multiChoseFolderSwitchAll,
    bool? autoDownloadUpdate,
    AppEnv? env,
  }) => AppConfigs(
    leftPanelShow: leftPanelShow ?? this.leftPanelShow,
    leftPanelWidth: leftPanelWidth ?? this.leftPanelWidth,
    useSystemWindowFrame: useSystemWindowFrame ?? this.useSystemWindowFrame,
    writeMode: clearWriteMode ? null : (writeMode ?? this.writeMode),
    historyLimit: historyLimit ?? this.historyLimit,
    locale: clearLocale ? null : (locale ?? this.locale),
    theme: theme ?? this.theme,
    choiceMode: choiceMode ?? this.choiceMode,
    showTitleOnTray: showTitleOnTray ?? this.showTitleOnTray,
    hideAtLaunch: hideAtLaunch ?? this.hideAtLaunch,
    sendUsageData: sendUsageData ?? this.sendUsageData,
    cmdAfterHostsApply: cmdAfterHostsApply ?? this.cmdAfterHostsApply,
    removeDuplicateRecords:
        removeDuplicateRecords ?? this.removeDuplicateRecords,
    hideDockIcon: hideDockIcon ?? this.hideDockIcon,
    useProxy: useProxy ?? this.useProxy,
    proxyProtocol: proxyProtocol ?? this.proxyProtocol,
    proxyHost: proxyHost ?? this.proxyHost,
    proxyPort: proxyPort ?? this.proxyPort,
    httpApiOn: httpApiOn ?? this.httpApiOn,
    httpApiOnlyLocal: httpApiOnlyLocal ?? this.httpApiOnlyLocal,
    trayMiniWindow: trayMiniWindow ?? this.trayMiniWindow,
    multiChoseFolderSwitchAll:
        multiChoseFolderSwitchAll ?? this.multiChoseFolderSwitchAll,
    autoDownloadUpdate: autoDownloadUpdate ?? this.autoDownloadUpdate,
    env: env ?? this.env,
  );

  Map<String, Object?> toJson() {
    final out = <String, Object?>{
      'left_panel_show': leftPanelShow,
      'left_panel_width': leftPanelWidth,
      'use_system_window_frame': useSystemWindowFrame,
      'write_mode': writeMode?.wireName,
      'history_limit': historyLimit,
    };
    if (locale case final l?) out['locale'] = l;
    out['theme'] = theme.wireName;
    out['choice_mode'] = choiceMode.wireValue;
    out['show_title_on_tray'] = showTitleOnTray;
    out['hide_at_launch'] = hideAtLaunch;
    out['send_usage_data'] = sendUsageData;
    out['cmd_after_hosts_apply'] = cmdAfterHostsApply;
    out['remove_duplicate_records'] = removeDuplicateRecords;
    out['hide_dock_icon'] = hideDockIcon;
    out['use_proxy'] = useProxy;
    out['proxy_protocol'] = proxyProtocol.wireName;
    out['proxy_host'] = proxyHost;
    out['proxy_port'] = proxyPort;
    out['http_api_on'] = httpApiOn;
    out['http_api_only_local'] = httpApiOnlyLocal;
    out['tray_mini_window'] = trayMiniWindow;
    out['multi_chose_folder_switch_all'] = multiChoseFolderSwitchAll;
    out['auto_download_update'] = autoDownloadUpdate;
    out['env'] = env.wireName;
    return out;
  }

  static AppConfigs? tryFromJson(Object? raw) {
    if (raw is! Map<String, Object?>) return null;

    final (leftPanelShowOk, leftPanelShow) = _parseBoolOrDefault(
      raw,
      'left_panel_show',
      true,
    );
    if (!leftPanelShowOk) return null;

    final (leftPanelWidthOk, leftPanelWidth) = _parseIntOrDefault(
      raw,
      'left_panel_width',
      270,
    );
    if (!leftPanelWidthOk) return null;

    final (useSystemFrameOk, useSystemWindowFrame) = _parseBoolOrDefault(
      raw,
      'use_system_window_frame',
      false,
    );
    if (!useSystemFrameOk) return null;

    WriteMode? writeMode = WriteMode.append;
    if (raw.containsKey('write_mode')) {
      final rawWriteMode = raw['write_mode'];
      if (rawWriteMode == null) {
        writeMode = null;
      } else {
        writeMode = WriteMode.tryFromWire(rawWriteMode);
        if (writeMode == null) return null;
      }
    }

    final (historyLimitOk, historyLimit) = _parseIntOrDefault(
      raw,
      'history_limit',
      50,
    );
    if (!historyLimitOk) return null;

    String? locale;
    if (raw.containsKey('locale')) {
      final rawLocale = raw['locale'];
      switch (rawLocale) {
        case null:
          locale = null;
        case final String s:
          locale = s;
        default:
          return null;
      }
    }

    var theme = AppThemeMode.light;
    if (raw.containsKey('theme')) {
      final parsedTheme = AppThemeMode.tryFromWire(raw['theme']);
      if (parsedTheme == null) return null;
      theme = parsedTheme;
    }

    var choiceMode = FolderMode.multiple;
    if (raw.containsKey('choice_mode')) {
      final parsedMode = FolderMode.tryFromWire(raw['choice_mode']);
      if (parsedMode == null) return null;
      choiceMode = parsedMode;
    }

    final (showTitleOnTrayOk, showTitleOnTray) = _parseBoolOrDefault(
      raw,
      'show_title_on_tray',
      false,
    );
    if (!showTitleOnTrayOk) return null;

    final (hideAtLaunchOk, hideAtLaunch) = _parseBoolOrDefault(
      raw,
      'hide_at_launch',
      false,
    );
    if (!hideAtLaunchOk) return null;

    final (sendUsageDataOk, sendUsageData) = _parseBoolOrDefault(
      raw,
      'send_usage_data',
      false,
    );
    if (!sendUsageDataOk) return null;

    final (cmdOk, cmdAfterHostsApply) = _parseStringOrDefault(
      raw,
      'cmd_after_hosts_apply',
      '',
    );
    if (!cmdOk) return null;

    final (removeDupOk, removeDuplicateRecords) = _parseBoolOrDefault(
      raw,
      'remove_duplicate_records',
      false,
    );
    if (!removeDupOk) return null;

    final (hideDockOk, hideDockIcon) = _parseBoolOrDefault(
      raw,
      'hide_dock_icon',
      false,
    );
    if (!hideDockOk) return null;

    final (useProxyOk, useProxy) = _parseBoolOrDefault(raw, 'use_proxy', false);
    if (!useProxyOk) return null;

    var proxyProtocol = ProxyProtocol.http;
    if (raw.containsKey('proxy_protocol')) {
      final parsedProtocol = ProxyProtocol.tryFromWire(raw['proxy_protocol']);
      if (parsedProtocol == null) return null;
      proxyProtocol = parsedProtocol;
    }

    final (proxyHostOk, proxyHost) = _parseStringOrDefault(
      raw,
      'proxy_host',
      '',
    );
    if (!proxyHostOk) return null;

    final (proxyPortOk, proxyPort) = _parseIntOrDefault(raw, 'proxy_port', 0);
    if (!proxyPortOk) return null;

    final (httpApiOnOk, httpApiOn) = _parseBoolOrDefault(
      raw,
      'http_api_on',
      false,
    );
    if (!httpApiOnOk) return null;

    final (httpApiOnlyLocalOk, httpApiOnlyLocal) = _parseBoolOrDefault(
      raw,
      'http_api_only_local',
      true,
    );
    if (!httpApiOnlyLocalOk) return null;

    final (trayMiniOk, trayMiniWindow) = _parseBoolOrDefault(
      raw,
      'tray_mini_window',
      true,
    );
    if (!trayMiniOk) return null;

    final (multiSwitchAllOk, multiChoseFolderSwitchAll) = _parseBoolOrDefault(
      raw,
      'multi_chose_folder_switch_all',
      false,
    );
    if (!multiSwitchAllOk) return null;

    final (autoDownloadOk, autoDownloadUpdate) = _parseBoolOrDefault(
      raw,
      'auto_download_update',
      true,
    );
    if (!autoDownloadOk) return null;

    var env = AppEnv.prod;
    if (raw.containsKey('env')) {
      final parsedEnv = AppEnv.tryFromWire(raw['env']);
      if (parsedEnv == null) return null;
      env = parsedEnv;
    }

    return AppConfigs(
      leftPanelShow: leftPanelShow,
      leftPanelWidth: leftPanelWidth,
      useSystemWindowFrame: useSystemWindowFrame,
      writeMode: writeMode,
      historyLimit: historyLimit,
      locale: locale,
      theme: theme,
      choiceMode: choiceMode,
      showTitleOnTray: showTitleOnTray,
      hideAtLaunch: hideAtLaunch,
      sendUsageData: sendUsageData,
      cmdAfterHostsApply: cmdAfterHostsApply,
      removeDuplicateRecords: removeDuplicateRecords,
      hideDockIcon: hideDockIcon,
      useProxy: useProxy,
      proxyProtocol: proxyProtocol,
      proxyHost: proxyHost,
      proxyPort: proxyPort,
      httpApiOn: httpApiOn,
      httpApiOnlyLocal: httpApiOnlyLocal,
      trayMiniWindow: trayMiniWindow,
      multiChoseFolderSwitchAll: multiChoseFolderSwitchAll,
      autoDownloadUpdate: autoDownloadUpdate,
      env: env,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AppConfigs &&
          other.leftPanelShow == leftPanelShow &&
          other.leftPanelWidth == leftPanelWidth &&
          other.useSystemWindowFrame == useSystemWindowFrame &&
          other.writeMode == writeMode &&
          other.historyLimit == historyLimit &&
          other.locale == locale &&
          other.theme == theme &&
          other.choiceMode == choiceMode &&
          other.showTitleOnTray == showTitleOnTray &&
          other.hideAtLaunch == hideAtLaunch &&
          other.sendUsageData == sendUsageData &&
          other.cmdAfterHostsApply == cmdAfterHostsApply &&
          other.removeDuplicateRecords == removeDuplicateRecords &&
          other.hideDockIcon == hideDockIcon &&
          other.useProxy == useProxy &&
          other.proxyProtocol == proxyProtocol &&
          other.proxyHost == proxyHost &&
          other.proxyPort == proxyPort &&
          other.httpApiOn == httpApiOn &&
          other.httpApiOnlyLocal == httpApiOnlyLocal &&
          other.trayMiniWindow == trayMiniWindow &&
          other.multiChoseFolderSwitchAll == multiChoseFolderSwitchAll &&
          other.autoDownloadUpdate == autoDownloadUpdate &&
          other.env == env);

  @override
  int get hashCode => Object.hashAll(<Object?>[
    leftPanelShow,
    leftPanelWidth,
    useSystemWindowFrame,
    writeMode,
    historyLimit,
    locale,
    theme,
    choiceMode,
    showTitleOnTray,
    hideAtLaunch,
    sendUsageData,
    cmdAfterHostsApply,
    removeDuplicateRecords,
    hideDockIcon,
    useProxy,
    proxyProtocol,
    proxyHost,
    proxyPort,
    httpApiOn,
    httpApiOnlyLocal,
    trayMiniWindow,
    multiChoseFolderSwitchAll,
    autoDownloadUpdate,
    env,
  ]);

  @override
  String toString() =>
      'AppConfigs(theme: ${theme.wireName}, writeMode: ${writeMode?.wireName}, choiceMode: ${choiceMode.wireValue})';
}
