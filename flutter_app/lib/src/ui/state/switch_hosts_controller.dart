import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../data/config/config.dart';
import '../../data/hosts/hosts.dart';
import '../../data/storage/storage.dart';
import '../../domain/hosts_text/newlines.dart';
import '../../domain/i18n/i18n.dart';
import '../../domain/models/models.dart';
import '../../domain/tree/hosts_tree_ops.dart';
import '../../services/hosts_apply/hosts_apply.dart';
import '../../services/remote/remote.dart';
import 'app_services.dart';
import 'switch_hosts_state.dart';

final class SwitchHostsController extends ChangeNotifier {
  SwitchHostsController({SwitchHostsServices? services})
    : _services = services ?? SwitchHostsServices.createDefault();

  final SwitchHostsServices _services;
  SwitchHostsState _state = SwitchHostsState();
  int _idCounter = 0;
  bool _disposed = false;
  Future<void> _configWriteQueue = Future<void>.value();

  SwitchHostsState get state => _state;

  StoragePaths get storagePaths => _services.paths;

  HostsDataService get hostsDataService => _services.hostsDataService;

  HostId generateHostId(String prefix) {
    _idCounter += 1;
    return HostId(
      '${prefix}_${DateTime.now().microsecondsSinceEpoch}_$_idCounter',
    );
  }

  void _emit(SwitchHostsState next) {
    if (_disposed) return;
    _state = next;
    notifyListeners();
  }

  Future<void> _enqueueConfigUpdate(
    AppConfigs Function(AppConfigs current) transform, {
    bool syncConfigState = false,
  }) {
    final nextFuture = _configWriteQueue.then((_) async {
      final updatedRes = await _services.configService.update(transform);
      if (syncConfigState && updatedRes is Ok<ConfigUpdateResult, StorageError>) {
        _emit(_state.copyWith(configs: updatedRes.value.config));
      }
    });
    _configWriteQueue = nextFuture.catchError((Object _) {});
    return nextFuture;
  }

  Future<void> initialize() async {
    _emit(_state.copyWith(loading: true, clearErrorMessage: true));
    await _services.paths.ensureDirs();
    await _services.paths.cleanupTmpFiles();

    final configsResult = await _services.configService.getAll();
    final configs = switch (configsResult) {
      Ok<AppConfigs, StorageError>(:final value) => value,
      Err<AppConfigs, StorageError>() => const AppConfigs(),
    };

    final basicResult = await _services.storage.loadBasicData();
    final (hostsList, trashcan, loadError) = switch (basicResult) {
      Ok<HostsBasicData, StorageError>(:final value) => (
        value.list,
        value.trashcan,
        null,
      ),
      Err<HostsBasicData, StorageError>(:final error) => (
        const <HostItem>[],
        const <TrashcanEntry>[],
        error.message,
      ),
    };

    final sysResult = await _services.systemHostsService.getSystemHosts();
    final sysContent = switch (sysResult) {
      Ok<String, HostsApplyError>(:final value) => value,
      Err<String, HostsApplyError>() => '',
    };

    final locale = resolveLocale(configs.locale);
    _emit(
      SwitchHostsState(
        loading: false,
        configs: configs,
        i18n: SwitchHostsI18n(locale),
        hostsList: hostsList,
        trashcan: trashcan,
        selectedTarget: const SystemHostsTarget(),
        editorContent: sysContent,
        editorRevision: _state.editorRevision + 1,
        isReadOnly: true,
        leftPanelVisible: configs.leftPanelShow,
        leftPanelWidth: configs.leftPanelWidth.toDouble().clamp(180, 520),
        errorMessage: loadError,
      ),
    );
  }

  Future<void> selectSystemHosts() async {
    final sysResult = await _services.systemHostsService.getSystemHosts();
    final content = switch (sysResult) {
      Ok<String, HostsApplyError>(:final value) => value,
      Err<String, HostsApplyError>(:final error) => '# ${error.message}',
    };
    _emit(
      _state.copyWith(
        selectedTarget: const SystemHostsTarget(),
        editorContent: content,
        editorRevision: _state.editorRevision + 1,
        isReadOnly: true,
        clearErrorMessage: true,
      ),
    );
  }

