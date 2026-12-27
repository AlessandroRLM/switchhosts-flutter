import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:switchhosts_flutter/src/data/storage/storage.dart';
import 'package:switchhosts_flutter/src/domain/models/app_configs.dart';
import 'package:switchhosts_flutter/src/domain/models/host_item.dart';
import 'package:switchhosts_flutter/src/domain/models/result.dart';
import 'package:switchhosts_flutter/src/services/remote/remote.dart';
import 'package:switchhosts_flutter/src/ui/dialogs/dialogs.dart';
import 'package:switchhosts_flutter/src/ui/state/app_services.dart';
import 'package:switchhosts_flutter/src/ui/state/switch_hosts_controller.dart';
import 'package:switchhosts_flutter/src/ui/state/switch_hosts_scope.dart';
import 'package:switchhosts_flutter/src/ui/theme/switch_hosts_theme.dart';

final class _FakeRemoteFetcher implements RemoteHostsFetcher {
  _FakeRemoteFetcher(this._body);

  final String _body;
  int callCount = 0;

  @override
  Future<Result<String, RemoteRefreshError>> fetch(
    String url, {
    AppConfigs configs = const AppConfigs(),
    Duration timeout = kDefaultRemoteTimeout,
  }) async {
    callCount += 1;
    return Ok<String, RemoteRefreshError>(_body);
  }
}

Future<({Directory tempDir, File hostsFile, SwitchHostsServices services})>
_createHarness(WidgetTester tester, {RemoteHostsFetcher? remoteFetcher}) async {
  final created = await tester.runAsync(() async {
    final tempDir = await Directory.systemTemp.createTemp(
      'swh_edit_dialog_test_',
    );
    final hostsFile = File('${tempDir.path}${Platform.pathSeparator}hosts');
    await hostsFile.writeAsString('127.0.0.1 localhost\n', flush: true);
    return (tempDir: tempDir, hostsFile: hostsFile);
  });
  if (created == null) {
    throw StateError('Failed to create isolated test directory.');
  }
  final (:tempDir, :hostsFile) = created;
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
    remoteFetcher: remoteFetcher,
    now: () => DateTime(2026, 12, 27, 10, 30, 0),
    nowMs: () => DateTime(2026, 12, 27, 10, 30, 0).millisecondsSinceEpoch,
  );
  return (tempDir: tempDir, hostsFile: hostsFile, services: services);
}

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() predicate,
) async {
  for (var i = 0; i < 200; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 2)),
    );
    await tester.pump(const Duration(milliseconds: 20));
    if (predicate()) return;
  }
}

final class _DialogTestHost extends StatelessWidget {
  const _DialogTestHost({
    required this.controller,
    required this.onResult,
    this.editingItem,
  });

  final SwitchHostsController controller;
  final ValueChanged<bool?> onResult;
  final HostItem? editingItem;

