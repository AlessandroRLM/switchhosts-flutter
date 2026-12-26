import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:switchhosts_flutter/main.dart';

void main() {
  testWidgets('renders the SwitchHosts two-pane shell', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const SwitchHostsApp());

    expect(find.byKey(const Key('left_panel')), findsOneWidget);
    expect(find.byKey(const Key('main_panel')), findsOneWidget);
    expect(find.text('SwitchHosts'), findsOneWidget);
    expect(find.text('System Hosts'), findsOneWidget);
    expect(find.text('SwitchHosts Flutter Shell Ready'), findsOneWidget);
  });
}
