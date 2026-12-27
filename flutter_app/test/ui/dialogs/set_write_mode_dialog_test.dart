import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:switchhosts_flutter/src/data/storage/storage.dart';
import 'package:switchhosts_flutter/src/domain/models/app_configs.dart';
import 'package:switchhosts_flutter/src/domain/models/host_item.dart';
import 'package:switchhosts_flutter/src/domain/models/result.dart';
import 'package:switchhosts_flutter/src/ui/dialogs/dialogs.dart';
import 'package:switchhosts_flutter/src/ui/state/app_services.dart';
import 'package:switchhosts_flutter/src/ui/state/switch_hosts_controller.dart';
import 'package:switchhosts_flutter/src/ui/state/switch_hosts_scope.dart';
import 'package:switchhosts_flutter/src/ui/theme/switch_hosts_theme.dart';

Future<({Directory tempDir, File hostsFile, SwitchHostsServices services})>
_createHarness(WidgetTester tester) async {
  final created = await tester.runAsync(() async {
    final tempDir = await Directory.systemTemp.createTemp(
      'swh_write_mode_test_',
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
  for (var i = 0; i < 200; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 2)),
    );
    await tester.pump(const Duration(milliseconds: 20));
    if (predicate()) return;
  }
}

final class _WriteModeTestHost extends StatelessWidget {
  const _WriteModeTestHost({
    required this.controller,
    required this.onResult,
    this.pendingToggleId,
    this.pendingToggleOn,
  });

  final SwitchHostsController controller;
  final ValueChanged<WriteMode?> onResult;
  final HostId? pendingToggleId;
  final bool? pendingToggleOn;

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
                  key: const Key('open_write_mode_button'),
                  onPressed: () {
                    unawaited(
                      showSetWriteModeDialog(
                        innerContext,
                        pendingToggleId: pendingToggleId,
                        pendingToggleOn: pendingToggleOn,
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
  await tester.tap(find.byKey(const Key('open_write_mode_button')));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('selecting overwrite persists WriteMode.overwrite to config', (
    WidgetTester tester,
  ) async {
    _configureDesktopViewport(tester);
    final harness = await _createHarness(tester);
    final controller = SwitchHostsController(services: harness.services);
    addTearDown(controller.dispose);

    WriteMode? dialogResult;
    await tester.pumpWidget(
      _WriteModeTestHost(
        controller: controller,
        onResult: (WriteMode? value) => dialogResult = value,
      ),
    );
    await tester.runAsync(controller.initialize);
    await tester.pump();

    await _openDialog(tester);
    expect(find.byKey(const Key('set_write_mode_dialog')), findsOneWidget);
    expect(
      find.text(
        'Append the new records to the end of the system hosts file.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('write_mode_overwrite_option')));
    await tester.pump();
    expect(
      find.text('Overwrite the system hosts file with the new records.'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('write_mode_ok_button')));
    await _pumpUntil(
      tester,
      () =>
          controller.state.configs.writeMode == WriteMode.overwrite &&
          find.byKey(const Key('set_write_mode_dialog')).evaluate().isEmpty,
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(dialogResult, WriteMode.overwrite);
    final persisted = await tester.runAsync(
      () => harness.services.configService.getAll(),
    );
    expect(persisted, isA<Ok<AppConfigs, StorageError>>());
    if (persisted is Ok<AppConfigs, StorageError>) {
      expect(persisted.value.writeMode, WriteMode.overwrite);
    }
  });

  testWidgets(
    'pending toggle applies selected write mode and writes hosts file',
    (WidgetTester tester) async {
      _configureDesktopViewport(tester);
      final harness = await _createHarness(tester);
      final item = LocalHostItem(
        id: HostId('pending_1'),
        title: 'Pending Host',
        on: false,
      );
      await tester.runAsync(() async {
        await harness.services.configService.update(
          (AppConfigs c) => c.copyWith(clearWriteMode: true),
        );
        await harness.services.hostsDataService.setList(<HostItem>[item]);
        await harness.services.hostsDataService.setContent(
          item.id,
          '10.9.9.9 pending.local\n',
        );
      });

      final controller = SwitchHostsController(services: harness.services);
      addTearDown(controller.dispose);
      WriteMode? dialogResult;
      await tester.pumpWidget(
        _WriteModeTestHost(
          controller: controller,
          pendingToggleId: item.id,
          pendingToggleOn: true,
          onResult: (WriteMode? value) => dialogResult = value,
        ),
      );
      await tester.runAsync(controller.initialize);
      await tester.pump();

      await _openDialog(tester);
      await tester.tap(find.byKey(const Key('write_mode_overwrite_option')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('write_mode_ok_button')));

      await _pumpUntil(
        tester,
        () =>
            controller.state.configs.writeMode == WriteMode.overwrite &&
            controller.state.hostsList.single.on == true &&
            !controller.state.applying &&
            find.byKey(const Key('set_write_mode_dialog')).evaluate().isEmpty,
      );
      await tester.pump(const Duration(milliseconds: 300));

      expect(dialogResult, WriteMode.overwrite);
      String written = '';
      await tester.runAsync(() async {
        written = await harness.hostsFile.readAsString();
      });
      expect(written, contains('10.9.9.9 pending.local'));
      expect(written, isNot(contains('127.0.0.1 localhost')));
    },
  );

  testWidgets('cancel closes dialog without updating write mode', (
    WidgetTester tester,
  ) async {
    _configureDesktopViewport(tester);
    final harness = await _createHarness(tester);
    final controller = SwitchHostsController(services: harness.services);
    addTearDown(controller.dispose);

    WriteMode? dialogResult = WriteMode.overwrite;
    await tester.pumpWidget(
      _WriteModeTestHost(
        controller: controller,
        onResult: (WriteMode? value) => dialogResult = value,
      ),
    );
    await tester.runAsync(controller.initialize);
    await tester.pump();

    await _openDialog(tester);
    await tester.tap(find.byKey(const Key('write_mode_overwrite_option')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('write_mode_cancel_button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(dialogResult, isNull);
    expect(controller.state.configs.writeMode, WriteMode.append);
  });
}
