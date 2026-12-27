import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

abstract interface class AppWindowService {
  Future<void> configureMainWindow({
    required String title,
    required Size size,
    required Size minimumSize,
    bool hideAtLaunch = false,
  });

  Future<void> setTitle(String title);

  Future<void> show();

  Future<void> hide();

  Future<void> focus();

  Future<void> quit();
}

final class MethodChannelAppWindowService implements AppWindowService {
  const MethodChannelAppWindowService({
    this._channel = const MethodChannel('switchhosts/window'),
  });

  final MethodChannel _channel;

  bool get _isDesktopSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.windows);

  Future<void> _invoke(String method, [Map<String, Object?>? arguments]) async {
    if (!_isDesktopSupported) return;
    try {
      await _channel.invokeMethod<void>(method, arguments);
    } on MissingPluginException {
      // Ignore when running in headless widget tests without native runner.
    } on PlatformException {
      // Ignore native window errors so app boot remains resilient.
    }
  }

  @override
  Future<void> configureMainWindow({
    required String title,
    required Size size,
    required Size minimumSize,
    bool hideAtLaunch = false,
  }) => _invoke('configure', <String, Object?>{
    'title': title,
    'width': size.width.round(),
    'height': size.height.round(),
    'minWidth': minimumSize.width.round(),
    'minHeight': minimumSize.height.round(),
    'hideAtLaunch': hideAtLaunch,
  });

  @override
  Future<void> setTitle(String title) =>
      _invoke('setTitle', <String, Object?>{'title': title});

  @override
  Future<void> show() => _invoke('show');

  @override
  Future<void> hide() => _invoke('hide');

  @override
  Future<void> focus() => _invoke('focus');

  @override
  Future<void> quit() => _invoke('quit');
}

final class NoopAppWindowService implements AppWindowService {
  const NoopAppWindowService();

  @override
  Future<void> configureMainWindow({
    required String title,
    required Size size,
    required Size minimumSize,
    bool hideAtLaunch = false,
  }) async {}

  @override
  Future<void> setTitle(String title) async {}

  @override
  Future<void> show() async {}

  @override
  Future<void> hide() async {}

  @override
  Future<void> focus() async {}

  @override
  Future<void> quit() async {}
}
