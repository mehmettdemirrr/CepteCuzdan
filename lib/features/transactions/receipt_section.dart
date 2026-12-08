import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/format/money.dart';
import '../../core/models/receipt_item.dart';
import '../../core/ui/widgets/amount_text.dart';
import '../../core/ui/widgets/app_card.dart';
import '../../core/ui/widgets/empty_state.dart';
import 'transaction_provider.dart';

/// Asistanla kaydedilmiş işlemin ürün kalemleri ve fiş fotoğrafı. Salt
/// okunurdur; gösterecek bir şey yoksa yer kaplamaz.
class ReceiptSection extends StatefulWidget {
  const ReceiptSection({
    super.key,
    required this.transactionId,
    this.receiptPath,
  });

  final int transactionId;
  final String? receiptPath;

  @override
  State<ReceiptSection> createState() => _ReceiptSectionState();
}

class _ReceiptSectionState extends State<ReceiptSection>
    with AutomaticKeepAliveClientMixin {
  List<ReceiptItem> _items = const [];
  bool _failed = false;

  // Form listesi kaydırılınca bölüm atılıp yeniden yüklenmesin.
  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final txs = context.read<TransactionProvider>();
    try {
      final items = await txs.itemsOf(widget.transactionId);
      if (!mounted) return;
      setState(() {
        _items = items;
        _failed = false;
      });
    } catch (e) {
      debugPrint('Fiş kalemleri okunamadı (${e.runtimeType})');
      if (!mounted) return;
      setState(() => _failed = true);
    }
  }

  void _openPhoto(String path) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => ReceiptPhotoScreen(path: path)),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final path = widget.receiptPath;
    final hasPhoto = path != null && path.isNotEmpty;
    if (_items.isEmpty && !_failed && !hasPhoto) return const SizedBox.shrink();

    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_failed) ...[
              Text(
                'Ürün kalemleri yüklenemedi',
                style: theme.textTheme.titleSmall,
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: _load,
                  child: const Text('Tekrar dene'),
                ),
              ),
            ] else if (_items.isNotEmpty) ...[
              Text(
                'Ürün kalemleri (${_items.length})',
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              for (final item in _items) _ItemRow(item),
            ],
            if (hasPhoto) ...[
              if (_items.isNotEmpty || _failed) const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => _openPhoto(path),
                icon: const Icon(Icons.receipt_long),
                label: const Text('Fiş fotoğrafını göster'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow(this.item);

  final ReceiptItem item;

  static final _quantity = NumberFormat('0.###', 'tr_TR');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = Provider.of<CurrencyStyle?>(context) ?? CurrencyStyle.symbol;
    final q = item.quantity;
    // Miktar 1 ise birim fiyat satır tutarıyla aynıdır, yazılmaz.
    final unit = q > 0 && q != 1 ? (item.price / q).round() : null;

    final name = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(item.name, style: theme.textTheme.bodyMedium),
        if (unit != null)
          Text(
            '${_quantity.format(q)} × ${formatKurus(unit, style: cs)}',
            semanticsLabel:
                '${_quantity.format(q)} çarpı ${spokenAmount(unit)}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
    final price = AmountText(item.price, style: theme.textTheme.bodyMedium);
    // Büyük yazıda tutar sağda sığmaz; adın altına iner.
    final large = MediaQuery.textScalerOf(context).scale(1) >= 1.5;

    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: large
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [name, price],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: name),
                  const SizedBox(width: 12),
                  price,
                ],
              ),
      ),
    );
  }
}

/// Fiş fotoğrafı, yakınlaştırılabilir. Dosya yoksa açıklama gösterir.
class ReceiptPhotoScreen extends StatelessWidget {
  const ReceiptPhotoScreen({super.key, required this.path});

  final String path;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Fiş fotoğrafı')),
      body: SafeArea(
        top: false,
        child: Image.file(
          File(path),
          width: double.infinity,
          height: double.infinity,
          fit: BoxFit.contain,
          semanticLabel: 'Fiş fotoğrafı',
          frameBuilder: (_, child, _, _) =>
              InteractiveViewer(maxScale: 6, child: child),
          errorBuilder: (_, _, _) => const Center(
            child: SingleChildScrollView(
              child: EmptyState(
                icon: Icons.image_not_supported_outlined,
                message: 'Fiş fotoğrafı bulunamadı',
              ),
            ),
          ),
        ),
      ),
    );
  }
}
