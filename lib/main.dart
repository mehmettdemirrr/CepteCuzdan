import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'app/providers.dart';
import 'core/db/app_database.dart';
import 'features/budget/alert_notifier.dart';
import 'firebase_options.dart';

/// Google Play üzerinden dağıtılan release derlemelerde Play Integrity App Check'i
/// açmak için `--dart-define=ENABLE_PLAY_INTEGRITY=true` verilir.
/// Play dışı (dosyadan kurulan / sideloaded) release APK'larda Play Integrity
/// istemci tarafında `getToken()` hatası fırlattığı için varsayılan kapalıdır.
const bool _enablePlayIntegrity = bool.fromEnvironment('ENABLE_PLAY_INTEGRITY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Firebase başlatılamazsa uygulama yine açılsın (manuel kayıt çalışmaya devam eder).
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    // App Check: debug derlemede Debug provider; release derlemede yalnızca
    // Play Store dağıtımı bayrağı (`ENABLE_PLAY_INTEGRITY=true`) açıksa Play Integrity.
    if (kDebugMode || _enablePlayIntegrity) {
      try {
        await FirebaseAppCheck.instance.activate(
          providerAndroid: kDebugMode
              ? const AndroidDebugProvider()
              : const AndroidPlayIntegrityProvider(),
        );
      } catch (e) {
        debugPrint('App Check başlatılamadı (${e.runtimeType})');
      }
    }
  } catch (e) {
    debugPrint('Firebase başlatılamadı (${e.runtimeType})');
  }
  await initializeDateFormatting('tr_TR');
  Intl.defaultLocale = 'tr_TR';
  final db = await AppDatabase.open();
  final prefs = await SharedPreferences.getInstance();
  final notifier = LocalAlertNotifier();
  // Bildirim altyapısı kurulamazsa uygulama yine açılsın.
  try {
    await notifier.init();
  } catch (e) {
    debugPrint('Bildirimler başlatılamadı (${e.runtimeType})');
  }
  runApp(
    buildProviders(
      deps: AppDeps.sqlite(db, prefs, notifier),
      child: const CepteCuzdanApp(),
    ),
  );
  // Bildirim izni uygulama açıldıktan sonra istenir.
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    try {
      await notifier.requestPermission();
    } catch (e) {
      debugPrint('Bildirim izni istenemedi (${e.runtimeType})');
    }
  });
}
