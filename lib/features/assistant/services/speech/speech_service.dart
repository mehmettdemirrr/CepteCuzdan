import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Sesli komut hata kodları.
enum SpeechErrorCode {
  permissionDenied,
  permissionPermanentlyDenied,
  serviceUnavailable,
  localeUnsupported,
  emptyResult,
  timeout,
  recognitionFailed,
}

/// Kullanıcıya gösterilebilir Türkçe ses tanıma hatası.
class SpeechError {
  const SpeechError({required this.code, required this.userMessage});

  final SpeechErrorCode code;
  final String userMessage;
}

/// Türkçe sesli komut servisi arayüzü (testlerde sahtelenir).
abstract interface class SpeechService {
  bool get isListening;

  /// Dinlemeyi başlatır. Başlatma başarısızsa [SpeechError] döner;
  /// başarılıysa `null` döner ve sonuçlar geri çağrılarla iletilir.
  Future<SpeechError?> startListening({
    required void Function(String partialText) onPartial,
    required void Function(String finalText) onFinal,
    required void Function(SpeechError error) onError,
  });

  Future<void> stopListening();

  Future<void> cancelListening();
}

/// `speech_to_text` (`tr_TR`) ve `permission_handler` kullanan cihaz servisi.
///
/// Kullanıcı "Bitir"e basana kadar birden fazla cümleyi/ürünü kesmeden
/// biriktirir (`ListenMode.dictation`); Android `SpeechRecognizer` nefes
/// aralığında veya süre sonunda bir parçayı bitirdiğinde metni saklayıp
/// dinlemeyi otomatik sürdürür.
class DeviceSpeechService implements SpeechService {
  DeviceSpeechService({
    SpeechToText? speechToText,
    Future<PermissionStatus> Function()? requestMicrophonePermission,
    this.doneFallbackDelay = const Duration(milliseconds: 450),
    this.segmentRestartDelay = const Duration(milliseconds: 150),
    this.maxSilentRestarts = 2,
  }) : _stt = speechToText ?? SpeechToText(),
       _requestMicrophonePermission =
           requestMicrophonePermission ?? Permission.microphone.request;

  final SpeechToText _stt;
  final Future<PermissionStatus> Function() _requestMicrophonePermission;

  /// Kullanıcı "Bitir"e bastıktan sonra `onStatus('done')` veya `stopListening()`
  /// ardından `finalResult`ın gecikmeli gelmesi ihtimaline karşı beklenen süre.
  final Duration doneFallbackDelay;

  /// Android bir konuşma parçasını kapattığında mikrofonu yeniden açmadan önce
  /// beklenen kısa nefes süresi.
  final Duration segmentRestartDelay;

  /// Kullanıcı hiç konuşmadan art arda kaç sessiz zaman aşımından sonra
  /// mikrofonun kendiliğinden kapanacağı.
  final int maxSilentRestarts;

  bool _initialized = false;
  bool _isListening = false;
  bool _sessionActive = false;
  bool _userRequestedStop = false;
  bool _restartingSegment = false;
  bool _segmentHadSpeech = false;
  int _consecutiveSilentSegments = 0;
  String? _turkishLocaleId;
  final List<String> _accumulatedSegments = <String>[];
  String _currentSegmentWords = '';
  bool _resultDelivered = false;
  Timer? _doneFallbackTimer;
  Timer? _restartTimer;

  void Function(String)? _onPartial;
  void Function(String)? _onFinal;
  void Function(SpeechError)? _onError;

  @override
  bool get isListening => _isListening;

  String get _fullTranscript {
    final parts = <String>[
      ..._accumulatedSegments,
      if (_currentSegmentWords.isNotEmpty) _currentSegmentWords,
    ];
    return parts.join(' ').trim();
  }

  void _cancelTimers() {
    _doneFallbackTimer?.cancel();
    _doneFallbackTimer = null;
    _restartTimer?.cancel();
    _restartTimer = null;
  }

  void _commitCurrentSegment() {
    final current = _currentSegmentWords.trim();
    if (current.isEmpty) return;
    if (_accumulatedSegments.isEmpty || _accumulatedSegments.last != current) {
      _accumulatedSegments.add(current);
    }
    _currentSegmentWords = '';
  }

