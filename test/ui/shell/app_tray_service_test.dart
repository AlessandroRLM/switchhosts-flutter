import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:switchhosts_flutter/src/data/storage/storage.dart';
import 'package:switchhosts_flutter/src/domain/i18n/i18n.dart';
import 'package:switchhosts_flutter/src/domain/models/app_configs.dart';
import 'package:switchhosts_flutter/src/domain/models/host_item.dart';
import 'package:switchhosts_flutter/src/ui/shell/app_tray_service.dart';
import 'package:switchhosts_flutter/src/ui/shell/app_window_service.dart';
import 'package:switchhosts_flutter/src/ui/state/app_services.dart';
import 'package:switchhosts_flutter/src/ui/state/switch_hosts_controller.dart';

const MethodChannel _trayChannel = MethodChannel('switchhosts/tray');
const StandardMethodCodec _codec = StandardMethodCodec();

final class _FakeAppWindowService implements AppWindowService {
  int showCalls = 0;
  int hideCalls = 0;
  int focusCalls = 0;
  int quitCalls = 0;

  @override
  Future<void> configureMainWindow({
    required String title,
    required Size size,
    required Size minimumSize,
    bool hideAtLaunch = false,
  }) async {}

  @override
  Future<void> setTitle(String title) async {}

  @override
  Future<void> show() async {
    showCalls += 1;
  }

  @override
  Future<void> hide() async {
    hideCalls += 1;
  }

  @override
  Future<void> focus() async {
    focusCalls += 1;
  }

  @override
  Future<void> quit() async {
    quitCalls += 1;
  }
}

Future<void> _sendTrayMenuClick(String actionId) async {
  await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .handlePlatformMessage(
        _trayChannel.name,
        _codec.encodeMethodCall(
          MethodCall('onMenuItemClick', <String, Object?>{'id': actionId}),
        ),
        (_) {},
      );
}

