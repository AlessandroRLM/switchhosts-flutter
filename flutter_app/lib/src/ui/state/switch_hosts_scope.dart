import 'package:material_ui/material_ui.dart';

import 'switch_hosts_controller.dart';
import 'switch_hosts_state.dart';

final class SwitchHostsScope extends InheritedNotifier<SwitchHostsController> {
  const SwitchHostsScope({
    required SwitchHostsController controller,
    required super.child,
    super.key,
  }) : super(notifier: controller);

  static SwitchHostsController watch(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<SwitchHostsScope>();
    final controller = scope?.notifier;
    if (controller == null) {
      throw StateError('SwitchHostsScope not found in widget tree.');
    }
    return controller;
  }

  static SwitchHostsController read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<SwitchHostsScope>();
    final controller = scope?.notifier;
    if (controller == null) {
      throw StateError('SwitchHostsScope not found in widget tree.');
    }
    return controller;
  }
}

typedef SwitchHostsValueSelector<T> = T Function(SwitchHostsState state);
typedef SwitchHostsSelectorBuilder<T> =
    Widget Function(BuildContext context, T value, Widget? child);

final class SwitchHostsSelector<T> extends StatefulWidget {
  const SwitchHostsSelector({
    required this.selector,
    required this.builder,
    this.child,
    super.key,
  });

  final SwitchHostsValueSelector<T> selector;
  final SwitchHostsSelectorBuilder<T> builder;
  final Widget? child;

  @override
  State<SwitchHostsSelector<T>> createState() => _SwitchHostsSelectorState<T>();
}

final class _SwitchHostsSelectorState<T> extends State<SwitchHostsSelector<T>> {
  SwitchHostsController? _controller;
  ({T value})? _cached;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextController = SwitchHostsScope.read(context);
    if (!identical(_controller, nextController)) {
      _controller?.removeListener(_handleUpdate);
      _controller = nextController;
      _controller?.addListener(_handleUpdate);
      _cached = (value: widget.selector(nextController.state));
    }
  }

  @override
  void didUpdateWidget(covariant SwitchHostsSelector<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    final controller = _controller;
    if (controller != null) {
      _cached = (value: widget.selector(controller.state));
    }
  }

  void _handleUpdate() {
    final controller = _controller;
    if (controller == null || !mounted) return;
    final nextValue = widget.selector(controller.state);
    final previous = _cached;
    if (previous == null || nextValue != previous.value) {
      setState(() {
        _cached = (value: nextValue);
      });
    }
  }

  @override
  void dispose() {
    _controller?.removeListener(_handleUpdate);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cached = _cached;
    final currentValue = cached != null
        ? cached.value
        : widget.selector(
            (_controller ?? SwitchHostsScope.read(context)).state,
          );
    return widget.builder(context, currentValue, widget.child);
  }
}