  /// Bazı Android cihazlarda (özellikle Samsung/Google ASR) uzun konuşmada
  /// tanıyıcı ara belleği sessizce sıfırlayıp yalnızca son söylenen 1-2 kelimeyi
  /// gönderebilir. Önceki metinle hiç ortak kelimesi olmayan belirgin kısalmada
  /// önceki metni birikmiş parçalara güvenle kaydederiz.
  bool _looksLikeBufferReset(String previous, String next) {
    final prevWords = previous.toLowerCase().split(RegExp(r'\s+'));
    final nextWords = next.toLowerCase().split(RegExp(r'\s+'));
    if (prevWords.length < 3 ||
        nextWords.isEmpty ||
        nextWords.length >= prevWords.length) {
      return false;
    }
    final prevSet = prevWords.toSet();
    final hasOverlap = nextWords.any(prevSet.contains);
    return !hasOverlap;
  }

  void _deliverFinalOrEmpty() {
    _cancelTimers();
    if (!_sessionActive || _resultDelivered) return;
    _commitCurrentSegment();
    _isListening = false;
    _sessionActive = false;
    _resultDelivered = true;
    final text = _fullTranscript;
    if (text.isNotEmpty) {
      _onFinal?.call(text);
    } else {
      _onError?.call(
        const SpeechError(
          code: SpeechErrorCode.emptyResult,
          userMessage:
              'Ses algılanamadı. Tekrar deneyebilir veya yazarak devam edebilirsiniz.',
        ),
      );
    }
  }

  void _deliverTimeoutError() {
    _cancelTimers();
    if (!_sessionActive || _resultDelivered) return;
    _isListening = false;
    _sessionActive = false;
    _resultDelivered = true;
    _onError?.call(
      const SpeechError(
        code: SpeechErrorCode.timeout,
        userMessage:
            'Konuşma algılanamadı veya zaman aşımına uğradı. Tekrar deneyin veya yazın.',
      ),
    );
  }

  void _scheduleDoneFallback() {
    if (!_sessionActive || _resultDelivered) return;
    _doneFallbackTimer?.cancel();
    _doneFallbackTimer = Timer(doneFallbackDelay, _deliverFinalOrEmpty);
  }

  void _scheduleSegmentRestart({required bool wasSilent}) {
    if (!_sessionActive || _resultDelivered || _userRequestedStop) return;
    if (_restartTimer != null || _restartingSegment) return;

    if (wasSilent) {
      _consecutiveSilentSegments++;
      if (_consecutiveSilentSegments > maxSilentRestarts) {
        if (_fullTranscript.isNotEmpty) {
          _deliverFinalOrEmpty();
        } else {
          _deliverTimeoutError();
        }
        return;
      }
    }

    _restartTimer = Timer(segmentRestartDelay, _restartListeningSegment);
  }

  Future<void> _restartListeningSegment() async {
    _restartTimer = null;
    if (!_sessionActive || _resultDelivered || _userRequestedStop) return;

    _restartingSegment = true;
    _commitCurrentSegment();
    _segmentHadSpeech = false;
    try {
      await _startSttListen();
    } catch (e) {
      debugPrint(
        'DeviceSpeechService: Parça yeniden başlatılamadı (${e.runtimeType})',
      );
      _restartingSegment = false;
      if (!_sessionActive || _resultDelivered) return;
      if (_fullTranscript.isNotEmpty) {
        _deliverFinalOrEmpty();
      } else {
        _handlePluginError('restart_failed');
      }
      return;
    }
    _restartingSegment = false;

    if (_userRequestedStop && _sessionActive && !_resultDelivered) {
      try {
        await _stt.stop();
      } catch (e) {
        debugPrint('DeviceSpeechService: Durdurma hatası (${e.runtimeType})');
      }
      _deliverFinalOrEmpty();
    }
  }