Future<void> _waitUntil(bool Function() predicate) async {
  for (var i = 0; i < 200; i++) {
    if (predicate()) return;
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

({Directory tempDir, File hostsFile, SwitchHostsServices services})
_createIsolatedServices() {
  final tempDir = Directory.systemTemp.createTempSync('swh_tray_test_');
  final hostsFile = File('${tempDir.path}${Platform.pathSeparator}hosts')
    ..writeAsStringSync('127.0.0.1 localhost\n', flush: true);
  addTearDown(() {
    try {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    } on FileSystemException {
      // Ignore cleanup errors during test teardown.
    }
  });
  final paths = StoragePaths.under(tempDir);
  final services = SwitchHostsServices.forPaths(
    paths,
    systemHostsPathOverride: hostsFile.path,
  );
  return (tempDir: tempDir, hostsFile: hostsFile, services: services);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('buildTrayMenuItems', () {
    const i18n = SwitchHostsI18n(AppLocale.en);

    test('builds minimal menu with show, disabled version, and quit when empty', () {
      final items = buildTrayMenuItems(
        hostsList: const <HostItem>[],
        i18n: i18n,
        versionLabel: 'v4.3.0 (test)',
      );

      expect(items.length, equals(4));
      expect(items[0].id, equals(kTrayActionShowMainWindow));
      expect(items[0].label, equals('Show main window'));
      expect(items[0].enabled, isTrue);

      expect(items[1].type, equals(TrayMenuItemType.separator));
      expect(items[1].enabled, isFalse);

      expect(items[2].id, equals('__version__'));
      expect(items[2].label, equals('v4.3.0 (test)'));
      expect(items[2].enabled, isFalse);

      expect(items[3].id, equals(kTrayActionQuit));
      expect(items[3].label, equals('Quit'));
      expect(items[3].enabled, isTrue);
    });

    test('includes active/inactive local hosts and indented nested folders', () {
      final hosts = <HostItem>[
        LocalHostItem(id: HostId('dev'), title: 'Dev', on: true),
        LocalHostItem(id: HostId('prod'), title: 'Prod', on: false),
        FolderHostItem(
          id: HostId('folder_work'),
          title: 'Work',
          on: true,
          children: <HostItem>[
            LocalHostItem(id: HostId('staging'), title: 'Staging', on: false),
            FolderHostItem(
              id: HostId('folder_inner'),
              title: 'Inner',
              on: false,
              children: <HostItem>[
                LocalHostItem(id: HostId('qa'), title: 'QA', on: true),
              ],
            ),
          ],
        ),
      ];

      final items = buildTrayMenuItems(hostsList: hosts, i18n: i18n);

      expect(items[0].id, equals(kTrayActionShowMainWindow));
      expect(items[1].type, equals(TrayMenuItemType.separator));

      expect(items[2].id, equals('${kTrayHostTogglePrefix}dev'));
      expect(items[2].label, equals('Dev'));
      expect(items[2].type, equals(TrayMenuItemType.checkbox));
      expect(items[2].checked, isTrue);

      expect(items[3].id, equals('${kTrayHostTogglePrefix}prod'));
      expect(items[3].label, equals('Prod'));
      expect(items[3].checked, isFalse);

      expect(items[4].id, equals('${kTrayHostTogglePrefix}folder_work'));
      expect(items[4].label, equals('Work'));
      expect(items[4].checked, isTrue);

      expect(items[5].id, equals('${kTrayHostTogglePrefix}staging'));
      expect(items[5].label, equals('  ↳ Staging'));
      expect(items[5].checked, isFalse);

      expect(items[6].id, equals('${kTrayHostTogglePrefix}folder_inner'));
      expect(items[6].label, equals('  ↳ Inner'));
      expect(items[6].checked, isFalse);

      expect(items[7].id, equals('${kTrayHostTogglePrefix}qa'));
      expect(items[7].label, equals('    ↳ QA'));
      expect(items[7].checked, isTrue);

      expect(items[8].type, equals(TrayMenuItemType.separator));
      expect(items[9].id, equals('__version__'));
      expect(items[9].enabled, isFalse);
      expect(items[10].id, equals(kTrayActionQuit));
    });
  });

  group('computeTrayTitle', () {
    final hosts = <HostItem>[
      LocalHostItem(id: HostId('h1'), title: 'Dev', on: true),
      LocalHostItem(id: HostId('h2'), title: 'Off', on: false),
      FolderHostItem(
        id: HostId('f1'),
        title: 'Work Folder',
        on: true,
        children: <HostItem>[
          LocalHostItem(id: HostId('h3'), title: 'Staging', on: true),
          LocalHostItem(id: HostId('h4'), title: '   ', on: true),
        ],
      ),
    ];

    test('returns empty string when showTitleOnTray is false', () {
      expect(
        computeTrayTitle(hostsList: hosts, showTitleOnTray: false),
        isEmpty,
      );
    });

    test('joins active non-folder host titles when showTitleOnTray is true', () {
      expect(
        computeTrayTitle(hostsList: hosts, showTitleOnTray: true),
        equals('Dev, Staging'),
      );
    });
  });

  group('MethodChannelAppTrayService', () {
    test('serializes setMenu, setTitle, and setVisible wire payloads', () async {
      final recordedCalls = <MethodCall>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            ..setMockMethodCallHandler(_trayChannel, (MethodCall call) async {
              recordedCalls.add(call);
              return null;
            });
      addTearDown(() {
        messenger.setMockMethodCallHandler(_trayChannel, null);
      });

      final trayService = MethodChannelAppTrayService();
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      try {
        final menu = <TrayMenuItem>[
          const TrayMenuItem(
            id: kTrayActionShowMainWindow,
            label: 'Show main window',
          ),
          const TrayMenuItem.separator('sep_1'),
          const TrayMenuItem(
            id: 'toggle:dev',
            label: 'Dev',
            type: TrayMenuItemType.checkbox,
            checked: true,
          ),
        ];

        await trayService.syncMenu(menu);
        await trayService.setTitle('Dev');
        await trayService.setVisible(true);
        await trayService.dispose();
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }

      expect(recordedCalls.length, equals(3));
      expect(recordedCalls[0].method, equals('setMenu'));
      expect(recordedCalls[0].arguments, equals(<String, Object?>{
        'items': <Map<String, Object?>>[
          <String, Object?>{
            'id': kTrayActionShowMainWindow,
            'label': 'Show main window',
            'type': 'normal',
            'checked': false,
            'enabled': true,
          },
          <String, Object?>{
            'id': 'sep_1',
            'label': '',
            'type': 'separator',
            'checked': false,
            'enabled': false,
          },
          <String, Object?>{
            'id': 'toggle:dev',
            'label': 'Dev',
            'type': 'checkbox',
            'checked': true,
            'enabled': true,
          },
        ],
      }));
      expect(recordedCalls[1].method, equals('setTitle'));
      expect(recordedCalls[1].arguments, equals(<String, Object?>{
        'title': 'Dev',
      }));
      expect(recordedCalls[2].method, equals('setVisible'));
      expect(recordedCalls[2].arguments, equals(<String, Object?>{
        'visible': true,
      }));
    });

    test(
      'incoming onMenuItemClick toggles host ON and dispatches show/quit window actions',
      () async {
        final harness = _createIsolatedServices();
        final item = LocalHostItem(
          id: HostId('tray_local_1'),
          title: 'Tray Dev',
          on: false,
        );
        await harness.services.configService.update(
          (AppConfigs c) => c.copyWith(writeMode: WriteMode.overwrite),
        );
        await harness.services.hostsDataService.setList(<HostItem>[item]);
        await harness.services.hostsDataService.setContent(
          item.id,
          '10.8.8.8 tray.local\n',
        );

        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              ..setMockMethodCallHandler(_trayChannel, (MethodCall call) async {
                return null;
              });
        addTearDown(() {
          messenger.setMockMethodCallHandler(_trayChannel, null);
        });

        final trayService = MethodChannelAppTrayService();
        final windowService = _FakeAppWindowService();
        final controller = SwitchHostsController(
          services: harness.services,
          trayService: trayService,
          windowService: windowService,
        );
        addTearDown(controller.dispose);

        debugDefaultTargetPlatformOverride = TargetPlatform.linux;
        try {
          await controller.initialize();
          expect(controller.state.hostsList.single.on, isFalse);

          await _sendTrayMenuClick('$kTrayHostTogglePrefix${item.id.value}');
          await _waitUntil(
            () =>
                controller.state.hostsList.single.on == true &&
                !controller.state.applying &&
                harness.hostsFile.readAsStringSync().contains(
                  '10.8.8.8 tray.local',
                ),
          );

          expect(controller.state.hostsList.single.on, isTrue);
          expect(
            harness.hostsFile.readAsStringSync(),
            equals('10.8.8.8 tray.local\n'),
          );

          await _sendTrayMenuClick(kTrayActionShowMainWindow);
          await _waitUntil(
            () => windowService.showCalls == 1 && windowService.focusCalls == 1,
          );
          expect(windowService.showCalls, equals(1));
          expect(windowService.focusCalls, equals(1));

          await _sendTrayMenuClick(kTrayActionQuit);
          await _waitUntil(() => windowService.quitCalls == 1);
          expect(windowService.quitCalls, equals(1));

          await trayService.dispose();
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );
  });
}
