import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:switchhosts_flutter/src/data/storage/storage.dart';
import 'package:switchhosts_flutter/src/domain/models/models.dart';
import 'package:switchhosts_flutter/src/services/find/find.dart';
import 'package:switchhosts_flutter/src/ui/find/find.dart';
import 'package:switchhosts_flutter/src/ui/state/app_services.dart';
import 'package:switchhosts_flutter/src/ui/state/switch_hosts_controller.dart';
import 'package:switchhosts_flutter/src/ui/state/switch_hosts_scope.dart';
import 'package:switchhosts_flutter/src/ui/state/switch_hosts_state.dart';
import 'package:switchhosts_flutter/src/ui/theme/switch_hosts_theme.dart';

void main() {
  void setDesktopView(WidgetTester tester) {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  Future<({
    Directory tempDir,
    File tempHostsFile,
    StoragePaths paths,
    SwitchHostsServices services,
    SwitchHostsController controller,
    HostId local1Id,
    HostId local2Id,
    HostId remoteId,
  })> setUpEnv() async {
    final tempDir = await Directory.systemTemp.createTemp('swh_find_ui_test_');
    final tempHostsFile = File('${tempDir.path}/system_hosts');
    await tempHostsFile.writeAsString('127.0.0.1 localhost\n');

    final paths = StoragePaths.under(Directory('${tempDir.path}/data'));
    final services = SwitchHostsServices.forPaths(
      paths,
      systemHostsPathOverride: tempHostsFile.path,
    );
    final controller = SwitchHostsController(services: services);

    addTearDown(() {
      controller.dispose();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    await controller.initialize();

    final local1Id = HostId('local_1');
    final local2Id = HostId('local_2');
    final remoteId = HostId('remote_1');

    await controller.createHostItem(
      LocalHostItem(id: local1Id, title: 'Active Dev', on: true),
      initialContent:
          '127.0.0.1 dev.example.com\n127.0.0.2 dev.example.com\n',
      selectAfterCreate: false,
    );
    await controller.createHostItem(
      LocalHostItem(id: local2Id, title: 'Staging', on: false),
      initialContent: '10.0.0.2 dev.example.com\n',
      selectAfterCreate: false,
    );
    await controller.createHostItem(
      RemoteHostItem(
        id: remoteId,
        title: 'Team Remote',
        on: false,
        url: 'https://example.com/hosts',
      ),
      initialContent: '192.168.1.10 dev.example.com\n',
      selectAfterCreate: false,
    );

    return (
      tempDir: tempDir,
      tempHostsFile: tempHostsFile,
      paths: paths,
      services: services,
      controller: controller,
      local1Id: local1Id,
      local2Id: local2Id,
      remoteId: remoteId,
    );
  }

  Future<void> pumpHostAndOpenDialog(
    WidgetTester tester,
    SwitchHostsController controller,
  ) async {
    await tester.pumpWidget(
      SwitchHostsScope(
        controller: controller,
        child: MaterialApp(
          theme: buildSwitchHostsTheme(Brightness.light),
          home: Scaffold(
            body: Center(
              child: Builder(
                builder: (BuildContext context) {
                  return ElevatedButton(
                    key: const Key('open_find_dialog_btn'),
                    onPressed: () {
                      unawaited(showFindReplaceDialog(context));
                    },
                    child: const Text('Open'),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('open_find_dialog_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }

  Future<void> waitUntil(
    WidgetTester tester,
    bool Function() predicate, {
    int maxIterations = 250,
  }) async {
    for (var i = 0; i < maxIterations; i += 1) {
      await tester.pump(const Duration(milliseconds: 10));
      if (predicate()) return;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
    }
  }

  testWidgets(
    'searches local and remote hosts and shows replace only for local hosts',
    (WidgetTester tester) async {
      setDesktopView(tester);
      final env = await tester.runAsync(setUpEnv);
      expect(env, isNotNull);
      if (env == null) return;

      await pumpHostAndOpenDialog(tester, env.controller);
      expect(find.byKey(const Key('find_replace_dialog')), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('find_keyword_field')),
        'dev.example.com',
      );
      await tester.tap(find.byKey(const Key('find_submit_button')));
      await waitUntil(
        tester,
        () => find.byKey(const Key('find_match_local_1_0')).evaluate().isNotEmpty,
      );

      expect(find.byKey(const Key('find_match_local_1_0')), findsOneWidget);
      expect(find.byKey(const Key('find_match_local_1_1')), findsOneWidget);
      expect(find.byKey(const Key('find_match_local_2_0')), findsOneWidget);
      expect(find.byKey(const Key('find_match_remote_1_0')), findsOneWidget);

      expect(
        find.byKey(const Key('find_replace_one_local_1_0')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('find_replace_one_local_1_1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('find_replace_one_local_2_0')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('find_replace_one_remote_1_0')),
        findsNothing,
      );

      final summary = tester.widget<Text>(
        find.byKey(const Key('find_summary_text')),
      );
      expect(summary.data, equals('4 matches in 3 hosts'));
    },
  );

  testWidgets('displays regex error in editorError color', (
    WidgetTester tester,
  ) async {
    setDesktopView(tester);
    final env = await tester.runAsync(setUpEnv);
    expect(env, isNotNull);
    if (env == null) return;

    await pumpHostAndOpenDialog(tester, env.controller);

    await tester.tap(find.byKey(const Key('find_regexp_toggle')));
    await tester.pump();
    await tester.enterText(
      find.byKey(const Key('find_keyword_field')),
      '[invalid',
    );
    await tester.tap(find.byKey(const Key('find_submit_button')));
    await waitUntil(tester, () {
      final text = tester
          .widget<Text>(find.byKey(const Key('find_summary_text')))
          .data;
      return text != null && text.isNotEmpty && text != 'Loading...';
    });

    final summary = tester.widget<Text>(
      find.byKey(const Key('find_summary_text')),
    );
    expect(summary.data, isNotEmpty);
    expect(summary.style?.color, equals(SwitchHostsColors.light.editorError));
  });

  testWidgets(
    'replaces single match, persists to disk, refreshes system hosts, updates list',
    (WidgetTester tester) async {
      setDesktopView(tester);
      final env = await tester.runAsync(setUpEnv);
      expect(env, isNotNull);
      if (env == null) return;

      await pumpHostAndOpenDialog(tester, env.controller);

      await tester.enterText(
        find.byKey(const Key('find_keyword_field')),
        'dev.example.com',
      );
      await tester.enterText(
        find.byKey(const Key('find_replace_field')),
        'prod.example.com',
      );
      await tester.tap(find.byKey(const Key('find_submit_button')));
      await waitUntil(
        tester,
        () => find
            .byKey(const Key('find_replace_one_local_1_0'))
            .evaluate()
            .isNotEmpty,
      );

      await tester.tap(find.byKey(const Key('find_replace_one_local_1_0')));
      await waitUntil(tester, () {
        final text = tester
            .widget<Text>(find.byKey(const Key('find_summary_text')))
            .data;
        return text == '3 matches in 3 hosts';
      });

      final updatedLocal1 = await tester.runAsync(
        () => env.services.hostsDataService.getContent(env.local1Id),
      );
      expect(
        updatedLocal1,
        equals(
          const Ok<String, StorageError>(
            '127.0.0.1 prod.example.com\n127.0.0.2 dev.example.com\n',
          ),
        ),
      );

      final systemHosts = await tester.runAsync<String>(
        () => env.tempHostsFile.readAsString(),
      );
      expect(systemHosts, contains('127.0.0.1 prod.example.com'));
      expect(systemHosts, contains('127.0.0.2 dev.example.com'));

      final replaceHistory = await tester.runAsync(
        () => FindReplaceService(
          paths: env.paths,
          hostsDataService: env.services.hostsDataService,
        ).getReplaceHistory(),
      );
      expect(
        replaceHistory,
        equals(
          const <ReplaceHistoryEntry>[
            ReplaceHistoryEntry(value: 'prod.example.com'),
          ],
        ),
      );
    },
  );

  testWidgets(
    'replace all updates all local hosts, leaves remote untouched, records history',
    (WidgetTester tester) async {
      setDesktopView(tester);
      final env = await tester.runAsync(setUpEnv);
      expect(env, isNotNull);
      if (env == null) return;

      await pumpHostAndOpenDialog(tester, env.controller);

      await tester.enterText(
        find.byKey(const Key('find_keyword_field')),
        'dev.example.com',
      );
      await tester.enterText(
        find.byKey(const Key('find_replace_field')),
        'qa.example.com',
      );
      await tester.tap(find.byKey(const Key('find_submit_button')));
      await waitUntil(
        tester,
        () => find.byKey(const Key('find_match_local_1_0')).evaluate().isNotEmpty,
      );

      await tester.tap(find.byKey(const Key('find_replace_all_button')));
      await waitUntil(tester, () {
        final text = tester
            .widget<Text>(find.byKey(const Key('find_summary_text')))
            .data;
        return text == '1 match in 1 host';
      });

      final local1 = await tester.runAsync(
        () => env.services.hostsDataService.getContent(env.local1Id),
      );
      final local2 = await tester.runAsync(
        () => env.services.hostsDataService.getContent(env.local2Id),
      );
      final remote = await tester.runAsync(
        () => env.services.hostsDataService.getContent(env.remoteId),
      );

      expect(
        local1,
        equals(
          const Ok<String, StorageError>(
            '127.0.0.1 qa.example.com\n127.0.0.2 qa.example.com\n',
          ),
        ),
      );
      expect(
        local2,
        equals(const Ok<String, StorageError>('10.0.0.2 qa.example.com\n')),
      );
      expect(
        remote,
        equals(
          const Ok<String, StorageError>('192.168.1.10 dev.example.com\n'),
        ),
      );

      final systemHosts = await tester.runAsync<String>(
        () => env.tempHostsFile.readAsString(),
      );
      expect(systemHosts, contains('127.0.0.1 qa.example.com'));
      expect(systemHosts, contains('127.0.0.2 qa.example.com'));

      final findService = FindReplaceService(
        paths: env.paths,
        hostsDataService: env.services.hostsDataService,
      );
      final replaceHistory = await tester.runAsync(
        findService.getReplaceHistory,
      );
      expect(
        replaceHistory,
        equals(
          const <ReplaceHistoryEntry>[
            ReplaceHistoryEntry(value: 'qa.example.com'),
          ],
        ),
      );
      expect(find.byKey(const Key('find_match_remote_1_0')), findsOneWidget);
      expect(find.byKey(const Key('find_match_local_1_0')), findsNothing);
    },
  );

  testWidgets('tapping a match row selects that host and closes dialog', (
    WidgetTester tester,
  ) async {
    setDesktopView(tester);
    final env = await tester.runAsync(setUpEnv);
    expect(env, isNotNull);
    if (env == null) return;

    await pumpHostAndOpenDialog(tester, env.controller);

    await tester.enterText(
      find.byKey(const Key('find_keyword_field')),
      'dev.example.com',
    );
    await tester.tap(find.byKey(const Key('find_submit_button')));
    await waitUntil(
      tester,
      () => find.byKey(const Key('find_match_local_2_0')).evaluate().isNotEmpty,
    );

    await tester.tap(find.byKey(const Key('find_match_local_2_0')));
    await waitUntil(
      tester,
      () => find.byKey(const Key('find_replace_dialog')).evaluate().isEmpty,
    );
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.byKey(const Key('find_replace_dialog')), findsNothing);
    expect(
      env.controller.state.selectedTarget,
      equals(HostItemTarget(env.local2Id)),
    );
  });
}
