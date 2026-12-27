import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../data/migrate/import_export_service.dart';
import '../../data/migrate/migrate_error.dart';
import '../../data/storage/storage_error.dart';
import '../../domain/i18n/switch_hosts_i18n.dart';
import '../../domain/models/app_configs.dart';
import '../../domain/models/host_item.dart';
import '../../domain/models/result.dart';
import '../state/switch_hosts_scope.dart';
import '../state/switch_hosts_state.dart';
import '../theme/switch_hosts_theme.dart';
import 'preferences_advanced_tab.dart';
import 'preferences_commands_tab.dart';
import 'preferences_general_tab.dart';
import 'preferences_proxy_tab.dart';

Future<void> showPreferencesDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (BuildContext dialogContext) => const PreferencesDialog(),
  );
}

final class PreferencesDialog extends StatefulWidget {
  const PreferencesDialog({super.key = const Key('preferences_dialog')});

  @override
  State<PreferencesDialog> createState() => _PreferencesDialogState();
}

final class _PreferencesDialogState extends State<PreferencesDialog>
    with SingleTickerProviderStateMixin {
  TabController? _tabController;
  final TextEditingController _cmdController = TextEditingController();
  final TextEditingController _proxyHostController = TextEditingController();
  final TextEditingController _proxyPortController = TextEditingController();
  final TextEditingController _exportPathController = TextEditingController();
  final TextEditingController _importFileController = TextEditingController();
  final TextEditingController _importUrlController = TextEditingController();

  bool _initialized = false;
  bool _cmdSaving = false;
  String? _cmdStatusMessage;
  bool _cmdStatusIsError = false;

  bool _historyVisible = false;
  bool _historyLoading = false;
  List<CommandRunResult> _historyEntries = const <CommandRunResult>[];
  String? _historyError;

  bool _useProxy = false;
  ProxyProtocol _proxyProtocol = ProxyProtocol.http;
  bool _proxySaving = false;
  String? _proxyStatusMessage;
  bool _proxyStatusIsError = false;

  bool _backupBusy = false;
  String? _backupStatusMessage;
  bool _backupStatusIsError = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      final configs = SwitchHostsScope.read(context).state.configs;
      _cmdController.text = configs.cmdAfterHostsApply;
      _useProxy = configs.useProxy;
      _proxyProtocol = configs.proxyProtocol;
      _proxyHostController.text = configs.proxyHost;
      _proxyPortController.text = configs.proxyPort > 0
          ? '${configs.proxyPort}'
          : '';
    }
  }

  @override
  void dispose() {
    _tabController?.dispose();
    _cmdController.dispose();
    _proxyHostController.dispose();
    _proxyPortController.dispose();
    _exportPathController.dispose();
    _importFileController.dispose();
    _importUrlController.dispose();
    super.dispose();
  }

  void _updateConfig(AppConfigs Function(AppConfigs current) transform) {
    final controller = SwitchHostsScope.read(context);
    unawaited(controller.updateConfigs(transform));
  }

  Future<void> _handleSaveCommand() async {
    if (_cmdSaving) return;
    final controller = SwitchHostsScope.read(context);
    final i18n = controller.state.i18n;
    final commandText = _cmdController.text;

    setState(() {
      _cmdSaving = true;
      _cmdStatusMessage = null;
      _cmdStatusIsError = false;
    });

    final ok = await controller.updateConfigs(
      (AppConfigs c) => c.copyWith(cmdAfterHostsApply: commandText),
    );
    if (!mounted) return;
    setState(() {
      _cmdSaving = false;
      _cmdStatusMessage = ok
          ? i18n.trans('success')
          : (controller.state.errorMessage ?? i18n.trans('fail'));
      _cmdStatusIsError = !ok;
    });
  }

  Future<void> _handleToggleHistory() async {
    final nextVisible = !_historyVisible;
    setState(() {
      _historyVisible = nextVisible;
      if (nextVisible) {
        _historyLoading = true;
        _historyError = null;
      }
    });
    if (!nextVisible) return;
    await _loadCommandHistory();
  }

  Future<void> _loadCommandHistory() async {
    final controller = SwitchHostsScope.read(context);
    final res = await controller.commandHistoryService.getHistoryList();
    if (!mounted) return;
    switch (res) {
      case Ok<List<CommandRunResult>, StorageError>(:final value):
        setState(() {
          _historyLoading = false;
          _historyEntries = value;
          _historyError = null;
        });
      case Err<List<CommandRunResult>, StorageError>(:final error):
        setState(() {
          _historyLoading = false;
          _historyEntries = const <CommandRunResult>[];
          _historyError = error.message;
        });
    }
  }

  Future<void> _handleClearHistory() async {
    final controller = SwitchHostsScope.read(context);
    setState(() {
      _historyLoading = true;
      _historyError = null;
    });
    final res = await controller.commandHistoryService.clearHistory();
    if (!mounted) return;
    switch (res) {
      case Ok<void, StorageError>():
        setState(() {
          _historyLoading = false;
          _historyEntries = const <CommandRunResult>[];
          _historyError = null;
        });
      case Err<void, StorageError>(:final error):
        setState(() {
          _historyLoading = false;
          _historyError = error.message;
        });
    }
  }

  Future<void> _handleSaveProxy() async {
    if (_proxySaving) return;
    final controller = SwitchHostsScope.read(context);
    final i18n = controller.state.i18n;
    final host = _proxyHostController.text.trim();
    final portRaw = _proxyPortController.text.trim();

    int parsedPort = 0;
    if (portRaw.isNotEmpty) {
      final candidate = int.tryParse(portRaw);
      if (candidate == null || candidate < 0 || candidate > 65535) {
        setState(() {
          _proxyStatusMessage = 'Port must be between 0 and 65535.';
          _proxyStatusIsError = true;
        });
        return;
      }
      parsedPort = candidate;
    }

    setState(() {
      _proxySaving = true;
      _proxyStatusMessage = null;
      _proxyStatusIsError = false;
    });

    final useProxy = _useProxy;
    final protocol = _proxyProtocol;
    final ok = await controller.updateConfigs(
      (AppConfigs c) => c.copyWith(
        useProxy: useProxy,
        proxyProtocol: protocol,
        proxyHost: host,
        proxyPort: parsedPort,
      ),
    );
    if (!mounted) return;
    setState(() {
      _proxySaving = false;
      _proxyStatusMessage = ok
          ? i18n.trans('success')
          : (controller.state.errorMessage ?? i18n.trans('fail'));
      _proxyStatusIsError = !ok;
    });
  }

  Future<void> _handleExportBackup() async {
    if (_backupBusy) return;
    final controller = SwitchHostsScope.read(context);
    final i18n = controller.state.i18n;
    final path = _exportPathController.text.trim();
    if (path.isEmpty) {
      setState(() {
        _backupStatusMessage = 'Export path is required.';
        _backupStatusIsError = true;
      });
      return;
    }

    setState(() {
      _backupBusy = true;
      _backupStatusMessage = null;
      _backupStatusIsError = false;
    });

    final res = await controller.exportBackupToFile(File(path));
    if (!mounted) return;
    switch (res) {
      case Ok<void, MigrateError>():
        setState(() {
          _backupBusy = false;
          _backupStatusMessage = i18n.trans('export_done');
          _backupStatusIsError = false;
        });
      case Err<void, MigrateError>(:final error):
        setState(() {
          _backupBusy = false;
          _backupStatusMessage = error.message;
          _backupStatusIsError = true;
        });
    }
  }

  Future<void> _handleImportFile() async {
    if (_backupBusy) return;
    final controller = SwitchHostsScope.read(context);
    final i18n = controller.state.i18n;
    final path = _importFileController.text.trim();
    if (path.isEmpty) {
      setState(() {
        _backupStatusMessage = 'Import file path is required.';
        _backupStatusIsError = true;
      });
      return;
    }

    setState(() {
      _backupBusy = true;
      _backupStatusMessage = null;
      _backupStatusIsError = false;
    });

    final res = await controller.importBackupFromFile(File(path));
    if (!mounted) return;
    switch (res) {
      case Ok<ImportSummary, MigrateError>():
        setState(() {
          _backupBusy = false;
          _backupStatusMessage = i18n.trans('import_done');
          _backupStatusIsError = false;
        });
      case Err<ImportSummary, MigrateError>(:final error):
        setState(() {
          _backupBusy = false;
          _backupStatusMessage = '${i18n.trans('import_fail')} ${error.message}';
          _backupStatusIsError = true;
        });
    }
  }

  Future<void> _handleImportUrl() async {
    if (_backupBusy) return;
    final controller = SwitchHostsScope.read(context);
    final i18n = controller.state.i18n;
    final rawUrl = _importUrlController.text.trim();
    final uri = Uri.tryParse(rawUrl);
    if (rawUrl.isEmpty || uri == null || !uri.hasScheme || uri.host.isEmpty) {
      setState(() {
        _backupStatusMessage = '${i18n.trans('import_fail')} Invalid URL.';
        _backupStatusIsError = true;
      });
      return;
    }

    setState(() {
      _backupBusy = true;
      _backupStatusMessage = null;
      _backupStatusIsError = false;
    });

    final res = await controller.importBackupFromUrl(uri);
    if (!mounted) return;
    switch (res) {
      case Ok<ImportSummary, MigrateError>():
        setState(() {
          _backupBusy = false;
          _backupStatusMessage = i18n.trans('import_done');
          _backupStatusIsError = false;
        });
      case Err<ImportSummary, MigrateError>(:final error):
        setState(() {
          _backupBusy = false;
          _backupStatusMessage = '${i18n.trans('import_fail')} ${error.message}';
          _backupStatusIsError = true;
        });
    }
  }

  void _handleClose() {
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final tabController = _tabController;
    if (tabController == null) {
      return const SizedBox.shrink();
    }
    final colors = SwitchHostsColors.of(context);
    final controller = SwitchHostsScope.read(context);

    return SwitchHostsSelector<({AppConfigs configs, SwitchHostsI18n i18n})>(
      selector: (SwitchHostsState state) =>
          (configs: state.configs, i18n: state.i18n),
      builder:
          (
            BuildContext context,
            ({AppConfigs configs, SwitchHostsI18n i18n}) data,
            Widget? _,
          ) {
            final configs = data.configs;
            final i18n = data.i18n;
            return Dialog(
              backgroundColor: colors.mainBg,
              surfaceTintColor: Colors.transparent,
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 24,
                vertical: 16,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(color: colors.border1),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minWidth: 520,
                  maxWidth: 680,
                  maxHeight: 520,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 12, 6),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              i18n.trans('preferences'),
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: colors.fontColor,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: _handleClose,
                            icon: const Icon(Icons.close),
                            iconSize: 18,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints.tightFor(
                              width: 28,
                              height: 28,
                            ),
                            color: colors.fontWeak,
                            tooltip: i18n.trans('close'),
                          ),
                        ],
                      ),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: colors.border1),
                        ),
                      ),
                      child: TabBar(
                        controller: tabController,
                        labelColor: colors.primary,
                        unselectedLabelColor: colors.fontWeak,
                        indicatorColor: colors.primary,
                        dividerColor: Colors.transparent,
                        tabs: <Widget>[
                          Tab(
                            key: const Key('pref_tab_general'),
                            text: i18n.trans('general'),
                          ),
                          Tab(
                            key: const Key('pref_tab_commands'),
                            text: i18n.trans('commands'),
                          ),
                          Tab(
                            key: const Key('pref_tab_proxy'),
                            text: i18n.trans('proxy'),
                          ),
                          Tab(
                            key: const Key('pref_tab_advanced'),
                            text: i18n.trans('advanced'),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: TabBarView(
                        controller: tabController,
                        children: <Widget>[
                          PreferencesGeneralTab(
                            configs: configs,
                            i18n: i18n,
                            onUpdateConfig: _updateConfig,
                          ),
                          PreferencesCommandsTab(
                            i18n: i18n,
                            cmdController: _cmdController,
                            isSaving: _cmdSaving,
                            statusMessage: _cmdStatusMessage,
                            statusIsError: _cmdStatusIsError,
                            historyVisible: _historyVisible,
                            historyLoading: _historyLoading,
                            historyEntries: _historyEntries,
                            historyError: _historyError,
                            onSaveCommand: () =>
                                unawaited(_handleSaveCommand()),
                            onToggleHistory: () =>
                                unawaited(_handleToggleHistory()),
                            onClearHistory: () =>
                                unawaited(_handleClearHistory()),
                          ),
                          PreferencesProxyTab(
                            i18n: i18n,
                            useProxy: _useProxy,
                            protocol: _proxyProtocol,
                            hostController: _proxyHostController,
                            portController: _proxyPortController,
                            isSaving: _proxySaving,
                            statusMessage: _proxyStatusMessage,
                            statusIsError: _proxyStatusIsError,
                            onUseProxyChanged: (bool next) {
                              setState(() {
                                _useProxy = next;
                              });
                            },
                            onProtocolChanged: (ProxyProtocol next) {
                              setState(() {
                                _proxyProtocol = next;
                              });
                            },
                            onSaveProxy: () => unawaited(_handleSaveProxy()),
                          ),
                          PreferencesAdvancedTab(
                            i18n: i18n,
                            sendUsageData: configs.sendUsageData,
                            systemHostsPath: controller.systemHostsPath,
                            dataDirPath: controller.storagePaths.root.path,
                            exportPathController: _exportPathController,
                            importFileController: _importFileController,
                            importUrlController: _importUrlController,
                            isBusy: _backupBusy,
                            backupStatusMessage: _backupStatusMessage,
                            backupStatusIsError: _backupStatusIsError,
                            onSendUsageDataChanged: (bool next) =>
                                _updateConfig(
                                  (AppConfigs c) =>
                                      c.copyWith(sendUsageData: next),
                                ),
                            onExport: () => unawaited(_handleExportBackup()),
                            onImportFile: () => unawaited(_handleImportFile()),
                            onImportUrl: () => unawaited(_handleImportUrl()),
                          ),
                        ],
                      ),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border(top: BorderSide(color: colors.border1)),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: <Widget>[
                            FilledButton(
                              key: const Key('pref_close_button'),
                              onPressed: _handleClose,
                              child: Text(i18n.trans('close')),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
    );
  }
}
