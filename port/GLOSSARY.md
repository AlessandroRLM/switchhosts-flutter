# SwitchHosts Port Glossary

Canonical mapping from SwitchHosts `v4.3.0` concepts (`src/common/data.d.ts`, `src/common/default_configs.ts`) to Dart 3 types and modules. Every unit uses these exact names.

| `v4.3.0` Term / Type | Meaning | Dart 3 Target Type | Module |
| --- | --- | --- | --- |
| `HostsType` (`'local' \| 'remote' \| 'group' \| 'folder'`) | Kind of entry in the hosts tree | `sealed class HostItem` (`LocalHostItem`, `RemoteHostItem`, `GroupHostItem`, `FolderHostItem`) | `domain/hosts` |
| `IHostsListObject.id` | Unique identifier of a hosts entry | `extension type const HostId._(String value)` | `domain/hosts` |
| `FolderModeType` (`0 \| 1 \| 2`) | Folder selection rule (default / single-choice / multi-choice) | `enum FolderMode` (`inherit(0)`, `single(1)`, `multiple(2)`) | `domain/hosts` |
| `IHostsContentObject` | Raw text content for one `HostId` | `final class HostContent` (`HostId id`, `String content`) | `domain/hosts` |
| `ITrashcanObject` | Soft-deleted entry with timestamp and former parent | `final class TrashcanEntry` (`HostItem item`, `int addedAtMs`, `HostId? parentId`) | `domain/trashcan` |
| `IHostsHistoryObject` | Snapshot of applied system hosts content | `final class HostsHistoryEntry` (`HistoryId id`, `String content`, `int addedAtMs`, `String? label`) | `domain/history` |
| `WriteModeType` (`null \| 'overwrite' \| 'append'`) | How managed hosts content is written into system hosts | `enum WriteMode` (`overwrite`, `append`) + nullable `WriteMode?` | `domain/config` |
| `ThemeType` (`'light' \| 'dark' \| 'system'`) | UI color theme | `enum AppThemeMode` | `domain/config` |
| `ProtocolType` (`'http' \| 'https'`) | Proxy protocol for remote fetches | `enum ProxyProtocol` | `domain/config` |
| `ConfigsType` | Persisted application preferences | `final class AppConfigs` | `domain/config` |
| `IHostsBasicData` | Top-level tree + trashcan + schema version tuple | `final class HostsBasicData` | `domain/hosts` |
| `IOperationResult` | IPC/command success or failure envelope | `sealed class Result<T, E>` (serialized to `{success, message, data, code}` at HTTP/export boundary) | `domain/result` |
| `ICommandRunResult` | Output of post-apply shell command (`cmd_after_hosts_apply`) | `final class CommandRunResult` | `domain/commands` |
| `PotDb` (`swh_local`, `config`, `data`) | Directory-backed JSON/JSONL persistence in `v4.3.0` | `abstract interface class StorageRepository` + `PotDbStorageRepository` | `data/storage` |
| `http_api_port` (`50761`) | Local HTTP API server port | `const int kHttpApiPort = 50761` | `services/http_api` |
