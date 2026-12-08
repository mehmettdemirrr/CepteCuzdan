import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/format/money.dart';
import '../../core/format/recurrence.dart';
import '../../core/models/enums.dart';
import '../../core/models/recurring_rule.dart';
import '../../core/ui/responsive.dart';
import '../../core/ui/widgets/category_avatar.dart';
import '../transactions/category_provider.dart';
import 'recurring_provider.dart';

/// Düzenli işlem ekleme / düzenleme.
class RecurringFormScreen extends StatefulWidget {
  const RecurringFormScreen({super.key, this.initial});

  final RecurringRule? initial;

  @override
  State<RecurringFormScreen> createState() => _RecurringFormScreenState();
}

class _RecurringFormScreenState extends State<RecurringFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late TxType _type;
  late final TextEditingController _name;
  late final TextEditingController _amount;
  int? _categoryId;

  /// Yeni kuralda boş: kullanıcı günü bilerek seçsin (bugün sessizce
  /// kaydedilmesin).
  int? _day;
  late bool _active;
  bool _saving = false;

  static final _dateFormat = DateFormat('d MMMM y', 'tr_TR');

  bool get _isEdit => widget.initial != null;

  @override
  void initState() {
    super.initState();
    final i = widget.initial;
    _type = i?.type ?? TxType.expense;
    _name = TextEditingController(text: i?.name ?? '');
    _amount = TextEditingController(
      text: i == null ? '' : formatKurusInput(i.amount),
    );
    _categoryId = i?.categoryId;
    _day = i?.dayOfMonth;
    _active = i?.active ?? true;
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  /// Kaydedilince ilk / sonraki kaydın tarihi (RecurringProvider ile aynı
  /// kural).
  DateTime _nextDue(int day, DateTime today) {
    final i = widget.initial;
    if (i == null) return firstDue(day, today);
    if (_active && !i.active) return resumeDue(i.nextDue, day, today);
    if (i.dayOfMonth == day) return i.nextDue;
    return rescheduleDue(i.nextDue, day);
  }

  Future<void> _delete() async {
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
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await context.read<RecurringProvider>().delete(widget.initial!.id!);
    } catch (e) {
      debugPrint('Düzenli işlem silinemedi (${e.runtimeType})');
      messenger.showSnackBar(
        const SnackBar(content: Text('Düzenli işlem silinemedi')),
      );
      return;
    }
    if (mounted) navigator.pop(true);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final rules = context.read<RecurringProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final amount = parseTlToKurus(_amount.text)!;
    setState(() => _saving = true);
    try {
      final i = widget.initial;
      if (i == null) {
        await rules.add(
          name: _name.text,
          type: _type,
          amount: amount,
          categoryId: _categoryId!,
          dayOfMonth: _day!,
          active: _active,
        );
      } else {
        await rules.update(
          i.copyWith(
            name: _name.text,
            type: _type,
            amount: amount,
            categoryId: _categoryId,
            dayOfMonth: _day!,
            active: _active,
          ),
        );
      }
    } catch (e) {
      // Form açık kalır, girilen değerler kaybolmaz.
      debugPrint('Düzenli işlem kaydedilemedi (${e.runtimeType})');
      if (!mounted) return;
      setState(() => _saving = false);
      messenger.showSnackBar(
        const SnackBar(content: Text('Düzenli işlem kaydedilemedi')),
      );
      return;
    }
    if (!mounted) return;
    navigator.pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final categories = context.watch<CategoryProvider>().ofType(_type);
    final selected = categories.any((c) => c.id == _categoryId)
        ? _categoryId
        : null;
    final amountStyle = theme.textTheme.displaySmall?.copyWith(
      fontWeight: FontWeight.w800,
    );
    final today = context.read<RecurringProvider>().now();

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Düzenli işlemi düzenle' : 'Yeni düzenli işlem'),
        actions: [
          if (_isEdit)
            IconButton(
              tooltip: 'Sil',
              icon: const Icon(Icons.delete_outline),
              onPressed: _saving ? null : _delete,
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: ContentWidth(
          maxWidth: kMaxFormWidth,
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                SegmentedButton<TxType>(
                  segments: const [
                    ButtonSegment(
                      value: TxType.expense,
                      label: Text('Gider'),
                      icon: Icon(Icons.arrow_upward),
                    ),
                    ButtonSegment(
                      value: TxType.income,
                      label: Text('Gelir'),
                      icon: Icon(Icons.arrow_downward),
                    ),
                  ],
                  selected: {_type},
                  onSelectionChanged: (s) => setState(() {
                    _type = s.first;
                    _categoryId = null;
                  }),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  key: const Key('recurring-amount'),
                  controller: _amount,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  textAlign: TextAlign.center,
                  style: amountStyle,
                  decoration: InputDecoration(
                    labelText: 'Tutar',
                    prefix: ExcludeSemantics(
                      child: Text('₺ ', style: amountStyle),
                    ),
                    hintText: '0,00',
                    hintStyle: amountStyle?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return 'Tutar giriniz';
                    final k = parseTlToKurus(v);
                    if (k == null || k <= 0) return 'Geçerli bir tutar giriniz';
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  key: const Key('recurring-name'),
                  controller: _name,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Ad',
                    hintText: 'Kira, maaş, abonelik…',
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Ad giriniz' : null,
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<int>(
                  key: const Key('recurring-category'),
                  initialValue: selected,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Kategori'),
                  items: [
                    for (final c in categories)
                      DropdownMenuItem(
                        value: c.id,
                        child: Row(
                          children: [
                            CategoryAvatar(c, size: 28),
                            const SizedBox(width: 12),
                            Flexible(
                              child: Text(
                                c.name,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                  onChanged: (v) => setState(() => _categoryId = v),
                  validator: (v) => v == null ? 'Kategori seçiniz' : null,
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<int>(
                  key: const Key('recurring-day'),
                  initialValue: _day,
                  isExpanded: true,
                  menuMaxHeight: 320,
                  decoration: InputDecoration(
                    labelText: 'Ayın günü',
                    helperText: (_day ?? 0) >= 29
                        ? 'Kısa aylarda ayın son günü'
                        : null,
                  ),
                  items: [
                    for (var d = 1; d <= 31; d++)
                      DropdownMenuItem(
                        value: d,
                        child: Text(
                          dayOfMonthLabel(d),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _day = v);
                  },
                  validator: (v) => v == null ? 'Gün seçiniz' : null,
                ),
                SwitchListTile(
                  key: const Key('recurring-active'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Aktif'),
                  subtitle: const Text('Kapalıyken kayıt yapılmaz'),
                  value: _active,
                  onChanged: (v) => setState(() => _active = v),
                ),
                if (_day != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    '${_isEdit ? 'Sonraki kayıt' : 'İlk kayıt'}: '
                    '${_dateFormat.format(_nextDue(_day!, today))}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: const Text('Kaydet'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
