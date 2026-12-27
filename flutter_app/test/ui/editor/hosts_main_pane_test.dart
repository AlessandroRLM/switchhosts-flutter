import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:re_editor/re_editor.dart';
import 'package:switchhosts_flutter/src/data/storage/storage.dart';
import 'package:switchhosts_flutter/src/domain/models/models.dart';
import 'package:switchhosts_flutter/src/services/remote/remote.dart';
import 'package:switchhosts_flutter/src/ui/editor/editor.dart';
import 'package:switchhosts_flutter/src/ui/state/app_services.dart';
import 'package:switchhosts_flutter/src/ui/state/switch_hosts_controller.dart';
import 'package:switchhosts_flutter/src/ui/state/switch_hosts_scope.dart';
import 'package:switchhosts_flutter/src/ui/theme/switch_hosts_theme.dart';

final class _FakeRemoteHostsFetcher implements RemoteHostsFetcher {
  _FakeRemoteHostsFetcher(this.body);

  String body;
  int callCount = 0;

  @override
  Future<Result<String, RemoteRefreshError>> fetch(
    String url, {
    AppConfigs configs = const AppConfigs(),
    Duration timeout = kDefaultRemoteTimeout,
  }) async {
    callCount += 1;
    return Ok<String, RemoteRefreshError>(body);
  }
}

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
    SwitchHostsServices services,
    _FakeRemoteHostsFetcher remoteFetcher,
    SwitchHostsController controller,
  })> setUpIsolatedApp({
    String initialSystemHosts = '127.0.0.1 localhost\n',
  }) async {
    final tempDir = await Directory.systemTemp.createTemp('swh_editor_test_');
    final tempHostsFile = File('${tempDir.path}/system_hosts');
    await tempHostsFile.writeAsString(initialSystemHosts);

    final remoteFetcher = _FakeRemoteHostsFetcher('10.20.30.40 remote.updated\n');
    final services = SwitchHostsServices.forPaths(
      StoragePaths.under(tempDir),
      systemHostsPathOverride: tempHostsFile.path,
      remoteFetcher: remoteFetcher,
    );
    final controller = SwitchHostsController(services: services);

    addTearDown(() {
      controller.dispose();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    await controller.initialize();
    return (
      tempDir: tempDir,
      tempHostsFile: tempHostsFile,
      services: services,
      remoteFetcher: remoteFetcher,
      controller: controller,
    );
  }

  Future<void> pumpPane(
    WidgetTester tester,
    SwitchHostsController controller,
  ) async {
    await tester.pumpWidget(
      SwitchHostsScope(
        controller: controller,
        child: MaterialApp(
          theme: buildSwitchHostsTheme(Brightness.light),
          home: const Scaffold(
            body: SizedBox(
              width: 900,
              height: 600,
              child: HostsMainPane(
                saveDebounce: Duration(milliseconds: 50),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }

  CodeEditor editorWidget(WidgetTester tester) =>
      tester.widget<CodeEditor>(find.byKey(const Key('hosts_code_editor')));

  testWidgets('renders read-only viewer for system hosts target', (
    WidgetTester tester,
  ) async {
    setDesktopView(tester);
    final env = await tester.runAsync(
      () => setUpIsolatedApp(
        initialSystemHosts: '# system\n127.0.0.1 localhost\n',
      ),
    );
    expect(env, isNotNull);
    if (env == null) return;

    await pumpPane(tester, env.controller);

    expect(find.byKey(const Key('hosts_main_pane')), findsOneWidget);
    expect(find.byKey(const Key('hosts_viewer_pane')), findsOneWidget);
    expect(find.byKey(const Key('hosts_editor_pane')), findsNothing);
    expect(find.byKey(const Key('editor_readonly_banner')), findsOneWidget);
    expect(find.textContaining('Read only'), findsOneWidget);
    expect(find.textContaining('System Hosts'), findsOneWidget);

    final editor = editorWidget(tester);
    expect(editor.readOnly, isTrue);
    expect(
      editor.controller?.text,
      equals('# system\n127.0.0.1 localhost\n'),
    );
  });

  testWidgets(
    'edits local host, toggles comments, saves, and applies active host to disk',
    (WidgetTester tester) async {
      setDesktopView(tester);
      final env = await tester.runAsync(
        () => setUpIsolatedApp(initialSystemHosts: '127.0.0.1 localhost\n'),
      );
      expect(env, isNotNull);
      if (env == null) return;

      final localId = HostId('local_1');
      await tester.runAsync(() async {
        await env.controller.createHostItem(
          LocalHostItem(id: localId, title: 'Dev', on: true),
          initialContent: '127.0.0.1 dev.local',
        );
      });

      await pumpPane(tester, env.controller);

      expect(find.byKey(const Key('hosts_editor_pane')), findsOneWidget);
      expect(find.byKey(const Key('hosts_viewer_pane')), findsNothing);
      expect(find.byKey(const Key('editor_readonly_banner')), findsNothing);
      expect(editorWidget(tester).readOnly, isFalse);
      expect(
        editorWidget(tester).controller?.text,
        equals('127.0.0.1 dev.local'),
      );

      await tester.tap(find.byKey(const Key('editor_comment_toggle_button')));
      await tester.pump(const Duration(milliseconds: 20));
      expect(
        editorWidget(tester).controller?.text,
        equals('# 127.0.0.1 dev.local'),
      );

      await tester.tap(find.byKey(const Key('editor_save_button')));
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 10));
        final ready = await tester.runAsync(() async {
          final diskContent = await env.tempHostsFile.readAsString();
          if (diskContent.contains('# 127.0.0.1 dev.local')) {
            return true;
          }
          await Future<void>.delayed(const Duration(milliseconds: 10));
          return false;
        });
        if (ready ?? false) break;
      }

      final persisted = await tester.runAsync(
        () => env.services.hostsDataService.getContent(localId),
      );
      expect(
        persisted,
        equals(const Ok<String, StorageError>('# 127.0.0.1 dev.local')),
      );

      final hostsOnDisk = await tester.runAsync<String>(
        () => env.tempHostsFile.readAsString(),
      );
      expect(hostsOnDisk, contains('# 127.0.0.1 dev.local'));
    },
  );

  testWidgets(
    'renders remote host read-only viewer with refresh button',
    (WidgetTester tester) async {
      setDesktopView(tester);
      final env = await tester.runAsync(setUpIsolatedApp);
      expect(env, isNotNull);
      if (env == null) return;

      final remoteId = HostId('remote_1');
      await tester.runAsync(() async {
        await env.controller.createHostItem(
          RemoteHostItem(
            id: remoteId,
            title: 'Team Remote',
            on: false,
            url: 'https://example.com/hosts',
          ),
          initialContent: '10.0.0.1 old.remote\n',
        );
      });

      await pumpPane(tester, env.controller);

      expect(find.byKey(const Key('hosts_viewer_pane')), findsOneWidget);
      expect(find.byKey(const Key('editor_readonly_banner')), findsOneWidget);
      expect(
        find.byKey(const Key('editor_refresh_remote_button')),
        findsOneWidget,
      );
      expect(find.textContaining('https://example.com/hosts'), findsOneWidget);
      expect(
        editorWidget(tester).controller?.text,
        equals('10.0.0.1 old.remote\n'),
      );

      await tester.tap(find.byKey(const Key('editor_refresh_remote_button')));
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 10));
        if (env.controller.state.editorContent.contains('remote.updated')) {
          break;
        }
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
      }

      await tester.pump(const Duration(milliseconds: 20));
      expect(env.remoteFetcher.callCount, equals(1));
      expect(
        editorWidget(tester).controller?.text,
        equals('10.20.30.40 remote.updated\n'),
      );
    },
  );
}
