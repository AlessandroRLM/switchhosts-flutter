import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:re_editor/re_editor.dart';
import 'package:switchhosts_flutter/src/data/storage/storage.dart';
import 'package:switchhosts_flutter/src/domain/models/app_configs.dart';
import 'package:switchhosts_flutter/src/domain/models/host_item.dart';
import 'package:switchhosts_flutter/src/domain/models/result.dart';
import 'package:switchhosts_flutter/src/ui/history/history.dart';
import 'package:switchhosts_flutter/src/ui/state/app_services.dart';
import 'package:switchhosts_flutter/src/ui/state/switch_hosts_controller.dart';
import 'package:switchhosts_flutter/src/ui/state/switch_hosts_scope.dart';
import 'package:switchhosts_flutter/src/ui/theme/switch_hosts_theme.dart';

Future<({Directory tempDir, File hostsFile, SwitchHostsServices services})>
_createHarness(
  WidgetTester tester, {
  int Function()? nowMs,
}) async {
  final created = await tester.runAsync(() async {
    final tempDir = await Directory.systemTemp.createTemp('swh_history_test_');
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
    nowMs: nowMs,
  );
  return (tempDir: tempDir, hostsFile: hostsFile, services: services);
}

void _configureDesktopViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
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

final class _HistoryTestHost extends StatelessWidget {
  const _HistoryTestHost({required this.controller});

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
                  key: const Key('open_history_button'),
                  onPressed: () {
                    unawaited(showHistoryDrawerDialog(innerContext));
                  },
                  child: const Text('History'),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> _openDialog(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('open_history_button')));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

Future<(HostsHistoryEntry, HostsHistoryEntry)> _seedTwoSnapshots(
  WidgetTester tester,
  SwitchHostsServices services,
  void Function(int value) setClock,
) async {
  final seeded = await tester.runAsync(() async {
    setClock(1700000000000);
    final olderRes = await services.historyService.recordSnapshot(
      '10.0.0.1 older.local\n',
    );
    setClock(1700000060000);
    final newerRes = await services.historyService.recordSnapshot(
      '10.0.0.2 newer.local\n10.0.0.3 api.local\n',
    );
    if (olderRes is Ok<HostsHistoryEntry, StorageError> &&
        newerRes is Ok<HostsHistoryEntry, StorageError>) {
      return (olderRes.value, newerRes.value);
    }
    throw StateError('Failed to seed history snapshots.');
  });
  if (seeded == null) {
    throw StateError('Failed to seed history snapshots.');
  }
  return seeded;
}

String? _previewText(WidgetTester tester) {
  final editor = tester.widget<CodeEditor>(
    find.byKey(const Key('history_preview_editor')),
  );
  return editor.controller?.text;
}

void main() {
  testWidgets('empty state renders history_empty_notice', (
    WidgetTester tester,
  ) async {
    _configureDesktopViewport(tester);
    final harness = await _createHarness(tester);
    final controller = SwitchHostsController(services: harness.services);
    addTearDown(controller.dispose);

    await tester.pumpWidget(_HistoryTestHost(controller: controller));
    await tester.runAsync(controller.initialize);
    await tester.pump();

    await _openDialog(tester);
    await _pumpUntil(
      tester,
      () => find.byKey(const Key('history_empty_notice')).evaluate().isNotEmpty,
    );

    expect(find.byKey(const Key('history_dialog')), findsOneWidget);
    expect(find.byKey(const Key('history_empty_notice')), findsOneWidget);
    expect(find.byKey(const Key('history_list')), findsNothing);

    final clearBtn = tester.widget<TextButton>(
      find.byKey(const Key('history_clear_button')),
    );
    final restoreBtn = tester.widget<FilledButton>(
      find.byKey(const Key('history_restore_button')),
    );
    expect(clearBtn.onPressed, isNull);
    expect(restoreBtn.onPressed, isNull);
  });

  testWidgets(
    'lists newest first, switches preview, and restores selected snapshot to disk',
    (WidgetTester tester) async {
      _configureDesktopViewport(tester);
      var clockMs = 1700000000000;
      final harness = await _createHarness(
        tester,
        nowMs: () => clockMs,
      );
      await tester.runAsync(() async {
        await harness.services.configService.update(
          (AppConfigs c) => c.copyWith(writeMode: WriteMode.overwrite),
        );
      });
      final (older, newer) = await _seedTwoSnapshots(
        tester,
        harness.services,
        (int value) => clockMs = value,
      );

      final controller = SwitchHostsController(services: harness.services);
      addTearDown(controller.dispose);

      await tester.pumpWidget(_HistoryTestHost(controller: controller));
      await tester.runAsync(controller.initialize);
      await tester.pump();

      await _openDialog(tester);
      await _pumpUntil(
        tester,
        () => find.byKey(const Key('history_list')).evaluate().isNotEmpty,
      );

      final newerKey = Key('history_entry_${newer.id.value}');
      final olderKey = Key('history_entry_${older.id.value}');
      expect(find.byKey(newerKey), findsOneWidget);
      expect(find.byKey(olderKey), findsOneWidget);
      expect(
        tester.getTopLeft(find.byKey(newerKey)).dy,
        lessThan(tester.getTopLeft(find.byKey(olderKey)).dy),
      );
      expect(_previewText(tester), equals(newer.content));

      await tester.tap(find.byKey(olderKey));
      await tester.pump(const Duration(milliseconds: 50));
      expect(_previewText(tester), equals(older.content));

      await tester.tap(find.byKey(const Key('history_restore_button')));
      await _pumpUntil(
        tester,
        () =>
            !controller.state.applying &&
            find.byKey(const Key('history_dialog')).evaluate().isEmpty,
      );
      await tester.pump(const Duration(milliseconds: 300));

      var written = '';
      await tester.runAsync(() async {
        written = await harness.hostsFile.readAsString();
      });
      expect(written, equals(older.content));
    },
  );

  testWidgets(
    'deletes snapshot from list and disk and persists history limit dropdown',
    (WidgetTester tester) async {
      _configureDesktopViewport(tester);
      var clockMs = 1700000000000;
      final harness = await _createHarness(
        tester,
        nowMs: () => clockMs,
      );
      final (older, newer) = await _seedTwoSnapshots(
        tester,
        harness.services,
        (int value) => clockMs = value,
      );

      final controller = SwitchHostsController(services: harness.services);
      addTearDown(controller.dispose);

      await tester.pumpWidget(_HistoryTestHost(controller: controller));
      await tester.runAsync(controller.initialize);
      await tester.pump();

      await _openDialog(tester);
      await _pumpUntil(
        tester,
        () => find.byKey(const Key('history_list')).evaluate().isNotEmpty,
      );

      await tester.tap(find.byKey(Key('history_delete_${newer.id.value}')));
      await _pumpUntil(
        tester,
        () =>
            find
                .byKey(Key('history_entry_${newer.id.value}'))
                .evaluate()
                .isEmpty &&
            _previewText(tester) == older.content,
      );

      expect(find.byKey(Key('history_entry_${newer.id.value}')), findsNothing);
      expect(find.byKey(Key('history_entry_${older.id.value}')), findsOneWidget);

      final remainingRes = await tester.runAsync(
        () => harness.services.historyService.getHistoryList(),
      );
      expect(remainingRes, isA<Ok<List<HostsHistoryEntry>, StorageError>>());
      if (remainingRes is Ok<List<HostsHistoryEntry>, StorageError>) {
        expect(
          remainingRes.value.map((HostsHistoryEntry e) => e.id).toList(),
          equals(<HistoryId>[older.id]),
        );
      }

      await tester.tap(find.byKey(const Key('history_limit_dropdown')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('100').last);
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
        if (persistedConfig?.historyLimit == 100) break;
      }
      expect(persistedConfig?.historyLimit, equals(100));

      await tester.tap(find.byKey(const Key('history_clear_button')));
      await _pumpUntil(
        tester,
        () =>
            find.byKey(const Key('history_empty_notice')).evaluate().isNotEmpty,
      );
      expect(find.byKey(const Key('history_empty_notice')), findsOneWidget);
    },
  );
}
