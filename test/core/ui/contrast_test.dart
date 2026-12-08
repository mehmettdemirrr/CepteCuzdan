// Kategori renkleri kullanıcı seçimi ve iki temada ortak; ikon ve grafik
// yazısı her renkte seçilebilmeli (WCAG: simge ≥ 3:1, metin ≥ 4,5:1).
import 'dart:math';

import 'package:cepte_cuzdan/core/models/category.dart';
import 'package:cepte_cuzdan/core/models/enums.dart';
import 'package:cepte_cuzdan/core/models/transaction_record.dart';
import 'package:cepte_cuzdan/core/ui/category_icons.dart';
import 'package:cepte_cuzdan/core/ui/widgets/category_avatar.dart';
import 'package:cepte_cuzdan/features/dashboard/dashboard_screen.dart';
import 'package:cepte_cuzdan/features/reports/report_screen.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart' hide Category;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (max(x, y) + 0.05) / (min(x, y) + 0.05);
}

Color _card(WidgetTester t, Finder f) =>
    Theme.of(t.element(f)).cardTheme.color!;

/// Yedi varsayılan gider kategorisinin her birinde bu ay harcama.
Future<TestDeps> _allCategories() async {
  final d = TestDeps();
  final now = DateTime.now();
  for (var id = 1; id <= 7; id++) {
    await d.txs.add(
      TransactionRecord(
        type: TxType.expense,
        amount: 10000,
        categoryId: id,
        date: DateTime(now.year, now.month, now.day),
        source: TxSource.manual,
        createdAt: now,
      ),
    );
  }
  return d;
}

void main() {
  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('kategori ikonu her renkte seçilir (${mode.name})', (t) async {
      await pumpApp(
        t,
        Wrap(
          children: [
            for (final c in categoryPalette)
              CategoryAvatar(
                Category(
                  name: 'x',
                  type: TxType.expense,
                  color: c.toARGB32(),
                  icon: 'category',
                ),
              ),
          ],
        ),
        themeMode: mode,
      );
      final avatars = find.byType(CategoryAvatar);
      expect(avatars, findsNWidgets(categoryPalette.length));
      for (var i = 0; i < categoryPalette.length; i++) {
        final box = t.widget<Container>(
          find.descendant(of: avatars.at(i), matching: find.byType(Container)),
        );
        final icon = t.widget<Icon>(
          find.descendant(of: avatars.at(i), matching: find.byType(Icon)),
        );
        final tile = Color.alphaBlend(
          (box.decoration! as BoxDecoration).color!,
          _card(t, avatars.at(i)),
        );
        expect(
          _contrast(icon.color!, tile),
          greaterThanOrEqualTo(3),
          reason: '${categoryPalette[i]}',
        );
      }
    });

    testWidgets('rapor grafiğinin ikonları seçilir (${mode.name})', (t) async {
      await pumpApp(
        t,
        const ReportScreen(),
        deps: await _allCategories(),
        themeMode: mode,
      );
      await t.pumpAndSettle();
      final chart = find.byType(BarChart);
      final icons = t.widgetList<Icon>(
        find.descendant(of: chart, matching: find.byType(Icon)),
      );
      expect(icons, hasLength(7));
      for (final i in icons) {
        expect(
          _contrast(i.color!, _card(t, chart)),
          greaterThanOrEqualTo(3),
          reason: '${i.icon}',
        );
      }
    });
  }

  testWidgets('pasta dilimindeki yüzde her renkte okunur', (t) async {
    await pumpApp(t, const DashboardScreen(), deps: await _allCategories());
    await t.pumpAndSettle();
    final sections = t.widget<PieChart>(find.byType(PieChart)).data.sections;
    expect(sections, hasLength(7));
    for (final s in sections) {
      expect(
        _contrast(s.titleStyle!.color!, s.color),
        greaterThanOrEqualTo(4.5),
        reason: '${s.color}',
      );
    }
  });
}
