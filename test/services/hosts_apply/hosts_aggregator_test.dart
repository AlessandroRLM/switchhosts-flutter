import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:switchhosts_flutter/src/data/config/config.dart';
import 'package:switchhosts_flutter/src/data/hosts/hosts.dart';
import 'package:switchhosts_flutter/src/data/storage/storage.dart';
import 'package:switchhosts_flutter/src/domain/hosts_text/hosts_normalize.dart';
import 'package:switchhosts_flutter/src/domain/models/models.dart';
import 'package:switchhosts_flutter/src/services/hosts_apply/hosts_apply.dart';

Future<Directory> _createTempRoot(String prefix) async {
  final dir = await Directory.systemTemp.createTemp(prefix);
  addTearDown(() async {
    try {
      if (dir.existsSync()) {
        await dir.delete(recursive: true);
      }
    } on FileSystemException {
      // Ignore cleanup failures in test teardown.
    }
  });
  return dir;
}

Future<({
  HostsDataService hostsData,
  ConfigService configService,
  HostsAggregator aggregator,
})>
_createFixture(String prefix) async {
  final root = await _createTempRoot(prefix);
  final repo = JsonStorageRepository(StoragePaths.under(root));
  final hostsData = HostsDataService(repo);
  final configService = ConfigService(repo);
  final aggregator = HostsAggregator(
    hostsData: hostsData,
    configService: configService,
  );
  return (
    hostsData: hostsData,
    configService: configService,
    aggregator: aggregator,
  );
}

