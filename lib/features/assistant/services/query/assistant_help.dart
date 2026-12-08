import '../../../../core/format/text.dart';
import 'budget_query_service.dart';

/// Kullanıcının selamlama, tanışma veya "ne yapabilirsin?" gibi yardım
/// mesajlarını yerelde (Gemini çağırmadan, çevrimdışı da çalışacak biçimde)
/// yanıtlar. Harcama/gelir kaydı veya bütçe sorusuysa `null` döner.
String? tryAnswerAssistantHelp(String rawText) {
  final trimmed = rawText.trim();
  if (trimmed.isEmpty) return null;

  // Rakam/tutar içeren mesajlar işlem kaydı veya bütçe sorusu olabilir;
  // selamlamayla başlasalar bile (ör. "Merhaba, markete 150 TL verdim")
  // burada yakalanmaz.
  if (RegExp(r'\d').hasMatch(trimmed)) return null;

  // Bütçe/harcama soruları (ör. "Selam, bu ay markete ne kadar harcadım?")
  // yerel bütçe hesaplayıcısına bırakılır.
  if (BudgetQueryService.isBudgetQuestion(trimmed)) return null;

  final folded = _normalize(trimmed);

  if (_matchesCapabilityOrHelp(folded)) {
    return _capabilitiesReply;
  }

  final words = _wordsOf(folded);
  if (words.isEmpty) return null;

  if (_isPureGreeting(words)) {
    return _capabilitiesReply;
  }

  if (_isPureThanks(words)) {
    return _thanksReply;
  }

  return null;
}

const String _capabilitiesReply =
    'Merhaba! Ben CepteCüzdan asistanıyım. Şunları yapabilirim:\n'
    '• Yazılı veya sesli gelir/gider taslağı oluşturma (ör. "Markete 250 TL verdim")\n'
    '• Fiş fotoğrafı tarama (kamera veya galeri simgesiyle)\n'
    '• Bütçe ve harcama sorularını yerelde yanıtlama '
    '(ör. "Bu ay markete ne kadar harcadım?", "Bu ay özetim nasıl?")\n\n'
    'Onayınız olmadan hiçbir işlem kaydedilmez.';

const String _thanksReply =
    'Rica ederim! Yeni bir gelir, gider ya da bütçe sorusu için yazabilir, '
    'konuşabilir veya fiş ekleyebilirsiniz.';

const List<String> _capabilityPhrases = [
  'ne yapabilirsin',
  'neler yapabilirsin',
  'ne yapabiliyorsun',
  'neler yapabiliyorsun',
  'ne ise yarar',
  'ne ise yariyor',
  'nasil calisir',
  'nasil calisiyor',
  'nasil kullan',
  'nasil yardim',
  'yardimci ol',
  'yardim et',
  'yardim eder misin',
  'kimsin',
  'sen nesin',
  'kendini tanit',
  'ozelliklerin',
  'hangi ozellik',
  'komutlar',
  'ornek ver',
];

final RegExp _standaloneHelp = RegExp(
  r'^(?:yardim|help|ornekler?)(?:\s+lutfen)?$',
);

const Set<String> _greetingTokens = {
  'merhaba',
  'merhabalar',
  'mrb',
  'selam',
  'selamlar',
  'slm',
  'hey',
  'hi',
  'hello',
  'gunaydin',
  'tunaydin',
  'iyi',
  'gunler',
  'aksamlar',
  'geceler',
  'hos',
  'bulduk',
  'nasilsin',
  'nasilsiniz',
  'naber',
  'ne',
  'haber',
  'asistan',
  'ceptecuzdan',
  'cepte',
  'cuzdan',
};

const Set<String> _greetingCoreTokens = {
  'merhaba',
  'merhabalar',
  'mrb',
  'selam',
  'selamlar',
  'slm',
  'hey',
  'hi',
  'hello',
  'gunaydin',
  'tunaydin',
  'nasilsin',
  'nasilsiniz',
  'naber',
};

const Set<String> _thanksTokens = {
  'tesekkur',
  'tesekkurler',
  'ederim',
  'cok',
  'sag',
  'ol',
  'olun',
  'sagol',
  'sagolun',
  'eyvallah',
  'eline',
  'saglik',
};

const Set<String> _thanksCoreTokens = {
  'tesekkur',
  'tesekkurler',
  'sagol',
  'sagolun',
  'eyvallah',
  'saglik',
};

String _normalize(String s) =>
    foldTr(s)
        .replaceAll('ç', 'c')
        .replaceAll('ğ', 'g')
        .replaceAll('ı', 'i')
        .replaceAll('ö', 'o')
        .replaceAll('ş', 's')
        .replaceAll('ü', 'u');

List<String> _wordsOf(String folded) => folded
    .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
    .trim()
    .split(RegExp(r'\s+'))
    .where((w) => w.isNotEmpty)
    .toList();

bool _matchesCapabilityOrHelp(String folded) {
  if (_capabilityPhrases.any(folded.contains)) return true;
  final clean = _wordsOf(folded).join(' ');
  return _standaloneHelp.hasMatch(clean);
}

bool _isPureGreeting(List<String> words) {
  if (words.length > 6) return false;
  if (!words.every(_greetingTokens.contains)) return false;
  if (words.any(_greetingCoreTokens.contains)) return true;
  final joined = words.join(' ');
  return joined.contains('iyi gunler') ||
      joined.contains('iyi aksamlar') ||
      joined.contains('iyi geceler') ||
      joined.contains('ne haber');
}

bool _isPureThanks(List<String> words) {
  if (words.length > 5) return false;
  if (!words.every(_thanksTokens.contains)) return false;
  if (words.any(_thanksCoreTokens.contains)) return true;
  final joined = words.join(' ');
  return joined.contains('sag ol');
}
