import 'package:cepte_cuzdan/features/assistant/services/ocr/receipt_text_cleaner.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('cleanReceiptText', () {
    test('fazla boşlukları, boş satırları ve ayırıcı çizgileri temizler', () {
      const raw = '''
      
      MİGROS   TİCARET  A.Ş.
      ------------------------
      TARİH : 08.11.2026   14:32
      ========================
      SÜT 1L          35,50
      EKMEK           12,50
      ************************
      TOPLAM         *48,00
      
      ''';

      final cleaned = cleanReceiptText(raw);

      expect(
        cleaned,
        'MİGROS TİCARET A.Ş.\n'
        'TARİH : 08.11.2026 14:32\n'
        'SÜT 1L 35,50\n'
        'EKMEK 12,50\n'
        'TOPLAM *48,00',
      );
    });

    test('ardışık yinelenen satırları tekilleştirir', () {
      const raw =
          'BİM BİRLEŞİK MAĞAZALAR\nBİM BİRLEŞİK MAĞAZALAR\nTOPLAM 120,00';
      expect(cleanReceiptText(raw), 'BİM BİRLEŞİK MAĞAZALAR\nTOPLAM 120,00');
    });
  });

  group('isMeaningfulReceiptText', () {
    test('boş, çok kısa veya yalnızca noktalama içeren metinleri reddeder', () {
      expect(isMeaningfulReceiptText(''), isFalse);
      expect(isMeaningfulReceiptText('   \n  '), isFalse);
      expect(isMeaningfulReceiptText('abc'), isFalse);
      expect(isMeaningfulReceiptText('-------- === ***'), isFalse);
    });

    test('okunaklı fiş metnini kabul eder', () {
      expect(isMeaningfulReceiptText('BİM\nTOPLAM 85,50'), isTrue);
    });
  });

  group('reconstructReceiptLines', () {
    test(
      'ayrı sütun bloklarından gelen ürün ve fiyatları aynı satırda hizalar',
      () {
        // ML Kit tipik olarak önce sol sütunu, sonra orta ve sağ sütunu ayrı blokta döner.
        const lines = [
          // Sol sütun (ürünler)
          OcrTextLine(
            text: 'VIVIDENT NANE',
            left: 50,
            top: 200,
            right: 220,
            bottom: 224,
          ),
          OcrTextLine(
            text: 'PATATES1000GNIMET',
            left: 50,
            top: 230,
            right: 250,
            bottom: 254,
          ),
          OcrTextLine(
            text: 'TORKU SÜT',
            left: 50,
            top: 260,
            right: 180,
            bottom: 284,
          ),
          // Orta sütun (KDV oranları)
          OcrTextLine(
            text: '%1.0',
            left: 320,
            top: 201,
            right: 370,
            bottom: 223,
          ),
          OcrTextLine(
            text: '%1.0',
            left: 320,
            top: 231,
            right: 370,
            bottom: 253,
          ),
          OcrTextLine(
            text: '%1.0',
            left: 320,
            top: 261,
            right: 370,
            bottom: 283,
          ),
          // Sağ sütun (fiyatlar)
          OcrTextLine(
            text: '*53.50',
            left: 460,
            top: 202,
            right: 540,
            bottom: 224,
          ),
          OcrTextLine(
            text: '*95.00',
            left: 460,
            top: 232,
            right: 540,
            bottom: 254,
          ),
          OcrTextLine(
            text: '*69.50',
            left: 460,
            top: 262,
            right: 540,
            bottom: 284,
          ),
        ];

        final reconstructed = reconstructReceiptLines(lines);

        expect(
          reconstructed,
          'VIVIDENT NANE %1.0 *53.50\n'
          'PATATES1000GNIMET %1.0 *95.00\n'
          'TORKU SÜT %1.0 *69.50',
        );
      },
    );

    test(
      'eğik çekilmiş fişte satır açısını düzelterek fiyat kaymasını önler',
      () {
        // 5 derece saat yönünde eğik fiş: sağ sütun (x≈500) soldakine (x≈100) göre
        // yaklaşık 400 * tan(5°) ≈ 35 px daha aşağıda görünür (satır yüksekliği 24 px).
        const lines = [
          OcrTextLine(
            text: 'VIVIDENT NANE',
            left: 60,
            top: 200,
            right: 200,
            bottom: 224,
            angleDegrees: 5.0,
          ),
          OcrTextLine(
            text: 'PATATES 1KG',
            left: 60,
            top: 234,
            right: 200,
            bottom: 258,
            angleDegrees: 5.0,
          ),
          OcrTextLine(
            text: '*53.50',
            left: 460,
            top: 235,
            right: 540,
            bottom: 259,
            angleDegrees: 5.0,
          ),
          OcrTextLine(
            text: '*95.00',
            left: 460,
            top: 269,
            right: 540,
            bottom: 293,
            angleDegrees: 5.0,
          ),
        ];

        final reconstructed = reconstructReceiptLines(lines);

        expect(
          reconstructed,
          'VIVIDENT NANE *53.50\n'
          'PATATES 1KG *95.00',
        );
      },
    );
  });
}
