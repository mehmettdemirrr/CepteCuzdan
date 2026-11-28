part of '../dashboard_screen.dart';

class _RecentCard extends StatelessWidget {
  const _RecentCard({required this.data});
  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    // Başlık kartsız; her işlem kendi kartında (kart içinde kart olmasın).
    final rows = data.recent.isEmpty
        ? const AppCard(
            child: EmptyState(
              icon: Icons.receipt_long_outlined,
              message: 'Henüz işlem yok',
            ),
          )
        : Column(
            key: const Key('recent-card'),
            children: [
              for (final (i, tx) in data.recent.indexed) ...[
                if (i > 0) const SizedBox(height: 8),
                AppCard(
                  padding: EdgeInsets.zero,
                  child: TransactionTile(
                    tx: tx,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => TransactionFormScreen(initial: tx),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, top: 4, bottom: 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Son işlemler',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              TextButton(
                onPressed: () =>
                    AppShell.selectTab(context, AppShell.transactionsTab),
                child: const Text('Tümü'),
              ),
            ],
          ),
        ),
        rows,
      ],
    );
  }
}
