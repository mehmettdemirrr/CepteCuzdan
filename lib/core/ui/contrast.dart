import 'dart:math';

import 'package:flutter/material.dart';

/// WCAG kontrast oranı (1–21).
double contrastRatio(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (max(x, y) + 0.05) / (min(x, y) + 0.05);
}

/// [color]'ın [background] üzerinde seçilebilen en yakın tonu: oran [minRatio]
/// olana kadar koyu zeminde açılır, açık zeminde koyulaşır. Zaten yeterliyse
/// renk değişmez. Simgeler için 3:1 yeterlidir.
Color readableTone(Color color, Color background, {double minRatio = 3}) {
  final target = textColorOn(background);
  var tone = color;
  for (var t = 0.05; contrastRatio(tone, background) < minRatio; t += 0.05) {
    if (t >= 1) return target;
    tone = Color.lerp(color, target, t)!;
  }
  return tone;
}

/// [background] üzerine yazılacak metin: siyah ya da beyazdan daha okunaklısı
/// (ikisinden biri her renkte en az 4,5:1 verir).
Color textColorOn(Color background) =>
    contrastRatio(Colors.white, background) >=
        contrastRatio(Colors.black, background)
    ? Colors.white
    : Colors.black;
