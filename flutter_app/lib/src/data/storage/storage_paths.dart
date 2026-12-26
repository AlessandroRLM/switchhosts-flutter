import 'dart:io';

import '../../domain/models/result.dart';
import 'storage_error.dart';

const String kDataDirEnvVar = 'SWITCHHOSTS_DATA_DIR';
const String kDefaultDataDirName = '.SwitchHosts';

String joinStoragePath(String base, String segment) {
  final sep = Platform.pathSeparator;
  if (base.endsWith(sep)) {
    return '$base$segment';
  }
  return '$base$sep$segment';
}

final class StoragePaths {
  const StoragePaths._({
    required this.root,
    required this.manifestFile,
    required this.trashcanFile,
    required this.entriesDir,
    required this.internalDir,
    required this.configFile,
    required this.stateFile,
    required this.historiesDir,
  });

  final Directory root;
  final File manifestFile;
  final File trashcanFile;
  final Directory entriesDir;
  final Directory internalDir;
  final File configFile;
  final File stateFile;
  final Directory historiesDir;

  factory StoragePaths.under(Directory root) {
    final rootPath = root.path;
    final entriesDir = Directory(joinStoragePath(rootPath, 'entries'));
    final internalDir = Directory(joinStoragePath(rootPath, 'internal'));
    return StoragePaths._(
      root: root,
      manifestFile: File(joinStoragePath(rootPath, 'manifest.json')),
      trashcanFile: File(joinStoragePath(rootPath, 'trashcan.json')),
      entriesDir: entriesDir,
      internalDir: internalDir,
      configFile: File(joinStoragePath(internalDir.path, 'config.json')),
      stateFile: File(joinStoragePath(internalDir.path, 'state.json')),
      historiesDir: Directory(joinStoragePath(internalDir.path, 'histories')),
    );
  }

  static Result<StoragePaths, StorageError> resolveDefault({
    Map<String, String>? environment,
  }) {
    final env = environment ?? Platform.environment;
    final override = env[kDataDirEnvVar];
    if (override != null && override.trim().isNotEmpty) {
      return Ok<StoragePaths, StorageError>(
        StoragePaths.under(Directory(override.trim())),
      );
    }

    final home = env['HOME'];
    if (home == null || home.trim().isEmpty) {
      return const Err<StoragePaths, StorageError>(StorageHomeDirNotFound());
    }
    return Ok<StoragePaths, StorageError>(
      StoragePaths.under(
        Directory(joinStoragePath(home.trim(), kDefaultDataDirName)),
      ),
    );
  }

  Future<Result<void, StorageError>> ensureDirs() async {
    final dirs = <Directory>[root, entriesDir, internalDir, historiesDir];
    for (final dir in dirs) {
      try {
        await dir.create(recursive: true);
      } on FileSystemException catch (e) {
        return Err<void, StorageError>(
          StorageIoError(path: dir.path, reason: _formatFsError(e)),
        );
      }
    }
    return const Ok<void, StorageError>(null);
  }

  Future<int> cleanupTmpFiles() async {
    final dirs = <Directory>[root, entriesDir, internalDir, historiesDir];
    var removed = 0;
    for (final dir in dirs) {
      try {
        if (!await dir.exists()) continue;
        await for (final entity in dir.list(followLinks: false)) {
          if (entity is File && entity.path.endsWith('.tmp')) {
            try {
              await entity.delete();
              removed++;
            } on FileSystemException {
              // Best-effort cleanup ignores disappearing or locked temp files.
            }
          }
        }
      } on FileSystemException {
        // Best-effort cleanup skips unreadable directories.
      }
    }
    return removed;
  }
}

String _formatFsError(FileSystemException e) {
  final osError = e.osError;
  if (osError != null && osError.message.isNotEmpty) {
    return '${e.message} (${osError.message})';
  }
  return e.message;
}
