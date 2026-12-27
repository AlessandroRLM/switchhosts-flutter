import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:switchhosts_flutter/src/data/storage/storage.dart';
import 'package:switchhosts_flutter/src/domain/models/host_item.dart';
import 'package:switchhosts_flutter/src/ui/left_panel/left_panel.dart';
import 'package:switchhosts_flutter/src/ui/shell/shell.dart';
import 'package:switchhosts_flutter/src/ui/state/app_services.dart';
import 'package:switchhosts_flutter/src/ui/state/switch_hosts_controller.dart';
import 'package:switchhosts_flutter/src/ui/state/switch_hosts_scope.dart';
import 'package:switchhosts_flutter/src/ui/theme/switch_hosts_theme.dart';

Future<({Directory tempDir, File hostsFile, SwitchHostsServices services})>
_createHarness(WidgetTester tester) async {
  final created = await tester.runAsync(() async {
    final tempDir = await Directory.systemTemp.createTemp(
      'swh_left_panel_test_',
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
  );
  return (tempDir: tempDir, hostsFile: hostsFile, services: services);
}

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() predicate,
) async {
  for (var i = 0; i < 60; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
    if (predicate()) return;
  }
}

Widget _buildTestApp(SwitchHostsController controller) {
  return SwitchHostsScope(
    controller: controller,
    child: MaterialApp(
      theme: buildSwitchHostsTheme(Brightness.light),
      home: const MainShell(
        editorPane: SizedBox.shrink(key: Key('test_editor_pane')),
      ),
    ),
  );
}

void main() {
  test('swapSiblingInTree swaps top-level and nested folder siblings', () {
    final a = LocalHostItem(id: HostId('a'), title: 'A');
    final b = LocalHostItem(id: HostId('b'), title: 'B');
    final folder = FolderHostItem(
      id: HostId('f1'),
      title: 'Folder',
      children: [
        LocalHostItem(id: HostId('c1'), title: 'C1'),
        LocalHostItem(id: HostId('c2'), title: 'C2'),
      ],
    );
    final tree = <HostItem>[a, b, folder];

    final topSwapped = swapSiblingInTree(tree, HostId('a'), 1);
    expect(topSwapped.map((HostItem i) => i.id.value).toList(), [
      'b',
      'a',
      'f1',
    ]);

    final childSwapped = swapSiblingInTree(tree, HostId('c2'), -1);
    final updatedFolder = childSwapped[2];
    expect(updatedFolder, isA<FolderHostItem>());
    if (updatedFolder is FolderHostItem) {
      expect(updatedFolder.children.map((HostItem i) => i.id.value).toList(), [
        'c2',
        'c1',
      ]);
    }
  });

  testWidgets('toggling a local host writes aggregated hosts content to disk', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final harness = await _createHarness(tester);
    final item = LocalHostItem(id: HostId('dev_1'), title: 'Dev', on: false);
    await tester.runAsync(() async {
      await harness.services.hostsDataService.setList([item]);
      await harness.services.hostsDataService.setContent(
        item.id,
        '10.0.0.42 dev.local\n',
      );
    });

    final controller = SwitchHostsController(services: harness.services);
    addTearDown(controller.dispose);
    await tester.pumpWidget(_buildTestApp(controller));
    await tester.runAsync(controller.initialize);
    await tester.pump();

    expect(find.byKey(const Key('host_tile_dev_1')), findsOneWidget);
    await tester.tap(find.byKey(const Key('host_switch_dev_1')));
    await _pumpUntil(tester, () => controller.state.hostsList.first.on == true);
    await _pumpUntil(tester, () => !controller.state.applying);

    String written = '';
    await tester.runAsync(() async {
      written = await harness.hostsFile.readAsString();
    });
    expect(written, contains('10.0.0.42 dev.local'));
  });

  testWidgets(
    'folder expand/collapse hides children and single mode switches siblings',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final harness = await _createHarness(tester);
      final childA = LocalHostItem(id: HostId('c_a'), title: 'Env A', on: true);
      final childB = LocalHostItem(
        id: HostId('c_b'),
        title: 'Env B',
        on: false,
      );
      final folder = FolderHostItem(
        id: HostId('f_single'),
        title: 'Envs',
        folderMode: FolderMode.single,
        folderOpen: true,
        children: [childA, childB],
      );
      await tester.runAsync(() async {
        await harness.services.hostsDataService.setList([folder]);
        await harness.services.hostsDataService.setContent(
          childA.id,
          '10.0.0.1 app.local\n',
        );
        await harness.services.hostsDataService.setContent(
          childB.id,
          '10.0.0.2 app.local\n',
        );
      });

      final controller = SwitchHostsController(services: harness.services);
      addTearDown(controller.dispose);
      await tester.pumpWidget(_buildTestApp(controller));
      await tester.runAsync(controller.initialize);
      await tester.pump();

      expect(find.byKey(const Key('host_tile_c_a')), findsOneWidget);
      expect(find.byKey(const Key('host_tile_c_b')), findsOneWidget);

      await tester.tap(find.byKey(const Key('host_switch_c_b')));
      await _pumpUntil(tester, () {
        final f = controller.state.hostsList.first;
        if (f is! FolderHostItem) return false;
        return f.children[0].on == false && f.children[1].on == true;
      });

      await tester.tap(find.byKey(const Key('folder_expand_f_single')));
      await _pumpUntil(tester, () {
        final f = controller.state.hostsList.first;
        return f is FolderHostItem && f.folderOpen == false;
      });
      await tester.pump();
      expect(find.byKey(const Key('host_tile_c_a')), findsNothing);
      expect(find.byKey(const Key('host_tile_c_b')), findsNothing);

      await tester.tap(find.byKey(const Key('folder_expand_f_single')));
      await _pumpUntil(tester, () {
        final f = controller.state.hostsList.first;
        return f is FolderHostItem && f.folderOpen == true;
      });
      await tester.pump();
      expect(find.byKey(const Key('host_tile_c_a')), findsOneWidget);
      expect(find.byKey(const Key('host_tile_c_b')), findsOneWidget);
    },
  );

  testWidgets(
    'trashcan drawer supports move, restore, and clear workflows',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final harness = await _createHarness(tester);
      final item = LocalHostItem(
        id: HostId('trash_me'),
        title: 'Temp Host',
        on: false,
      );
      await tester.runAsync(() async {
        await harness.services.hostsDataService.setList([item]);
        await harness.services.hostsDataService.setContent(
          item.id,
          '10.0.0.9 temp.local\n',
        );
      });

      final controller = SwitchHostsController(services: harness.services);
      addTearDown(controller.dispose);
      await tester.pumpWidget(_buildTestApp(controller));
      await tester.runAsync(controller.initialize);
      await tester.pump();

      await tester.tap(find.byKey(const Key('host_delete_trash_me')));
      await _pumpUntil(
        tester,
        () =>
            controller.state.hostsList.isEmpty &&
            controller.state.trashcan.length == 1,
      );
      expect(find.byKey(const Key('host_tile_trash_me')), findsNothing);

      await tester.tap(find.byKey(const Key('trashcan_button')));
      await tester.pump();
      expect(find.byKey(const Key('trashcan_drawer')), findsOneWidget);
      expect(
        find.byKey(const Key('trashcan_restore_trash_me')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('trashcan_restore_trash_me')));
      await _pumpUntil(
        tester,
        () =>
            controller.state.trashcan.isEmpty &&
            controller.state.hostsList.length == 1,
      );
      expect(find.byKey(const Key('host_tile_trash_me')), findsOneWidget);

      await tester.tap(find.byKey(const Key('host_delete_trash_me')));
      await _pumpUntil(tester, () => controller.state.trashcan.length == 1);
      await tester.pump();

      await tester.tap(find.byKey(const Key('trashcan_clear_button')));
      await _pumpUntil(tester, () => controller.state.trashcan.isEmpty);
      expect(controller.state.trashcan, isEmpty);
    },
  );
}
