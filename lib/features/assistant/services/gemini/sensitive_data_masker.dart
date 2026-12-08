/// Gemini API'ye gönderilmeden önce fiş OCR metni, sesli komut ve sohbet
/// girdilerindeki hassas kişisel/finansal numaraları (kart numarası, T.C.
/// kimlik numarası, IBAN, CVV/CVC) yerelde maskeler.
///
/// Tutarlar (`1.234,50`, `*48,00`), tarihler (`08.11.2026`), saatler, VKN
/// (10 hane) ve 0 ile başlayan telefon numaralarına dokunmaz.
String maskSensitiveData(String input) {
  if (input.isEmpty) return input;

  var out = input;

  // 1. Türk IBAN (TR + 24 rakam, boşluk/tireli veya bitişik).
  out = out.replaceAll(_ibanPattern, '[IBAN]');

  // 2. Kısmen maskelenmiş POS fişi kart numaraları (ör. 4543 60** **** 1234).
  out = out.replaceAllMapped(_partiallyMaskedCardPattern, (m) {
    final raw = m.group(0)!;
    final compact = raw.replaceAll(_sepPattern, '');
    if (compact.length < 13 || compact.length > 19) return raw;
    final maskCount = _maskCharPattern.allMatches(compact).length;
    final digitCount = _digitPattern.allMatches(compact).length;
    if (maskCount >= 2 && digitCount >= 2) {
      return '[KART_NO]';
    }
    return raw;
  });

  // 3. Boşluk veya tireyle gruplanmış kart numaraları (4-4-4-4, Amex 4-6-5).
  out = out.replaceAll(_groupedCardPattern, '[KART_NO]');

  // 4. Etiketli kart numaraları (KART NO, KREDİ KARTI, CARD NO, PAN).
  out = out.replaceAllMapped(_labeledCardPattern, (m) {
    final label = m.group(1)!;
    final value = m.group(2)!;
    final compact = value.replaceAll(_sepPattern, '');
    if (compact.length < 12 || compact.length > 19) return m.group(0)!;
    return '$label[KART_NO]';
  });

  // 5. Bitişik 13-19 haneli kart numaraları (15-19 her zaman, 13-14 Luhn ile).
  out = out.replaceAllMapped(_continuousCardPattern, (m) {
    final digits = m.group(0)!;
    if (digits.length >= 15 || _passesLuhn(digits)) {
      return '[KART_NO]';
    }
    return digits;
  });

  // 6. Etiketli T.C. kimlik numaraları (T.C. Kimlik No, TCKN, TC NO, TC: ...).
  out = out.replaceAllMapped(_labeledTcknPattern, (m) {
    final label = m.group(1)!;
    final value = m.group(2)!;
    final compact = value.replaceAll(_sepPattern, '');
    final digits = _digitPattern.allMatches(compact).length;
    if (compact.length < 10 || compact.length > 12 || digits < 3) {
      return m.group(0)!;
    }
    return '$label[KIMLIK_NO]';
  });

  // 7. Etiketsiz gruplu 11 haneli TCKN (123 456 789 01 veya 123-456-789-01).
  out = out.replaceAll(_groupedTcknPattern, '[KIMLIK_NO]');

  // 8. Etiketsiz bitişik 11 haneli TCKN (1-9 ile başlar; 05.. telefon hariç).
  out = out.replaceAll(_continuousTcknPattern, '[KIMLIK_NO]');

  // 9. Etiketli güvenlik kodu (CVV/CVC/CVV2/CVC2).
  out = out.replaceAllMapped(
    _labeledCvvPattern,
    (m) => '${m.group(1)}[GUVENLIK_KODU]',
  );

  return out;
}

/// Maskeleme yer tutucularını ([KART_NO], [KIMLIK_NO], [IBAN], [GUVENLIK_KODU])
/// metinden temizler (anlamlı fiş metni kontrolü için).
String stripSensitivePlaceholders(String input) =>
    input.replaceAll(_placeholderPattern, ' ');

