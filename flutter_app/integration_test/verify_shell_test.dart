import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:switchhosts_flutter/main.dart';
import 'package:switchhosts_flutter/src/data/storage/storage.dart';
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

  testWidgets('verify live SwitchHosts Linux shell and capture screenshot', (
    WidgetTester tester,
  ) async {
    final tempDir = Directory.systemTemp.createTempSync('swh_int_shell_');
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
    if (!hostsFile.existsSync()) {
      hostsFile.parent.createSync(recursive: true);
      hostsFile.writeAsStringSync('127.0.0.1 localhost\n');
    }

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

    expect(find.byKey(const Key('left_panel')), findsOneWidget);
    expect(find.byKey(const Key('system_hosts_tile')), findsOneWidget);
    expect(find.byKey(const Key('hosts_main_pane')), findsOneWidget);
    expect(find.byKey(const Key('hosts_viewer_pane')), findsOneWidget);
    expect(find.byKey(const Key('status_bar')), findsOneWidget);

    await tester.tap(find.byKey(const Key('toggle_left_panel_button')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('left_panel')), findsNothing);

    await tester.tap(find.byKey(const Key('toggle_left_panel_button')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('left_panel')), findsOneWidget);

    if (_screenshotPath.isNotEmpty) {
      await _captureBoundaryPng(boundaryKey, _screenshotPath);
      final File file = File(_screenshotPath);
      expect(file.existsSync(), isTrue);
      expect(file.lengthSync(), greaterThan(100));
    }
  });
}
