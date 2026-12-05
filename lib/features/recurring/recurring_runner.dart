import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'recurring_provider.dart';

/// Uygulama açıldığında ve öne geldiğinde vadesi gelen düzenli işlemleri
/// kaydeder; bir şey eklendiyse kısa bir bildirim gösterir.
class RecurringRunner extends StatefulWidget {
  const RecurringRunner({super.key, required this.child});

  final Widget child;

  @override
  State<RecurringRunner> createState() => _RecurringRunnerState();
}

class _RecurringRunnerState extends State<RecurringRunner>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _run();
  }

  Future<void> _run() async {
    if (!mounted) return;
    final added = await context.read<RecurringProvider>().runDue();
    if (!mounted || added.isEmpty) return;
    final message = added.length == 1
        ? '${added.single.merchant} eklendi'
        : '${added.length} düzenli işlem eklendi';
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
