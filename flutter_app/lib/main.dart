import 'package:material_ui/material_ui.dart';

void main() {
  runApp(const SwitchHostsApp());
}

final class SwitchHostsApp extends StatelessWidget {
  const SwitchHostsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SwitchHosts',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: .fromSeed(seedColor: Colors.blue),
        useMaterial3: true,
      ),
      home: const _SwitchHostsSmokeShell(),
    );
  }
}

final class _SwitchHostsSmokeShell extends StatelessWidget {
  const _SwitchHostsSmokeShell();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Row(
        children: [
          SizedBox(
            key: Key('left_panel'),
            width: 270,
            child: ColoredBox(
              color: Color(0xFFF5F6F8),
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: .start,
                  children: [
                    Text(
                      'SwitchHosts',
                      style: TextStyle(fontSize: 18, fontWeight: .w600),
                    ),
                    SizedBox(height: 12),
                    Text('System Hosts'),
                  ],
                ),
              ),
            ),
          ),
          VerticalDivider(width: 1),
          Expanded(
            key: Key('main_panel'),
            child: Center(
              child: Text('SwitchHosts Flutter Shell Ready'),
            ),
          ),
        ],
      ),
    );
  }
}
