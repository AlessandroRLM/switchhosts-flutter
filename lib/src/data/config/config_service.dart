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