  Future<void> selectHost(HostId id) async {
    final item = findItemById(_state.hostsList, id);
    if (item == null) return;

    final readOnly = switch (item) {
      LocalHostItem() => false,
      RemoteHostItem() => true,
      GroupHostItem() => true,
      FolderHostItem() => true,
    };

    final contentResult = await _services.aggregator.getContentOfHost(id);
    final content = switch (contentResult) {
      Ok<String, StorageError>(:final value) => value,
      Err<String, StorageError>() => '',
    };

    _emit(
      _state.copyWith(
        selectedTarget: HostItemTarget(id),
        editorContent: content,
        editorRevision: _state.editorRevision + 1,
        isReadOnly: readOnly,
        clearErrorMessage: true,
      ),
    );
  }

  Future<void> selectTrashcanEntry(HostId id) async {
    final contentResult = await _services.hostsDataService.getContent(id);
    final content = switch (contentResult) {
      Ok<String, StorageError>(:final value) => value,
      Err<String, StorageError>() => '',
    };

    _emit(
      _state.copyWith(
        selectedTarget: TrashcanEntryTarget(id),
        editorContent: content,
        editorRevision: _state.editorRevision + 1,
        isReadOnly: true,
        clearErrorMessage: true,
      ),
    );
  }

  Future<void> saveCurrentContent(String rawContent) async {
    final target = _state.selectedTarget;
    if (target is! HostItemTarget || _state.isReadOnly) return;

    final normalized = normalizeLineEndings(rawContent);
    if (normalized == _state.editorContent) return;

    _emit(_state.copyWith(editorContent: normalized, clearErrorMessage: true));

    final saveRes = await _services.hostsDataService.setContent(
      target.id,
      normalized,
    );
    if (saveRes is Err<void, StorageError>) {
      _emit(_state.copyWith(errorMessage: saveRes.error.message));
      return;
    }

    if (_isAffectingActiveHosts(target.id)) {
      await _applyCurrentList(_state.hostsList);
    }
  }

  Future<bool> updateHostContent(HostId id, String rawContent) async {
    final item = findItemById(_state.hostsList, id);
    if (item is! LocalHostItem) return false;

    final normalized = normalizeLineEndings(rawContent);
    final saveRes = await _services.hostsDataService.setContent(id, normalized);
    if (saveRes is Err<void, StorageError>) {
      _emit(_state.copyWith(errorMessage: saveRes.error.message));
      return false;
    }

    if (_state.selectedTarget == HostItemTarget(id)) {
      _emit(
        _state.copyWith(
          editorContent: normalized,
          editorRevision: _state.editorRevision + 1,
          clearErrorMessage: true,
        ),
      );
    } else {
      _emit(_state.copyWith(clearErrorMessage: true));
      final currentTarget = _state.selectedTarget;
      if (currentTarget is HostItemTarget) {
        final selectedItem = findItemById(_state.hostsList, currentTarget.id);
        final shouldRefreshSelected = switch (selectedItem) {
          GroupHostItem(:final include) => include.contains(id),
          FolderHostItem(:final children) => findItemById(children, id) != null,
          LocalHostItem() || RemoteHostItem() || null => false,
        };
        if (shouldRefreshSelected) {
          await selectHost(currentTarget.id);
        }
      }
    }

    if (_isAffectingActiveHosts(id)) {
      await _applyCurrentList(_state.hostsList);
    }
    return true;
  }

  Future<bool> updateHostItem(HostItem updated) async {
    final existing = findItemById(_state.hostsList, updated.id);
    if (existing == null) return false;

    final updatedList = _replaceItemInTree(_state.hostsList, updated);
    final setRes = await _services.hostsDataService.setList(updatedList);
    if (setRes is Err<void, StorageError>) {
      _emit(_state.copyWith(errorMessage: setRes.error.message));
      return false;
    }

    _emit(_state.copyWith(hostsList: updatedList, clearErrorMessage: true));

    if (_state.selectedTarget == HostItemTarget(updated.id)) {
      await selectHost(updated.id);
    }
    if ((existing.on ?? false) || (updated.on ?? false)) {
      await _applyCurrentList(_state.hostsList);
    }
    return true;
  }

  List<HostItem> _replaceItemInTree(List<HostItem> list, HostItem replacement) {
    return List<HostItem>.unmodifiable(<HostItem>[
      for (final item in list)
        if (item.id == replacement.id)
          replacement
        else if (item is FolderHostItem)
          item.copyWith(
            children: _replaceItemInTree(item.children, replacement),
          )
        else
          item,
    ]);
  }

