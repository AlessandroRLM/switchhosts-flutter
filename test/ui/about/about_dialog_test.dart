import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:switchhosts_flutter/src/data/storage/storage.dart';
import 'package:switchhosts_flutter/src/ui/about/about.dart';
import 'package:switchhosts_flutter/src/ui/state/app_services.dart';
import 'package:switchhosts_flutter/src/ui/state/switch_hosts_controller.dart';
import 'package:switchhosts_flutter/src/ui/state/switch_hosts_scope.dart';
import 'package:switchhosts_flutter/src/ui/theme/switch_hosts_theme.dart';

Future<SwitchHostsController> _createController(WidgetTester tester) async {
  final created = await tester.runAsync(() async {
    final tempDir = await Directory.systemTemp.createTemp('swh_about_test_');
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
  final controller = SwitchHostsController(services: services);
  addTearDown(controller.dispose);
  return controller;
}

final class _AboutTestHost extends StatelessWidget {
  const _AboutTestHost({required this.controller, this.versionFetcher});

  final SwitchHostsController controller;
  final VersionTextFetcher? versionFetcher;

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
                  key: const Key('open_about_button'),
                  onPressed: () {
                    unawaited(
                      showAboutSwitchHostsDialog(
                        innerContext,
                        versionFetcher: versionFetcher,
                      ),
                    );
                  },
                  child: const Text('Open About'),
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

Future<void> _openAbout(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('open_about_button')));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  expect(find.byKey(const Key('about_dialog')), findsOneWidget);
}

void main() {
  group('isNewerVersion', () {
    test('compares dot-separated numeric parts accurately', () {
      expect(isNewerVersion('4.3.0', '4.3.0'), isFalse);
      expect(isNewerVersion('4.3.0', '4.3.1'), isTrue);
      expect(isNewerVersion('4.3.0', '5.0.0'), isTrue);
      expect(isNewerVersion('4.3.0', '4.2.9'), isFalse);
      expect(isNewerVersion('4.3.0', '  v4.3.2\n'), isTrue);
      expect(isNewerVersion('4.3', '4.3.0'), isFalse);
      expect(isNewerVersion('4.3.0', '4.4'), isTrue);
    });

    test('returns false for invalid version strings', () {
      expect(isNewerVersion('4.3.0', ''), isFalse);
      expect(isNewerVersion('4.3.0', '   '), isFalse);
      expect(isNewerVersion('4.3.0', 'v'), isFalse);
      expect(isNewerVersion('4.3.0', 'invalid'), isFalse);
      expect(isNewerVersion('4.3.0', '4.3.0-beta'), isFalse);
      expect(isNewerVersion('4.3.0', '4..1'), isFalse);
      expect(isNewerVersion('bad', '4.3.1'), isFalse);
    });
  });

  group('SwitchHostsAboutDialog', () {
    testWidgets('displays up-to-date message when remote equals current', (
      WidgetTester tester,
    ) async {
      _configureDesktopViewport(tester);
      final controller = await _createController(tester);
      await tester.pumpWidget(
        _AboutTestHost(
          controller: controller,
          versionFetcher: (Uri _) async => 'v4.3.0\n',
        ),
      );
      await tester.runAsync(controller.initialize);
      await tester.pump();

      await _openAbout(tester);
      expect(find.text('SwitchHosts'), findsOneWidget);
      expect(
        find.text('v$kCurrentAppVersion ($kCurrentAppBuild)'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('about_check_update_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.byKey(const Key('about_update_status')), findsOneWidget);
      expect(
        find.text('Great, you are running the latest version!'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('about_close_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('about_dialog')), findsNothing);
    });

    testWidgets('displays newer version message when remote is newer', (
      WidgetTester tester,
    ) async {
      _configureDesktopViewport(tester);
      final controller = await _createController(tester);
      await tester.pumpWidget(
        _AboutTestHost(
          controller: controller,
          versionFetcher: (Uri _) async => '4.4.0',
        ),
      );
      await tester.runAsync(controller.initialize);
      await tester.pump();

      await _openAbout(tester);
      await tester.tap(find.byKey(const Key('about_check_update_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(
        find.textContaining('New version found'),
        findsOneWidget,
      );
      expect(find.textContaining('4.4.0'), findsOneWidget);
    });

    testWidgets('displays failure message when fetcher throws or returns bad data', (
      WidgetTester tester,
    ) async {
      _configureDesktopViewport(tester);
      final controller = await _createController(tester);
      await tester.pumpWidget(
        _AboutTestHost(
          controller: controller,
          versionFetcher: (Uri _) async => throw Exception('offline'),
        ),
      );
      await tester.runAsync(controller.initialize);
      await tester.pump();

      await _openAbout(tester);
      await tester.tap(find.byKey(const Key('about_check_update_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Check for updates failed!'), findsOneWidget);
    });
  });
}
