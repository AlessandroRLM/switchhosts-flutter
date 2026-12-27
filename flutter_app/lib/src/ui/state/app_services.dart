import 'dart:io';

import '../../data/config/config.dart';
import '../../data/history/history.dart';
import '../../data/hosts/hosts.dart';
import '../../data/migrate/migrate.dart';
import '../../data/storage/storage.dart';
import '../../domain/models/constants.dart';
import '../../domain/models/result.dart';
import '../../services/hosts_apply/hosts_apply.dart';
import '../../services/remote/remote.dart';

final class SwitchHostsServices {
  const SwitchHostsServices({
    required this.paths,
    required this.storage,
    required this.configService,
    required this.hostsDataService,
    required this.historyService,
    required this.commandHistoryService,
    required this.importExportService,
    required this.aggregator,
    required this.systemHostsService,
    required this.remoteRefreshService,
    required this.systemHostsPath,
    this.httpApiPort = kHttpApiPort,
    this.enableBackgroundScheduler = false,
  });

  factory SwitchHostsServices.forPaths(
    StoragePaths paths, {
    String? systemHostsPathOverride,
    PrivilegedHostsWriter? privilegedWriter,
    ShellCommandExecutor? shellExecutor,
    RemoteHostsFetcher? remoteFetcher,
    RemoteTextFetcher? importUrlFetcher,
    int httpApiPort = kHttpApiPort,
    bool enableBackgroundScheduler = false,
    int Function()? nowMs,
    DateTime Function()? now,
  }) {
    final storage = JsonStorageRepository(paths);
    final configService = ConfigService(storage);
    final hostsDataService = HostsDataService(storage, nowMs: nowMs);
    final historyService = HostsHistoryService(storage, nowMs: nowMs);
    final commandHistoryService = CommandHistoryService(paths, nowMs: nowMs);
    final importExportService = ImportExportService(
      storage,
      fetcher: importUrlFetcher,
    );
    final aggregator = HostsAggregator(
      hostsData: hostsDataService,
      configService: configService,
    );
    final commandRunner = PostApplyCommandRunner(
      configService: configService,
      commandHistoryService: commandHistoryService,
      executor: shellExecutor ?? const SystemShellCommandExecutor(),
    );
    final resolvedHostsPath =
        systemHostsPathOverride ?? resolveSystemHostsPath();
    final systemHostsService = SystemHostsService(
      configService: configService,
      historyService: historyService,
      commandRunner: commandRunner,
      privilegedWriter: privilegedWriter ?? LinuxPkexecHostsWriter(),
      pathResolver: systemHostsPathOverride != null
          ? () => systemHostsPathOverride
          : resolveSystemHostsPath,
    );
    final remoteRefreshService = RemoteRefreshService(
      hostsService: hostsDataService,
      configService: configService,
      fetcher: remoteFetcher ?? const HttpRemoteHostsFetcher(),
      now: now,
    );

    return SwitchHostsServices(
      paths: paths,
      storage: storage,
      configService: configService,
      hostsDataService: hostsDataService,
      historyService: historyService,
      commandHistoryService: commandHistoryService,
      importExportService: importExportService,
      aggregator: aggregator,
      systemHostsService: systemHostsService,
      remoteRefreshService: remoteRefreshService,
      systemHostsPath: resolvedHostsPath,
      httpApiPort: httpApiPort,
      enableBackgroundScheduler: enableBackgroundScheduler,
    );
  }

  factory SwitchHostsServices.createDefault({
    Map<String, String>? environment,
  }) {
    final env = environment ?? Platform.environment;
    final resolved = StoragePaths.resolveDefault(environment: env);
    final paths = switch (resolved) {
      Ok<StoragePaths, StorageError>(:final value) => value,
      Err<StoragePaths, StorageError>() => StoragePaths.under(
        Directory('${Directory.systemTemp.path}/switchhosts_fallback'),
      ),
    };
    return SwitchHostsServices.forPaths(
      paths,
      enableBackgroundScheduler: true,
    );
  }

  final StoragePaths paths;
  final StorageRepository storage;
  final ConfigService configService;
  final HostsDataService hostsDataService;
  final HostsHistoryService historyService;
  final CommandHistoryService commandHistoryService;
  final ImportExportService importExportService;
  final HostsAggregator aggregator;
  final SystemHostsService systemHostsService;
  final RemoteRefreshService remoteRefreshService;
  final String systemHostsPath;
  final int httpApiPort;
  final bool enableBackgroundScheduler;
}
