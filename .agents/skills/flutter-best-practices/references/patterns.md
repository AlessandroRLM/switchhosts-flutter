# Flutter Patterns & Counterexamples

Minimal examples for framework pitfalls that `flutter analyze` does not catch mechanically.

## 1. Never Create `Future`/`Stream` Inside `build()`

```dart
// Avoid: every setState() re-runs fetchItems() and resets the snapshot
class BadScreen extends StatefulWidget {
  const BadScreen({super.key});
  @override
  State<BadScreen> createState() => _BadScreenState();
}

class _BadScreenState extends State<BadScreen> {
  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<String>>(
      future: fetchItems(), // Re-fired on every rebuild
      builder: (context, snapshot) => Text('${snapshot.data?.length ?? 0}'),
    );
  }
}

// Prefer: cache in initState() (or lift into a ViewModel / async state container)
class GoodScreen extends StatefulWidget {
  const GoodScreen({super.key});
  @override
  State<GoodScreen> createState() => _GoodScreenState();
}

class _GoodScreenState extends State<GoodScreen> {
  late final Future<List<String>> _itemsFuture = fetchItems();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<String>>(
      future: _itemsFuture,
      builder: (context, snapshot) => Text('${snapshot.data?.length ?? 0}'),
    );
  }
}
```

## 2. Dispose Owned Resources & Guard `mounted` Before `setState`

```dart
class SearchBarWidget extends StatefulWidget {
  const SearchBarWidget({required this.onSubmit, super.key});
  final Future<void> Function(String query) onSubmit;

  @override
  State<SearchBarWidget> createState() => _SearchBarWidgetState();
}

class _SearchBarWidgetState extends State<SearchBarWidget> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  bool _saving = false;

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    setState(() => _saving = true);
    await widget.onSubmit(_controller.text);
    if (!mounted) return; // Guard BEFORE setState / BuildContext use
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Saved')),
    );
  }

  @override
  Widget build(BuildContext context) => TextField(
        controller: _controller,
        focusNode: _focusNode,
        enabled: !_saving,
        onSubmitted: (_) => _handleSubmit(),
      );
}
```

## 3. Narrow Rebuilds (`MediaQuery.sizeOf`, `child:`, `StatelessWidget` Classes)

```dart
// Avoid: MediaQuery.of rebuilds on keyboard/text-scale changes; ignoring child rebuilds static subtrees
// final width = MediaQuery.of(context).size.width;

// Prefer: granular InheritedModel query + static child reuse + dedicated const StatelessWidget
class AppShell extends StatelessWidget {
  const AppShell({required this.activeListenable, required this.body, super.key});

  final ValueListenable<bool> activeListenable;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return ValueListenableBuilder<bool>(
      valueListenable: activeListenable,
      child: body, // Reused across rebuilds without recreating Element subtree
      builder: (context, isActive, staticBody) => Column(
        children: [
          _StatusStrip(isActive: isActive, compact: width < 800),
          Expanded(child: staticBody ?? body),
        ],
      ),
    );
  }
}

class _StatusStrip extends StatelessWidget {
  const _StatusStrip({required this.isActive, required this.compact});
  final bool isActive;
  final bool compact;

  @override
  Widget build(BuildContext context) =>
      Text(isActive ? (compact ? 'On' : 'Active') : 'Idle');
}
```

## 4. Slivers Over `shrinkWrap: true` & Avoiding `saveLayer()`

```dart
// Avoid: ListView.builder(shrinkWrap: true, physics: NeverScrollableScrollPhysics(), ...)
// Avoid: Opacity(opacity: 0.5, child: ComplexSubtree())

// Prefer: single-pass lazy slivers + direct alpha on Color
class HostsScrollView extends StatelessWidget {
  const HostsScrollView({required this.header, required this.entries, super.key});
  final Widget header;
  final List<String> entries;

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(child: header),
        SliverList.builder(
          itemCount: entries.length,
          itemBuilder: (context, index) => ColoredBox(
            color: Colors.black.withValues(alpha: 0.04),
            child: Text(entries[index]),
          ),
        ),
      ],
    );
  }
}
```

## 5. Stable Keys & Offloading CPU Work From the Merged UI/Platform Thread

```dart
// Avoid: key: UniqueKey() inside build() (destroys State every frame)
// Prefer: stable domain key
ListView.builder(
  itemCount: items.length,
  itemBuilder: (context, i) => HostTile(key: ValueKey(items[i].id), item: items[i]),
);

// Offload heavy parsing/diffing so UI rendering and native window/tray events never stall
Future<List<String>> parseLargeHostsFile(String raw) =>
    Isolate.run(() => raw.split('\n').where((l) => l.trim().isNotEmpty).toList());
```

## 6. Deterministic Widget Tests

```dart
// Avoid: await tester.pumpAndSettle(); when a CircularProgressIndicator or ticker runs forever
testWidgets('renders loading state then loaded entries', (tester) async {
  await tester.pumpWidget(const MaterialApp(home: HostsPage(repo: FakeHostsRepo())));
  await tester.pump(const Duration(milliseconds: 50));
  expect(find.text('localhost'), findsOneWidget);
});
```
