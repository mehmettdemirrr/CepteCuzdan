part of '../report_screen.dart';

class ChangeBadge extends StatelessWidget {
  const ChangeBadge(this.change, {super.key, this.color});

  /// `null` = önceki dönemde harcama yok.
  final int? change;

  /// Verilirse renk yerine bu kullanılır (kahraman kartta beyaz).
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final money = MoneyColors.of(context);
    final c = change;
    final (text, tone) = switch (c) {
      null => ('Yeni', Theme.of(context).colorScheme.primary),
      0 => ('%0', Theme.of(context).colorScheme.outline),
      // Giderde artış kötü (gider rengi), azalış iyi (gelir rengi).
      > 0 => ('▲ %$c', money.expense),
      _ => ('▼ %${-c}', money.income),
    };
    return Text(
      text,
      semanticsLabel: spokenChange(c),
      style: Theme.of(context).textTheme.labelMedium
          ?.copyWith(color: color ?? tone),
    );
  }
}

/// Ekran okuyucu için değişim: "▲ %12" yerine "yüzde 12 arttı".
String spokenChange(int? change) => switch (change) {
  null => 'yeni',
  0 => 'değişmedi',
  > 0 => 'yüzde $change arttı',
  _ => 'yüzde ${-change} azaldı',
};

/// Gradyanlı kahraman kart: dönemin toplam gideri (sayan tutar), önceki
/// döneme göre değişim ve (kategori seçili değilse) gelir.
class _TotalsCard extends StatelessWidget {
  const _TotalsCard({required this.data});
  final ReportData data;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Gradyanda yarı saydam beyaz 4,5:1'in altına düşer; hep tam beyaz.
    const soft = Colors.white;
    return HeroCard(
      // Büyük yazıda / dar ekranda Gelir alt satıra iner.
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 16,
        runSpacing: 12,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Toplam gider',
                style: theme.textTheme.labelLarge?.copyWith(color: soft),
              ),
              const SizedBox(height: 4),
              AnimatedAmount(
                data.currentTotal,
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              if (data.currentTotal > 0 || data.previousTotal > 0)
                Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    DecoratedBox(
                      decoration: ShapeDecoration(
                        color: HeroCard.chipColor,
                        shape: const StadiumBorder(),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 3,
                        ),
                        child: ChangeBadge(
                          data.totalChange,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    Text(
                      'önceki döneme göre',
                      style: theme.textTheme.bodySmall?.copyWith(color: soft),
                    ),
                  ],
                ),
            ],
          ),
          if (data.categoryId == null)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Gelir',
                  style: theme.textTheme.labelLarge?.copyWith(color: soft),
                ),
                const SizedBox(height: 4),
                AnimatedAmount(
                  data.incomeTotal,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
