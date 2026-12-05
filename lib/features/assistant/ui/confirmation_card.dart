import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/format/dates.dart';
import '../../../core/format/money.dart';
import '../../../core/models/enums.dart';
import '../../../core/ui/app_theme.dart';
import '../../../core/ui/widgets/amount_text.dart';
import '../../../core/ui/widgets/app_card.dart';
import '../services/gemini/parsed_expense_draft.dart';
import '../state/assistant_controller.dart';

/// AI tarafından üretilen işlem taslağının onay kartı.
/// Kullanıcı "Kaydet" demeden veritabanına hiçbir şey yazılmaz.
/// Yatay ekranda kaydırılabilir; Kaydet/Düzenle/İptal düğmeleri ≥ 48×48 dp.
class ConfirmationCard extends StatelessWidget {
  const ConfirmationCard({
    super.key,
    required this.pending,
    required this.isSaving,
    required this.onSave,
    required this.onEdit,
    required this.onCancel,
    this.saveErrorMessage,
    this.currencyStyle,
  });

  final PendingDraft pending;
  final bool isSaving;
  final String? saveErrorMessage;
  final CurrencyStyle? currencyStyle;
  final VoidCallback onSave;
  final VoidCallback onEdit;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final money = MoneyColors.of(context);
    final draft = pending.draft;
    final effectiveStyle =
        currencyStyle ??
        Provider.of<CurrencyStyle?>(context) ??
        CurrencyStyle.symbol;
    final amountKurus = tlToKurus(draft.amountTl);
    final typeLabel = draft.type == TxType.income ? 'Gelir' : 'Gider';
    final sourceLabel = switch (draft.source) {
      TxSource.receipt => 'Fiş',
      TxSource.voice => 'Ses',
      TxSource.chat => 'Sohbet',
      TxSource.manual => 'Manuel',
    };
    final largeText = MediaQuery.textScalerOf(context).scale(1) >= 1.5;

    return Provider<CurrencyStyle>.value(
      value: effectiveStyle,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: AppCard(
          padding: EdgeInsets.zero,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(
                      pending.isSaved
                          ? Icons.check_circle_outline
                          : Icons.receipt_long_outlined,
                      color: pending.isSaved ? money.income : scheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        pending.isSaved
                            ? 'Kaydedildi'
                            : 'Onay bekleyen $typeLabel ($sourceLabel)',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: pending.isSaved
                              ? money.income
                              : scheme.onSurface,
                        ),
                      ),
                    ),
                    if (pending.isSaved)
                      IconButton(
                        tooltip: 'Kartı kapat',
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                        onPressed: onCancel,
                        icon: Icon(Icons.close, color: scheme.onSurfaceVariant),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: AmountText(
                    amountKurus,
                    type: draft.type,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    _InfoChip(
                      icon: Icons.category_outlined,
                      label: draft.categoryName,
                    ),
                    _InfoChip(
                      icon: Icons.calendar_today_outlined,
                      label: toDbDate(draft.date),
                    ),
                    if (draft.merchant != null &&
                        draft.merchant!.trim().isNotEmpty)
                      _InfoChip(
                        icon: Icons.storefront_outlined,
                        label: draft.merchant!,
                      ),
                  ],
                ),
                if (draft.usedDefaultDate || draft.usedFallbackCategory) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      if (draft.usedDefaultDate)
                        _WarningNote(
                          text: 'Tarih okunamadı, bugün seçildi.',
                          color: scheme.onSurfaceVariant,
                        ),
                      if (draft.usedFallbackCategory)
                        _WarningNote(
                          text: 'Kategori eşleşmedi, Diğer seçildi.',
                          color: scheme.onSurfaceVariant,
                        ),
                    ],
                  ),
                ],
                if (draft.items.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  const Divider(height: 1),
                  const SizedBox(height: 6),
                  Text(
                    'Ürün kalemleri (${draft.items.length})',
                    style: theme.textTheme.labelMedium,
                  ),
                  const SizedBox(height: 4),
                  for (final item in draft.items) ...[
                    _ReceiptItemRow(
                      item: item,
                      style: effectiveStyle,
                      largeText: largeText,
                    ),
                  ],
                ],
                if (saveErrorMessage != null) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(Icons.error_outline, size: 18, color: scheme.error),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          saveErrorMessage!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.error,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (!pending.isSaved) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(48, 48),
                        ),
                        onPressed: isSaving ? null : onSave,
                        icon: isSaving
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.check),
                        label: Text(isSaving ? 'Kaydediliyor…' : 'Kaydet'),
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(48, 48),
                        ),
                        onPressed: isSaving ? null : onEdit,
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Düzenle'),
                      ),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                        ),
                        onPressed: isSaving ? null : onCancel,
                        icon: const Icon(Icons.close),
                        label: const Text('İptal'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  const _InfoChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: scheme.onSurface),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: scheme.onSurface),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WarningNote extends StatelessWidget {
  const _WarningNote({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.info_outline, size: 14, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            text,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: color),
          ),
        ),
      ],
    );
  }
}