  @override
  Widget build(BuildContext context) {
    return SwitchHostsScope(
      controller: controller,
      child: MaterialApp(
        theme: buildSwitchHostsTheme(Brightness.light),
        home: Scaffold(
          body: Center(
            child: Builder(
              builder: (BuildContext innerContext) {
                return FilledButton(
                  key: const Key('open_edit_dialog_button'),
                  onPressed: () {
                    unawaited(
                      showEditHostsInfoDialog(
                        innerContext,
                        editingItem: editingItem,
                      ).then(onResult),
                    );
                  },
                  child: const Text('Open'),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

void _configureDesktopViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _openDialog(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('open_edit_dialog_button')));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('adds a local host item and trims its title', (
    WidgetTester tester,
  ) async {
    _configureDesktopViewport(tester);
    final harness = await _createHarness(tester);
    final controller = SwitchHostsController(services: harness.services);
    addTearDown(controller.dispose);

    bool? dialogResult;
    await tester.pumpWidget(
      _DialogTestHost(
        controller: controller,
        onResult: (bool? value) => dialogResult = value,
      ),
    );
    await tester.runAsync(controller.initialize);
    await tester.pump();

    await _openDialog(tester);
    expect(find.byKey(const Key('edit_hosts_info_dialog')), findsOneWidget);
    expect(find.byKey(const Key('edit_host_delete_button')), findsNothing);

    await tester.enterText(
      find.byKey(const Key('edit_host_title_field')),
      '  Dev Local  ',
    );
    await tester.tap(find.byKey(const Key('edit_host_save_button')));
    await _pumpUntil(
      tester,
      () =>
          controller.state.hostsList.length == 1 &&
          find.byKey(const Key('edit_hosts_info_dialog')).evaluate().isEmpty,
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(dialogResult, isTrue);
    final created = controller.state.hostsList.single;
    expect(created, isA<LocalHostItem>());
    expect(created.title, 'Dev Local');
    expect(created.on, isFalse);
  });

  testWidgets('adds a remote host item with URL and refresh interval', (
    WidgetTester tester,
  ) async {
    _configureDesktopViewport(tester);
    final harness = await _createHarness(tester);
    final controller = SwitchHostsController(services: harness.services);
    addTearDown(controller.dispose);

    bool? dialogResult;
    await tester.pumpWidget(
      _DialogTestHost(
        controller: controller,
        onResult: (bool? value) => dialogResult = value,
      ),
    );
    await tester.runAsync(controller.initialize);
    await tester.pump();

    await _openDialog(tester);
    await tester.tap(find.byKey(const Key('host_type_remote')));
    await tester.pump();

    await tester.enterText(
      find.byKey(const Key('edit_host_title_field')),
      'Team Remote',
    );
    // Saving with empty URL shows validation error and keeps dialog open.
    await tester.tap(find.byKey(const Key('edit_host_save_button')));
    await tester.pump();
    expect(find.byKey(const Key('edit_hosts_info_dialog')), findsOneWidget);
    expect(controller.state.hostsList, isEmpty);

    await tester.enterText(
      find.byKey(const Key('edit_host_url_field')),
      '  https://example.com/hosts.txt  ',
    );
    await tester.tap(find.byKey(const Key('edit_host_refresh_interval_dropdown')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('5 minutes').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.byKey(const Key('edit_host_save_button')));
    await _pumpUntil(
      tester,
      () =>
          controller.state.hostsList.length == 1 &&
          find.byKey(const Key('edit_hosts_info_dialog')).evaluate().isEmpty,
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(dialogResult, isTrue);
    final created = controller.state.hostsList.single;
    expect(created, isA<RemoteHostItem>());
    if (created is RemoteHostItem) {
      expect(created.title, 'Team Remote');
      expect(created.url, 'https://example.com/hosts.txt');
      expect(created.refreshInterval, 300);
      expect(created.on, isFalse);
    }
  });

  testWidgets(
    'adds a group host by transferring and reordering local hosts',
    (WidgetTester tester) async {
      _configureDesktopViewport(tester);
      final harness = await _createHarness(tester);
      final localA = LocalHostItem(
        id: HostId('local_a'),
        title: 'Alpha',
        on: false,
      );
      final localB = LocalHostItem(
        id: HostId('local_b'),
        title: 'Beta',
        on: false,
      );
      await tester.runAsync(() async {
        await harness.services.hostsDataService.setList(<HostItem>[
          localA,
          localB,
        ]);
        await harness.services.hostsDataService.setContent(
          localA.id,
          '10.0.0.1 alpha.local\n',
        );
        await harness.services.hostsDataService.setContent(
          localB.id,
          '10.0.0.2 beta.local\n',
        );
      });

      final controller = SwitchHostsController(services: harness.services);
      addTearDown(controller.dispose);
      bool? dialogResult;
      await tester.pumpWidget(
        _DialogTestHost(
          controller: controller,
          onResult: (bool? value) => dialogResult = value,
        ),
      );
      await tester.runAsync(controller.initialize);
      await tester.pump();

      await _openDialog(tester);
      await tester.tap(find.byKey(const Key('host_type_group')));
      await tester.pump();

      await tester.enterText(
        find.byKey(const Key('edit_host_title_field')),
        'Combined Group',
      );
      expect(find.byKey(const Key('transfer_available_list')), findsOneWidget);
      expect(find.byKey(const Key('transfer_chosen_list')), findsOneWidget);

      await tester.tap(find.byKey(const Key('transfer_add_local_a')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('transfer_add_local_b')));
      await tester.pump();

      // Reorder Beta above Alpha.
      await tester.tap(find.byKey(const Key('transfer_up_local_b')));
      await tester.pump();

      await tester.tap(find.byKey(const Key('edit_host_save_button')));
      await _pumpUntil(
        tester,
        () =>
            controller.state.hostsList.length == 3 &&
            controller.state.editorContent.contains('beta.local') &&
            find.byKey(const Key('edit_hosts_info_dialog')).evaluate().isEmpty,
      );
      await tester.pump(const Duration(milliseconds: 300));

      expect(dialogResult, isTrue);
      final group = controller.state.hostsList.last;
      expect(group, isA<GroupHostItem>());
      if (group is GroupHostItem) {
        expect(group.title, 'Combined Group');
        expect(group.include, <HostId>[HostId('local_b'), HostId('local_a')]);
      }
      final agg = controller.state.editorContent;
      expect(agg.indexOf('beta.local'), lessThan(agg.indexOf('alpha.local')));
    },
  );

  testWidgets('adds a folder host with single choice mode', (
    WidgetTester tester,
  ) async {
    _configureDesktopViewport(tester);
    final harness = await _createHarness(tester);
    final controller = SwitchHostsController(services: harness.services);
    addTearDown(controller.dispose);

    bool? dialogResult;
    await tester.pumpWidget(
      _DialogTestHost(
        controller: controller,
        onResult: (bool? value) => dialogResult = value,
      ),
    );
    await tester.runAsync(controller.initialize);
    await tester.pump();

    await _openDialog(tester);
    await tester.tap(find.byKey(const Key('host_type_folder')));
    await tester.pump();

    await tester.enterText(
      find.byKey(const Key('edit_host_title_field')),
      'Environments',
    );
    await tester.tap(find.byKey(const Key('folder_mode_single')));
    await tester.pump();

    await tester.tap(find.byKey(const Key('edit_host_save_button')));
    await _pumpUntil(
      tester,
      () =>
          controller.state.hostsList.length == 1 &&
          find.byKey(const Key('edit_hosts_info_dialog')).evaluate().isEmpty,
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(dialogResult, isTrue);
    final created = controller.state.hostsList.single;
    expect(created, isA<FolderHostItem>());
    if (created is FolderHostItem) {
      expect(created.title, 'Environments');
      expect(created.folderMode, FolderMode.single);
      expect(created.folderOpen, isTrue);
    }
  });

  testWidgets(
    'edits existing local, group, and folder items while preserving state',
    (WidgetTester tester) async {
      _configureDesktopViewport(tester);
      final harness = await _createHarness(tester);
      final localItem = LocalHostItem(
        id: HostId('loc_1'),
        title: 'Old Local',
        on: true,
      );
      final extraLocal = LocalHostItem(
        id: HostId('loc_2'),
        title: 'Second',
        on: false,
      );
      final groupItem = GroupHostItem(
        id: HostId('grp_1'),
        title: 'Old Group',
        on: true,
        include: <HostId>[HostId('loc_1'), HostId('loc_2')],
      );
      final child = LocalHostItem(
        id: HostId('child_1'),
        title: 'Child',
        on: false,
      );
      final folderItem = FolderHostItem(
        id: HostId('fld_1'),
        title: 'Old Folder',
        on: false,
        folderMode: FolderMode.inherit,
        folderOpen: false,
        children: <HostItem>[child],
      );
      await tester.runAsync(() async {
        await harness.services.hostsDataService.setList(<HostItem>[
          localItem,
          extraLocal,
          groupItem,
          folderItem,
        ]);
      });

      final controller = SwitchHostsController(services: harness.services);
      addTearDown(controller.dispose);
      bool? result;

      // Edit Local item.
      await tester.pumpWidget(
        _DialogTestHost(
          controller: controller,
          editingItem: localItem,
          onResult: (bool? value) => result = value,
        ),
      );
      await tester.runAsync(controller.initialize);
      await tester.pump();

      await _openDialog(tester);
      await tester.enterText(
        find.byKey(const Key('edit_host_title_field')),
        'Renamed Local',
      );
      await tester.tap(find.byKey(const Key('edit_host_save_button')));
      await _pumpUntil(
        tester,
        () =>
            controller.state.hostsList.first.title == 'Renamed Local' &&
            find.byKey(const Key('edit_hosts_info_dialog')).evaluate().isEmpty,
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(result, isTrue);
      expect(controller.state.hostsList.first.on, isTrue);

      // Edit Group item: remove loc_2 and rename.
      await tester.pumpWidget(
        _DialogTestHost(
          controller: controller,
          editingItem: groupItem,
          onResult: (bool? value) => result = value,
        ),
      );
      await tester.pump();
      await _openDialog(tester);
      await tester.enterText(
        find.byKey(const Key('edit_host_title_field')),
        'Updated Group',
      );
      await tester.tap(find.byKey(const Key('transfer_remove_loc_2')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('edit_host_save_button')));
      await _pumpUntil(
        tester,
        () =>
            controller.state.hostsList[2].title == 'Updated Group' &&
            find.byKey(const Key('edit_hosts_info_dialog')).evaluate().isEmpty,
      );
      await tester.pump(const Duration(milliseconds: 300));
      final updatedGroup = controller.state.hostsList[2];
      expect(updatedGroup, isA<GroupHostItem>());
      if (updatedGroup is GroupHostItem) {
        expect(updatedGroup.on, isTrue);
        expect(updatedGroup.include, <HostId>[HostId('loc_1')]);
      }

      // Edit Folder item: change mode to multiple and rename; preserve children.
      await tester.pumpWidget(
        _DialogTestHost(
          controller: controller,
          editingItem: folderItem,
          onResult: (bool? value) => result = value,
        ),
      );
      await tester.pump();
      await _openDialog(tester);
      await tester.enterText(
        find.byKey(const Key('edit_host_title_field')),
        'Updated Folder',
      );
      await tester.tap(find.byKey(const Key('folder_mode_multiple')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('edit_host_save_button')));
      await _pumpUntil(
        tester,
        () =>
            controller.state.hostsList[3].title == 'Updated Folder' &&
            find.byKey(const Key('edit_hosts_info_dialog')).evaluate().isEmpty,
      );
      await tester.pump(const Duration(milliseconds: 300));
      final updatedFolder = controller.state.hostsList[3];
      expect(updatedFolder, isA<FolderHostItem>());
      if (updatedFolder is FolderHostItem) {
        expect(updatedFolder.folderMode, FolderMode.multiple);
        expect(updatedFolder.folderOpen, isFalse);
        expect(updatedFolder.children.single.id, HostId('child_1'));
      }
    },
  );

  testWidgets('refreshes remote host in edit mode and keeps timestamp', (
    WidgetTester tester,
  ) async {
    _configureDesktopViewport(tester);
    final fetcher = _FakeRemoteFetcher('10.20.30.40 remote.local\n');
    final harness = await _createHarness(tester, remoteFetcher: fetcher);
    final remoteItem = RemoteHostItem(
      id: HostId('rem_1'),
      title: 'Remote Feed',
      on: false,
      url: 'https://example.com/feed.hosts',
      refreshInterval: 3600,
      lastRefresh: '2026-01-01 00:00:00',
    );
    await tester.runAsync(() async {
      await harness.services.hostsDataService.setList(<HostItem>[remoteItem]);
    });

    final controller = SwitchHostsController(services: harness.services);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _DialogTestHost(
        controller: controller,
        editingItem: remoteItem,
        onResult: (bool? _) {},
      ),
    );
    await tester.runAsync(controller.initialize);
    await tester.pump();

    await _openDialog(tester);
    expect(find.textContaining('2026-01-01 00:00:00'), findsOneWidget);

    await tester.tap(find.byKey(const Key('edit_host_refresh_now_button')));
    await _pumpUntil(tester, () => fetcher.callCount == 1);
    await _pumpUntil(
      tester,
      () => find.textContaining('2026-12-27 10:30:00').evaluate().isNotEmpty,
    );

    expect(find.textContaining('2026-12-27 10:30:00'), findsOneWidget);

    await tester.tap(find.byKey(const Key('edit_host_save_button')));
    await _pumpUntil(
      tester,
      () => find.byKey(const Key('edit_hosts_info_dialog')).evaluate().isEmpty,
    );
    await tester.pump(const Duration(milliseconds: 300));
    final saved = controller.state.hostsList.single;
    expect(saved, isA<RemoteHostItem>());
    if (saved is RemoteHostItem) {
      expect(saved.lastRefresh, '2026-12-27 10:30:00');
    }
  });

  testWidgets('deletes existing item to trashcan from edit dialog', (
    WidgetTester tester,
  ) async {
    _configureDesktopViewport(tester);
    final harness = await _createHarness(tester);
    final item = LocalHostItem(
      id: HostId('delete_me'),
      title: 'Disposable',
      on: false,
    );
    await tester.runAsync(() async {
      await harness.services.hostsDataService.setList(<HostItem>[item]);
    });

    final controller = SwitchHostsController(services: harness.services);
    addTearDown(controller.dispose);
    bool? dialogResult;
    await tester.pumpWidget(
      _DialogTestHost(
        controller: controller,
        editingItem: item,
        onResult: (bool? value) => dialogResult = value,
      ),
    );
    await tester.runAsync(controller.initialize);
    await tester.pump();

    await _openDialog(tester);
    expect(find.byKey(const Key('edit_host_delete_button')), findsOneWidget);
    await tester.tap(find.byKey(const Key('edit_host_delete_button')));
    await _pumpUntil(
      tester,
      () =>
          controller.state.hostsList.isEmpty &&
          controller.state.trashcan.length == 1 &&
          find.byKey(const Key('edit_hosts_info_dialog')).evaluate().isEmpty,
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(dialogResult, isTrue);
    expect(controller.state.trashcan.single.item.id, HostId('delete_me'));
  });

  testWidgets('cancel closes dialog with false and leaves list unchanged', (
    WidgetTester tester,
  ) async {
    _configureDesktopViewport(tester);
    final harness = await _createHarness(tester);
    final controller = SwitchHostsController(services: harness.services);
    addTearDown(controller.dispose);
    bool? dialogResult;
    await tester.pumpWidget(
      _DialogTestHost(
        controller: controller,
        onResult: (bool? value) => dialogResult = value,
      ),
    );
    await tester.runAsync(controller.initialize);
    await tester.pump();

    await _openDialog(tester);
    await tester.enterText(
      find.byKey(const Key('edit_host_title_field')),
      'Discarded',
    );
    await tester.tap(find.byKey(const Key('edit_host_cancel_button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(dialogResult, isFalse);
    expect(controller.state.hostsList, isEmpty);
  });
}
