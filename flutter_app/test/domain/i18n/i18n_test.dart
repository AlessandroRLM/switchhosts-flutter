import 'package:flutter_test/flutter_test.dart';
import 'package:switchhosts_flutter/src/domain/i18n/i18n.dart';

void main() {
  group('AppLocale', () {
    test('exposes expected wire names for all nine locales', () {
      expect(AppLocale.values.length, 9);
      expect(
        <String>[for (final locale in AppLocale.values) locale.wireName],
        const <String>[
          'en',
          'zh',
          'zh-hant',
          'fr',
          'de',
          'ja',
          'tr',
          'ko',
          'pl',
        ],
      );
    });

    test('tryParse accepts exact wire names with case-insensitive trim', () {
      for (final locale in AppLocale.values) {
        expect(AppLocale.tryParse(locale.wireName), locale);
        expect(AppLocale.tryParse('  ${locale.wireName.toUpperCase()}  '), locale);
      }
    });

    test('tryParse resolves all v4.3.0 locale aliases', () {
      expect(AppLocale.tryParse('cn'), AppLocale.zh);
      expect(AppLocale.tryParse('  CN  '), AppLocale.zh);
      expect(AppLocale.tryParse('zh-CN'), AppLocale.zh);
      expect(AppLocale.tryParse('zh-cn'), AppLocale.zh);
      expect(AppLocale.tryParse('  ZH-cn '), AppLocale.zh);
      expect(AppLocale.tryParse('zh_hant'), AppLocale.zhHant);
      expect(AppLocale.tryParse('ZH_HANT'), AppLocale.zhHant);
      expect(AppLocale.tryParse('zh-TW'), AppLocale.zhHant);
      expect(AppLocale.tryParse('  zh-tw  '), AppLocale.zhHant);
    });

    test('tryParse returns null for unknown, empty, or non-string values', () {
      expect(AppLocale.tryParse(null), isNull);
      expect(AppLocale.tryParse(''), isNull);
      expect(AppLocale.tryParse('   '), isNull);
      expect(AppLocale.tryParse('es'), isNull);
      expect(AppLocale.tryParse('pt-BR'), isNull);
      expect(AppLocale.tryParse(123), isNull);
      expect(AppLocale.tryParse(true), isNull);
      expect(AppLocale.tryParse(const <String>['en']), isNull);
    });

    test('resolveLocale resolves aliases and falls back to en', () {
      expect(resolveLocale('cn'), AppLocale.zh);
      expect(resolveLocale('zh-TW'), AppLocale.zhHant);
      expect(resolveLocale('ja'), AppLocale.ja);
      expect(resolveLocale('unknown'), AppLocale.en);
      expect(resolveLocale(''), AppLocale.en);
      expect(resolveLocale(null), AppLocale.en);
    });
  });

  group('SwitchHostsI18n dictionaries', () {
    test('canonicalKeys matches English dictionary keys exactly', () {
      final enKeys = SwitchHostsI18n.dictionaryFor(AppLocale.en).keys.toSet();
      expect(SwitchHostsI18n.canonicalKeys.length, 182);
      expect(SwitchHostsI18n.canonicalKeys, equals(enKeys));
    });

    test('all nine locales match canonical key set and expose metadata', () {
      for (final locale in AppLocale.values) {
        final dict = SwitchHostsI18n.dictionaryFor(locale);
        final keys = dict.keys.toSet();
        expect(
          keys,
          equals(SwitchHostsI18n.canonicalKeys),
          reason: 'Key mismatch for ${locale.wireName}',
        );
        expect(dict['_key'], locale.wireName);
        expect(dict['_app_name'], isNotEmpty);
        expect(dict['_name'], isNotEmpty);
      }
    });

    test('dictionaryFor returns an unmodifiable map', () {
      for (final locale in AppLocale.values) {
        final dict = SwitchHostsI18n.dictionaryFor(locale);
        expect(
          () => dict['__mutated__'] = 'value',
          throwsA(isA<UnsupportedError>()),
        );
        expect(
          () => dict.remove('about'),
          throwsA(isA<UnsupportedError>()),
        );
      }
    });

    test('preserves upstream v4.3.0 literal strings and key spellings', () {
      const en = SwitchHostsI18n(AppLocale.en);
      expect(en.trans('source_code'), 'Souce code');
      expect(
        en.trans('multi_chose_folder_switch_all'),
        'multi-select folder switch to control sub-items',
      );
      expect(
        const SwitchHostsI18n(AppLocale.fr).trans('export_done'),
        "L'export est terminé.",
      );
      expect(
        const SwitchHostsI18n(AppLocale.zh).trans('reset_data_dir_confirm', const <String>['/data']),
        '确定要把数据文件夹重置为默认地址吗？(/data)?',
      );
      expect(
        const SwitchHostsI18n(AppLocale.zhHant).trans('reset_data_dir_confirm', const <String>['/data']),
        '確定要把資料夾重設為預設路徑嗎？(/data)?',
      );
      expect(
        const SwitchHostsI18n(AppLocale.fr).trans('reset_data_dir_confirm', const <String>['/data']),
        "Êtes-vous sûr de vouloir réinitialiser le dossier de données à l'adresse par défaut?(/data)?",
      );
    });
  });

  group('SwitchHostsI18n trans and interpolation', () {
    test('returns empty string for missing keys', () {
      const i18n = SwitchHostsI18n(AppLocale.en);
      expect(i18n.trans('does_not_exist'), '');
      expect(i18n.trans('does_not_exist', const <String>['a', 'b']), '');
    });

    test('interpolates {0} and {1} placeholders via trans', () {
      const en = SwitchHostsI18n(AppLocale.en);
      expect(
        en.trans('http_api_on_desc', const <String>['50761']),
        'Runs on port 50761, can be used by third-party software such as Alfred to switch hosts.',
      );
      expect(
        en.trans('update_downloading_desc', const <String>['4.3.1', '50%']),
        'Downloading version 4.3.1: 50%',
      );

      const ja = SwitchHostsI18n(AppLocale.ja);
      expect(
        ja.trans('http_api_on_desc', const <String>['50761']),
        '50761番ポートで実行され、Alfredなどのサードパーティソフトウェアでhostsを切り替えるために使用できます。',
      );
      expect(
        ja.trans('update_downloading_desc', const <String>['4.3.1', '50%']),
        'バージョン 4.3.1 をダウンロード中: 50%',
      );

      const pl = SwitchHostsI18n(AppLocale.pl);
      expect(
        pl.trans('latest_version_desc', const <String>['4.3.1']),
        'Najnowsza wersja to: 4.3.1',
      );
    });

    test('interpolates spaced placeholders such as { 1 } and replaces first match', () {
      expect(
        SwitchHostsI18n.interpolate('a={0}, b={ 1 }, c={  0  }', const <String>['X', 'Y']),
        'a=X, b=Y, c={  0  }',
      );
      expect(
        SwitchHostsI18n.interpolate('first={0}, second={0}', const <String>['one']),
        'first=one, second={0}',
      );
      expect(
        SwitchHostsI18n.interpolate('chain={0}', const <String>['{ 1 }', 'done']),
        'chain=done',
      );
      expect(
        SwitchHostsI18n.interpolate('price={0}', const <String>[r'$100']),
        r'price=$100',
      );
    });
  });
}
