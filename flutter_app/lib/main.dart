import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'src/domain/models/app_configs.dart';
import 'src/domain/models/host_item.dart';
import 'src/ui/about/about.dart';
import 'src/ui/dialogs/dialogs.dart';
import 'src/ui/editor/editor.dart';
import 'src/ui/find/find.dart';
import 'src/ui/history/history.dart';
import 'src/ui/preferences/preferences.dart';
import 'src/ui/shell/shell.dart';
import 'src/ui/state/app_services.dart';
import 'src/ui/state/switch_hosts_controller.dart';
import 'src/ui/state/switch_hosts_scope.dart';
import 'src/ui/state/switch_hosts_state.dart';
import 'src/ui/theme/switch_hosts_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SwitchHostsApp());
}

final class SwitchHostsApp extends StatefulWidget {
  const SwitchHostsApp({
    this.servicesOverride,
    this.windowServiceOverride,
    this.trayServiceOverride,
    super.key,
  });

  final SwitchHostsServices? servicesOverride;
  final AppWindowService? windowServiceOverride;
  final AppTrayService? trayServiceOverride;

  @override
  State<SwitchHostsApp> createState() => _SwitchHostsAppState();
}

final class _SwitchHostsAppState extends State<SwitchHostsApp> {
  SwitchHostsController? _controller;

  AppWindowService get _windowService =>
      widget.windowServiceOverride ?? const MethodChannelAppWindowService();

  AppTrayService _createTrayService() =>
      widget.trayServiceOverride ?? MethodChannelAppTrayService();

  SwitchHostsController get _activeController =>
      _controller ??= SwitchHostsController(
        services: widget.servicesOverride,
        windowService: _windowService,
        trayService: _createTrayService(),
      );

  @override
  void initState() {
    super.initState();
    _controller = SwitchHostsController(
      services: widget.servicesOverride,
      windowService: _windowService,
      trayService: _createTrayService(),
    );
    WidgetsBinding.instance.addPostFrameCallback((Duration _) {
      if (mounted) {
        unawaited(_boot());
      }
    });
  }

  Future<void> _boot() async {
    final controller = _controller;
    if (controller == null) return;
    await controller.initialize();
    if (!mounted) return;
    final configs = controller.state.configs;
    await _windowService.configureMainWindow(
      title: 'SwitchHosts',
      size: const Size(860, 560),
      minimumSize: const Size(640, 400),
      hideAtLaunch: configs.hideAtLaunch,
    );
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SwitchHostsScope(
      controller: _activeController,
      child: SwitchHostsSelector<AppThemeMode>(
        selector: (SwitchHostsState s) => s.configs.theme,
        builder: (BuildContext context, AppThemeMode appTheme, Widget? child) {
          final themeMode = switch (appTheme) {
            AppThemeMode.light => ThemeMode.light,
            AppThemeMode.dark => ThemeMode.dark,
            AppThemeMode.system => ThemeMode.system,
          };
          return MaterialApp(
            title: 'SwitchHosts',
            debugShowCheckedModeBanner: false,
            theme: buildSwitchHostsTheme(Brightness.light),
            darkTheme: buildSwitchHostsTheme(Brightness.dark),
            themeMode: themeMode,
            home: child,
          );
        },
        child: const _SwitchHostsShellHome(),
      ),
    );
  }
}

final class _OpenGlobalFindIntent extends Intent {
  const _OpenGlobalFindIntent();
}

final class _SwitchHostsShellHome extends StatelessWidget {
  const _SwitchHostsShellHome();

  @override
  Widget build(BuildContext context) {
    return Shortcuts(
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(
          LogicalKeyboardKey.keyF,
          control: true,
          shift: true,
        ): _OpenGlobalFindIntent(),
      },
      child: Actions(
        actions: <Type, Action<Intent>>{
          _OpenGlobalFindIntent: CallbackAction<_OpenGlobalFindIntent>(
            onInvoke: (_OpenGlobalFindIntent intent) {
              unawaited(showFindReplaceDialog(context));
              return null;
            },
          ),
        },
        child: MainShell(
          editorPane: const HostsMainPane(),
          onAddHost: () {
            unawaited(showEditHostsInfoDialog(context));
          },
          onEditHost: (HostItem item) {
            unawaited(showEditHostsInfoDialog(context, editingItem: item));
          },
          onOpenFind: () {
            unawaited(showFindReplaceDialog(context));
          },
          onOpenHistory: () {
            unawaited(showHistoryDrawerDialog(context));
          },
          onOpenPreferences: () {
            unawaited(showPreferencesDialog(context));
          },
          onOpenAbout: () {
            unawaited(showAboutSwitchHostsDialog(context));
          },
        ),
      ),
    );
  }
}
