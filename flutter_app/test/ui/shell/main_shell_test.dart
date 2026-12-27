import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:switchhosts_flutter/src/data/storage/storage.dart';
import 'package:switchhosts_flutter/src/domain/models/app_configs.dart';
import 'package:switchhosts_flutter/src/domain/models/host_item.dart';
import 'package:switchhosts_flutter/src/domain/models/result.dart';
import 'package:switchhosts_flutter/src/ui/left_panel/left_panel.dart';
import 'package:switchhosts_flutter/src/ui/shell/shell.dart';
import 'package:switchhosts_flutter/src/ui/state/app_services.dart';
import 'package:switchhosts_flutter/src/ui/state/switch_hosts_controller.dart';
import 'package:switchhosts_flutter/src/ui/state/switch_hosts_scope.dart';
import 'package:switchhosts_flutter/src/ui/theme/switch_hosts_theme.dart';

Future<({Directory tempDir, File hostsFile, SwitchHostsServices services})>
_createHarness(WidgetTester tester) async {
  final created = await tester.runAsync(() async {
    final tempDir = await Directory.systemTemp.createTemp('swh_shell_test_');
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

Widget _buildTestApp({
  required SwitchHostsController controller,
  required Widget editorPane,
}) {
  return SwitchHostsScope(
    controller: controller,
    child: MaterialApp(
      theme: buildSwitchHostsTheme(Brightness.light),
      darkTheme: buildSwitchHostsTheme(Brightness.dark),
      home: MainShell(editorPane: editorPane),
    ),
  );
}

void main() {
  test('formatByteSize formats B, KB, and MB cleanly', () {
    expect(formatByteSize(0), '0 B');
    expect(formatByteSize(512), '512 B');
    expect(formatByteSize(1536), '1.5 KB');
    expect(formatByteSize(128 * 1024), '128 KB');
    expect(formatByteSize(2 * 1024 * 1024), '2.0 MB');
  });

  testWidgets('MainShell toggles left panel, persists config, and cycles theme', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final harness = await _createHarness(tester);
    final controller = SwitchHostsController(services: harness.services);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _buildTestApp(
        controller: controller,
        editorPane: const ColoredBox(
          key: Key('test_editor_pane'),
          color: Colors.transparent,
        ),
      ),
    );

    await tester.runAsync(controller.initialize);
    await tester.pump();

    expect(find.byType(TopBar), findsOneWidget);
    expect(find.byType(LeftPanel), findsOneWidget);
    expect(find.byKey(const Key('test_editor_pane')), findsOneWidget);
    expect(find.byKey(const Key('status_bar')), findsOneWidget);

    await tester.tap(find.byKey(const Key('toggle_left_panel_button')));
    await _pumpUntil(tester, () => !controller.state.leftPanelVisible);
    expect(find.byType(LeftPanel), findsNothing);

    AppConfigs? persisted;
    for (var i = 0; i < 60; i++) {
      await tester.runAsync(() async {
        final res = await harness.services.configService.getAll();
        if (res is Ok<AppConfigs, StorageError>) {
          persisted = res.value;
        }
      });
      if (persisted?.leftPanelShow == false) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    expect(persisted?.leftPanelShow, isFalse);

    await tester.tap(find.byKey(const Key('toggle_left_panel_button')));
    await _pumpUntil(tester, () => controller.state.leftPanelVisible);
    expect(find.byType(LeftPanel), findsOneWidget);

    expect(controller.state.configs.theme, AppThemeMode.light);
    await tester.tap(find.byKey(const Key('theme_cycle_button')));
    await _pumpUntil(
      tester,
      () => controller.state.configs.theme == AppThemeMode.dark,
    );
    expect(controller.state.configs.theme, AppThemeMode.dark);

    await tester.tap(find.byKey(const Key('theme_cycle_button')));
    await _pumpUntil(
      tester,
      () => controller.state.configs.theme == AppThemeMode.system,
    );
    expect(controller.state.configs.theme, AppThemeMode.system);

    await tester.tap(find.byKey(const Key('theme_cycle_button')));
    await _pumpUntil(
      tester,
      () => controller.state.configs.theme == AppThemeMode.light,
    );
    expect(controller.state.configs.theme, AppThemeMode.light);
  });

  testWidgets('quick-add local host creates and selects the new item', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final harness = await _createHarness(tester);
    final controller = SwitchHostsController(services: harness.services);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _buildTestApp(
        controller: controller,
        editorPane: const SizedBox.shrink(key: Key('test_editor_pane')),
      ),
    );

    await tester.runAsync(controller.initialize);
    await tester.pump();

    await tester.tap(find.byKey(const Key('add_host_button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.byKey(const Key('quick_add_title_field')), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('quick_add_title_field')),
      'Dev Environment',
    );
    await tester.tap(find.byKey(const Key('quick_add_confirm_button')));

    await _pumpUntil(tester, () {
      final state = controller.state;
      return state.hostsList.length == 1 && state.selectedHostItem != null;
    });
    await tester.pump(const Duration(milliseconds: 50));

    final added = controller.state.hostsList.first;
    expect(added, isA<LocalHostItem>());
    expect(added.title, 'Dev Environment');
    expect(find.byKey(Key('host_tile_${added.id.value}')), findsOneWidget);
    expect(controller.state.selectedHostItem?.id, added.id);
  });
}
