// Berkay'ın notu (30 Kasım): debugPrint ham istisnayı basarsa SQLite hata
// metnindeki kişisel işlem verisi logcat'e düşebilir. Loglarda yalnızca
// istisnanın türü (`${e.runtimeType}`) yazılır.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Bu satır PR #8'in (Berkay) main.dart değişikliğiyle aynı yerde; çakışma
/// olmasın diye orada düzeltilecek.
const _allowed = {'lib/main.dart: Firebase başlatılamadı'};

void main() {
  test('debugPrint ham istisna metnini loglamıyor', () {
    final rawException = RegExp(r'\$e\b|\$\{e\}|\$error\b|\$\{error\}');
    final call = RegExp(r'debugPrint\(([\s\S]*?)\);');
    final offenders = <String>[];
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        // Asistan modülü Berkay'ın; kendi PR'ında ele alınıyor.
        .where(
          (f) => !f.path.replaceAll('\\', '/').contains('features/assistant/'),
        );
    for (final f in files) {
      final path = f.path.replaceAll('\\', '/');
      for (final m in call.allMatches(f.readAsStringSync())) {
        final args = m.group(1)!;
        if (!rawException.hasMatch(args)) continue;
        if (_allowed.any(
          (a) =>
              a == '$path: ${args.split(':').first.replaceAll("'", '').trim()}',
        )) {
          continue;
        }
        offenders.add('$path: $args');
      }
    }
    expect(offenders, isEmpty);
  });
}