class _ReceiptItemRow extends StatelessWidget {
  const _ReceiptItemRow({
    required this.item,
    required this.style,
    required this.largeText,
  });

  final ParsedReceiptItem item;
  final CurrencyStyle style;
  final bool largeText;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final money = MoneyColors.of(context);
    final brand = BrandColors.of(context);

    final unitText = _formatUnitPriceText(item, style);
    final hasDiscount = item.discountTl != null && item.discountTl! > 0;
    final discKurus = hasDiscount ? tlToKurus(item.discountTl!) : 0;
    final origKurus = hasDiscount
        ? tlToKurus(item.priceTl + item.discountTl!)
        : 0;

    final priceWidget = Column(
      crossAxisAlignment: largeText
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: [
        if (discKurus > 0)
          Text(
            formatKurus(origKurus, style: style),
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
              decoration: TextDecoration.lineThrough,
              decorationColor: scheme.onSurfaceVariant,
            ),
          ),
        AmountText(
          tlToKurus(item.priceTl),
          style: theme.textTheme.bodySmall?.copyWith(
            fontWeight: discKurus > 0 ? FontWeight.w600 : null,
          ),
        ),
      ],
    );

    final detailsWidget = (unitText != null || discKurus > 0)
        ? Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (unitText != null)
                  Text(
                    unitText,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                if (discKurus > 0)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: brand.incomeTint,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.local_offer_outlined,
                            size: 11,
                            color: money.income,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            '-${formatKurus(discKurus, style: style)} indirim',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: money.income,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          )
        : null;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: largeText
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _formatItemLabel(item.name, item.quantity),
                  style: theme.textTheme.bodySmall,
                ),
                ?detailsWidget,
                const SizedBox(height: 2),
                priceWidget,
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _formatItemLabel(item.name, item.quantity),
                        style: theme.textTheme.bodySmall,
                      ),
                      ?detailsWidget,
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                priceWidget,
              ],
            ),
    );
  }
}

/// Fiş kaleminde miktar 1 ise yalnızca ürün adını, tam sayı ise ondalıksız
/// (`×2`), ondalıklı ise Türkçe virgüllü (`×1,5`) biçimi döndürür.
String _formatItemLabel(String name, double quantity) {
  if (quantity == 1) return name;
  final qtyText = quantity == quantity.roundToDouble()
      ? quantity.toInt().toString()
      : quantity.toString().replaceAll('.', ',');
  return '$name ×$qtyText';
}

/// Miktar ≠ 1 ise birim fiyat metnini (`₺35,00 / adet` veya `₺60,00 / birim`) döndürür.
String? _formatUnitPriceText(ParsedReceiptItem item, CurrencyStyle style) {
  if (item.quantity <= 0 || item.quantity == 1) return null;
  final unitKurus = tlToKurus(item.priceTl / item.quantity);
  if (unitKurus <= 0) return null;
  final unitLabel = item.quantity == item.quantity.roundToDouble()
      ? 'adet'
      : 'birim';
  return '${formatKurus(unitKurus, style: style)} / $unitLabel';
}
