import 'package:cepte_cuzdan/features/assistant/services/speech/speech_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

class _FakeSpeechToText implements SpeechToText {
  SpeechStatusListener? _onStatus;
  SpeechErrorListener? _onError;
  SpeechResultListener? _onResult;
  int listenCalls = 0;
  int stopCalls = 0;
  int cancelCalls = 0;
  SpeechListenOptions? lastListenOptions;

  void emitStatus(String status) => _onStatus?.call(status);

  void emitError(String errorMsg, {bool permanent = true}) =>
      _onError?.call(SpeechRecognitionError(errorMsg, permanent));

  void emitResult(String words, {required bool isFinal}) {
    _onResult?.call(
      SpeechRecognitionResult.init(
        [SpeechRecognitionWords(words, null, 1.0)],
        isFinal ? ResultType.finalResult : ResultType.partial,
      ),
    );
  }

  @override
  Future<bool> initialize({
    SpeechErrorListener? onError,
    SpeechStatusListener? onStatus,
    debugLogging = false,
    Duration finalTimeout = SpeechToText.defaultFinalTimeout,
    List<SpeechConfigOption>? options,
  }) async {
    _onError = onError;
    _onStatus = onStatus;
    return true;
  }

  @override
  Future<List<LocaleName>> locales() async => [
    LocaleName('tr_TR', 'Turkish'),
  ];

  @override
  Future listen({
    SpeechResultListener? onResult,
    Duration? listenFor,
    Duration? pauseFor,
    String? localeId,
    SpeechSoundLevelChange? onSoundLevelChange,
    cancelOnError = false,
    partialResults = true,
    onDevice = false,
    ListenMode listenMode = ListenMode.confirmation,
    sampleRate = 0,
    SpeechListenOptions? listenOptions,
  }) async {
    listenCalls++;
    lastListenOptions = listenOptions;
    _onResult = onResult;
  }

  @override
  Future<void> stop() async {
    stopCalls++;
  }