  Future<void> toggleHost(HostId id, bool targetOn) async {
    final updatedList = setOnStateOfItem(
      _state.hostsList,
      id,
      targetOn,
      defaultChoiceMode: _state.configs.choiceMode,
      multiChoseFolderSwitchAll: _state.configs.multiChoseFolderSwitchAll,
    );

    final setRes = await _services.hostsDataService.setList(updatedList);
    if (setRes is Err<void, StorageError>) {
      _emit(_state.copyWith(errorMessage: setRes.error.message));
      return;
    }

    _emit(_state.copyWith(hostsList: updatedList, clearErrorMessage: true));
    await _applyCurrentList(updatedList);
  }

  Future<HostItem?> createHostItem(
    HostItem item, {
    String initialContent = '',
    bool selectAfterCreate = true,
  }) async {
    final updatedList = <HostItem>[..._state.hostsList, item];
    final setRes = await _services.hostsDataService.setList(updatedList);
    if (setRes is Err<void, StorageError>) {
      _emit(_state.copyWith(errorMessage: setRes.error.message));
      return null;
    }

    if (item is LocalHostItem || item is RemoteHostItem) {
      final contentRes = await _services.hostsDataService.setContent(
        item.id,
        initialContent,
      );
      if (contentRes is Err<void, StorageError>) {
        _emit(_state.copyWith(errorMessage: contentRes.error.message));
        return null;
      }
    }

    _emit(_state.copyWith(hostsList: updatedList, clearErrorMessage: true));
    if (selectAfterCreate) {
      await selectHost(item.id);
    }
    return item;
  }

  Future<HostItem?> addLocalHost({
    required String title,
    String initialContent = '',
  }) {
    _idCounter += 1;
    final id = HostId(
      'local_${DateTime.now().microsecondsSinceEpoch}_$_idCounter',
    );
    return createHostItem(
      LocalHostItem(id: id, title: title, on: false),
      initialContent: initialContent,
    );
  }

  Future<void> reorderHosts(List<HostItem> updatedList) async {
    final setRes = await _services.hostsDataService.setList(updatedList);
    if (setRes is Err<void, StorageError>) {
      _emit(_state.copyWith(errorMessage: setRes.error.message));
      return;
    }
    _emit(_state.copyWith(hostsList: updatedList, clearErrorMessage: true));
  }

  Future<void> toggleFolderOpen(HostId id) async {
    final item = findItemById(_state.hostsList, id);
    if (item is! FolderHostItem) return;
    final nextOpen = !(item.folderOpen ?? true);
    final updatedList = updateOneItem(
      _state.hostsList,
      HostItemPatch(id: id, folderOpen: nextOpen),
    );
    final setRes = await _services.hostsDataService.setList(updatedList);
    if (setRes is Err<void, StorageError>) {
      _emit(_state.copyWith(errorMessage: setRes.error.message));
      return;
    }
    _emit(_state.copyWith(hostsList: updatedList, clearErrorMessage: true));
  }

  Future<void> moveToTrashcan(HostId id) async {
    final res = await _services.hostsDataService.moveItemToTrashcan(id);
    switch (res) {
      case Err<TrashMoveOutcome, StorageError>(:final error):
        _emit(_state.copyWith(errorMessage: error.message));
        return;
      case Ok<TrashMoveOutcome, StorageError>(:final value):
        if (!value.moved) return;
        await _reloadTreeAndTrashcan();
        if (_state.selectedTarget == HostItemTarget(id)) {
          await selectSystemHosts();
        }
        if (value.wasActive) {
          await _applyCurrentList(_state.hostsList);
        }
    }
  }

  Future<void> restoreFromTrashcan(HostId id) async {
    final res = await _services.hostsDataService.restoreItemFromTrashcan(id);
    switch (res) {
      case Err<bool, StorageError>(:final error):
        _emit(_state.copyWith(errorMessage: error.message));
        return;
      case Ok<bool, StorageError>(:final value):
        if (!value) return;
        await _reloadTreeAndTrashcan();
        if (_state.selectedTarget == TrashcanEntryTarget(id)) {
          await selectHost(id);
        }
    }
  }

  Future<void> deleteFromTrashcan(HostId id) async {
    final res = await _services.hostsDataService.deleteItemFromTrashcan(id);
    switch (res) {
      case Err<bool, StorageError>(:final error):
        _emit(_state.copyWith(errorMessage: error.message));
        return;
      case Ok<bool, StorageError>():
        await _reloadTreeAndTrashcan();
        if (_state.selectedTarget == TrashcanEntryTarget(id)) {
          await selectSystemHosts();
        }
    }
  }

  Future<void> clearTrashcan() async {
    final res = await _services.hostsDataService.clearTrashcan();
    if (res is Err<bool, StorageError>) {
      _emit(_state.copyWith(errorMessage: res.error.message));
      return;
    }
    await _reloadTreeAndTrashcan();
    if (_state.selectedTarget is TrashcanEntryTarget) {
      await selectSystemHosts();
    }
  }

