import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:switchhosts_flutter/src/data/hosts/hosts_data_service.dart';
import 'package:switchhosts_flutter/src/data/storage/storage.dart';
import 'package:switchhosts_flutter/src/domain/find/find_positions.dart';
import 'package:switchhosts_flutter/src/domain/models/models.dart';
import 'package:switchhosts_flutter/src/services/find/find.dart';

void main() {
  Future<({
    Directory tempDir,
    StoragePaths paths,
    HostsDataService hostsData,
    FindReplaceService service,
  })> createEnv() async {
    final tempDir = await Directory.systemTemp.createTemp('swh_find_svc_test_');
    addTearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });
    final paths = StoragePaths.under(tempDir);
    await paths.ensureDirs();
    final repo = JsonStorageRepository(paths);
    final hostsData = HostsDataService(repo);
    final service = FindReplaceService(
      paths: paths,
      hostsDataService: hostsData,
    );
    return (
      tempDir: tempDir,
      paths: paths,
      hostsData: hostsData,
      service: service,
    );
  }

  group('FindOptions / history models JSON', () {
    test('FindOptions round-trips and validates types', () {
      const options = FindOptions(isRegExp: true, isIgnoreCase: false);
      expect(FindOptions.tryFromJson(options.toJson()), equals(options));
      expect(
        FindOptions.tryFromJson(<String, Object?>{}),
        equals(const FindOptions()),
      );
      expect(
        FindOptions.tryFromJson(<String, Object?>{'is_regexp': 'yes'}),
        isNull,
      );
      expect(FindOptions.tryFromJson('invalid'), isNull);
    });

    test('FindHistoryEntry round-trips flat and nested options', () {
      const entry = FindHistoryEntry(
        value: 'api.example.com',
        options: FindOptions(isRegExp: true, isIgnoreCase: false),
      );
      expect(FindHistoryEntry.tryFromJson(entry.toJson()), equals(entry));
      expect(
        FindHistoryEntry.tryFromJson(<String, Object?>{
          'value': 'api.example.com',
          'options': <String, Object?>{
            'is_regexp': true,
            'is_ignore_case': false,
          },
        }),
        equals(entry),
      );
      expect(
        FindHistoryEntry.tryFromJson(<String, Object?>{'value': 123}),
        isNull,
      );
      expect(
        FindHistoryEntry.tryFromJson(<String, Object?>{
          'value': 'ok',
          'is_ignore_case': 1,
        }),
        isNull,
      );
    });

    test('ReplaceHistoryEntry parses object and legacy string entries', () {
      const entry = ReplaceHistoryEntry(value: 'prod.example.com');
      expect(ReplaceHistoryEntry.tryFromJson(entry.toJson()), equals(entry));
      expect(ReplaceHistoryEntry.tryFromJson('prod.example.com'), equals(entry));
      expect(ReplaceHistoryEntry.tryFromJson(42), isNull);
      expect(
        ReplaceHistoryEntry.tryFromJson(<String, Object?>{'value': null}),
        isNull,
      );
    });
  });

  group('replaceMatchAt & replaceAllMatches', () {
    test('replaces a single match and clamps out-of-range coordinates', () {
      const content = '127.0.0.1 alpha.local\n127.0.0.2 alpha.local\n';
      final positions = findPositionsInContent(content, RegExp('alpha'));
      expect(positions.length, equals(2));

      expect(
        replaceMatchAt(content, positions[0], 'beta'),
        equals('127.0.0.1 beta.local\n127.0.0.2 alpha.local\n'),
      );
      expect(
        replaceMatchAt(content, positions[1], 'gamma'),
        equals('127.0.0.1 alpha.local\n127.0.0.2 gamma.local\n'),
      );

      const outOfBounds = FindPosition(
        start: -5,
        end: 999,
        before: '',
        match: 'abc',
        after: '',
        line: 1,
        linePos: 0,
        endLine: 1,
        endLinePos: 3,
      );
      expect(replaceMatchAt('abc', outOfBounds, 'xyz'), equals('xyz'));
    });

    test('replaces multiple matches on same line and across lines', () {
      const content = 'foo bar foo\nbaz foo\nqux';
      final positions = findPositionsInContent(content, RegExp('foo'));
      expect(positions.length, equals(3));

      expect(
        replaceAllMatches(content, positions, 'longer_word'),
        equals('longer_word bar longer_word\nbaz longer_word\nqux'),
      );
      expect(
        replaceAllMatches(content, positions, 'x'),
        equals('x bar x\nbaz x\nqux'),
      );
      expect(
        replaceAllMatches(content, const <FindPosition>[], 'x'),
        equals(content),
      );
    });
  });

  group('FindReplaceService.findBy', () {
    test('returns empty list for empty keyword', () async {
      final env = await createEnv();
      final result = await env.service.findBy('', const FindOptions());
      expect(result, equals(const Ok<List<FindHostMatch>, String>(<FindHostMatch>[])));
    });

    test('matches plain text with escaped metacharacters', () async {
      final env = await createEnv();
      final localId = HostId('local_1');
      await env.hostsData.setList(<HostItem>[
        LocalHostItem(id: localId, title: 'Dev', on: true),
      ]);
      await env.hostsData.setContent(
        localId,
        '127.0.0.1 dev.local\n127x0x0x1 other.local\n',
      );

      final result = await env.service.findBy('127.0.0.1', const FindOptions());
      expect(result, isA<Ok<List<FindHostMatch>, String>>());
      final matches = switch (result) {
        Ok<List<FindHostMatch>, String>(:final value) => value,
        Err<List<FindHostMatch>, String>() => const <FindHostMatch>[],
      };
      expect(matches.length, equals(1));
      expect(matches[0].positions.length, equals(1));
      expect(matches[0].positions[0].match, equals('127.0.0.1'));
      expect(matches[0].splitters.length, equals(1));
    });

    test('respects case sensitivity and regex options', () async {
      final env = await createEnv();
      final localId = HostId('local_case');
      await env.hostsData.setList(<HostItem>[
        LocalHostItem(id: localId, title: 'Case', on: false),
      ]);
      await env.hostsData.setContent(
        localId,
        '10.0.0.1 App.Local\n10.0.0.2 app.local\n10.0.0.3 api.local\n',
      );

      final insensitive = await env.service.findBy(
        'app',
        const FindOptions(),
      );
      expect(insensitive.valueOrNull?.single.positions.length, equals(2));

      final sensitive = await env.service.findBy(
        'app',
        const FindOptions(isIgnoreCase: false),
      );
      expect(sensitive.valueOrNull?.single.positions.length, equals(1));
      expect(
        sensitive.valueOrNull?.single.positions[0].match,
        equals('app'),
      );

      final regex = await env.service.findBy(
        r'ap[pi]\.local',
        const FindOptions(isRegExp: true),
      );
      expect(regex.valueOrNull?.single.positions.length, equals(3));
    });

    test('returns Err for invalid regex pattern', () async {
      final env = await createEnv();
      final result = await env.service.findBy(
        '[unclosed',
        const FindOptions(isRegExp: true),
      );
      expect(result, isA<Err<List<FindHostMatch>, String>>());
      expect(result.errorOrNull, isNotEmpty);
    });

    test('skips groups and folders, descends into children, marks editability',
        () async {
      final env = await createEnv();
      final localTop = HostId('local_top');
      final localChild = HostId('local_child');
      final remoteId = HostId('remote_1');
      final groupId = HostId('group_1');
      final folderId = HostId('folder_1');

      await env.hostsData.setList(<HostItem>[
        LocalHostItem(id: localTop, title: 'Top Local', on: true),
        GroupHostItem(
          id: groupId,
          title: 'Target Group',
          on: false,
          include: <HostId>[localTop],
        ),
        FolderHostItem(
          id: folderId,
          title: 'Target Folder',
          on: false,
          children: <HostItem>[
            LocalHostItem(id: localChild, title: 'Nested Local', on: false),
            RemoteHostItem(
              id: remoteId,
              title: 'Nested Remote',
              on: false,
              url: 'https://example.com/hosts',
            ),
          ],
        ),
      ]);

      await env.hostsData.setContent(localTop, '127.0.0.1 target.test\n');
      await env.hostsData.setContent(groupId, '127.0.0.1 target.test\n');
      await env.hostsData.setContent(folderId, '127.0.0.1 target.test\n');
      await env.hostsData.setContent(localChild, '127.0.0.2 target.test\n');
      await env.hostsData.setContent(remoteId, '10.0.0.1 target.test\n');

      final result = await env.service.findBy('target', const FindOptions());
      final matches = switch (result) {
        Ok<List<FindHostMatch>, String>(:final value) => value,
        Err<List<FindHostMatch>, String>() => const <FindHostMatch>[],
      };

      expect(matches.length, equals(3));
      expect(
        matches.map((FindHostMatch m) => m.itemId).toList(),
        equals(<HostId>[localTop, localChild, remoteId]),
      );
      expect(matches[0].isEditable, isTrue);
      expect(matches[0].itemType, equals('local'));
      expect(matches[1].isEditable, isTrue);
      expect(matches[1].itemType, equals('local'));
      expect(matches[2].isEditable, isFalse);
      expect(matches[2].itemType, equals('remote'));
    });
  });

  group('FindReplaceService history persistence', () {
    test('deduplicates, keeps newest last, caps at 20, persists and clears',
        () async {
      final env = await createEnv();

      for (var i = 1; i <= 25; i += 1) {
        await env.service.addFindHistory(
          FindHistoryEntry(
            value: 'term_$i',
            options: FindOptions(
              isRegExp: i.isEven,
              isIgnoreCase: i % 3 != 0,
            ),
          ),
        );
      }

      // Duplicate entry should move to the end with updated options.
      final afterDedup = await env.service.addFindHistory(
        const FindHistoryEntry(
          value: 'term_10',
          options: FindOptions(isIgnoreCase: false),
        ),
      );

      expect(afterDedup.length, equals(FindReplaceService.maxHistoryLength));
      expect(afterDedup.first.value, equals('term_6'));
      expect(afterDedup.last.value, equals('term_10'));
      expect(afterDedup.last.options.isIgnoreCase, isFalse);
      expect(
        afterDedup.where((FindHistoryEntry e) => e.value == 'term_10').length,
        equals(1),
      );

      // Fresh service instance reads from disk.
      final reloaded = FindReplaceService(
        paths: env.paths,
        hostsDataService: env.hostsData,
      );
      expect(await reloaded.getFindHistory(), equals(afterDedup));

      await reloaded.clearFindHistory();
      expect(await reloaded.getFindHistory(), isEmpty);
    });

    test('replace history deduplicates, caps at 20, persists and clears',
        () async {
      final env = await createEnv();

      for (var i = 1; i <= 22; i += 1) {
        await env.service.addReplaceHistory('repl_$i');
      }
      final afterDedup = await env.service.addReplaceHistory('repl_5');

      expect(afterDedup.length, equals(FindReplaceService.maxHistoryLength));
      expect(afterDedup.first.value, equals('repl_3'));
      expect(afterDedup.last.value, equals('repl_5'));
      expect(
        afterDedup.where((ReplaceHistoryEntry e) => e.value == 'repl_5').length,
        equals(1),
      );

      final reloaded = FindReplaceService(
        paths: env.paths,
        hostsDataService: env.hostsData,
      );
      expect(await reloaded.getReplaceHistory(), equals(afterDedup));

      await reloaded.clearReplaceHistory();
      expect(await reloaded.getReplaceHistory(), isEmpty);
    });

    test('returns empty lists when history files contain invalid JSON',
        () async {
      final env = await createEnv();
      await File(
        joinStoragePath(env.paths.internalDir.path, kFindHistoryFileName),
      ).writeAsString('{broken');
      await File(
        joinStoragePath(env.paths.internalDir.path, kReplaceHistoryFileName),
      ).writeAsString('not-an-array');

      expect(await env.service.getFindHistory(), isEmpty);
      expect(await env.service.getReplaceHistory(), isEmpty);
    });

    test('offloads large multi-host find via Isolate.run with exact parity',
        () async {
      final env = await createEnv();
      final buf = StringBuffer();
      for (var i = 0; i < 2500; i += 1) {
        buf.writeln('0.0.0.1 large-${i.toString().padLeft(4, '0')}.test');
      }
      final largeContent = buf.toString();

      await env.hostsData.setList(<HostItem>[
        LocalHostItem(id: HostId('big_1'), title: 'Big One', on: false),
      ]);
      await env.hostsData.setContent(HostId('big_1'), largeContent);

      final result = await env.service.findBy(
        r'large-249\d',
        const FindOptions(isRegExp: true),
      );
      expect(result.isOk, isTrue);
      final matches = result.valueOrNull ?? const <FindHostMatch>[];
      expect(matches.length, equals(1));
      expect(matches.first.positions.length, equals(10));
      expect(matches.first.positions.first.match, equals('large-2490'));
      expect(matches.first.positions.first.line, equals(2491));
      expect(matches.first.positions.last.match, equals('large-2499'));
      expect(matches.first.positions.last.line, equals(2500));
    });
  });
}
