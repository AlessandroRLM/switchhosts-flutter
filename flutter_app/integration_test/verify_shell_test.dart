import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:switchhosts_flutter/main.dart';

const String _screenshotPath = String.fromEnvironment('VERIFY_SCREENSHOT_PATH');

Future<void> _captureBoundaryPng(GlobalKey boundaryKey, String outPath) async {
  final RenderObject? renderObject =
      boundaryKey.currentContext?.findRenderObject();
  if (renderObject is! RenderRepaintBoundary) {
    fail('Expected RenderRepaintBoundary for screenshot capture');
  }
  final ui.Image image = await renderObject.toImage(pixelRatio: 1.0);
  final ByteData? byteData = await image.toByteData(
    format: ui.ImageByteFormat.png,
  );
  image.dispose();
  if (byteData == null) {
    fail('Failed to encode screenshot PNG bytes');
  }
  final File outFile = File(outPath);
  await outFile.parent.create(recursive: true);
  await outFile.writeAsBytes(byteData.buffer.asUint8List(), flush: true);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('verify live SwitchHosts Linux shell and capture screenshot', (
    WidgetTester tester,
  ) async {
    final GlobalKey boundaryKey = GlobalKey();

    await tester.pumpWidget(
      RepaintBoundary(
        key: boundaryKey,
        child: const SwitchHostsApp(),
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('left_panel')), findsOneWidget);
    expect(find.byKey(const Key('main_panel')), findsOneWidget);
    expect(find.text('SwitchHosts'), findsOneWidget);
    expect(find.text('System Hosts'), findsOneWidget);
    expect(find.text('SwitchHosts Flutter Shell Ready'), findsOneWidget);

    if (_screenshotPath.isNotEmpty) {
      await _captureBoundaryPng(boundaryKey, _screenshotPath);
      final File file = File(_screenshotPath);
      expect(file.existsSync(), isTrue);
      expect(file.lengthSync(), greaterThan(100));
    }
  });
}
