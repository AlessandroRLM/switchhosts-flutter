import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:switchhosts_flutter/src/data/storage/storage.dart';
import 'package:switchhosts_flutter/src/domain/i18n/app_locale.dart';
import 'package:switchhosts_flutter/src/domain/models/app_configs.dart';
import 'package:switchhosts_flutter/src/domain/models/host_item.dart';
import 'package:switchhosts_flutter/src/domain/models/result.dart';
import 'package:switchhosts_flutter/src/ui/preferences/preferences.dart';
import 'package:switchhosts_flutter/src/ui/state/app_services.dart';
import 'package:switchhosts_flutter/src/ui/state/switch_hosts_controller.dart';
import 'package:switchhosts_flutter/src/ui/state/switch_hosts_scope.dart';
import 'package:switchhosts_flutter/src/ui/theme/switch_hosts_theme.dart';

Future<({Directory tempDir, File hostsFile, SwitchHostsServices services})>
_createHarness(WidgetTester tester, {int httpApiPort = 0}) async {
  final created = await tester.runAsync(() async {
    final tempDir = await Directory.systemTemp.createTemp('swh_prefs_test_');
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
    httpApiPort: httpApiPort,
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

void _configureViewport(
  WidgetTester tester, {
  Size size = const Size(1200, 800),
}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

final class _PreferencesTestHost extends StatelessWidget {
  const _PreferencesTestHost({required this.controller});

  final SwitchHostsController controller;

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
                  key: const Key('open_preferences_button'),
                  onPressed: () {
                    unawaited(showPreferencesDialog(innerContext));
                  },
                  child: const Text('Open Preferences'),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> _openPreferences(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('open_preferences_button')));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  expect(find.byKey(const Key('preferences_dialog')), findsOneWidget);
}

Future<void> _scrollIntoView(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  testWidgets('General tab switches locale and toggles HTTP API server', (
    WidgetTester tester,
  ) async {
    _configureViewport(tester);
    final harness = await _createHarness(tester);
    final controller = SwitchHostsController(services: harness.services);
    addTearDown(controller.dispose);

    await tester.pumpWidget(_PreferencesTestHost(controller: controller));
    await tester.runAsync(controller.initialize);
    await tester.pump();

    await _openPreferences(tester);

    // Switch locale to French.
    await tester.tap(find.byKey(const Key('pref_locale_dropdown')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tap(find.text('Français').last);
    await _pumpUntil(
      tester,
      () => controller.state.i18n.locale == AppLocale.fr,
    );
    expect(controller.state.configs.locale, 'fr');

    // Toggle HTTP API ON (binds ephemeral port 0).
    final httpApiCheckbox = find.byKey(const Key('pref_http_api_on'));
    await _scrollIntoView(tester, httpApiCheckbox);
    await tester.tap(httpApiCheckbox);
    await _pumpUntil(
      tester,
      () =>
          controller.state.configs.httpApiOn &&
          controller.isHttpApiRunning &&
          controller.httpApiBoundPort != null,
    );
    expect(controller.isHttpApiRunning, isTrue);
    expect(controller.httpApiBoundPort, isNotNull);

    // Toggle HTTP API OFF (stops server).
    await tester.tap(httpApiCheckbox);
    await _pumpUntil(
      tester,
      () => !controller.state.configs.httpApiOn && !controller.isHttpApiRunning,
    );
    expect(controller.isHttpApiRunning, isFalse);

    // Close dialog.
    await tester.tap(find.byKey(const Key('pref_close_button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('preferences_dialog')), findsNothing);
  });

  testWidgets('Commands tab saves command, views history, and clears history', (
    WidgetTester tester,
  ) async {
    _configureViewport(tester);
    final harness = await _createHarness(tester);
    await tester.runAsync(() async {
      await harness.services.commandHistoryService.recordOutput(
        success: true,
        stdout: 'flushed dns cache',
        stderr: '',
        id: 'cmd_1',
      );
    });

    final controller = SwitchHostsController(services: harness.services);
    addTearDown(controller.dispose);

    await tester.pumpWidget(_PreferencesTestHost(controller: controller));
    await tester.runAsync(controller.initialize);
    await tester.pump();

    await _openPreferences(tester);
    await tester.tap(find.byKey(const Key('pref_tab_commands')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();

    await tester.enterText(
      find.byKey(const Key('pref_cmd_after_apply_field')),
      'echo applied',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('pref_cmd_save_button')));
    await _pumpUntil(
      tester,
      () => controller.state.configs.cmdAfterHostsApply == 'echo applied',
    );
    expect(controller.state.configs.cmdAfterHostsApply, 'echo applied');

    await tester.tap(find.byKey(const Key('pref_cmd_history_toggle')));
    await _pumpUntil(
      tester,
      () => find.text('flushed dns cache').evaluate().isNotEmpty,
    );
    expect(find.text('flushed dns cache'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('pref_cmd_history_list')),
        matching: find.text('Success!'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('pref_cmd_history_clear')));
    await _pumpUntil(
      tester,
      () => find.text('No record').evaluate().isNotEmpty,
    );
    expect(find.text('flushed dns cache'), findsNothing);
    expect(find.text('No record'), findsOneWidget);

    final remaining = await tester.runAsync(
      harness.services.commandHistoryService.getHistoryList,
    );
    expect(remaining, isA<Ok<List<CommandRunResult>, StorageError>>());
    if (remaining is Ok<List<CommandRunResult>, StorageError>) {
      expect(remaining.value, isEmpty);
    }
  });

  testWidgets('Proxy tab enables proxy and persists protocol, host, and port', (
    WidgetTester tester,
  ) async {
    _configureViewport(tester);
    final harness = await _createHarness(tester);
    final controller = SwitchHostsController(services: harness.services);
    addTearDown(controller.dispose);

    await tester.pumpWidget(_PreferencesTestHost(controller: controller));
    await tester.runAsync(controller.initialize);
    await tester.pump();

    await _openPreferences(tester);
    await tester.tap(find.byKey(const Key('pref_tab_proxy')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();

    await tester.tap(find.byKey(const Key('pref_use_proxy')));
    await tester.pump();

    await tester.tap(find.byKey(const Key('pref_proxy_protocol')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tap(find.text('HTTPS').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    await tester.enterText(
      find.byKey(const Key('pref_proxy_host')),
      '127.0.0.1',
    );
    await tester.enterText(find.byKey(const Key('pref_proxy_port')), '8888');
    await tester.pump();

    await tester.tap(find.byKey(const Key('pref_proxy_save_button')));
    AppConfigs? persistedConfig;
    for (var i = 0; i < 200; i++) {
      await tester.runAsync(() async {
        final res = await harness.services.configService.getAll();
        if (res is Ok<AppConfigs, StorageError>) {
          persistedConfig = res.value;
        }
        await Future<void>.delayed(const Duration(milliseconds: 2));
      });
      await tester.pump(const Duration(milliseconds: 20));
      if (persistedConfig?.useProxy == true &&
          persistedConfig?.proxyProtocol == ProxyProtocol.https &&
          persistedConfig?.proxyHost == '127.0.0.1' &&
          persistedConfig?.proxyPort == 8888) {
        break;
      }
    }
    expect(persistedConfig?.useProxy, isTrue);
    expect(persistedConfig?.proxyProtocol, ProxyProtocol.https);
    expect(persistedConfig?.proxyHost, '127.0.0.1');
    expect(persistedConfig?.proxyPort, 8888);
  });

  testWidgets(
    'Advanced tab displays paths, exports backup, and restores via import',
    (WidgetTester tester) async {
      _configureViewport(tester, size: const Size(860, 560));
      final harness = await _createHarness(tester);
      final seeded = LocalHostItem(
        id: HostId('seed_1'),
        title: 'Seeded Profile',
        on: false,
      );
      await tester.runAsync(() async {
        await harness.services.hostsDataService.setList(<HostItem>[seeded]);
        await harness.services.hostsDataService.setContent(
          seeded.id,
          '10.1.2.3 seeded.local\n',
        );
      });

      final controller = SwitchHostsController(services: harness.services);
      addTearDown(controller.dispose);

      await tester.pumpWidget(_PreferencesTestHost(controller: controller));
      await tester.runAsync(controller.initialize);
      await tester.pump();

      await _openPreferences(tester);
      await tester.tap(find.byKey(const Key('pref_tab_advanced')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump();

      expect(find.byKey(const Key('pref_hosts_path_text')), findsOneWidget);
      expect(find.text(harness.hostsFile.path), findsOneWidget);
      expect(find.byKey(const Key('pref_data_path_text')), findsOneWidget);
      expect(find.text(harness.tempDir.path), findsOneWidget);

      final backupPath =
          '${harness.tempDir.path}${Platform.pathSeparator}backup.json';
      final exportField = find.byKey(const Key('pref_export_path_field'));
      await _scrollIntoView(tester, exportField);
      await tester.enterText(exportField, backupPath);
      await tester.pump();

      await _scrollIntoView(tester, find.byKey(const Key('pref_export_button')));
      await tester.tap(find.byKey(const Key('pref_export_button')));
      await _pumpUntil(
        tester,
        () =>
            find.byKey(const Key('pref_backup_status')).evaluate().isNotEmpty &&
            File(backupPath).existsSync(),
      );
      expect(File(backupPath).existsSync(), isTrue);
      await _scrollIntoView(tester, find.byKey(const Key('pref_backup_status')));
      expect(find.text('The export is complete.'), findsOneWidget);

      // Mutate current hosts list before importing back.
      await tester.runAsync(() async {
        await harness.services.hostsDataService.setList(<HostItem>[
          LocalHostItem(id: HostId('mutated_1'), title: 'Mutated', on: false),
        ]);
      });

      final importField = find.byKey(const Key('pref_import_file_field'));
      await _scrollIntoView(tester, importField);
      await tester.enterText(importField, backupPath);
      await tester.pump();

      await _scrollIntoView(
        tester,
        find.byKey(const Key('pref_import_file_button')),
      );
      await tester.tap(find.byKey(const Key('pref_import_file_button')));
      await _pumpUntil(
        tester,
        () =>
            controller.state.hostsList.length == 1 &&
            controller.state.hostsList.single.id == seeded.id &&
            find.text('The import is complete.').evaluate().isNotEmpty,
      );
      expect(controller.state.hostsList.single.title, 'Seeded Profile');
      await _scrollIntoView(tester, find.byKey(const Key('pref_backup_status')));
      expect(find.text('The import is complete.'), findsOneWidget);
    },
  );
}