  Future<void> _startSttListen() {
    return _stt.listen(
      onResult: (result) {
        if (!_sessionActive || _resultDelivered) return;
        final words = result.recognizedWords.trim();
        if (words.isNotEmpty) {
          _segmentHadSpeech = true;
          _consecutiveSilentSegments = 0;
          if (_currentSegmentWords.isNotEmpty &&
              _looksLikeBufferReset(_currentSegmentWords, words)) {
            _commitCurrentSegment();
          }
          _currentSegmentWords = words;
        }

        if (result.finalResult) {
          if (_userRequestedStop) {
            _deliverFinalOrEmpty();
            return;
          }
          // Kullanıcı henüz "Bitir"e basmadı: bu parçayı biriktir ve dinlemeyi sürdür.
          _commitCurrentSegment();
          final combined = _fullTranscript;
          if (combined.isNotEmpty) {
            _onPartial?.call(combined);
          }
          _scheduleSegmentRestart(wasSilent: !_segmentHadSpeech);
        } else {
          final combined = _fullTranscript;
          if (combined.isNotEmpty) {
            _onPartial?.call(combined);
          }
        }
      },
      listenOptions: SpeechListenOptions(
        localeId: _turkishLocaleId,
        partialResults: true,
        cancelOnError: true,
        listenFor: const Duration(seconds: 120),
        pauseFor: const Duration(seconds: 10),
        listenMode: ListenMode.dictation,
      ),
    );
  }

  @override
  Future<SpeechError?> startListening({
    required void Function(String partialText) onPartial,
    required void Function(String finalText) onFinal,
    required void Function(SpeechError error) onError,
  }) async {
    _cancelTimers();
    final perm = await _requestMicrophonePermission();
    if (perm.isPermanentlyDenied) {
      return const SpeechError(
        code: SpeechErrorCode.permissionPermanentlyDenied,
        userMessage:
            'Mikrofon izni kalıcı olarak reddedildi. Ayarlardan izin verebilir, yazarak veya manuel devam edebilirsiniz.',
      );
    }
    if (!perm.isGranted) {
      return const SpeechError(
        code: SpeechErrorCode.permissionDenied,
        userMessage:
            'Sesli komut için mikrofon izni gerekiyor. Yazarak veya manuel devam edebilirsiniz.',
      );
    }

    _onPartial = onPartial;
    _onFinal = onFinal;
    _onError = onError;
    _accumulatedSegments.clear();
    _currentSegmentWords = '';
    _userRequestedStop = false;
    _restartingSegment = false;
    _segmentHadSpeech = false;
    _consecutiveSilentSegments = 0;
    _resultDelivered = false;

    if (!_initialized) {
      try {
        _initialized = await _stt.initialize(
          onError: (err) {
            debugPrint('DeviceSpeechService: STT hatası (${err.errorMsg})');
            _handlePluginError(err.errorMsg);
          },
          onStatus: (status) {
            if (status == 'done') {
              if (!_sessionActive || _resultDelivered) return;
              if (_userRequestedStop) {
                _isListening = false;
                // `speech_to_text 7.5.0` Android'de `doneNoResult` ve
                // `ResultType.intermediate` durumlarında `'done'`u `finalResult`tan
                // önce iletebilir; hemen teslim etmek yerine kısa süre bekle.
                _scheduleDoneFallback();
              } else {
                // Kullanıcı henüz "Bitir"e basmadı: birikeni koruyup dinlemeyi sürdür.
                _scheduleSegmentRestart(wasSilent: !_segmentHadSpeech);
              }
            } else if (status == 'notListening') {
              if (_userRequestedStop || !_sessionActive) {
                _isListening = false;
              }
            }
          },
        );
      } catch (e) {
        debugPrint('DeviceSpeechService: Başlatma hatası (${e.runtimeType})');
        _initialized = false;
      }
    }

    if (!_initialized) {
      return const SpeechError(
        code: SpeechErrorCode.serviceUnavailable,
        userMessage:
            'Bu cihazda konuşma tanıma servisi kullanılamıyor. Yazarak veya manuel devam edebilirsiniz.',
      );
    }

    if (_turkishLocaleId == null) {
      try {
        final locales = await _stt.locales();
        _turkishLocaleId = _pickTurkishLocale(locales);
      } catch (e) {
        debugPrint(
          'DeviceSpeechService: Dil listesi alınamadı (${e.runtimeType})',
        );
      }
    }

    if (_turkishLocaleId == null) {
      return const SpeechError(
        code: SpeechErrorCode.localeUnsupported,
        userMessage:
            'Cihazda Türkçe (tr_TR) ses tanıma desteği bulunamadı. Yazarak veya manuel devam edebilirsiniz.',
      );
    }

    try {
      _isListening = true;
      _sessionActive = true;
      await _startSttListen();
      return null;
    } catch (e) {
      _cancelTimers();
      _isListening = false;
      _sessionActive = false;
      debugPrint('DeviceSpeechService: Dinleme hatası (${e.runtimeType})');
      return const SpeechError(
        code: SpeechErrorCode.recognitionFailed,
        userMessage:
            'Sesli komut başlatılamadı. İnternet bağlantınızı kontrol edip tekrar deneyin veya yazın.',
      );
    }
  }