void main() {
  group('HostsAggregator', () {
    test('returns normalized content for local, remote, and missing entries', () async {
      final f = await _createFixture('swh_agg_basic_');
      final list = <HostItem>[
        LocalHostItem(id: HostId('local-1'), title: 'Local', on: true),
        RemoteHostItem(
          id: HostId('remote-1'),
          title: 'Remote',
          on: true,
          url: 'https://example.test/hosts',
        ),
      ];
      expect((await f.hostsData.setList(list)).isOk, isTrue);
      expect(
        (await f.hostsData.setContent(
          HostId('local-1'),
          '127.0.0.1 a.test\r\n127.0.0.1 b.test',
        )).isOk,
        isTrue,
      );
      expect(
        (await f.hostsData.setContent(
          HostId('remote-1'),
          '2.2.2.2 remote.test\r\n',
        )).isOk,
        isTrue,
      );
      expect(
        (await f.hostsData.setContent(
          HostId('orphan-1'),
          '3.3.3.3 orphan.test\r\n',
        )).isOk,
        isTrue,
      );

      expect(
        (await f.aggregator.getContentOfHost(HostId('local-1'))).valueOrNull,
        '127.0.0.1 a.test\n127.0.0.1 b.test',
      );
      expect(
        (await f.aggregator.getContentOfHost(HostId('remote-1'))).valueOrNull,
        '2.2.2.2 remote.test\n',
      );
      expect(
        (await f.aggregator.getContentOfHost(HostId('orphan-1'))).valueOrNull,
        '3.3.3.3 orphan.test\n',
      );
      expect(
        (await f.aggregator.getContentOfHost(HostId('unknown'))).valueOrNull,
        '',
      );
    });

    test('aggregates group members including disabled items and keeps slot for missing ids', () async {
      final f = await _createFixture('swh_agg_group_');
      final list = <HostItem>[
        LocalHostItem(id: HostId('l1'), title: 'First', on: false),
        LocalHostItem(id: HostId('l2'), title: 'Second', on: true),
        GroupHostItem(
          id: HostId('g1'),
          title: 'Bundle',
          on: true,
          include: <HostId>[HostId('l1'), HostId('missing'), HostId('l2')],
        ),
      ];
      expect((await f.hostsData.setList(list)).isOk, isTrue);
      expect(
        (await f.hostsData.setContent(HostId('l1'), '1.1.1.1 one.test')).isOk,
        isTrue,
      );
      expect(
        (await f.hostsData.setContent(HostId('l2'), '2.2.2.2 two.test')).isOk,
        isTrue,
      );

      final groupContent =
          (await f.aggregator.getContentOfHost(HostId('g1'))).valueOrNull;
      expect(
        groupContent,
        '# file: First\n1.1.1.1 one.test\n\n\n\n# file: Second\n2.2.2.2 two.test',
      );
    });

    test('resolves repeated diamond references while breaking cycles', () async {
      final f = await _createFixture('swh_agg_cycle_');
      final list = <HostItem>[
        LocalHostItem(id: HostId('leaf'), title: 'Leaf', on: false),
        GroupHostItem(
          id: HostId('g-diamond'),
          title: 'Diamond',
          on: true,
          include: <HostId>[HostId('leaf'), HostId('leaf')],
        ),
        GroupHostItem(
          id: HostId('g-a'),
          title: 'Group A',
          on: false,
          include: <HostId>[HostId('g-b'), HostId('leaf')],
        ),
        GroupHostItem(
          id: HostId('g-b'),
          title: 'Group B',
          on: false,
          include: <HostId>[HostId('g-a')],
        ),
      ];
      expect((await f.hostsData.setList(list)).isOk, isTrue);
      expect(
        (await f.hostsData.setContent(HostId('leaf'), '10.0.0.1 leaf.test'))
            .isOk,
        isTrue,
      );

      expect(
        (await f.aggregator.getContentOfHost(HostId('g-diamond'))).valueOrNull,
        '# file: Leaf\n10.0.0.1 leaf.test\n\n# file: Leaf\n10.0.0.1 leaf.test',
      );
      expect(
        (await f.aggregator.getContentOfHost(HostId('g-a'))).valueOrNull,
        '# file: Group B\n# file: Group A\n\n\n# file: Leaf\n10.0.0.1 leaf.test',
      );
    });

    test('handles folder aggregation and multi_chose_folder_switch_all rule', () async {
      final f = await _createFixture('swh_agg_folder_');
      final list = <HostItem>[
        FolderHostItem(
          id: HostId('f-multi'),
          title: 'Multi Folder',
          on: true,
          folderMode: FolderMode.multiple,
          children: <HostItem>[
            LocalHostItem(id: HostId('c1'), title: 'Child 1', on: false),
            LocalHostItem(id: HostId('c2'), title: 'Child 2', on: true),
          ],
        ),
        FolderHostItem(
          id: HostId('f-single'),
          title: 'Single Folder',
          on: true,
          folderMode: FolderMode.single,
          children: <HostItem>[
            LocalHostItem(id: HostId('s1'), title: 'Single Child', on: true),
          ],
        ),
      ];
      expect((await f.hostsData.setList(list)).isOk, isTrue);
      expect(
        (await f.hostsData.setContent(HostId('c1'), '1.1.1.1 c1.test')).isOk,
        isTrue,
      );
      expect(
        (await f.hostsData.setContent(HostId('c2'), '2.2.2.2 c2.test')).isOk,
        isTrue,
      );
      expect(
        (await f.hostsData.setContent(HostId('s1'), '3.3.3.3 s1.test')).isOk,
        isTrue,
      );

      expect(
        (await f.aggregator.getContentOfHost(HostId('f-multi'))).valueOrNull,
        '# file: Child 1\n1.1.1.1 c1.test\n\n# file: Child 2\n2.2.2.2 c2.test',
      );

      expect(
        (await f.configService.update(
          (cfg) => cfg.copyWith(multiChoseFolderSwitchAll: true),
        )).isOk,
        isTrue,
      );

      expect(
        (await f.aggregator.getContentOfHost(HostId('f-multi'))).valueOrNull,
        '',
      );
      expect(
        (await f.aggregator.getContentOfHost(HostId('f-single'))).valueOrNull,
        '# file: Single Child\n3.3.3.3 s1.test',
      );
    });

    test('aggregateActiveHosts joins active flattened entries and removes duplicates when configured', () async {
      final f = await _createFixture('swh_agg_active_');
      final list = <HostItem>[
        LocalHostItem(id: HostId('a'), title: 'A', on: true),
        LocalHostItem(id: HostId('b'), title: 'B', on: false),
        FolderHostItem(
          id: HostId('folder'),
          title: 'Folder',
          on: false,
          children: <HostItem>[
            LocalHostItem(id: HostId('c'), title: 'C', on: true),
          ],
        ),
      ];
      expect((await f.hostsData.setList(list)).isOk, isTrue);
      expect(
        (await f.hostsData.setContent(HostId('a'), '1.1.1.1 dup.test')).isOk,
        isTrue,
      );
      expect(
        (await f.hostsData.setContent(HostId('b'), '9.9.9.9 off.test')).isOk,
        isTrue,
      );
      expect(
        (await f.hostsData.setContent(
          HostId('c'),
          '2.2.2.2 dup.test\n3.3.3.3 uniq.test',
        )).isOk,
        isTrue,
      );

      expect(
        (await f.aggregator.aggregateActiveHosts(list)).valueOrNull,
        '1.1.1.1 dup.test\n\n2.2.2.2 dup.test\n3.3.3.3 uniq.test',
      );

      expect(
        (await f.configService.update(
          (cfg) => cfg.copyWith(removeDuplicateRecords: true),
        )).isOk,
        isTrue,
      );

      expect(
        (await f.aggregator.aggregateActiveHosts(list)).valueOrNull,
        '1.1.1.1 dup.test\n\n# invalid hosts (repeated): 2.2.2.2 dup.test\n3.3.3.3 uniq.test',
      );
    });

    test('offloads deduplication above threshold via Isolate.run identically', () async {
      final f = await _createFixture('swh_agg_isolate_');
      final buf = StringBuffer();
      for (var i = 0; i < 2500; i += 1) {
        buf.writeln('127.0.0.1 host-${i.toString().padLeft(4, '0')}.example.test');
      }
      buf.writeln('10.0.0.1 host-0001.example.test');
      final largeContent = buf.toString();
      expect(largeContent.length, greaterThan(kIsolateOffloadThresholdChars));

      final list = <HostItem>[
        LocalHostItem(id: HostId('large'), title: 'Large', on: true),
      ];
      expect((await f.hostsData.setList(list)).isOk, isTrue);
      expect(
        (await f.hostsData.setContent(HostId('large'), largeContent)).isOk,
        isTrue,
      );
      expect(
        (await f.configService.update(
          (cfg) => cfg.copyWith(removeDuplicateRecords: true),
        )).isOk,
        isTrue,
      );

      final offloaded = (await f.aggregator.aggregateActiveHosts(list)).valueOrNull;
      final expected = normalizeHosts(
        largeContent,
        options: const NormalizeOptions(removeDuplicateRecords: true, eol: '\n'),
      );
      expect(offloaded, equals(expected));
    });
  });
}
