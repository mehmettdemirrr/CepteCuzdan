import 'package:cepte_cuzdan/app/providers.dart';
import 'package:cepte_cuzdan/core/repositories/budget_repository.dart';
import 'package:cepte_cuzdan/core/repositories/recurring_rule_repository.dart';
import 'package:cepte_cuzdan/core/repositories/transaction_repository.dart';
import 'package:cepte_cuzdan/core/ui/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fakes/fake_alert_notifier.dart';
import '../fakes/fake_repositories.dart';
import 'screen_matrix.dart';

export 'screen_matrix.dart';

/// Widget testleri için sahte bağımlılıklar.
class TestDeps {
  TestDeps({
    this.initialPrefs = const {},
    this.resetData,
    this.txsOverride,
    this.budgetsOverride,
    this.recurringOverride,
    this.now,
  });

  /// Verilirse düzenli işlem repository'si yerine kullanılır.
  final RecurringRuleRepository? recurringOverride;

  /// Verilirse "bugün" bu olur (düzenli işlem vadeleri için).
  final DateTime Function()? now;

  /// Verilirse veri sıfırlama bunu çağırır (hata senaryoları için).
  final Future<void> Function()? resetData;

  /// Verilirse işlem repository'si yerine kullanılır (hata senaryoları için).
  final TransactionRepository? txsOverride;

  /// Verilirse bütçe repository'si yerine kullanılır (hata senaryoları için).
  final BudgetRepository? budgetsOverride;

  final repos = FakeRepos();
  final notifier = FakeAlertNotifier();

  /// `SharedPreferences.setMockInitialValues` için başlangıç değerleri.
  final Map<String, Object> initialPrefs;

  FakeTransactionRepository get txs => repos.txs;
  FakeCategoryRepository get categories => repos.categories;
  FakeBudgetRepository get budgets => repos.budgets;
  FakeChatMessageRepository get chats => repos.chats;
  FakeRecurringRuleRepository get recurring => repos.recurring;

  Future<AppDeps> build() async {
    SharedPreferences.setMockInitialValues(initialPrefs);
    return AppDeps(
      txs: txsOverride ?? txs,
      categories: categories,
      budgets: budgetsOverride ?? budgets,
      chats: chats,
      recurring: recurringOverride ?? recurring,
      notifier: notifier,
      prefs: await SharedPreferences.getInstance(),
      resetData: resetData ?? repos.reset,
      now: now,
    );
  }
}

/// [child]'ı uygulamanın teması ve Türkçe yerelleştirmesiyle sarar. [deps]
/// verilirse uygulamanın provider ağacı sahte repository'lerle kurulur.
/// [screen] ekran boyutunu, yazı ölçeğini ve sistem paylarını belirler
/// (varsayılan: 360×800 dikey telefon).
Future<void> pumpApp(
  WidgetTester t,
  Widget child, {
  TestDeps? deps,
  ScreenCase screen = ScreenCase.phone,
  ThemeMode themeMode = ThemeMode.light,
}) async {
  const dpr = 3.0;
  t.view.physicalSize = screen.size * dpr;
  t.view.devicePixelRatio = dpr;
  final p = screen.padding * dpr;
  t.view.padding = FakeViewPadding(
    left: p.left,
    top: p.top,
    right: p.right,
    bottom: p.bottom,
  );
  t.view.viewPadding = t.view.padding;
  addTearDown(t.view.reset);
  t.platformDispatcher.textScaleFactorTestValue = screen.textScale;
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  await initializeDateFormatting('tr_TR');
  Intl.defaultLocale = 'tr_TR';
  Widget app = MaterialApp(
    theme: AppTheme.light(),
    darkTheme: AppTheme.dark(),
    themeMode: themeMode,
    locale: const Locale('tr', 'TR'),
    supportedLocales: const [Locale('tr', 'TR')],
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: Scaffold(body: child),
  );
  if (deps != null) {
    app = buildProviders(deps: await deps.build(), child: app);
  }
  await t.pumpWidget(app);
  // Provider'ların ilk async yüklemesini (kategoriler vb.) bitir.
  await t.pump();
  await t.pump();
}
