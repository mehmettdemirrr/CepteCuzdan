import 'package:flutter/material.dart';

import '../app_theme.dart';

/// Yeni görsel dilin kartı: 20 dp köşe, kart rengi, yumuşak gölge.
/// İçinde bir [Card] vardır; [onTap] verilirse dokunma dalgası kartın
/// köşelerine göre kırpılır.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  static const radius = BorderRadius.all(Radius.circular(20));

  @override
  Widget build(BuildContext context) {
    final shadow = BrandColors.of(context).shadow;
    Widget content = Padding(padding: padding, child: child);
    if (onTap != null) content = InkWell(onTap: onTap, child: content);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            // Sıradan kartlarda gölge, kahraman karttakinin üçte biri.
            color: shadow.withValues(alpha: shadow.a * 0.35),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Card(
        clipBehavior: Clip.antiAlias,
        shape: const RoundedRectangleBorder(borderRadius: radius),
        child: content,
      ),
    );
  }
}