final RegExp _sepPattern = RegExp(r'[\s\-]');
final RegExp _digitPattern = RegExp(r'[0-9]');
final RegExp _maskCharPattern = RegExp(r'[\*xX●•]');
final RegExp _placeholderPattern = RegExp(
  r'\[(?:KART_NO|KIMLIK_NO|IBAN|GUVENLIK_KODU)\]',
);

final RegExp _ibanPattern = RegExp(
  r'(?<![A-Za-z0-9])TR\s*\d{2}(?:[\s\-]?\d{4}){5}[\s\-]?\d{2}(?![A-Za-z0-9])',
  caseSensitive: false,
);

final RegExp _partiallyMaskedCardPattern = RegExp(
  r'(?<![0-9A-Za-z])(?:[0-9\*xX●•]{4}[\s\-]?){3}[0-9\*xX●•]{3,7}(?![0-9A-Za-z])',
);

final RegExp _groupedCardPattern = RegExp(
  r'(?<![0-9.,])(?:\d{4}(?:[\s\-]\d{4}){3}(?:[\s\-]\d{1,3})?|\d{4}[\s\-]\d{6}[\s\-]\d{5})(?![0-9.,])',
);

final RegExp _labeledCardPattern = RegExp(
  r'((?<![A-Za-zÇĞİÖŞÜçğıöşü])(?:kred[iıİI]\s*kart[iıİI]|banka\s*kart[iıİI]|kart\s*(?:no|numara(?:s[iıİI]|m)?|num)|card\s*(?:no|number)|pan)(?![A-Za-zÇĞİÖŞÜçğıöşü])\s*[:=\-#]?\s*)([0-9\*xX#●•](?:[\s\-]?[0-9\*xX#●•]){11,22})(?![0-9.,])',
  caseSensitive: false,
);

final RegExp _continuousCardPattern = RegExp(
  r'(?<![0-9.,])\d{13,19}(?![0-9.,])',
);

final RegExp _labeledTcknPattern = RegExp(
  r'((?<![A-Za-zÇĞİÖŞÜçğıöşü])(?:t\.?\s*c\.?\s*(?:k\.?\s*n\.?|k[iıİI]ml[iıİI]k\s*(?:no|numara(?:s[iıİI]|m)?|num)?|no|numara(?:s[iıİI]|m)?)?|tckn|k[iıİI]ml[iıİI]k\s*(?:no|numara(?:s[iıİI]|m)?|num)?)(?![A-Za-zÇĞİÖŞÜçğıöşü])\s*[:=\-#]?\s*)([0-9\*xX●•](?:[\s\-]?[0-9\*xX●•]){9,12})(?![0-9.,])',
  caseSensitive: false,
);

final RegExp _groupedTcknPattern = RegExp(
  r'(?<![0-9.,])[1-9]\d{2}[\s\-]\d{3}[\s\-]\d{3}[\s\-]\d{2}(?![0-9.,])',
);

final RegExp _continuousTcknPattern = RegExp(
  r'(?<![0-9.,])[1-9]\d{10}(?![0-9.,])',
);

final RegExp _labeledCvvPattern = RegExp(
  r'((?<![A-Za-zÇĞİÖŞÜçğıöşü])(?:cvv2?|cvc2?|g[uüÜ]venl[iıİI]k\s*kodu)(?![A-Za-zÇĞİÖŞÜçğıöşü])\s*[:=\-#]?\s*)\d{3,4}(?![0-9.,])',
  caseSensitive: false,
);

bool _passesLuhn(String digits) {
  var sum = 0;
  var alternate = false;
  for (var i = digits.length - 1; i >= 0; i--) {
    var n = digits.codeUnitAt(i) - 48;
    if (n < 0 || n > 9) return false;
    if (alternate) {
      n *= 2;
      if (n > 9) n -= 9;
    }
    sum += n;
    alternate = !alternate;
  }
  return sum % 10 == 0;
}
