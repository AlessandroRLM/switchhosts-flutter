import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../domain/i18n/i18n.dart';
import '../../domain/models/host_item.dart';
import '../../domain/tree/hosts_tree_ops.dart';

const String kTrayActionShowMainWindow = '__show_main_window__';
const String kTrayActionQuit = '__quit__';
const String kTrayHostTogglePrefix = 'toggle:';

enum TrayMenuItemType {
  normal('normal'),
  checkbox('checkbox'),
  separator('separator');

  const TrayMenuItemType(this.wireName);

  final String wireName;
}

@immutable
final class TrayMenuItem {
  const TrayMenuItem({
    required this.id,
    required this.label,
    this.type = TrayMenuItemType.normal,
    this.checked = false,
    this.enabled = true,
  });

  const TrayMenuItem.separator(this.id)
    : label = '',
      type = TrayMenuItemType.separator,
      checked = false,
      enabled = false;

  final String id;
  final String label;
  final TrayMenuItemType type;
  final bool checked;
  final bool enabled;

  Map<String, Object?> toWire() => <String, Object?>{
    'id': id,
    'label': label,
    'type': type.wireName,
    'checked': checked,
    'enabled': enabled,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TrayMenuItem &&
          other.id == id &&
          other.label == label &&
          other.type == type &&
          other.checked == checked &&
          other.enabled == enabled);

  @override
  int get hashCode => Object.hash(id, label, type, checked, enabled);
}

List<TrayMenuItem> buildTrayMenuItems({
  required List<HostItem> hostsList,
  required SwitchHostsI18n i18n,
  String versionLabel = 'v4.3.0 (6137)',
}) {
  final appName = i18n.trans('_app_name');
  final showLabel = i18n.trans('show_main_window');
  final quitLabel = i18n.trans('quit');
  final untitled = i18n.trans('untitled');

  final items = <TrayMenuItem>[
    TrayMenuItem(
      id: kTrayActionShowMainWindow,
      label: showLabel.isEmpty
          ? (appName.isEmpty ? 'SwitchHosts' : appName)
          : showLabel,
    ),
  ];

  final hostEntries = <TrayMenuItem>[];
  void visit(List<HostItem> nodes, int depth) {
    for (final node in nodes) {
      final rawTitle = node.title?.trim() ?? '';
      final title = rawTitle.isEmpty
          ? (untitled.isEmpty ? 'Untitled' : untitled)
          : rawTitle;
      final prefix = depth > 0 ? '${'  ' * depth}↳ ' : '';
      hostEntries.add(
        TrayMenuItem(
          id: '$kTrayHostTogglePrefix${node.id.value}',
          label: '$prefix$title',
          type: TrayMenuItemType.checkbox,
          checked: node.on ?? false,
        ),
      );
      if (node is FolderHostItem && node.children.isNotEmpty) {
        visit(node.children, depth + 1);
      }
    }
  }

  visit(hostsList, 0);

  if (hostEntries.isNotEmpty) {
    items
      ..add(const TrayMenuItem.separator('sep_hosts'))
      ..addAll(hostEntries);
  }

  items.addAll(<TrayMenuItem>[
    const TrayMenuItem.separator('sep_footer'),
    TrayMenuItem(
      id: '__version__',
      label: versionLabel,
      enabled: false,
    ),
    TrayMenuItem(
      id: kTrayActionQuit,
      label: quitLabel.isEmpty ? 'Quit' : quitLabel,
    ),
  ]);

  return List<TrayMenuItem>.unmodifiable(items);
}

String computeTrayTitle({
  required List<HostItem> hostsList,
  required bool showTitleOnTray,
}) {
  if (!showTitleOnTray) return '';
  final activeTitles = <String>[];
  for (final item in flattenHosts(hostsList)) {
    if (item is FolderHostItem) continue;
    if (item.on ?? false) {
      final title = item.title?.trim() ?? '';
      if (title.isNotEmpty) {
        activeTitles.add(title);
      }
    }
  }
  return activeTitles.join(', ');
}

abstract interface class AppTrayService {
  void setActionHandler(void Function(String actionId)? handler);

  Future<void> syncMenu(List<TrayMenuItem> items);

  Future<void> setTitle(String title);

  Future<void> setVisible(bool visible);

  Future<void> dispose();
}

final class MethodChannelAppTrayService implements AppTrayService {
  MethodChannelAppTrayService({
    this._channel = const MethodChannel('switchhosts/tray'),
  });

  final MethodChannel _channel;
  void Function(String actionId)? _handler;

  bool get _isDesktopSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.windows);

  @override
  void setActionHandler(void Function(String actionId)? handler) {
    _handler = handler;
    if (!_isDesktopSupported) return;
    if (handler == null) {
      _channel.setMethodCallHandler(null);
      return;
    }
    _channel.setMethodCallHandler((MethodCall call) async {
      if (call.method == 'onMenuItemClick') {
        final args = call.arguments;
        if (args is Map<Object?, Object?>) {
          final rawId = args['id'];
          if (rawId is String && rawId.isNotEmpty) {
            _handler?.call(rawId);
          }
        }
      }
    });
  }

  Future<void> _invoke(String method, [Map<String, Object?>? arguments]) async {
    if (!_isDesktopSupported) return;
    try {
      await _channel.invokeMethod<void>(method, arguments);
    } on MissingPluginException {
      // Ignore in headless tests without native runner.
    } on PlatformException {
      // Ignore native tray errors so app continues smoothly.
    }
  }

  @override
  Future<void> syncMenu(List<TrayMenuItem> items) => _invoke(
    'setMenu',
    <String, Object?>{
      'items': <Map<String, Object?>>[
        for (final item in items) item.toWire(),
      ],
    },
  );

  @override
  Future<void> setTitle(String title) =>
      _invoke('setTitle', <String, Object?>{'title': title});

  @override
  Future<void> setVisible(bool visible) =>
      _invoke('setVisible', <String, Object?>{'visible': visible});

  @override
  Future<void> dispose() async {
    setActionHandler(null);
  }
}

final class NoopAppTrayService implements AppTrayService {
  const NoopAppTrayService();

  @override
  void setActionHandler(void Function(String actionId)? handler) {}

  @override
  Future<void> syncMenu(List<TrayMenuItem> items) async {}

  @override
  Future<void> setTitle(String title) async {}

  @override
  Future<void> setVisible(bool visible) async {}

  @override
  Future<void> dispose() async {}
}
