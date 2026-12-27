import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../data/config/config.dart';
import '../../data/history/history.dart';
import '../../data/hosts/hosts.dart';
import '../../data/migrate/migrate.dart';
import '../../data/storage/storage.dart';
import '../../domain/hosts_text/newlines.dart';
import '../../domain/i18n/i18n.dart';
import '../../domain/models/models.dart';
import '../../domain/tree/hosts_tree_ops.dart';
import '../../services/hosts_apply/hosts_apply.dart';
import '../../services/http_api/http_api.dart';
import '../../services/remote/remote.dart';
import '../shell/app_tray_service.dart';
import '../shell/app_window_service.dart';
import 'app_services.dart';
import 'switch_hosts_state.dart';

final class SwitchHostsController extends ChangeNotifier {
  SwitchHostsController({
    SwitchHostsServices? services,
    AppTrayService? trayService,
    AppWindowService? windowService,
  }) : _services = services ?? SwitchHostsServices.createDefault(),
       _trayService = trayService ?? const NoopAppTrayService(),
       _windowService = windowService ?? const NoopAppWindowService();

  final SwitchHostsServices _services;
  final AppTrayService _trayService;
  final AppWindowService _windowService;
  SwitchHostsState _state = SwitchHostsState();
  HttpApiServer? _httpApiServer;
  RefreshScheduler? _refreshScheduler;
  int _idCounter = 0;
  bool _disposed = false;
  Future<void> _configWriteQueue = Future<void>.value();

  SwitchHostsState get state => _state;

  StoragePaths get storagePaths => _services.paths;

  HostsDataService get hostsDataService => _services.hostsDataService;

  HostsHistoryService get historyService => _services.historyService;

  CommandHistoryService get commandHistoryService =>
      _services.commandHistoryService;

  ImportExportService get importExportService => _services.importExportService;

  String get systemHostsPath => _services.systemHostsPath;

  bool get isHttpApiRunning => _httpApiServer?.isRunning ?? false;

  int? get httpApiBoundPort => _httpApiServer?.boundPort;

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

  Future<Result<ConfigUpdateResult, StorageError>> _enqueueConfigUpdate(
    AppConfigs Function(AppConfigs current) transform, {
    bool syncConfigState = false,
  }) {
    final completer = Completer<Result<ConfigUpdateResult, StorageError>>();
    final nextFuture = _configWriteQueue.then((_) async {
      final updatedRes = await _services.configService.update(transform);
      if (syncConfigState && updatedRes is Ok<ConfigUpdateResult, StorageError>) {
        final updatedConfig = updatedRes.value.config;
        final locale = resolveLocale(updatedConfig.locale);
        _emit(
          _state.copyWith(
            configs: updatedConfig,
            i18n: SwitchHostsI18n(locale),
          ),
        );
      }
      completer.complete(updatedRes);
    });
    _configWriteQueue = nextFuture.catchError((Object _) {});
    return completer.future;
  }

  Future<void> initialize() async {
    _emit(_state.copyWith(loading: true, clearErrorMessage: true));
    await _services.paths.ensureDirs();
    await _services.paths.cleanupTmpFiles();

    // First-run legacy v4.3.0 PotDb import when no JSON manifest exists yet.
    if (!_services.paths.manifestFile.existsSync()) {
      final legacyLayout = PotDbLayout.at(_services.paths.root);
      if (await legacyLayout.hasLegacyData()) {
        await migrateFromPotDb(legacyLayout, _services.storage);
      }
    }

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

    _trayService.setActionHandler(_handleTrayAction);
    await _syncTray();

    if (configs.httpApiOn) {
      await _syncHttpApiServer(configs);
    }

    if (_services.enableBackgroundScheduler && !_disposed) {
      _refreshScheduler?.dispose();
      _refreshScheduler = RefreshScheduler(
        refreshService: _services.remoteRefreshService,
        hostsService: _services.hostsDataService,
        onCycleCompleted: () {
          unawaited(_reloadTreeAndTrashcan());
        },
      )..start();
    }
  }

  void _handleTrayAction(String actionId) {
    if (_disposed) return;
    if (actionId == kTrayActionShowMainWindow) {
      unawaited(_windowService.show());
      unawaited(_windowService.focus());
      return;
    }
    if (actionId == kTrayActionQuit) {
      unawaited(_windowService.quit());
      return;
    }
    if (actionId.startsWith(kTrayHostTogglePrefix)) {
      final rawId = actionId.substring(kTrayHostTogglePrefix.length);
      if (rawId.isEmpty) return;
      final id = HostId(rawId);
      final existing = findItemById(_state.hostsList, id);
      if (existing == null) return;
      unawaited(toggleHost(id, !(existing.on ?? false)));
    }
  }

