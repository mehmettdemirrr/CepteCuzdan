import 'package:flutter/material.dart';

import '../../models/category.dart';
import '../category_icons.dart';
import '../contrast.dart';

/// Kategorinin renginde, köşeleri yuvarlatılmış kare zemin üzerinde ikonu.
/// İkonun tonu, zeminden seçilmesi için temaya göre açılır ya da koyulaşır.
class CategoryAvatar extends StatelessWidget {
  const CategoryAvatar(this.category, {super.key, this.size = 40});

  final Category category;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = Color(category.color);
    final tile = color.withValues(alpha: 0.16);
    final card = Theme.of(context).colorScheme.surfaceContainerLow;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tile,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(
        iconFor(category.icon),
        color: readableTone(color, Color.alphaBlend(tile, card)),
        size: size * 0.55,
      ),
    );
  }
}
