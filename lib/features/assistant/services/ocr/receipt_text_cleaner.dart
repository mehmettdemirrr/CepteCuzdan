import 'dart:math' as math;

import '../gemini/sensitive_data_masker.dart';

/// OCR motorundan gelen tek bir metin satırı ve görseldeki konumu.
class OcrTextLine {
  const OcrTextLine({
    required this.text,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
    this.angleDegrees,
  });

  final String text;
  final double left;
  final double top;
  final double right;
  final double bottom;
  final double? angleDegrees;

  double get centerX => (left + right) / 2;
  double get centerY => (top + bottom) / 2;
  double get height => (bottom - top).abs();
}

/// ML Kit'in sütun/blok bazlı ayırdığı OCR satırlarını görseldeki (Y, X)
/// konumlarına göre gerçek yatay fiş satırları hâlinde yeniden birleştirir.
/// Eğik çekilmiş fişlerde medyan satır açısıyla hizalama düzeltmesi yapar.
String reconstructReceiptLines(List<OcrTextLine> lines) {
  final valid = [
    for (final line in lines)
      if (line.text.trim().isNotEmpty) line,
  ];
  if (valid.isEmpty) return '';

  final angles = [
    for (final line in valid)
      if (line.angleDegrees != null &&
          line.angleDegrees!.isFinite &&
          line.angleDegrees!.abs() <= 45)
        line.angleDegrees!,
  ]..sort();
  final medianAngle = angles.isEmpty ? 0.0 : angles[angles.length ~/ 2];
  final useRotation = medianAngle.abs() >= 0.3;
  final rad = useRotation ? medianAngle * math.pi / 180.0 : 0.0;
  final cosA = useRotation ? math.cos(rad) : 1.0;
  final sinA = useRotation ? math.sin(rad) : 0.0;

  final projected =
      [
        for (final line in valid)
          _ProjectedLine(
            text: line.text.trim(),
            x: useRotation
                ? line.centerX * cosA + line.centerY * sinA
                : line.left,
            y: useRotation
                ? -line.centerX * sinA + line.centerY * cosA
                : line.centerY,
            height: line.height > 0 ? line.height : 12.0,
          ),
      ]..sort((a, b) {
        final dy = a.y.compareTo(b.y);
        return dy != 0 ? dy : a.x.compareTo(b.x);
      });

  final rows = <_OcrRow>[];
  for (final item in projected) {
    if (rows.isEmpty) {
      rows.add(_OcrRow(item));
      continue;
    }
    final current = rows.last;
    final tolerance = math.max(
      4.0,
      math.max(current.avgHeight, item.height) * 0.55,
    );
    if ((item.y - current.avgY).abs() <= tolerance) {
      current.add(item);
    } else {
      rows.add(_OcrRow(item));
    }
  }

  final output = <String>[];
  for (final row in rows) {
    row.items.sort((a, b) => a.x.compareTo(b.x));
    output.add(row.items.map((e) => e.text).join(' '));
  }
  return output.join('\n');
}

class _ProjectedLine {
  const _ProjectedLine({
    required this.text,
    required this.x,
    required this.y,
    required this.height,
  });

  final String text;
  final double x;
  final double y;
  final double height;
}

class _OcrRow {
  _OcrRow(_ProjectedLine first)
    : items = [first],
      _sumY = first.y,
      _sumHeight = first.height;

  final List<_ProjectedLine> items;
  double _sumY;
  double _sumHeight;

  double get avgY => _sumY / items.length;
  double get avgHeight => _sumHeight / items.length;

  void add(_ProjectedLine item) {
    items.add(item);
    _sumY += item.y;
    _sumHeight += item.height;
  }
}

/// Ham OCR çıktısını Gemini'ye göndermeden önce temizler ve kart/kimlik/IBAN
/// numaralarını maskeler. Gereksiz boşlukları, yalnızca ayırıcı çizgilerden
/// oluşan satırları ve ardışık yinelenen satırları kaldırır.
String cleanReceiptText(String rawText) {
  final normalized = rawText.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final lines = normalized.split('\n');
  final cleanedLines = <String>[];

  for (final line in lines) {
    final collapsed = line.trim().replaceAll(RegExp(r'[ \t]+'), ' ');
    if (collapsed.isEmpty) continue;
    // Yalnızca ayırıcı / noktalama karakterlerinden oluşan satırları ele.
    if (_isOnlyPunctuation(collapsed)) continue;
    final masked = maskSensitiveData(collapsed);
    if (cleanedLines.isNotEmpty && cleanedLines.last == masked) continue;
    cleanedLines.add(masked);
  }

  return cleanedLines.join('\n');
}

/// Temizlenmiş OCR metninin Gemini'ye gönderilmeye değer olup olmadığını kontrol eder.
/// Boş, çok kısa, yalnızca gürültü veya yalnızca maskelenmiş hassas numara
/// içeren metinlerde `false` döner.
bool isMeaningfulReceiptText(String cleanedText) {
  final trimmed = stripSensitivePlaceholders(cleanedText).trim();
  if (trimmed.length < 8) return false;

  final alphaNumCount = RegExp(r'[0-9A-Za-zÇĞİÖŞÜçğıöşü]')
      .allMatches(trimmed)
      .length;
  return alphaNumCount >= 4;
}

bool _isOnlyPunctuation(String line) {
  return !RegExp(r'[0-9A-Za-zÇĞİÖŞÜçğıöşü]').hasMatch(line);
}