  String? _pickTurkishLocale(List<LocaleName> locales) {
    for (final l in locales) {
      final norm = l.localeId.toLowerCase().replaceAll('-', '_');
      if (norm == 'tr_tr') return l.localeId;
    }
    for (final l in locales) {
      final norm = l.localeId.toLowerCase().replaceAll('-', '_');
      if (norm.startsWith('tr')) return l.localeId;
    }
    return null;
  }

  void _handlePluginError(String errorMsg) {
    if (!_sessionActive || _resultDelivered) return;
    final lower = errorMsg.toLowerCase();
    final isSoftSilence =
        lower.contains('timeout') || lower.contains('no_match');

    if (!_userRequestedStop && isSoftSilence) {
      _commitCurrentSegment();
      _scheduleSegmentRestart(wasSilent: !_segmentHadSpeech);
      return;
    }

    _cancelTimers();
    if (isSoftSilence && _fullTranscript.isNotEmpty) {
      _deliverFinalOrEmpty();
      return;
    }

    _isListening = false;
    _sessionActive = false;
    _resultDelivered = true;

    if (isSoftSilence) {
      _onError?.call(
        const SpeechError(
          code: SpeechErrorCode.timeout,
          userMessage:
              'Konuşma algılanamadı veya zaman aşımına uğradı. Tekrar deneyin veya yazın.',
        ),
      );
      return;
    }
    if (lower.contains('network')) {
      _onError?.call(
        const SpeechError(
          code: SpeechErrorCode.recognitionFailed,
          userMessage:
              'Ses tanıma için internet bağlantısı gerekiyor. Bağlantınızı kontrol edin veya manuel ekleyin.',
        ),
      );
      return;
    }
    _onError?.call(
      const SpeechError(
        code: SpeechErrorCode.recognitionFailed,
        userMessage:
            'Ses tanıma tamamlanamadı. Tekrar deneyebilir veya yazarak devam edebilirsiniz.',
      ),
    );
  }

  @override
  Future<void> stopListening() async {
    _userRequestedStop = true;
    _isListening = false;
    final wasPendingRestart = _restartTimer != null;
    _restartTimer?.cancel();
    _restartTimer = null;

    if (wasPendingRestart) {
      // Parçalar arası beklemedeydik; aktif mikrofon yok, biriken metni hemen teslim et.
      _deliverFinalOrEmpty();
      return;
    }

    try {
      await _stt.stop();
    } catch (e) {
      debugPrint('DeviceSpeechService: Durdurma hatası (${e.runtimeType})');
    }
    // `stop()` sonrası `finalResult` asenkron gelebilir; anında kısmi metni
    // teslim etmek yerine kısa bekleme penceresi aç.
    _scheduleDoneFallback();
  }

  @override
  Future<void> cancelListening() async {
    _cancelTimers();
    _userRequestedStop = true;
    _isListening = false;
    _sessionActive = false;
    _resultDelivered = true;
    _accumulatedSegments.clear();
    _currentSegmentWords = '';
    try {
      await _stt.cancel();
    } catch (e) {
      debugPrint('DeviceSpeechService: İptal hatası (${e.runtimeType})');
    }
  }
}