  @override
  Future<void> cancel() async {
    cancelCalls++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('DeviceSpeechService sürekli dikte ve done/finalResult koruması', () {
    test(
      'birden fazla ürün/cümlede erken otomatik göndermez; tüm parçaları birleştirip Bitir ile teslim eder',
      () async {
        final fakeStt = _FakeSpeechToText();
        final service = DeviceSpeechService(
          speechToText: fakeStt,
          requestMicrophonePermission: () async => PermissionStatus.granted,
          doneFallbackDelay: const Duration(milliseconds: 50),
          segmentRestartDelay: const Duration(milliseconds: 20),
        );

        final partials = <String>[];
        final finals = <String>[];
        final errors = <SpeechError>[];

        final startErr = await service.startListening(
          onPartial: partials.add,
          onFinal: finals.add,
          onError: errors.add,
        );
        expect(startErr, isNull);
        expect(fakeStt.lastListenOptions?.listenMode, ListenMode.dictation);
        expect(fakeStt.listenCalls, 1);

        // 1. parça: Android nefes aralığında finalResult + done gönderiyor.
        fakeStt.emitResult('2 adet süt 70 lira', isFinal: false);
        fakeStt.emitResult('2 adet süt 70 lira', isFinal: true);
        fakeStt.emitStatus('done');

        // Henüz Bitir'e basılmadığı için otomatik gönderilmemeli!
        expect(finals, isEmpty);
        expect(service.isListening, isTrue);

        // Kısa süre sonra mikrofon otomatik olarak 2. parça için yeniden açılır.
        await Future<void>.delayed(const Duration(milliseconds: 40));
        expect(fakeStt.listenCalls, 2);

        // 2. parça söyleniyor; canlı önizleme iki parçayı birleşik göstermeli.
        fakeStt.emitResult('1 ekmek 15 lira', isFinal: false);
        expect(partials.last, '2 adet süt 70 lira 1 ekmek 15 lira');

        // Kullanıcı Bitir'e basıyor ve finalResult gecikmeli geliyor.
        await service.stopListening();
        await Future<void>.delayed(const Duration(milliseconds: 15));
        fakeStt.emitResult('1 ekmek 15 lira 1 domates 40 lira', isFinal: true);
        await Future<void>.delayed(const Duration(milliseconds: 70));

        expect(
          finals,
          ['2 adet süt 70 lira 1 ekmek 15 lira 1 domates 40 lira'],
        );
        expect(errors, isEmpty);
      },
    );

    test(
      'ASR ara belleği sıfırlayıp sadece son kelimeyi gönderirse önceki cümle kaybolmaz',
      () async {
        final fakeStt = _FakeSpeechToText();
        final service = DeviceSpeechService(
          speechToText: fakeStt,
          requestMicrophonePermission: () async => PermissionStatus.granted,
          doneFallbackDelay: const Duration(milliseconds: 40),
          segmentRestartDelay: const Duration(milliseconds: 20),
        );

        final partials = <String>[];
        final finals = <String>[];

        await service.startListening(
          onPartial: partials.add,
          onFinal: finals.add,
          onError: (_) {},
        );

        fakeStt.emitResult('2 adet süt 70 lira 1 ekmek 15 lira', isFinal: false);
        // Bazı Android cihazlarda tanıyıcı ara belleği sıfırlayıp tek kelime yollar.
        fakeStt.emitResult('domates', isFinal: false);

        expect(
          partials.last,
          '2 adet süt 70 lira 1 ekmek 15 lira domates',
        );

        await service.stopListening();
        await Future<void>.delayed(const Duration(milliseconds: 60));

        expect(finals, ['2 adet süt 70 lira 1 ekmek 15 lira domates']);
      },
    );

    test(
      'stopListening sonrası onStatus(done) önce, finalResult hemen sonra gelirse finalResult teslim edilir',
      () async {
        final fakeStt = _FakeSpeechToText();
        final service = DeviceSpeechService(
          speechToText: fakeStt,
          requestMicrophonePermission: () async => PermissionStatus.granted,
          doneFallbackDelay: const Duration(milliseconds: 60),
          segmentRestartDelay: const Duration(milliseconds: 20),
        );

        final finals = <String>[];
        final errors = <SpeechError>[];

        await service.startListening(
          onPartial: (_) {},
          onFinal: finals.add,
          onError: errors.add,
        );

        await service.stopListening();
        // Android doneNoResult yarışı: sonuç yokken done geliyor.
        fakeStt.emitStatus('done');
        expect(finals, isEmpty);
        expect(errors, isEmpty);

        // Kısa süre sonra gerçek finalResult ulaşıyor.
        await Future<void>.delayed(const Duration(milliseconds: 20));
        fakeStt.emitResult('Kahveye 80 lira verdim', isFinal: true);
        await Future<void>.delayed(const Duration(milliseconds: 80));

        expect(finals, ['Kahveye 80 lira verdim']);
        expect(errors, isEmpty);
      },
    );

    test(
      'stopListening sonrası hiç metin ve finalResult gelmezse süre dolunca emptyResult döner',
      () async {
        final fakeStt = _FakeSpeechToText();
        final service = DeviceSpeechService(
          speechToText: fakeStt,
          requestMicrophonePermission: () async => PermissionStatus.granted,
          doneFallbackDelay: const Duration(milliseconds: 40),
          segmentRestartDelay: const Duration(milliseconds: 20),
        );

        final finals = <String>[];
        final errors = <SpeechError>[];

        await service.startListening(
          onPartial: (_) {},
          onFinal: finals.add,
          onError: errors.add,
        );

        await service.stopListening();
        fakeStt.emitStatus('done');
        expect(errors, isEmpty);

        await Future<void>.delayed(const Duration(milliseconds: 70));
        expect(finals, isEmpty);
        expect(errors.length, 1);
        expect(errors.single.code, SpeechErrorCode.emptyResult);
      },
    );

    test(
      'kullanıcı konuşmayı bırakıp Bitir demeyi unutursa art arda sessiz zaman aşımında biriken metni teslim eder',
      () async {
        final fakeStt = _FakeSpeechToText();
        final service = DeviceSpeechService(
          speechToText: fakeStt,
          requestMicrophonePermission: () async => PermissionStatus.granted,
          doneFallbackDelay: const Duration(milliseconds: 40),
          segmentRestartDelay: const Duration(milliseconds: 15),
          maxSilentRestarts: 1,
        );

        final finals = <String>[];
        final errors = <SpeechError>[];

        await service.startListening(
          onPartial: (_) {},
          onFinal: finals.add,
          onError: errors.add,
        );

        // 1. parça konuşuldu ve bitti.
        fakeStt.emitResult('Markete 120 lira', isFinal: true);
        await Future<void>.delayed(const Duration(milliseconds: 30));
        expect(fakeStt.listenCalls, 2);

        // 2. parça sessiz zaman aşımı (1. sessiz yeniden başlatma).
        fakeStt.emitError('error_speech_timeout');
        await Future<void>.delayed(const Duration(milliseconds: 30));
        expect(fakeStt.listenCalls, 3);
        expect(finals, isEmpty);

        // 3. parça da sessiz zaman aşımı -> maxSilentRestarts aşıldı, biriken metin teslim edilir.
        fakeStt.emitError('error_speech_timeout');
        expect(finals, ['Markete 120 lira']);
        expect(errors, isEmpty);
      },
    );

    test(
      'cancelListening bekleyen zamanlayıcıları ve biriken parçaları iptal eder',
      () async {
        final fakeStt = _FakeSpeechToText();
        final service = DeviceSpeechService(
          speechToText: fakeStt,
          requestMicrophonePermission: () async => PermissionStatus.granted,
          doneFallbackDelay: const Duration(milliseconds: 40),
          segmentRestartDelay: const Duration(milliseconds: 20),
        );

        final finals = <String>[];
        final errors = <SpeechError>[];

        await service.startListening(
          onPartial: (_) {},
          onFinal: finals.add,
          onError: errors.add,
        );

        fakeStt.emitResult('Süt 70 lira', isFinal: true);
        await service.cancelListening();
        await Future<void>.delayed(const Duration(milliseconds: 70));

        expect(fakeStt.cancelCalls, 1);
        expect(finals, isEmpty);
        expect(errors, isEmpty);
      },
    );

    test(
      'yeni startListening önceki oturumun bekleyen zamanlayıcısını temizler',
      () async {
        final fakeStt = _FakeSpeechToText();
        final service = DeviceSpeechService(
          speechToText: fakeStt,
          requestMicrophonePermission: () async => PermissionStatus.granted,
          doneFallbackDelay: const Duration(milliseconds: 50),
          segmentRestartDelay: const Duration(milliseconds: 20),
        );

        final firstFinals = <String>[];
        final firstErrors = <SpeechError>[];
        await service.startListening(
          onPartial: (_) {},
          onFinal: firstFinals.add,
          onError: firstErrors.add,
        );
        await service.stopListening();
        fakeStt.emitStatus('done');

        // Eski zamanlayıcı dolmadan yeni oturum başlat.
        final secondFinals = <String>[];
        final secondErrors = <SpeechError>[];
        await service.startListening(
          onPartial: (_) {},
          onFinal: secondFinals.add,
          onError: secondErrors.add,
        );

        await Future<void>.delayed(const Duration(milliseconds: 80));
        expect(firstFinals, isEmpty);
        expect(firstErrors, isEmpty);
        expect(secondFinals, isEmpty);
        expect(secondErrors, isEmpty);
      },
    );
  });
}
