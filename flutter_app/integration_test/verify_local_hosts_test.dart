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

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('verify local hosts create, edit, toggle, and disk apply', (
    WidgetTester tester,
  ) async {
    final tempDir = Directory.systemTemp.createTempSync('swh_int_local_');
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
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));

    // Create a local host via the real TopBar "+" button and EditHostsInfoDialog.
    await tester.tap(find.byKey(const Key('add_host_button')));
    await tester.pump(const Duration(milliseconds: 150));
    await tester.enterText(
      find.byKey(const Key('edit_host_title_field')),
      'Dev Local',
    );
    await tester.tap(find.byKey(const Key('edit_host_save_button')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const Key('hosts_editor_pane')), findsOneWidget);
    expect(find.text('Dev Local'), findsWidgets);

    // Edit content in the live CodeEditor and save.
    final codeEditor = tester.widget<CodeEditor>(
      find.byKey(const Key('hosts_code_editor')),
    );
    final editorController = codeEditor.controller;
    expect(editorController, isNotNull);
    if (editorController != null) {
      editorController.text = '# Dev rules\n127.0.0.1 dev.switchhosts.local';
    }
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byKey(const Key('editor_save_button')));
    await tester.pump(const Duration(milliseconds: 250));

    // Toggle the created host ON via TopBar switch and verify isolated hosts file on disk.
    await tester.tap(find.byKey(const Key('topbar_host_switch')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    final writtenHosts = hostsFile.readAsStringSync();
    expect(writtenHosts, contains('127.0.0.1 dev.switchhosts.local'));

    // Verify manifest persisted to isolated data directory.
    final listRes = await services.hostsDataService.getList();
    expect(listRes, isA<Ok<List<HostItem>, StorageError>>());
    if (listRes case Ok<List<HostItem>, StorageError>(:final value)) {
      expect(value, hasLength(1));
      expect(value.first.title, 'Dev Local');
      expect(value.first.on, isTrue);
    }

    if (_screenshotPath.isNotEmpty) {
      await _captureBoundaryPng(boundaryKey, _screenshotPath);
      final File file = File(_screenshotPath);
      expect(file.existsSync(), isTrue);
      expect(file.lengthSync(), greaterThan(100));
    }
  });
}
