import '../../domain/models/app_configs.dart';
import '../../domain/models/result.dart';
import '../storage/storage_error.dart';
import '../storage/storage_repository.dart';

typedef ConfigChangeSet = ({
  bool localeChanged,
  bool trayTitleChanged,
  bool httpApiChanged,
});

typedef ConfigUpdateResult = ({AppConfigs config, ConfigChangeSet changes});

const Set<String> kKnownConfigKeys = <String>{
  'left_panel_show',
  'left_panel_width',
  'use_system_window_frame',
  'write_mode',
  'history_limit',
  'locale',
  'theme',
  'choice_mode',
  'show_title_on_tray',
  'hide_at_launch',
  'send_usage_data',
  'cmd_after_hosts_apply',
  'remove_duplicate_records',
  'hide_dock_icon',
  'use_proxy',
  'proxy_protocol',
  'proxy_host',
  'proxy_port',
  'http_api_on',
  'http_api_only_local',
  'tray_mini_window',
  'multi_chose_folder_switch_all',
  'auto_download_update',
  'env',
};

ConfigChangeSet diffConfigs(AppConfigs before, AppConfigs after) => (
  localeChanged: before.locale != after.locale,
  trayTitleChanged: before.showTitleOnTray != after.showTitleOnTray,
  httpApiChanged:
      before.httpApiOn != after.httpApiOn ||
      before.httpApiOnlyLocal != after.httpApiOnlyLocal,
);

final class ConfigService {
  const ConfigService(this._storage);

  final StorageRepository _storage;

  Future<Result<AppConfigs, StorageError>> getAll({
    String? systemLocale,
  }) async {
    final result = await _storage.readConfig();
    return switch (result) {
      Err<AppConfigs, StorageError>(:final error) =>
        Err<AppConfigs, StorageError>(error),
      Ok<AppConfigs, StorageError>(:final value) =>
        Ok<AppConfigs, StorageError>(_applySystemLocaleFallback(value, systemLocale)),
    };
  }

  Future<Result<T, StorageError>> getValue<T>(
    T Function(AppConfigs config) selector, {
    String? systemLocale,
  }) async {
    final result = await getAll(systemLocale: systemLocale);
    return switch (result) {
      Err<AppConfigs, StorageError>(:final error) => Err<T, StorageError>(error),
      Ok<AppConfigs, StorageError>(:final value) => Ok<T, StorageError>(
        selector(value),
      ),
    };
  }

  Future<Result<ConfigUpdateResult, StorageError>> update(
    AppConfigs Function(AppConfigs current) transform,
  ) async {
    final currentResult = await _storage.readConfig();
    final AppConfigs current;
    switch (currentResult) {
      case Err<AppConfigs, StorageError>(:final error):
        return Err<ConfigUpdateResult, StorageError>(error);
      case Ok<AppConfigs, StorageError>(:final value):
        current = value;
    }

    final next = transform(current);
    final writeResult = await _storage.writeConfig(next);
    if (writeResult case Err<void, StorageError>(:final error)) {
      return Err<ConfigUpdateResult, StorageError>(error);
    }

    return Ok<ConfigUpdateResult, StorageError>((
      config: next,
      changes: diffConfigs(current, next),
    ));
  }

  Future<Result<ConfigUpdateResult, StorageError>> mergePatchJson(
    Map<String, Object?> patch,
  ) async {
    for (final key in patch.keys) {
      if (!kKnownConfigKeys.contains(key)) {
        return Err<ConfigUpdateResult, StorageError>(
          StorageParseError(
            path: 'config.patch',
            reason: 'Unknown config key: $key',
          ),
        );
      }
    }

    final currentResult = await _storage.readConfig();
    final AppConfigs current;
    switch (currentResult) {
      case Err<AppConfigs, StorageError>(:final error):
        return Err<ConfigUpdateResult, StorageError>(error);
      case Ok<AppConfigs, StorageError>(:final value):
        current = value;
    }

    final merged = <String, Object?>{...current.toJson(), ...patch};
    final next = AppConfigs.tryFromJson(merged);
    if (next == null) {
      return const Err<ConfigUpdateResult, StorageError>(
        StorageParseError(
          path: 'config.patch',
          reason: 'Invalid config value in patch.',
        ),
      );
    }

    final writeResult = await _storage.writeConfig(next);
    if (writeResult case Err<void, StorageError>(:final error)) {
      return Err<ConfigUpdateResult, StorageError>(error);
    }

    return Ok<ConfigUpdateResult, StorageError>((
      config: next,
      changes: diffConfigs(current, next),
    ));
  }
}

AppConfigs _applySystemLocaleFallback(
  AppConfigs config,
  String? systemLocale,
) {
  if (config.locale == null &&
      systemLocale != null &&
      systemLocale.isNotEmpty) {
    return config.copyWith(locale: systemLocale);
  }
  return config;
}
