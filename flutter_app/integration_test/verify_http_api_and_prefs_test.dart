import 'dart:convert';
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

Future<({int statusCode, String body})> _httpGet(String url) async {
  final client = HttpClient();
  try {
    final request = await client.getUrl(Uri.parse(url));
    final response = await request.close();
    final body = await response.transform(utf8.decoder).join();
    return (statusCode: response.statusCode, body: body);
  } finally {
    client.close(force: true);
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('verify Preferences HTTP API toggle, live HTTP toggle, and History drawer', (
    WidgetTester tester,
  ) async {
    final tempDir = Directory.systemTemp.createTempSync('swh_int_http_');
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
      httpApiPort: kHttpApiPort,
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

    // Create a local host to toggle via the live HTTP API.
    await tester.tap(find.byKey(const Key('add_host_button')));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.enterText(
      find.byKey(const Key('edit_host_title_field')),
      'API Controlled',
    );
    await tester.tap(find.byKey(const Key('edit_host_save_button')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    final editor = tester.widget<CodeEditor>(
      find.byKey(const Key('hosts_code_editor')),
    );
    editor.controller?.text = '10.42.0.1 api-toggled.local\n';
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byKey(const Key('editor_save_button')));
    await tester.pump(const Duration(milliseconds: 300));

    // Open Preferences and turn HTTP API ON (port 50761).
    await tester.tap(find.byKey(const Key('topbar_preferences_button')));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byKey(const Key('preferences_dialog')), findsOneWidget);

    final httpApiToggle = find.byKey(const Key('pref_http_api_on'));
    await Scrollable.ensureVisible(
      tester.element(httpApiToggle),
      alignment: 0.5,
    );
    await tester.pump(const Duration(milliseconds: 150));
    await tester.tap(httpApiToggle);
    await tester.pump(const Duration(milliseconds: 350));

    await tester.tap(find.byKey(const Key('pref_close_button')));
    await tester.pump(const Duration(milliseconds: 250));

    // Exercise live HTTP API on 127.0.0.1:50761.
    final rootRes = await _httpGet('http://127.0.0.1:$kHttpApiPort/');
    expect(rootRes.statusCode, 200);
    expect(rootRes.body, 'Hello SwitchHosts!');

    final listRes = await _httpGet('http://127.0.0.1:$kHttpApiPort/api/list');
    expect(listRes.statusCode, 200);
    final decoded = jsonDecode(listRes.body);
    expect(decoded, isA<Map<String, Object?>>());
    String? hostId;
    if (decoded is Map<String, Object?>) {
      final data = decoded['data'];
      if (data is List<Object?> && data.isNotEmpty) {
        final first = data.first;
        if (first is Map<String, Object?>) {
          final rawId = first['id'];
          if (rawId is String) {
            hostId = rawId;
          }
        }
      }
    }
    expect(hostId, isNotNull);

    final toggleRes = await _httpGet(
      'http://127.0.0.1:$kHttpApiPort/api/toggle?id=$hostId',
    );
    expect(toggleRes.statusCode, 200);
    expect(toggleRes.body, 'ok');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 350));

    expect(hostsFile.readAsStringSync(), contains('10.42.0.1 api-toggled.local'));

    // Open History drawer and verify snapshot is visible.
    await tester.tap(find.byKey(const Key('topbar_history_button')));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byKey(const Key('history_dialog')), findsOneWidget);
    expect(find.byKey(const Key('history_list')), findsOneWidget);

    if (_screenshotPath.isNotEmpty) {
      await _captureBoundaryPng(boundaryKey, _screenshotPath);
      final File file = File(_screenshotPath);
      expect(file.existsSync(), isTrue);
      expect(file.lengthSync(), greaterThan(100));
    }

    await tester.tap(find.byKey(const Key('history_close_button')));
    await tester.pump(const Duration(milliseconds: 200));
  });
}
