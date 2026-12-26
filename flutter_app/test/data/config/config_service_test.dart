import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:switchhosts_flutter/src/data/config/config.dart';
import 'package:switchhosts_flutter/src/data/storage/storage.dart';
import 'package:switchhosts_flutter/src/domain/models/models.dart';

Future<Directory> _createTempRoot(String prefix) async {
  final dir = await Directory.systemTemp.createTemp(prefix);
  addTearDown(() async {
    try {
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } on FileSystemException {
      // Ignore cleanup failures in test teardown.
    }
  });
  return dir;
}

void main() {
  group('ConfigService', () {
    test('returns defaults and applies systemLocale fallback without writing disk', () async {
      final root = await _createTempRoot('swh_config_test_');
      final paths = StoragePaths.under(root);
      final service = ConfigService(JsonStorageRepository(paths));

      final defaults = (await service.getAll()).valueOrNull;
      expect(defaults, const AppConfigs());

      final withFallback = (await service.getAll(systemLocale: 'es')).valueOrNull;
      expect(withFallback?.locale, 'es');
      expect(await paths.configFile.exists(), isFalse);

      final selected = (await service.getValue(
        (cfg) => cfg.locale,
        systemLocale: 'ja',
      )).valueOrNull;
      expect(selected, 'ja');
    });

    test('stored locale overrides systemLocale fallback', () async {
      final root = await _createTempRoot('swh_config_test_');
      final repo = JsonStorageRepository(StoragePaths.under(root));
      final service = ConfigService(repo);

      await repo.writeConfig(const AppConfigs(locale: 'de'));

      final loaded = (await service.getAll(systemLocale: 'en')).valueOrNull;
      expect(loaded?.locale, 'de');
    });

    test('update persists atomically and reports side-effect change flags', () async {
      final root = await _createTempRoot('swh_config_test_');
      final repo = JsonStorageRepository(StoragePaths.under(root));
      final service = ConfigService(repo);

      final noSideEffect = (await service.update(
        (cfg) => cfg.copyWith(leftPanelWidth: 300),
      )).valueOrNull;
      expect(noSideEffect?.config.leftPanelWidth, 300);
      expect(noSideEffect?.config.locale, isNull);
      expect(
        noSideEffect?.changes,
        (localeChanged: false, trayTitleChanged: false, httpApiChanged: false),
      );

      final withSideEffects = (await service.update(
        (cfg) => cfg.copyWith(
          locale: 'zh',
          showTitleOnTray: true,
          httpApiOn: true,
        ),
      )).valueOrNull;
      expect(withSideEffects?.config.locale, 'zh');
      expect(
        withSideEffects?.changes,
        (localeChanged: true, trayTitleChanged: true, httpApiChanged: true),
      );

      final onlyLocalChanged = (await service.update(
        (cfg) => cfg.copyWith(httpApiOnlyLocal: false),
      )).valueOrNull;
      expect(
        onlyLocalChanged?.changes,
        (localeChanged: false, trayTitleChanged: false, httpApiChanged: true),
      );
    });

    test('mergePatchJson merges known keys, clears nullable keys, and rejects invalid patches', () async {
      final root = await _createTempRoot('swh_config_test_');
      final service = ConfigService(JsonStorageRepository(StoragePaths.under(root)));

      final patched = (await service.mergePatchJson(<String, Object?>{
        'theme': 'dark',
        'locale': 'en',
        'http_api_on': true,
        'write_mode': null,
      })).valueOrNull;
      expect(patched?.config.theme, AppThemeMode.dark);
      expect(patched?.config.locale, 'en');
      expect(patched?.config.httpApiOn, isTrue);
      expect(patched?.config.writeMode, isNull);
      expect(
        patched?.changes,
        (localeChanged: true, trayTitleChanged: false, httpApiChanged: true),
      );

      final cleared = (await service.mergePatchJson(<String, Object?>{
        'locale': null,
      })).valueOrNull;
      expect(cleared?.config.locale, isNull);
      expect(
        cleared?.changes,
        (localeChanged: true, trayTitleChanged: false, httpApiChanged: false),
      );

      final unknownKey = await service.mergePatchJson(<String, Object?>{
        'does_not_exist': true,
      });
      expect(unknownKey.errorOrNull, isA<StorageParseError>());

      final invalidValue = await service.mergePatchJson(<String, Object?>{
        'left_panel_width': 'wide',
      });
      expect(invalidValue.errorOrNull, isA<StorageParseError>());
    });

    test('kKnownConfigKeys matches AppConfigs.toJson keys exactly', () {
      const defaults = AppConfigs(locale: 'en');
      expect(kKnownConfigKeys, defaults.toJson().keys.toSet());
    });
  });
}