  Future<void> _syncTray() async {
    if (_disposed) return;
    final menuItems = buildTrayMenuItems(
      hostsList: _state.hostsList,
      i18n: _state.i18n,
    );
    final title = computeTrayTitle(
      hostsList: _state.hostsList,
      showTitleOnTray: _state.configs.showTitleOnTray,
    );
    await _trayService.syncMenu(menuItems);
    await _trayService.setTitle(title);
  }

  Future<void> _syncHttpApiServer(AppConfigs configs) async {
    if (_disposed) return;
    if (!configs.httpApiOn) {
      await _httpApiServer?.stop();
      return;
    }
    _httpApiServer ??= HttpApiServer(
      hostsService: _services.hostsDataService,
      onToggle: (HostId id, bool targetOn) => toggleHost(id, targetOn),
    );
    final startRes = await _httpApiServer?.start(
      onlyLocal: configs.httpApiOnlyLocal,
      port: _services.httpApiPort,
    );
    if (startRes case Err<int, HttpApiError>(:final error)) {
      _emit(_state.copyWith(errorMessage: error.message));
    }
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
    await _syncTray();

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
    await _syncTray();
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
    await _syncTray();
    if (selectAfterCreate) {
      await selectHost(item.id);
    }
    return item;
  }

  Future<void> reorderHosts(List<HostItem> updatedList) async {
    final setRes = await _services.hostsDataService.setList(updatedList);
    if (setRes is Err<void, StorageError>) {
      _emit(_state.copyWith(errorMessage: setRes.error.message));
      return;
    }
    _emit(_state.copyWith(hostsList: updatedList, clearErrorMessage: true));
    await _syncTray();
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

  Future<void> setTheme(AppThemeMode mode) =>
      updateConfigs((AppConfigs c) => c.copyWith(theme: mode));

  Future<void> setWriteMode(WriteMode mode) =>
      updateConfigs((AppConfigs c) => c.copyWith(writeMode: mode));

  Future<bool> updateConfigs(
    AppConfigs Function(AppConfigs current) transform,
  ) async {
    final previous = _state.configs;
    final optimistic = transform(previous);
    final optimisticLocale = resolveLocale(optimistic.locale);
    _emit(
      _state.copyWith(
        configs: optimistic,
        i18n: SwitchHostsI18n(optimisticLocale),
        clearErrorMessage: true,
      ),
    );

    final res = await _enqueueConfigUpdate(transform, syncConfigState: true);
    switch (res) {
      case Err<ConfigUpdateResult, StorageError>(:final error):
        _emit(_state.copyWith(errorMessage: error.message));
        return false;
      case Ok<ConfigUpdateResult, StorageError>(:final value):
        final changes = value.changes;
        if (changes.localeChanged || changes.trayTitleChanged) {
          await _syncTray();
        }
        if (changes.httpApiChanged) {
          await _syncHttpApiServer(value.config);
        }
        if (previous.removeDuplicateRecords !=
            value.config.removeDuplicateRecords) {
          await _applyCurrentList(_state.hostsList);
        }
        return true;
    }
  }

  Future<bool> applyHistorySnapshot(HostsHistoryEntry entry) async {
    _emit(_state.copyWith(applying: true, clearErrorMessage: true));
    final applyRes = await _services.systemHostsService.applySystemHosts(
      entry.content,
    );
    switch (applyRes) {
      case Err<SystemHostsApplyResult, HostsApplyError>(:final error):
        _emit(_state.copyWith(applying: false, errorMessage: error.message));
        return false;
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
        return true;
    }
  }

  Future<Result<void, MigrateError>> exportBackupToFile(File destination) =>
      _services.importExportService.exportToFile(destination);

  Future<Result<ImportSummary, MigrateError>> importBackupFromFile(
    File source,
  ) async {
    final res = await _services.importExportService.importFromFile(source);
    if (res is Ok<ImportSummary, MigrateError>) {
      await _reloadTreeAndTrashcan();
      await selectSystemHosts();
    }
    return res;
  }

  Future<Result<ImportSummary, MigrateError>> importBackupFromUrl(
    Uri url,
  ) async {
    final res = await _services.importExportService.importFromUrl(url);
    if (res is Ok<ImportSummary, MigrateError>) {
      await _reloadTreeAndTrashcan();
      await selectSystemHosts();
    }
    return res;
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
    await _syncTray();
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
    _refreshScheduler?.dispose();
    unawaited(_httpApiServer?.stop());
    unawaited(_trayService.dispose());
    super.dispose();
  }
}
