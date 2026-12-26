import 'package:flutter_test/flutter_test.dart';
import 'package:switchhosts_flutter/src/domain/models/models.dart';

void main() {
  group('Constants', () {
    test('match expected constants', () {
      expect(kServerUrl, 'https://switchhosts.vercel.app');
      expect(kHomepageUrl, 'https://switchhosts.vercel.app/home/');
      expect(kDownloadUrl, 'https://switchhosts.vercel.app/download/');
      expect(kSourceUrl, 'https://github.com/oldj/SwitchHosts');
      expect(kFeedbackUrl, 'https://github.com/oldj/SwitchHosts/issues');
      expect(kHttpApiPort, 50761);
    });
  });

  group('Result', () {
    test('Ok and Err expose state, equality, and exhaustive switching', () {
      const Result<int, String> ok = Ok<int, String>(42);
      const Result<int, String> err = Err<int, String>('boom');

      expect(ok.isOk, isTrue);
      expect(ok.isErr, isFalse);
      expect(ok.valueOrNull, 42);
      expect(ok.errorOrNull, isNull);
      expect(ok, const Ok<int, String>(42));
      expect(ok.hashCode, const Ok<int, String>(42).hashCode);
      expect(ok, isNot(err));

      expect(err.isOk, isFalse);
      expect(err.isErr, isTrue);
      expect(err.valueOrNull, isNull);
      expect(err.errorOrNull, 'boom');
      expect(err, const Err<int, String>('boom'));
      expect(err.hashCode, const Err<int, String>('boom').hashCode);

      String describe(Result<int, String> result) => switch (result) {
        Ok<int, String>(:final value) => 'ok:$value',
        Err<int, String>(:final error) => 'err:$error',
      };
      expect(describe(ok), 'ok:42');
      expect(describe(err), 'err:boom');
    });
  });

  group('HostId and HistoryId', () {
    test('validate non-empty strings', () {
      expect(HostId('abc').value, 'abc');
      expect(() => HostId(''), throwsArgumentError);
      expect(HostId.tryParse('item-1')?.value, 'item-1');
      expect(HostId.tryParse(''), isNull);
      expect(HostId.tryParse(null), isNull);
      expect(HostId.tryParse(123), isNull);

      expect(HistoryId('h-1').value, 'h-1');
      expect(() => HistoryId(''), throwsArgumentError);
      expect(HistoryId.tryParse('h-2')?.value, 'h-2');
      expect(HistoryId.tryParse(''), isNull);
      expect(HistoryId.tryParse(false), isNull);
    });
  });

  group('Enums wire parsing', () {
    test('FolderMode round-trips valid wire values and rejects invalid', () {
      expect(FolderMode.tryFromWire(0), FolderMode.inherit);
      expect(FolderMode.tryFromWire(1), FolderMode.single);
      expect(FolderMode.tryFromWire(2), FolderMode.multiple);
      expect(FolderMode.tryFromWire(3), isNull);
      expect(FolderMode.tryFromWire('1'), isNull);
      expect(FolderMode.tryFromWire(null), isNull);
      for (final mode in FolderMode.values) {
        expect(FolderMode.tryFromWire(mode.wireValue), mode);
      }
    });

    test('WriteMode, AppThemeMode, ProxyProtocol, and AppEnv round-trip', () {
      for (final value in WriteMode.values) {
        expect(WriteMode.tryFromWire(value.wireName), value);
      }
      expect(WriteMode.tryFromWire('merge'), isNull);
      expect(WriteMode.tryFromWire(null), isNull);

      for (final value in AppThemeMode.values) {
        expect(AppThemeMode.tryFromWire(value.wireName), value);
      }
      expect(AppThemeMode.tryFromWire('solarized'), isNull);

      for (final value in ProxyProtocol.values) {
        expect(ProxyProtocol.tryFromWire(value.wireName), value);
      }
      expect(ProxyProtocol.tryFromWire('socks5'), isNull);

      for (final value in AppEnv.values) {
        expect(AppEnv.tryFromWire(value.wireName), value);
      }
      expect(AppEnv.tryFromWire('STAGING'), isNull);
    });
  });

  group('HostItem', () {
    test('defaults omitted type to local and preserves optional fields', () {
      final parsed = HostItem.tryFromJson(<String, Object?>{
        'id': '1',
        'title': 'Default Local',
      });

      expect(parsed, isA<LocalHostItem>());
      expect(
        parsed,
        LocalHostItem(id: HostId('1'), title: 'Default Local'),
      );
      expect(parsed?.toJson(), <String, Object?>{
        'id': '1',
        'title': 'Default Local',
        'type': 'local',
      });
    });

    test('round-trips remote, group, and folder variants', () {
      final remoteJson = <String, Object?>{
        'id': 'r1',
        'title': 'Remote',
        'type': 'remote',
        'on': true,
        'is_sys': false,
        'content': '127.0.0.1 example.com',
        'url': 'https://example.com/hosts',
        'last_refresh': '2026-01-01 00:00:00',
        'last_refresh_ms': 1767225600000,
        'refresh_interval': 3600,
      };
      final remote = HostItem.tryFromJson(remoteJson);
      expect(remote, isA<RemoteHostItem>());
      expect(remote?.toJson(), remoteJson);

      final groupJson = <String, Object?>{
        'id': 'g1',
        'title': 'Group',
        'type': 'group',
        'include': <String>['1', 'r1'],
      };
      final group = HostItem.tryFromJson(groupJson);
      expect(group, isA<GroupHostItem>());
      expect(group?.toJson(), groupJson);

      final folderJson = <String, Object?>{
        'id': 'f1',
        'title': 'Folder',
        'type': 'folder',
        'folder_mode': 1,
        'folder_open': true,
        'children': <Map<String, Object?>>[
          <String, Object?>{'id': 'c1', 'type': 'local', 'on': false},
        ],
      };
      final folder = HostItem.tryFromJson(folderJson);
      expect(folder, isA<FolderHostItem>());
      expect(folder?.toJson(), folderJson);
    });

    test('enforces immutability on group include and folder children', () {
      final include = <HostId>[HostId('a')];
      final group = GroupHostItem(id: HostId('g1'), include: include);
      include.add(HostId('b'));
      expect(group.include, <HostId>[HostId('a')]);
      expect(() => group.include.add(HostId('c')), throwsUnsupportedError);

      final children = <HostItem>[LocalHostItem(id: HostId('c1'))];
      final folder = FolderHostItem(id: HostId('f1'), children: children);
      children.add(LocalHostItem(id: HostId('c2')));
      expect(folder.children.length, 1);
      expect(
        () => folder.children.add(LocalHostItem(id: HostId('c3'))),
        throwsUnsupportedError,
      );
    });

    test('rejects malformed payloads at boundary', () {
      expect(HostItem.tryFromJson(null), isNull);
      expect(HostItem.tryFromJson('not-a-map'), isNull);
      expect(HostItem.tryFromJson(<String, Object?>{'type': 'local'}), isNull);
      expect(
        HostItem.tryFromJson(<String, Object?>{'id': '', 'type': 'local'}),
        isNull,
      );
      expect(
        HostItem.tryFromJson(<String, Object?>{'id': '1', 'type': 'unknown'}),
        isNull,
      );
      expect(
        HostItem.tryFromJson(<String, Object?>{
          'id': '1',
          'type': 'local',
          'on': 'true',
        }),
        isNull,
      );
      expect(
        HostItem.tryFromJson(<String, Object?>{
          'id': 'r1',
          'type': 'remote',
          'refresh_interval': '60',
        }),
        isNull,
      );
      expect(
        HostItem.tryFromJson(<String, Object?>{
          'id': 'g1',
          'type': 'group',
          'include': <Object?>['ok', ''],
        }),
        isNull,
      );
      expect(
        HostItem.tryFromJson(<String, Object?>{
          'id': 'f1',
          'type': 'folder',
          'folder_mode': 9,
        }),
        isNull,
      );
      expect(
        HostItem.tryFromJson(<String, Object?>{
          'id': 'f1',
          'type': 'folder',
          'children': <Object?>[<String, Object?>{'id': ''}],
        }),
        isNull,
      );
    });

    test('equality and hashCode compare structurally', () {
      final a = FolderHostItem(
        id: HostId('f1'),
        folderMode: FolderMode.multiple,
        children: <HostItem>[
          GroupHostItem(id: HostId('g1'), include: <HostId>[HostId('1')]),
        ],
      );
      final b = FolderHostItem(
        id: HostId('f1'),
        folderMode: FolderMode.multiple,
        children: <HostItem>[
          GroupHostItem(id: HostId('g1'), include: <HostId>[HostId('1')]),
        ],
      );
      final c = a.copyWith(folderOpen: false);

      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(c));
      expect(
        LocalHostItem(id: HostId('x')).copyWith(on: true).copyWith(clearOn: true).on,
        isNull,
      );
    });
  });

  group('Supporting domain models', () {
    test('HostContent round-trips and validates', () {
      final json = <String, Object?>{'id': '1', 'content': '127.0.0.1 local'};
      final content = HostContent.tryFromJson(json);
      expect(content?.toJson(), json);
      expect(HostContent.tryFromJson(<String, Object?>{'id': '1'}), isNull);
    });

    test('TrashcanEntry round-trips null and non-null parent_id', () {
      final withNullParent = <String, Object?>{
        'data': <String, Object?>{'id': '1', 'type': 'local'},
        'add_time_ms': 1000,
        'parent_id': null,
      };
      final entry1 = TrashcanEntry.tryFromJson(withNullParent);
      expect(entry1?.parentId, isNull);
      expect(entry1?.toJson(), withNullParent);

      final withParent = <String, Object?>{
        'data': <String, Object?>{'id': '2', 'type': 'local'},
        'add_time_ms': 2000,
        'parent_id': 'f1',
      };
      final entry2 = TrashcanEntry.tryFromJson(withParent);
      expect(entry2?.parentId?.value, 'f1');
      expect(entry2?.toJson(), withParent);

      expect(
        TrashcanEntry.tryFromJson(<String, Object?>{
          'data': <String, Object?>{'id': '1', 'type': 'local'},
          'add_time_ms': 1000,
        }),
        isNull,
      );
    });

    test('HostsHistoryEntry round-trips and validates', () {
      final json = <String, Object?>{
        'id': 'hist-1',
        'content': '# hosts',
        'add_time_ms': 12345,
        'label': 'before switch',
      };
      final entry = HostsHistoryEntry.tryFromJson(json);
      expect(entry?.toJson(), json);
      expect(
        HostsHistoryEntry.tryFromJson(<String, Object?>{
          'id': '',
          'content': '',
          'add_time_ms': 1,
        }),
        isNull,
      );
    });

    test('HostsBasicData round-trips and protects list immutability', () {
      final json = <String, Object?>{
        'list': <Map<String, Object?>>[
          <String, Object?>{'id': '1', 'type': 'local'},
        ],
        'trashcan': <Map<String, Object?>>[],
        'version': <int>[4, 3, 0, 0],
      };
      final data = HostsBasicData.tryFromJson(json);
      expect(data?.version, (4, 3, 0, 0));
      expect(data?.toJson(), json);
      expect(
        () => data?.list.add(LocalHostItem(id: HostId('2'))),
        throwsUnsupportedError,
      );
      expect(
        HostsBasicData.tryFromJson(<String, Object?>{
          'list': <Object?>[],
          'trashcan': <Object?>[],
          'version': <int>[4, 3, 0],
        }),
        isNull,
      );
    });

    test('CommandRunResult round-trips optional _id', () {
      final json = <String, Object?>{
        '_id': 'cmd-1',
        'success': true,
        'stdout': 'ok',
        'stderr': '',
        'add_time_ms': 99,
      };
      final result = CommandRunResult.tryFromJson(json);
      expect(result?.toJson(), json);
      expect(
        CommandRunResult.tryFromJson(<String, Object?>{
          'success': 'true',
          'stdout': '',
          'stderr': '',
          'add_time_ms': 1,
        }),
        isNull,
      );
    });
  });

  group('AppConfigs', () {
    test('defaults match baseline configuration', () {
      const defaults = AppConfigs();
      expect(defaults.leftPanelShow, isTrue);
      expect(defaults.leftPanelWidth, 270);
      expect(defaults.useSystemWindowFrame, isFalse);
      expect(defaults.writeMode, WriteMode.append);
      expect(defaults.historyLimit, 50);
      expect(defaults.locale, isNull);
      expect(defaults.theme, AppThemeMode.light);
      expect(defaults.choiceMode, FolderMode.multiple);
      expect(defaults.showTitleOnTray, isFalse);
      expect(defaults.hideAtLaunch, isFalse);
      expect(defaults.sendUsageData, isFalse);
      expect(defaults.cmdAfterHostsApply, '');
      expect(defaults.removeDuplicateRecords, isFalse);
      expect(defaults.hideDockIcon, isFalse);
      expect(defaults.useProxy, isFalse);
      expect(defaults.proxyProtocol, ProxyProtocol.http);
      expect(defaults.proxyHost, '');
      expect(defaults.proxyPort, 0);
      expect(defaults.httpApiOn, isFalse);
      expect(defaults.httpApiOnlyLocal, isTrue);
      expect(defaults.trayMiniWindow, isTrue);
      expect(defaults.multiChoseFolderSwitchAll, isFalse);
      expect(defaults.autoDownloadUpdate, isTrue);
      expect(defaults.env, AppEnv.prod);
    });

    test('round-trips JSON including nullable write_mode and locale', () {
      const configs = AppConfigs(
        writeMode: null,
        locale: 'en',
        theme: AppThemeMode.dark,
        choiceMode: FolderMode.single,
        proxyProtocol: ProxyProtocol.https,
        proxyHost: '127.0.0.1',
        proxyPort: 8080,
        env: AppEnv.dev,
      );
      final json = configs.toJson();
      expect(json.containsKey('write_mode'), isTrue);
      expect(json['write_mode'], isNull);
      expect(json['locale'], 'en');

      final parsed = AppConfigs.tryFromJson(json);
      expect(parsed, configs);
      expect(parsed?.hashCode, configs.hashCode);

      final emptyParsed = AppConfigs.tryFromJson(<String, Object?>{});
      expect(emptyParsed, const AppConfigs());

      final cleared = configs.copyWith(clearWriteMode: true, clearLocale: true);
      expect(cleared.writeMode, isNull);
      expect(cleared.locale, isNull);
      expect(cleared.toJson().containsKey('locale'), isFalse);
    });

    test('rejects invalid field types and enum wire values', () {
      expect(AppConfigs.tryFromJson(null), isNull);
      expect(
        AppConfigs.tryFromJson(<String, Object?>{'write_mode': 'invalid'}),
        isNull,
      );
      expect(
        AppConfigs.tryFromJson(<String, Object?>{'theme': 'neon'}),
        isNull,
      );
      expect(
        AppConfigs.tryFromJson(<String, Object?>{'choice_mode': 5}),
        isNull,
      );
      expect(
        AppConfigs.tryFromJson(<String, Object?>{'proxy_protocol': 'ftp'}),
        isNull,
      );
      expect(
        AppConfigs.tryFromJson(<String, Object?>{'env': 'TEST'}),
        isNull,
      );
      expect(
        AppConfigs.tryFromJson(<String, Object?>{'left_panel_width': '270'}),
        isNull,
      );
      expect(
        AppConfigs.tryFromJson(<String, Object?>{'locale': 42}),
        isNull,
      );
    });
  });
}