  Future<void> refreshRemoteHost(HostId id) async {
    final res = await _services.remoteRefreshService.refreshHost(id);
    switch (res) {
      case Err<RefreshOutcome, RemoteRefreshError>(:final error):
        _emit(_state.copyWith(errorMessage: error.message));
        return;
      case Ok<RefreshOutcome, RemoteRefreshError>(:final value):
        await _reloadTreeAndTrashcan();
        if (_state.selectedTarget == HostItemTarget(id)) {
          await selectHost(id);
        }
        if (value.contentChanged && _isAffectingActiveHosts(id)) {
          await _applyCurrentList(_state.hostsList);
        }
    }
  }

  Future<void> toggleLeftPanel() async {
    final nextVisible = !_state.leftPanelVisible;
    _emit(
      _state.copyWith(
        leftPanelVisible: nextVisible,
        configs: _state.configs.copyWith(leftPanelShow: nextVisible),
      ),
    );
    await _enqueueConfigUpdate(
      (AppConfigs c) => c.copyWith(leftPanelShow: nextVisible),
    );
  }

  Future<void> setLeftPanelWidth(double width) async {
    final clamped = width.clamp(180.0, 520.0);
    final rounded = clamped.round();
    _emit(
      _state.copyWith(
        leftPanelWidth: clamped,
        configs: _state.configs.copyWith(leftPanelWidth: rounded),
      ),
    );
    await _enqueueConfigUpdate(
      (AppConfigs c) => c.copyWith(leftPanelWidth: rounded),
    );
  }

  void setTrashcanDrawerOpen(bool open) {
    _emit(_state.copyWith(trashcanDrawerOpen: open));
  }

  Future<void> setTheme(AppThemeMode mode) async {
    _emit(_state.copyWith(configs: _state.configs.copyWith(theme: mode)));
    await _enqueueConfigUpdate(
      (AppConfigs c) => c.copyWith(theme: mode),
      syncConfigState: true,
    );
  }

  Future<void> setWriteMode(WriteMode mode) async {
    _emit(_state.copyWith(configs: _state.configs.copyWith(writeMode: mode)));
    await _enqueueConfigUpdate(
      (AppConfigs c) => c.copyWith(writeMode: mode),
      syncConfigState: true,
    );
  }

  Future<void> _reloadTreeAndTrashcan() async {
    final listRes = await _services.hostsDataService.getList();
    final trashRes = await _services.hostsDataService.getTrashcanList();
    _emit(
      _state.copyWith(
        hostsList: switch (listRes) {
          Ok<List<HostItem>, StorageError>(:final value) => value,
          Err<List<HostItem>, StorageError>() => _state.hostsList,
        },
        trashcan: switch (trashRes) {
          Ok<List<TrashcanEntry>, StorageError>(:final value) => value,
          Err<List<TrashcanEntry>, StorageError>() => _state.trashcan,
        },
      ),
    );
  }

  Future<void> _applyCurrentList(List<HostItem> list) async {
    _emit(_state.copyWith(applying: true, clearErrorMessage: true));
    final aggRes = await _services.aggregator.aggregateActiveHosts(list);
    final String aggregated;
    switch (aggRes) {
      case Err<String, StorageError>(:final error):
        _emit(_state.copyWith(applying: false, errorMessage: error.message));
        return;
      case Ok<String, StorageError>(:final value):
        aggregated = value;
    }

    final applyRes = await _services.systemHostsService.applySystemHosts(
      aggregated,
    );
    switch (applyRes) {
      case Err<SystemHostsApplyResult, HostsApplyError>(:final error):
        _emit(_state.copyWith(applying: false, errorMessage: error.message));
      case Ok<SystemHostsApplyResult, HostsApplyError>(:final value):
        _emit(_state.copyWith(applying: false, statusMessage: 'Hosts applied'));
        if (_state.selectedTarget is SystemHostsTarget &&
            value.newContent != null) {
          _emit(
            _state.copyWith(
              editorContent: value.newContent,
              editorRevision: _state.editorRevision + 1,
            ),
          );
        }
    }
  }

  bool _isAffectingActiveHosts(HostId id) {
    final flat = flattenHosts(_state.hostsList);
    for (final item in flat) {
      if (item.id == id && (item.on ?? false)) return true;
      if (item is GroupHostItem &&
          (item.on ?? false) &&
          item.include.contains(id)) {
        return true;
      }
    }
    return false;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
