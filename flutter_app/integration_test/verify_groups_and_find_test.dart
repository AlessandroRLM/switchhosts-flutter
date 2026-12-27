import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:re_editor/re_editor.dart';
import 'package:switchhosts_flutter/main.dart';
import 'package:switchhosts_flutter/src/data/storage/storage.dart';
import 'package:switchhosts_flutter/src/domain/models/models.dart';
import 'package:switchhosts_flutter/src/ui/shell/shell.dart';
import 'package:switchhosts_flutter/src/ui/state/app_services.dart';

const String _screenshotPath = String.fromEnvironment('VERIFY_SCREENSHOT_PATH');

Future<void> _captureBoundaryPng(GlobalKey boundaryKey, String outPath) async {
  final RenderObject? renderObject =
      boundaryKey.currentContext?.findRenderObject();
  if (renderObject is! RenderRepaintBoundary) {
    fail('Expected RenderRepaintBoundary for screenshot capture');
  }
  final ui.Image image = await renderObject.toImage(pixelRatio: 1.0);
  final ByteData? byteData = await image.toByteData(
    format: ui.ImageByteFormat.png,
  );
  image.dispose();
  if (byteData == null) {
    fail('Failed to encode screenshot PNG bytes');
  }
  final File outFile = File(outPath);
  await outFile.parent.create(recursive: true);
  await outFile.writeAsBytes(byteData.buffer.asUint8List(), flush: true);
}

Future<void> _addLocalWithContent(
  WidgetTester tester, {
  required String title,
  required String content,
}) async {
  await tester.tap(find.byKey(const Key('add_host_button')));
  await tester.pump(const Duration(milliseconds: 200));
  await tester.enterText(find.byKey(const Key('edit_host_title_field')), title);
  await tester.tap(find.byKey(const Key('edit_host_save_button')));
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 300));

  final editor = tester.widget<CodeEditor>(
    find.byKey(const Key('hosts_code_editor')),
  );
  final controller = editor.controller;
  expect(controller, isNotNull);
  if (controller != null) {
    controller.text = content;
  }
  await tester.pump(const Duration(milliseconds: 100));
  await tester.tap(find.byKey(const Key('editor_save_button')));
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('verify group creation, transfer selector, and global find/replace', (
    WidgetTester tester,
  ) async {
    final tempDir = Directory.systemTemp.createTempSync('swh_int_groups_');
    addTearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });
    final envDataDir = Platform.environment['SWITCHHOSTS_DATA_DIR'];
    final envHostsPath = Platform.environment['SWITCHHOSTS_SYSTEM_HOSTS_PATH'];
    final dataDir = Directory(
      (envDataDir != null && envDataDir.isNotEmpty)
          ? envDataDir
          : '${tempDir.path}/data',
    );
    final hostsPath = (envHostsPath != null && envHostsPath.isNotEmpty)
        ? envHostsPath
        : '${tempDir.path}/system_hosts';
    final hostsFile = File(hostsPath);
    hostsFile.parent.createSync(recursive: true);
    hostsFile.writeAsStringSync('127.0.0.1 localhost\n');

    final services = SwitchHostsServices.forPaths(
      StoragePaths.under(dataDir),
      systemHostsPathOverride: hostsPath,
    );
    final GlobalKey boundaryKey = GlobalKey();

    await tester.pumpWidget(
      RepaintBoundary(
        key: boundaryKey,
        child: SwitchHostsApp(
          servicesOverride: services,
          windowServiceOverride: const NoopAppWindowService(),
          trayServiceOverride: const NoopAppTrayService(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 250));

    // Create two local hosts.
    await _addLocalWithContent(
      tester,
      title: 'API Local',
      content: '127.0.0.1 api.old.local\n',
    );
    await _addLocalWithContent(
      tester,
      title: 'Web Local',
      content: '127.0.0.2 web.old.local\n',
    );

    final listAfterLocals = await services.hostsDataService.getList();
    final List<HostItem> localItems = switch (listAfterLocals) {
      Ok<List<HostItem>, StorageError>(:final value) => value,
      Err<List<HostItem>, StorageError>() => const <HostItem>[],
    };
    expect(localItems, hasLength(2));

    // Create a Group combining both locals via HostsTransferSelector.
    await tester.tap(find.byKey(const Key('add_host_button')));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const Key('host_type_group')));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(
      find.byKey(const Key('edit_host_title_field')),
      'Team Bundle',
    );
    await tester.pump(const Duration(milliseconds: 250));
    final addFirst = find.byKey(Key('transfer_add_${localItems[0].id.value}'));
    await Scrollable.ensureVisible(
      tester.element(addFirst),
      alignment: 0.5,
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(addFirst);
    await tester.pump(const Duration(milliseconds: 150));
    final addSecond = find.byKey(Key('transfer_add_${localItems[1].id.value}'));
    await Scrollable.ensureVisible(
      tester.element(addSecond),
      alignment: 0.5,
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(addSecond);
    await tester.pump(const Duration(milliseconds: 150));
    await tester.tap(find.byKey(const Key('edit_host_save_button')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    // Toggle the Group ON and confirm both included hosts hit disk.
    await tester.tap(find.byKey(const Key('topbar_host_switch')));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 350));

    final beforeReplace = hostsFile.readAsStringSync();
    expect(beforeReplace, contains('127.0.0.1 api.old.local'));
    expect(beforeReplace, contains('127.0.0.2 web.old.local'));

    // Open Global Find & Replace, search old.local, replace all with prod.local.
    await tester.tap(find.byKey(const Key('topbar_find_button')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(const Key('find_replace_dialog')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('find_keyword_field')),
      'old.local',
    );
    await tester.enterText(
      find.byKey(const Key('find_replace_field')),
      'prod.local',
    );
    await tester.tap(find.byKey(const Key('find_submit_button')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('2 matches in 2 hosts'), findsOneWidget);

    await tester.tap(find.byKey(const Key('find_replace_all_button')));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));

    final afterReplace = hostsFile.readAsStringSync();
    expect(afterReplace, contains('127.0.0.1 api.prod.local'));
    expect(afterReplace, contains('127.0.0.2 web.prod.local'));

    await tester.tap(find.byKey(const Key('find_close_button')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    // Confirm the already-selected Team Bundle viewer refreshed automatically.
    final groupViewer = tester.widget<CodeEditor>(
      find.byKey(const Key('hosts_code_editor')),
    );
    expect(groupViewer.controller?.text, contains('127.0.0.1 api.prod.local'));
    expect(groupViewer.controller?.text, contains('127.0.0.2 web.prod.local'));

    if (_screenshotPath.isNotEmpty) {
      await _captureBoundaryPng(boundaryKey, _screenshotPath);
      final File file = File(_screenshotPath);
      expect(file.existsSync(), isTrue);
      expect(file.lengthSync(), greaterThan(100));
    }
  });
}
