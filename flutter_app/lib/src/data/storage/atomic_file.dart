import 'dart:convert';
import 'dart:io';

import '../../domain/models/result.dart';
import 'storage_error.dart';

int _tmpWriteSequence = 0;

File tmpSiblingFor(File target) => File('${target.path}.tmp');

File _uniqueTmpSiblingFor(File target) {
  _tmpWriteSequence += 1;
  return File('${target.path}.$pid.$_tmpWriteSequence.tmp');
}

Future<Result<void, StorageError>> atomicWriteString(
  File target,
  String contents,
) async {
  final parent = target.parent;
  try {
    if (!await parent.exists()) {
      await parent.create(recursive: true);
    }
  } on FileSystemException catch (e) {
    return Err<void, StorageError>(
      StorageIoError(path: parent.path, reason: _formatFsError(e)),
    );
  }

  final tmp = _uniqueTmpSiblingFor(target);
  try {
    await tmp.writeAsString(contents, encoding: utf8, flush: true);
  } on FileSystemException catch (e) {
    return Err<void, StorageError>(
      StorageIoError(path: tmp.path, reason: _formatFsError(e)),
    );
  }

  try {
    await tmp.rename(target.path);
  } on FileSystemException catch (e) {
    return Err<void, StorageError>(
      StorageIoError(path: target.path, reason: _formatFsError(e)),
    );
  }

  return const Ok<void, StorageError>(null);
}

Future<Result<String?, StorageError>> readStringIfExists(File file) async {
  final bool exists;
  try {
    exists = await file.exists();
  } on FileSystemException catch (e) {
    return Err<String?, StorageError>(
      StorageIoError(path: file.path, reason: _formatFsError(e)),
    );
  }
  if (!exists) {
    return const Ok<String?, StorageError>(null);
  }

  final List<int> bytes;
  try {
    bytes = await file.readAsBytes();
  } on PathNotFoundException {
    return const Ok<String?, StorageError>(null);
  } on FileSystemException catch (e) {
    return Err<String?, StorageError>(
      StorageIoError(path: file.path, reason: _formatFsError(e)),
    );
  }

  try {
    return Ok<String?, StorageError>(utf8.decode(bytes));
  } on FormatException catch (e) {
    return Err<String?, StorageError>(
      StorageParseError(path: file.path, reason: e.message),
    );
  }
}

Future<Result<void, StorageError>> deleteFileIfExists(File file) async {
  try {
    await file.delete();
    return const Ok<void, StorageError>(null);
  } on PathNotFoundException {
    return const Ok<void, StorageError>(null);
  } on FileSystemException catch (e) {
    return Err<void, StorageError>(
      StorageIoError(path: file.path, reason: _formatFsError(e)),
    );
  }
}

String _formatFsError(FileSystemException e) {
  final osError = e.osError;
  if (osError != null && osError.message.isNotEmpty) {
    return '${e.message} (${osError.message})';
  }
  return e.message;
}
