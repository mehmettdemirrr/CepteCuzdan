part of '../dashboard_screen.dart';

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child, this.action});

  final String title;
  final Widget child;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              ?action,
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

/// Gradyanlı kahraman kart: kalan bütçe sayarak yükselir, altında beyaz
/// ilerleme çubuğu ve "₺X harcandı · ₺Y bütçe".
class _RemainingCard extends StatelessWidget {
  const _RemainingCard({required this.data});
  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final overall = data.overall;
    final remaining = data.remaining;
    final cs = Provider.of<CurrencyStyle?>(context) ?? CurrencyStyle.symbol;
    final soft = Colors.white.withValues(alpha: 0.85);
    final label = Text(
      'Kalan Bütçe',
      style: theme.textTheme.labelLarge?.copyWith(color: soft),
    );

    if (overall == null || remaining == null) {
      return HeroCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            label,
            const SizedBox(height: 4),
            Text(
              'Bütçe tanımlanmadı',
              style: theme.textTheme.titleLarge?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: BrandColors.of(context)
                    .heroGradient
                    .colors
                    .last,
              ),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const BudgetSettingsScreen(),
                ),
              ),
              child: const Text('Bütçe belirle'),
            ),
          ],
        ),
      );
    }

    final meta = theme.textTheme.bodySmall?.copyWith(color: soft);
    return HeroCard(
      // Ekran okuyucu: ilerleme çubuğunun yalın yüzdesi ve ₺ işaretleri
      // yerine tek bir cümle.
      child: Semantics(
        container: true,
        excludeSemantics: true,
        label:
            'Kalan bütçe: ${spokenAmount(remaining)}. '
            '${spokenAmount(overall.budget.limitAmount)}lık bütçenin '
            '${spokenAmount(overall.spent)}sı harcandı, '
            'yüzde ${(overall.ratio * 100).round()}.',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            label,
            const SizedBox(height: 4),
            // Bütçe aşılınca da beyaz: gradyanda kırmızı okunmaz; durum
            // altta yazıyla söylenir.
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: AnimatedAmount(
                remaining,
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: overall.ratio.clamp(0, 1).toDouble(),
                minHeight: 8,
                color: Colors.white,
                backgroundColor: Colors.white.withValues(alpha: 0.25),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 2,
              children: [
                Text(
                  '${formatKurus(overall.spent, style: cs)} harcandı',
                  style: meta,
                ),
                Text(
                  '${formatKurus(overall.budget.limitAmount, style: cs)} bütçe',
                  style: meta,
                ),
              ],
            ),
            if (remaining < 0) ...[
              const SizedBox(height: 4),
              Text(
                'Bütçe aşıldı',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

Color _levelColor(BuildContext context, BudgetLevel level) {
  final scheme = Theme.of(context).colorScheme;
  return switch (level) {
    BudgetLevel.ok => scheme.primary,
    BudgetLevel.warning => Colors.orange.shade700,
    BudgetLevel.exceeded => MoneyColors.of(context).expense,
  };
}

class _IncomeExpenseRow extends StatelessWidget {
  const _IncomeExpenseRow({required this.data});
  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    final money = MoneyColors.of(context);
    final brand = BrandColors.of(context);
    Widget tile(
      String label,
      int amount,
      Color color,
      Color tint,
      IconData icon,
    ) => AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
                child: Icon(icon, size: 16, color: color),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.labelLarge,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: AnimatedAmount(
              amount,
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(color: color, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
    final income = tile(
      'Gelir',
      data.summary.incomeTotal,
      money.income,
      brand.incomeTint,
      Icons.arrow_downward,
    );
    final expense = tile(
      'Gider',
      data.summary.expenseTotal,
      money.expense,
      brand.expenseTint,
      Icons.arrow_upward,
    );
    // Büyük yazıda yan yana sığmaz: alt alta.
    if (MediaQuery.textScalerOf(context).scale(1) >= 1.5) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [income, const SizedBox(height: 12), expense],
      );
    }
    return Row(
      children: [
        Expanded(child: income),
        const SizedBox(width: 12),
        Expanded(child: expense),
      ],
    );
  }
}

/// Limitine yaklaşan / aşan kategoriler: dolgulu, yuvarlak çipler.
class _BudgetBadges extends StatelessWidget {
  const _BudgetBadges({required this.lines});
  final List<BudgetLine> lines;

  @override
  Widget build(BuildContext context) {
    final categories = context.watch<CategoryProvider>();
    final scheme = Theme.of(context).colorScheme;
    final brand = BrandColors.of(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final l in lines.where((l) => l.level != BudgetLevel.ok))
          Chip(
            backgroundColor: l.level == BudgetLevel.exceeded
                ? brand.expenseTint
                : scheme.tertiaryContainer,
            side: BorderSide.none,
            avatar: Icon(
              l.level == BudgetLevel.exceeded
                  ? Icons.error_outline
                  : Icons.warning_amber,
              size: 18,
              color: _levelColor(context, l.level),
            ),
            label: Text(
              '${categories.byId(l.budget.categoryId!)?.name ?? 'Kategori'} '
              '${l.level == BudgetLevel.exceeded ? 'aşıldı' : '%${(l.ratio * 100).floor()}'}',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: l.level == BudgetLevel.exceeded
                    ? scheme.onSurface
                    : scheme.onTertiaryContainer,
              ),
            ),
          ),
      ],
    );
  }
}
