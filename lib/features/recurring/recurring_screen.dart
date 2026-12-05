import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/format/recurrence.dart';
import '../../core/models/recurring_rule.dart';
import '../../core/ui/responsive.dart';
import '../../core/ui/widgets/amount_text.dart';
import '../../core/ui/widgets/app_card.dart';
import '../../core/ui/widgets/category_avatar.dart';
import '../../core/ui/widgets/empty_state.dart';
import '../transactions/category_provider.dart';
import 'recurring_form_screen.dart';
import 'recurring_provider.dart';

/// Ayarlar › Düzenli işlemler: her ay kendiliğinden kaydedilen gelir/giderler.
class RecurringScreen extends StatefulWidget {
  const RecurringScreen({super.key});

  @override
  State<RecurringScreen> createState() => _RecurringScreenState();
}

class _RecurringScreenState extends State<RecurringScreen> {
  static final _nextFormat = DateFormat('d MMMM', 'tr_TR');

  /// Kaydırılarak silinen kurallar; liste yenilenene kadar gizlenir
  /// (Dismissible ağaçta kalmasın).
  final _dismissed = <int>{};

  /// Silinemeyip geri gelen satırların anahtar sürümü.
  final _restored = <int, int>{};

  @override
  void initState() {
    super.initState();
    context.read<RecurringProvider>().load();
  }

  void _openForm([RecurringRule? rule]) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RecurringFormScreen(initial: rule),
      ),
    );
  }

  Future<bool> _confirmDelete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Düzenli işlem silinsin mi?'),
        content: const Text('Daha önce kaydedilen işlemler silinmez.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  Future<void> _delete(RecurringRule rule) async {
    setState(() => _dismissed.add(rule.id!));
    final messenger = ScaffoldMessenger.of(context);
    try {
      await context.read<RecurringProvider>().delete(rule.id!);
    } catch (e) {
      debugPrint('Düzenli işlem silinemedi (${e.runtimeType})');
      if (mounted) {
        setState(() {
          _dismissed.remove(rule.id);
          _restored.update(rule.id!, (v) => v + 1, ifAbsent: () => 1);
        });
      }
      messenger.showSnackBar(
        const SnackBar(content: Text('Düzenli işlem silinemedi')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<RecurringProvider>();
    final rules = provider.rules
        .where((r) => !_dismissed.contains(r.id))
        .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Düzenli işlemler')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openForm,
        icon: const Icon(Icons.add),
        label: const Text('Düzenli işlem ekle'),
      ),
      body: SafeArea(
        top: false,
        child: ContentWidth(
          child: rules.isEmpty && provider.loadFailed
              ? EmptyState(
                  icon: Icons.error_outline,
                  message: 'Düzenli işlemler yüklenemedi',
                  action: FilledButton(
                    onPressed: provider.load,
                    child: const Text('Tekrar dene'),
                  ),
                )
              : rules.isEmpty
              ? const EmptyState(
                  icon: Icons.event_repeat,
                  message: 'Henüz düzenli işlem yok',
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
                  children: [
                    AppCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          for (final (i, rule) in rules.indexed) ...[
                            if (i > 0) const Divider(height: 1, indent: 72),
                            _row(rule),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _row(RecurringRule rule) {
    final category = context.watch<CategoryProvider>().byId(rule.categoryId);
    final large = MediaQuery.textScalerOf(context).scale(1) >= 1.5;
    final when =
        '${dayOfMonthLabel(rule.dayOfMonth)} · sonraki: '
        '${_nextFormat.format(rule.nextDue)}'
        '${rule.active ? '' : ' · Duraklatıldı'}';
    final amount = AmountText(rule.amount, type: rule.type);
    return Dismissible(
      key: ValueKey('rule-${rule.id}-${_restored[rule.id] ?? 0}'),
      direction: DismissDirection.endToStart,
      background: Container(
        color: Theme.of(context).colorScheme.errorContainer,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        child: Icon(
          Icons.delete_outline,
          color: Theme.of(context).colorScheme.onErrorContainer,
        ),
      ),
      confirmDismiss: (_) => _confirmDelete(),
      onDismissed: (_) => _delete(rule),
      child: ListTile(
        leading: category == null
            ? const CircleAvatar(child: Icon(Icons.event_repeat))
            : CategoryAvatar(category),
        title: Text(rule.name),
        // Büyük yazıda tutar sağa sığmaz: alt satıra iner.
        subtitle: large
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [Text(when), amount],
              )
            : Text(when),
        trailing: large ? null : amount,
        onTap: () => _openForm(rule),
      ),
    );
  }
}
