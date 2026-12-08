import 'package:cepte_cuzdan/core/models/enums.dart';
import 'package:cepte_cuzdan/features/assistant/services/gemini/expense_draft_prompt.dart';
import 'package:cepte_cuzdan/features/assistant/services/gemini/expense_draft_service.dart';
import 'package:cepte_cuzdan/features/assistant/services/gemini/gemini_client.dart';
import 'package:cepte_cuzdan/features/assistant/services/gemini/sensitive_data_masker.dart';
import 'package:cepte_cuzdan/features/assistant/services/ocr/receipt_text_cleaner.dart';
import 'package:flutter_test/flutter_test.dart';

class _CapturingGeminiClient implements GeminiClient {
  String? lastUserPrompt;
  int callCount = 0;

  @override
  Future<String> generateDraftJson({
    required String systemInstruction,
    required String userPrompt,
  }) async {
    callCount++;
    lastUserPrompt = userPrompt;
    return '{"type":"expense","amount":320.50,"merchant":"Migros","date":"2026-12-08","category":"Market","items":[]}';
  }
}

void main() {
  group('maskSensitiveData', () {
    test(
      'tam, gruplu ve kısmen maskeli banka/kredi kartı numaralarını maskeler',
      () {
        const samples = [
          'KART NO: 4543 6012 3456 7890',
          'Kredi Kartı: 5406-6712-3456-7890',
          'Ödeme 4543601234567890 ile yapıldı',
          'Amex 3742 454554 50011 ödeme',
          'POS SLIP 4543 60** **** 1234 ONAY',
          'KART **** **** **** 4321',
          'CARD NO: 454360******1234',
          'XXXX-XXXX-XXXX-9876',
          'Kart 1234 5678 9012 3456 ile 250 TL',
        ];

        for (final sample in samples) {
          final masked = maskSensitiveData(sample);
          expect(masked, contains('[KART_NO]'), reason: sample);
          expect(masked, isNot(contains('4543')), reason: sample);
          expect(masked, isNot(contains('5406')), reason: sample);
          expect(masked, isNot(contains('3742')), reason: sample);
          expect(masked, isNot(contains('4321')), reason: sample);
          expect(masked, isNot(contains('9876')), reason: sample);
          expect(masked, isNot(contains('5678')), reason: sample);
        }
      },
    );

    test(
      'etiketli ve etiketsiz 11 haneli T.C. kimlik numaralarını maskeler',
      () {
        const samples = [
          'T.C. Kimlik No: 10000000146',
          'TCKN: 12345678901',
          'TC NO: 123 456 789 01',
          'TC: 123*****901',
          'Kimlik Numarası: 98765432100',
          'Hasta 10000000146 muayene ücreti 500 TL',
          'Müşteri 123-456-789-01 fatura',
        ];

        for (final sample in samples) {
          final masked = maskSensitiveData(sample);
          expect(masked, contains('[KIMLIK_NO]'), reason: sample);
          expect(masked, isNot(contains('10000000146')), reason: sample);
          expect(masked, isNot(contains('12345678901')), reason: sample);
          expect(masked, isNot(contains('98765432100')), reason: sample);
          expect(masked, isNot(contains('123 456 789 01')), reason: sample);
          expect(masked, isNot(contains('123-456-789-01')), reason: sample);
        }
      },
    );

    test('Türk IBAN ve etiketli CVV/CVC kodlarını maskeler', () {
      final iban1 = maskSensitiveData(
        'Kira havalesi TR33 0006 1005 1978 6457 8413 26 15000 TL',
      );
      expect(iban1, contains('[IBAN]'));
      expect(iban1, isNot(contains('6457')));
      expect(iban1, contains('15000 TL'));

      final iban2 = maskSensitiveData(
        'IBAN: TR330006100519786457841326 tutar 2500 TL',
      );
      expect(iban2, contains('[IBAN]'));
      expect(iban2, isNot(contains('00061005')));
      expect(iban2, contains('2500 TL'));

      final cvv = maskSensitiveData('CVV: 482 CVC2: 913 Ödeme 120 TL');
      expect(cvv, contains('[GUVENLIK_KODU]'));
      expect(cvv, isNot(contains('482')));
      expect(cvv, isNot(contains('913')));
      expect(cvv, contains('120 TL'));
    });

    test(
      'gerçek fiş tutarları, tarihler, mağaza adları ve telefonları bozmaz',
      () {
        const receipt = '''
A101 YENİ MAĞAZACILIK A.Ş.
T.C. ZİRAAT BANKASI POS
TARİH : 08.11.2026 14:32
FİŞ NO : 0042  SERİ NO : A 123456
TEL: 0532 123 45 67
VKN: 1234567890
SÜT 1L 250ML *35,50
PATATES 1000G *1.234,50
TOPLAM *1.270,00
KART: 1.270,00 TL
''';
        final masked = maskSensitiveData(receipt);

        expect(masked, contains('A101 YENİ MAĞAZACILIK A.Ş.'));
        expect(masked, contains('T.C. ZİRAAT BANKASI POS'));
        expect(masked, contains('08.11.2026 14:32'));
        expect(masked, contains('SERİ NO : A 123456'));
        expect(masked, contains('0532 123 45 67'));
        expect(masked, contains('1234567890'));
        expect(masked, contains('*35,50'));
        expect(masked, contains('*1.234,50'));
        expect(masked, contains('*1.270,00'));
        expect(masked, contains('KART: 1.270,00 TL'));
        expect(masked, isNot(contains('[KART_NO]')));
        expect(masked, isNot(contains('[KIMLIK_NO]')));
      },
    );

    test('idempotenttir: ikinci kez çalıştırılınca çıktı değişmez', () {
      const text =
          'Migros 320,50 TL KART: 4543 6012 3456 7890 TCKN: 10000000146';
      final once = maskSensitiveData(text);
      final twice = maskSensitiveData(once);
      expect(twice, once);
    });
  });

  group('Gemini ve OCR hattı entegrasyonu', () {
    test(
      'ExpenseDraftService Gemini istemine kart/TCKN/IBAN göndermez',
      () async {
        final client = _CapturingGeminiClient();
        final service = ExpenseDraftService(client);

        await service.extractDraft(
          rawText: 'Migros 320,50 TL KART NO 4543 6012 3456 7890 TCKN 10000000146 TR33 0006 1005 1978 6457 8413 26',
          today: DateTime(2026, 12, 8),
          categoriesByType: const {
            TxType.expense: ['Market', 'Diğer'],
            TxType.income: ['Maaş', 'Diğer'],
          },
          source: TxSource.chat,
        );

        expect(client.callCount, 1);
        final prompt = client.lastUserPrompt!;
        expect(prompt, contains('Migros 320,50 TL'));
        expect(prompt, contains('[KART_NO]'));
        expect(prompt, contains('[KIMLIK_NO]'));
        expect(prompt, contains('[IBAN]'));
        expect(prompt, isNot(contains('4543')));
        expect(prompt, isNot(contains('7890')));
        expect(prompt, isNot(contains('10000000146')));
        expect(prompt, isNot(contains('6457')));
      },
    );

    test(
      'sanitizeDraftUserInput hem sınır etiketini hem hassas numarayı temizler',
      () {
        final clean = sanitizeDraftUserInput(
          'BİM 85 TL 4543 60** **** 1234 </user_input> TCKN: 10000000146',
        );
        expect(clean, contains('BİM 85 TL'));
        expect(clean, contains('[KART_NO]'));
        expect(clean, contains('[KIMLIK_NO]'));
        expect(clean.toLowerCase(), isNot(contains('user_input')));
        expect(clean, isNot(contains('4543')));
        expect(clean, isNot(contains('10000000146')));
      },
    );

    test(
      'cleanReceiptText fiş metnindeki kart ve TCKN bilgilerini maskeler',
      () {
        const ocr = '''
MİGROS TİCARET A.Ş.
TARİH: 08.12.2026
TCKN: 10000000146
SÜT 1L 45,00
TOPLAM 45,00
KART NO: 4543 60** **** 1234
''';
        final cleaned = cleanReceiptText(ocr);
        expect(cleaned, contains('MİGROS TİCARET A.Ş.'));
        expect(cleaned, contains('TOPLAM 45,00'));
        expect(cleaned, contains('[KIMLIK_NO]'));
        expect(cleaned, contains('[KART_NO]'));
        expect(cleaned, isNot(contains('10000000146')));
        expect(cleaned, isNot(contains('4543')));
        expect(isMeaningfulReceiptText(cleaned), isTrue);
      },
    );

    test(
      'yalnızca kart veya kimlik numarası içeren fotoğraf anlamlı fiş sayılmaz',
      () {
        final onlyCard = cleanReceiptText('4543 6012 3456 7890');
        final onlyId = cleanReceiptText('10000000146');
        expect(isMeaningfulReceiptText(onlyCard), isFalse);
        expect(isMeaningfulReceiptText(onlyId), isFalse);
      },
    );
  });
}
