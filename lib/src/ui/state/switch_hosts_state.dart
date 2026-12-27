import 'dart:convert';

import 'package:meta/meta.dart';

import '../../domain/i18n/i18n.dart';
import '../../domain/models/models.dart';
import '../../domain/tree/hosts_tree_ops.dart';

sealed class SelectedTarget {
  const SelectedTarget();
}

@immutable
final class SystemHostsTarget extends SelectedTarget {
  const SystemHostsTarget();

  @override
  bool operator ==(Object other) => other is SystemHostsTarget;

  @override
  int get hashCode => 0x535953;
}

@immutable
final class HostItemTarget extends SelectedTarget {
  const HostItemTarget(this.id);

  final HostId id;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is HostItemTarget && other.id == id);

  @override
  int get hashCode => id.hashCode;
}

@immutable
final class TrashcanEntryTarget extends SelectedTarget {
  const TrashcanEntryTarget(this.id);

  final HostId id;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TrashcanEntryTarget && other.id == id);

  @override
  int get hashCode => Object.hash(0x545241, id);
}

final class SwitchHostsState {
  SwitchHostsState({
    this.loading = true,
    this.configs = const AppConfigs(),
    this.i18n = const SwitchHostsI18n(AppLocale.en),
    List<HostItem> hostsList = const [],
    List<TrashcanEntry> trashcan = const [],
    this.selectedTarget = const SystemHostsTarget(),
    this.editorContent = '',
    this.editorRevision = 0,
    this.isReadOnly = true,
    this.leftPanelVisible = true,
    this.leftPanelWidth = 270,
    this.trashcanDrawerOpen = false,
    this.applying = false,
    this.statusMessage,
    this.errorMessage,
  }) : hostsList = List<HostItem>.unmodifiable(hostsList),
       trashcan = List<TrashcanEntry>.unmodifiable(trashcan);

  final bool loading;
  final AppConfigs configs;
  final SwitchHostsI18n i18n;
  final List<HostItem> hostsList;
  final List<TrashcanEntry> trashcan;
  final SelectedTarget selectedTarget;
  final String editorContent;
  final int editorRevision;
  final bool isReadOnly;
  final bool leftPanelVisible;
  final double leftPanelWidth;
  final bool trashcanDrawerOpen;
  final bool applying;
  final String? statusMessage;
  final String? errorMessage;

  HostItem? get selectedHostItem => switch (selectedTarget) {
    SystemHostsTarget() => null,
    HostItemTarget(:final id) => findItemById(hostsList, id),
    TrashcanEntryTarget() => null,
  };

  TrashcanEntry? get selectedTrashcanEntry => switch (selectedTarget) {
    SystemHostsTarget() => null,
    HostItemTarget() => null,
    TrashcanEntryTarget(:final id) => _findTrashcanById(id),
  };

  TrashcanEntry? _findTrashcanById(HostId id) {
    for (final entry in trashcan) {
      if (entry.item.id == id) return entry;
    }
    return null;
  }

  int get lineCount =>
      editorContent.isEmpty ? 1 : editorContent.split('\n').length;

  int get byteLength => utf8.encode(editorContent).length;

  SwitchHostsState copyWith({
    bool? loading,
    AppConfigs? configs,
    SwitchHostsI18n? i18n,
    List<HostItem>? hostsList,
    List<TrashcanEntry>? trashcan,
    SelectedTarget? selectedTarget,
    String? editorContent,
    int? editorRevision,
    bool? isReadOnly,
    bool? leftPanelVisible,
    double? leftPanelWidth,
    bool? trashcanDrawerOpen,
    bool? applying,
    String? statusMessage,
    bool clearStatusMessage = false,
    String? errorMessage,
    bool clearErrorMessage = false,
  }) {
    return SwitchHostsState(
      loading: loading ?? this.loading,
      configs: configs ?? this.configs,
      i18n: i18n ?? this.i18n,
      hostsList: hostsList ?? this.hostsList,
      trashcan: trashcan ?? this.trashcan,
      selectedTarget: selectedTarget ?? this.selectedTarget,
      editorContent: editorContent ?? this.editorContent,
      editorRevision: editorRevision ?? this.editorRevision,
      isReadOnly: isReadOnly ?? this.isReadOnly,
      leftPanelVisible: leftPanelVisible ?? this.leftPanelVisible,
      leftPanelWidth: leftPanelWidth ?? this.leftPanelWidth,
      trashcanDrawerOpen: trashcanDrawerOpen ?? this.trashcanDrawerOpen,
      applying: applying ?? this.applying,
      statusMessage: clearStatusMessage
          ? null
          : (statusMessage ?? this.statusMessage),
      errorMessage: clearErrorMessage
          ? null
          : (errorMessage ?? this.errorMessage),
    );
  }
}
