// Yeni görsel dilin ortak bileşenleri: AppCard, HeroCard, AnimatedAmount,
// FadeSlideIn, köşeli CategoryAvatar ve gradyan rozetli EmptyState.
import 'package:cepte_cuzdan/core/format/money.dart';
import 'package:cepte_cuzdan/core/models/default_categories.dart';
import 'package:cepte_cuzdan/core/models/enums.dart';
import 'package:cepte_cuzdan/core/ui/widgets/animated_amount.dart';
import 'package:cepte_cuzdan/core/ui/widgets/app_card.dart';
import 'package:cepte_cuzdan/core/ui/widgets/category_avatar.dart';
import 'package:cepte_cuzdan/core/ui/widgets/empty_state.dart';
import 'package:cepte_cuzdan/core/ui/widgets/fade_slide_in.dart';
import 'package:cepte_cuzdan/core/ui/widgets/hero_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../helpers/pump_app.dart';

Widget _noMotion(Widget child) => Builder(
  builder: (c) => MediaQuery(
    data: MediaQuery.of(c).copyWith(disableAnimations: true),
    child: child,
  ),
);

/// Ekrandaki tutar metni (sayarken ara değerler dahil).
String _shown(WidgetTester t) => t
    .widget<Text>(
      find.descendant(
        of: find.byType(AnimatedAmount),
        matching: find.byType(Text),
      ),
    )
    .data!;

void main() {
  group('AnimatedAmount', () {
    testWidgets('ilk karede ekran okuyucuya son değeri verir', (t) async {
      final h = t.ensureSemantics();
      await pumpApp(t, const AnimatedAmount(15000, type: TxType.expense));
      expect(find.bySemanticsLabel('150,00 lira gider'), findsOneWidget);
      expect(_shown(t), isNot('-₺150,00')); // henüz sayıyor
      await t.pumpAndSettle();
      expect(_shown(t), '-₺150,00');
      h.dispose();
    });

    testWidgets('disableAnimations açıkken hemen son değer', (t) async {
      await pumpApp(
        t,
        _noMotion(const AnimatedAmount(15000, type: TxType.expense)),
      );
      expect(_shown(t), '-₺150,00');
    });

    testWidgets('değer değişince eskiden yeniye gider', (t) async {
      final value = ValueNotifier(10000);
      await pumpApp(
        t,
        ValueListenableBuilder<int>(
          valueListenable: value,
          builder: (_, v, _) => AnimatedAmount(v),
        ),
      );
      await t.pumpAndSettle();
      expect(_shown(t), '₺100,00');
      value.value = 20000;
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      final mid = _shown(t);
      expect(mid, isNot('₺0,00'));
      expect(mid, isNot('₺100,00'));
      expect(mid, isNot('₺200,00'));
      await t.pumpAndSettle();
      expect(_shown(t), '₺200,00');
    });

    testWidgets('TL kodu görünümüne uyar', (t) async {
      await pumpApp(
        t,
        Provider<CurrencyStyle?>.value(
          value: CurrencyStyle.code,
          child: const AnimatedAmount(15000),
        ),
      );
      await t.pumpAndSettle();
      expect(_shown(t), formatKurus(15000, style: CurrencyStyle.code));
    });
  });

  group('FadeSlideIn', () {
    double opacity(WidgetTester t) => t
        .widget<FadeTransition>(
          find.descendant(
            of: find.byType(FadeSlideIn),
            matching: find.byType(FadeTransition),
          ),
        )
        .opacity
        .value;

    testWidgets('disableAnimations açıkken ilk karede tam görünür', (t) async {
      await pumpApp(t, _noMotion(const FadeSlideIn(child: Text('kart'))));
      expect(opacity(t), 1);
    });

    testWidgets('sonunda tam görünür ve yerinde', (t) async {
      await pumpApp(t, const FadeSlideIn(index: 3, child: Text('kart')));
      expect(opacity(t), lessThan(1));
      await t.pumpAndSettle();
      expect(opacity(t), 1);
      final slide = t.widget<SlideTransition>(
        find.descendant(
          of: find.byType(FadeSlideIn),
          matching: find.byType(SlideTransition),
        ),
      );
      expect(slide.position.value, Offset.zero);
    });
  });

  testWidgets('HeroCard içindeki metin beyaz ve Card içerir', (t) async {
    await pumpApp(t, const HeroCard(child: Text('Kalan bütçe')));
    final ctx = t.element(find.text('Kalan bütçe'));
    expect(DefaultTextStyle.of(ctx).style.color, Colors.white);
    expect(IconTheme.of(ctx).color, Colors.white);
    expect(
      find.ancestor(of: find.text('Kalan bütçe'), matching: find.byType(Card)),
      findsOneWidget,
    );
  });

  testWidgets('AppCard Card içerir ve onTap çalışır', (t) async {
    var taps = 0;
    await pumpApp(t, AppCard(onTap: () => taps++, child: const Text('kutu')));
    expect(
      find.ancestor(of: find.text('kutu'), matching: find.byType(Card)),
      findsOneWidget,
    );
    await t.tap(find.text('kutu'));
    expect(taps, 1);
  });

  testWidgets('CategoryAvatar köşeli kare', (t) async {
    await pumpApp(t, CategoryAvatar(defaultCategories.first));
    expect(find.byType(CircleAvatar), findsNothing);
    final box = t.widget<Container>(
      find.descendant(
        of: find.byType(CategoryAvatar),
        matching: find.byType(Container),
      ),
    );
    final deco = box.decoration! as BoxDecoration;
    expect(deco.borderRadius, BorderRadius.circular(12));
  });

  testWidgets('EmptyState ikonu gradyanlı rozette', (t) async {
    await pumpApp(t, const EmptyState(icon: Icons.inbox, message: 'Boş'));
    final badge = t.widget<Container>(
      find
          .ancestor(
            of: find.byIcon(Icons.inbox),
            matching: find.byType(Container),
          )
          .first,
    );
    expect((badge.decoration! as BoxDecoration).gradient, isNotNull);
  });
}
