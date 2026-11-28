// Yeni görsel dil: renkler, yazı tipi ve gradyan kontrastı.
import 'dart:io';
import 'dart:math';

import 'package:cepte_cuzdan/core/ui/app_theme.dart';
import 'package:cepte_cuzdan/core/ui/widgets/hero_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double contrastRatio(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (max(la, lb) + 0.05) / (min(la, lb) + 0.05);
}

void main() {
  test('yazı tipi pubspec\'te kayıtlı ve temada kullanılıyor', () {
    expect(
      File('pubspec.yaml').readAsStringSync(),
      contains('family: PlusJakartaSans'),
    );
    for (final f in ['Regular', 'SemiBold', 'Bold', 'ExtraBold']) {
      expect(File('assets/fonts/PlusJakartaSans-$f.ttf').existsSync(), isTrue);
    }
    expect(
      AppTheme.light().textTheme.bodyMedium!.fontFamily,
      AppTheme.fontFamily,
    );
    expect(
      AppTheme.dark().textTheme.bodyMedium!.fontFamily,
      AppTheme.fontFamily,
    );
  });

  test('zemin, kart ve birincil renkler', () {
    final l = AppTheme.light().colorScheme;
    final d = AppTheme.dark().colorScheme;
    expect(l.surface, const Color(0xFFF4F6FB));
    expect(l.surfaceContainerLow, const Color(0xFFFFFFFF));
    expect(l.primary, const Color(0xFF3B5BDB));
    expect(l.secondary, const Color(0xFF0B7A70));
    expect(l.outlineVariant, const Color(0xFFE8EAF2));
    expect(d.surface, const Color(0xFF0F1220));
    expect(d.surfaceContainerLow, const Color(0xFF181C2B));
    expect(d.primary, const Color(0xFF91A7FF));
    expect(d.secondary, const Color(0xFF63E6BE));
    expect(d.outlineVariant, const Color(0xFF2A2F42));
  });

  for (final (name, b) in [
    ('açık', BrandColors.light),
    ('koyu', BrandColors.dark),
  ]) {
    test('$name temada gradyan uçları beyazla ≥ 4.5:1', () {
      expect(b.heroGradient.colors, hasLength(2));
      for (final c in b.heroGradient.colors) {
        expect(contrastRatio(Colors.white, c), greaterThanOrEqualTo(4.5));
      }
    });
  }

  test('gradyan uçları spec\'teki değerler', () {
    expect(BrandColors.light.heroGradient.colors, const [
      Color(0xFF0B7A70),
      Color(0xFF3B5BDB),
    ]);
    expect(BrandColors.dark.heroGradient.colors, const [
      Color(0xFF0A5F57),
      Color(0xFF2F4AC0),
    ]);
  });

  test('buton stadium, giriş dolgulu, temada BrandColors var', () {
    final t = AppTheme.light();
    expect(t.extension<BrandColors>(), isNotNull);
    expect(AppTheme.dark().extension<BrandColors>(), BrandColors.dark);
    expect(t.inputDecorationTheme.filled, isTrue);
    expect(t.filledButtonTheme.style!.shape!.resolve({}), isA<StadiumBorder>());
    final card = t.cardTheme.shape! as RoundedRectangleBorder;
    expect(card.borderRadius, BorderRadius.circular(20));
  });

  for (final (name, theme) in [
    ('açık', AppTheme.light()),
    ('koyu', AppTheme.dark()),
  ]) {
    test('$name temada alan çerçevesi dolguyla ≥ 3:1', () {
      final d = theme.inputDecorationTheme;
      final side = (d.enabledBorder! as OutlineInputBorder).borderSide;
      expect(contrastRatio(side.color, d.fillColor!), greaterThanOrEqualTo(3));
    });

    test('$name temada hatalı alanın çerçevesi kırmızı', () {
      final d = theme.inputDecorationTheme;
      final err = (d.errorBorder! as OutlineInputBorder).borderSide;
      final focusedErr =
          (d.focusedErrorBorder! as OutlineInputBorder).borderSide;
      expect(err.color, theme.colorScheme.error);
      expect(focusedErr.color, theme.colorScheme.error);
      expect(focusedErr.width, 2);
    });
  }

  for (final (name, b) in [
    ('açık', BrandColors.light),
    ('koyu', BrandColors.dark),
  ]) {
    test('$name temada kahraman kart rozetinde beyaz yazı ≥ 4.5:1', () {
      for (final c in b.heroGradient.colors) {
        final chip = Color.alphaBlend(HeroCard.chipColor, c);
        expect(contrastRatio(Colors.white, chip), greaterThanOrEqualTo(4.5));
      }
    });
  }
}
