import 'package:flutter/material.dart';

import '../app_theme.dart';

/// Gradyan zeminli "kahraman" kart (Ana Sayfa'da kalan bütçe, Raporlar'da
/// toplam gider). İçindeki metin ve ikonlar beyazdır; gradyan uçları beyazla
/// en az 4,5:1 kontrastta (bkz. [BrandColors]).
class HeroCard extends StatelessWidget {
  const HeroCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  static const radius = BorderRadius.all(Radius.circular(24));

  /// Kart içindeki küçük rozetlerin zemini (siyah %15): üzerindeki beyaz
  /// yazı gradyanın her iki ucunda da ≥ 4,5:1 kalır.
  static const chipColor = Color(0x26000000);

  @override
  Widget build(BuildContext context) {
    final gradient = BrandColors.of(context).heroGradient;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: gradient.colors.last.withValues(alpha: 0.35),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Card(
        clipBehavior: Clip.antiAlias,
        color: Colors.transparent,
        shape: const RoundedRectangleBorder(borderRadius: radius),
        child: Ink(
          decoration: BoxDecoration(gradient: gradient),
          child: Padding(
            padding: padding,
            child: IconTheme.merge(
              data: const IconThemeData(color: Colors.white),
              child: DefaultTextStyle.merge(
                style: const TextStyle(color: Colors.white),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
