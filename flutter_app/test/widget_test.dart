import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:switchhosts_flutter/main.dart';
import 'package:switchhosts_flutter/src/data/storage/storage.dart';
import 'package:switchhosts_flutter/src/ui/shell/shell.dart';
import 'package:switchhosts_flutter/src/ui/state/app_services.dart';

void main() {
  testWidgets('renders the full SwitchHosts desktop shell', (
    WidgetTester tester,
  ) async {
    final tempDir = Directory.systemTemp.createTempSync('swh_widget_smoke_');
    addTearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });
    final hostsFile = File('${tempDir.path}/system_hosts')
      ..writeAsStringSync('127.0.0.1 localhost\n');
    final services = SwitchHostsServices.forPaths(
      StoragePaths.under(Directory('${tempDir.path}/data')),
      systemHostsPathOverride: hostsFile.path,
    );

    tester.view.physicalSize = const Size(1100, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      SwitchHostsApp(
        servicesOverride: services,
        windowServiceOverride: const NoopAppWindowService(),
        trayServiceOverride: const NoopAppTrayService(),
      ),
    );
    for (var i = 0; i < 60; i++) {
      await tester.pump();
      if (find.byKey(const Key('hosts_viewer_pane')).evaluate().isNotEmpty) {
        break;
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
    }

    expect(find.byKey(const Key('left_panel')), findsOneWidget);
    expect(find.byKey(const Key('system_hosts_tile')), findsOneWidget);
    expect(find.byKey(const Key('hosts_main_pane')), findsOneWidget);
    expect(find.byKey(const Key('hosts_viewer_pane')), findsOneWidget);
    expect(find.byKey(const Key('status_bar')), findsOneWidget);
  });
}
