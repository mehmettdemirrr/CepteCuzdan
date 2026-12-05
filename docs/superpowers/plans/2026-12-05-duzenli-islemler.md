# Düzenli işlemler – uygulama planı

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Her ayın belli gününde tekrar eden gelir/giderleri bir kez tanımlatmak ve uygulama açıldığında/öne geldiğinde vadesi gelenleri (kaçan aylar dahil) çift kayıt olmadan kendiliğinden işlem olarak kaydetmek.

**Architecture:** Yeni `recurring_rules` tablosu (DB sürüm 3) ve ayrı bir `RecurringRuleRepository` (SQLite + fake, ortak sözleşme testi). Vade hesabı saf fonksiyonlar. Üretim repository'de tek DB işleminde yapılır; `RecurringProvider` bunu sıraya koyarak çağırır ve `TransactionProvider.addedExternally` ile Ana Sayfa/Raporlar/bütçe bildirimini tetikler. `RecurringRunner` açılışta ve öne gelişte çalıştırır, SnackBar gösterir. Ayarlar'dan liste ve form ekranı.

**Tech Stack:** Flutter 3.47, Dart 3.13, sqflite (+ testte sqflite_common_ffi), provider. Yeni paket yok.

**Spec:** `docs/superpowers/specs/2026-12-05-duzenli-islemler-design.md`

**Dal:** `mehmet-duzenli` (main'den). Commit mesajlarına Claude atfı eklenmez.

## Global Constraints

- Yalnızca aylık tekrar; gün 1–31; kısa ayda ayın son günü.
- Kaydedilen işlem: `source: TxSource.manual`, `merchant: kural adı`, `note: 'Düzenli'`, `date: vade günü`, `createdAt: DateTime.now()`.
- `TxSource`, `TransactionRecord`, mevcut repository arabirimleri ve `lib/features/assistant/**` değişmez.
- DB sürümü 2 → 3; `_create` ve `_upgrade` (`if (oldVersion < 3)`) ikisi de tabloyu kurar; mevcut veriler silinmez.
- Bir kural için tek üretimde en fazla 24 işlem (en yeni 24 vade); `next_due` her durumda bugünden sonraya ilerler.
- Üretim tek DB işleminde; aynı anda tek üretim (kuyruk).
- Loglarda yalnızca `${e.runtimeType}` (privacy_logs_test).
- Yeni ekranlar: `AppCard`, `AmountText`, `EmptyState`, `SafeArea` + `ContentWidth`; beş ekran durumu + iki tema kontrast + 48 dp testleri.
- Metinler: Ayarlar satırı "Düzenli işlemler" / "Her ay tekrarlanan gelir ve giderler"; boş liste "Henüz düzenli işlem yok"; FAB "Düzenli işlem ekle"; SnackBar tek işlemde "<ad> eklendi", çoklukta "<n> düzenli işlem eklendi"; 29–31 notu "Kısa aylarda ayın son günü"; form bilgisi "İlk kayıt: <d MMMM y>".
- Her görev sonunda `flutter analyze` → `No issues found!`, `flutter test` → hepsi geçer.

## Review Focus

1. **Saatli `today`:** üretim `DateTime(2026, 12, 1, 23, 59)` ile çağrılınca 1 Aralık vadesi dahil edilir (saat yok sayılır). → Görev 2 sözleşme testi `vadesi bugün olan saatli today ile üretilir`.
2. **Eşzamanlı çalıştırma:** açılış ve öne geliş aynı anda tetiklenirse işlem bir kez eklenir. → Görev 3 `runDue iki kez beklenmeden çağrılınca çift kayıt yok`.
3. **Ayın 31'i zinciri:** 31 Ocak → 28 Şubat → **31 Mart** (28 Mart değil). → Görev 1 `nextDueAfter kısa aydan sonra asıl güne döner`.
4. **Kategorisi silinmiş kural:** uygulama kapalıyken kategori silindiyse üretilen işlem "Diğer"e gider, üretim hata vermez. → Görev 2 `silinen kategorinin kuralları Diğer'e taşınır` + `taşınan kuralın işlemi Diğer'de`.
5. **Üretim hatası açılışı bozmaz:** repository hata verirse uygulama açılır, SnackBar çıkmaz, hata türüyle loglanır. → Görev 4 `üretim hatası açılışı bozmaz`.

---

### Task 1: Vade hesabı

**Files:**
- Create: `lib/core/format/recurrence.dart`
- Test: `test/core/format/recurrence_test.dart`

**Interfaces:**
- Produces:
  - `DateTime dueIn(int year, int month, int dayOfMonth)` — o ayın `dayOfMonth`'u, ay kısaysa son günü (saat 00:00).
  - `DateTime firstDue(int dayOfMonth, DateTime today)` — bu ayın vadesi bugün ya da sonrasıysa o, değilse gelecek ayınki.
  - `DateTime nextDueAfter(DateTime due, int dayOfMonth)` — `due`'nun bir sonraki ayı için `dueIn`.
  - `DateTime rescheduleDue(DateTime currentNext, int newDay, DateTime today)` — `dueIn(currentNext.year, currentNext.month, newDay)`; bu `today`'den (gün olarak) önceyse `nextDueAfter(o, newDay)`.

- [ ] **Step 1: Failing testler** (`today` ve sonuçlar gün olarak karşılaştırılır):
  - `dueIn kısa ayda son gün`: `dueIn(2026, 2, 31) == DateTime(2026, 2, 28)`, `dueIn(2028, 2, 30) == DateTime(2028, 2, 29)`, `dueIn(2026, 4, 31) == DateTime(2026, 4, 30)`, `dueIn(2026, 12, 15) == DateTime(2026, 12, 15)`.
  - `firstDue`: `firstDue(5, DateTime(2026, 12, 5, 18)) == DateTime(2026, 12, 5)` (bugün); `firstDue(1, DateTime(2026, 12, 5)) == DateTime(2027, 1, 1)` (geçti); `firstDue(20, DateTime(2026, 12, 5)) == DateTime(2026, 12, 20)`.
  - `nextDueAfter kısa aydan sonra asıl güne döner`: `nextDueAfter(DateTime(2026, 1, 31), 31) == DateTime(2026, 2, 28)`; `nextDueAfter(DateTime(2026, 2, 28), 31) == DateTime(2026, 3, 31)`; `nextDueAfter(DateTime(2026, 12, 10), 10) == DateTime(2027, 1, 10)`.
  - `rescheduleDue`: `rescheduleDue(DateTime(2027, 1, 1), 20, DateTime(2026, 12, 5)) == DateTime(2027, 1, 20)`; `rescheduleDue(DateTime(2026, 12, 20), 3, DateTime(2026, 12, 5)) == DateTime(2027, 1, 3)` (aynı ayda geçmişe düşüyor).
- [ ] **Step 2:** `flutter test test/core/format/recurrence_test.dart` → derleme hatası (dosya yok).
- [ ] **Step 3:** Dört fonksiyonu yaz (`DateTime(year, month + 1, 0).day` ile ayın son günü).
- [ ] **Step 4:** Aynı komut → PASS.
- [ ] **Step 5:** Commit `feat(recurring): vade hesabı`.

### Task 2: Model, tablo ve repository

**Files:**
- Create: `lib/core/models/recurring_rule.dart`, `lib/core/repositories/recurring_rule_repository.dart`, `lib/core/db/sqlite_recurring_rule_repository.dart`
- Modify: `lib/core/db/app_database.dart` (sürüm 3, tablo, `resetAll`, sınıf yorumu "altı tablo"), `lib/core/db/sqlite_category_repository.dart` (silmede kuralları taşı), `test/fakes/fake_repositories.dart` (`FakeRecurringRuleRepository`, `_Store.rules`, `reset`, kategori silme), `test/core/repositories/repository_contract.dart` (`RepoSet.recurring`, yeni grup), `test/core/db/sqlite_repositories_test.dart`, `test/fakes/fake_repositories_test.dart`, `test/core/db/schema_test.dart`, `test/core/db/reset_test.dart`

**Interfaces:**
- Consumes: Task 1 (`firstDue` yalnızca testlerde vade kurmak için gerekmez; repository `nextDueAfter` kullanır).
- Produces:
  - `class RecurringRule { int? id; String name; TxType type; int amount; int categoryId; int dayOfMonth; DateTime nextDue; bool active; DateTime createdAt; }` — `toMap()` / `fromMap()` (sütunlar: `id, name, type, amount, category_id, day_of_month, next_due` (`toDbDate`), `active` (1/0), `created_at` (ISO)), `copyWith`, `==`.
  - `abstract class RecurringRuleRepository { Future<List<RecurringRule>> all(); Future<int> add(RecurringRule r); Future<void> update(RecurringRule r); Future<void> delete(int id); Future<List<TransactionRecord>> generateDue(DateTime today); }` — `all()` gün sonra ad sırasıyla; `add`/`update` `amount <= 0`, `dayOfMonth` 1–31 dışı ya da boş ad için `ArgumentError`; `generateDue` eklenen işlemleri (id'li) vade sırasıyla döndürür.
  - `SqliteRecurringRuleRepository(Database db)`, `FakeRepos.recurring` (`FakeRecurringRuleRepository`), `RepoSet.recurring`.

- [ ] **Step 1: Failing testler**
  - `repository_contract.dart` › yeni grup `düzenli işlemler` (her iki implementasyonda çalışır). `rule({day, nextDue, active = true, amount = 750000, type = expense})` yardımcı; kategori `Faturalar`:
    - `ekle, listele, güncelle, sil`.
    - `geçersiz kural reddedilir`: amount 0, day 0, day 32, ad `'  '` → `throwsArgumentError`.
    - `kaçan üç ay üç işlem olur`: `day: 10, nextDue: 2026-09-10`, `generateDue(DateTime(2026, 12, 5))` → tarihler `[09-10, 10-10, 11-10]`; her biri `merchant == 'Kira'`, `note == 'Düzenli'`, `source == manual`, `amount == 750000`; kuralın `nextDue == 2026-12-10`; `txs.query()` 3 kayıt.
    - `ikinci çağrı eklemez`: aynı `generateDue` tekrar → boş liste, `txs.query()` hâlâ 3.
    - `vadesi bugün olan saatli today ile üretilir`: `nextDue: 2026-12-01, day: 1`, `generateDue(DateTime(2026, 12, 1, 23, 59))` → 1 işlem, tarih `2026-12-01`.
    - `duraklatılmış kural üretmez`: `active: false` → boş, `nextDue` değişmez.
    - `24 ay sınırı`: `day: 1, nextDue: 2024-01-01`, today `2026-12-05` → 24 işlem, ilki `2025-01-01`, sonuncusu `2026-12-01`, kuralın `nextDue == 2027-01-01`.
    - `ayın 31'i kısa aylarda son gün`: `day: 31, nextDue: 2027-01-31`, today `2027-03-31` → `[01-31, 02-28, 03-31]`.
  - Aynı dosya › `kategoriler` grubu: `silinen kategorinin kuralları Diğer'e taşınır` (kullanıcı kategorisi ekle, ona kural bağla, kategoriyi sil → kuralın `categoryId` gider `Diğer`) ve `taşınan kuralın işlemi Diğer'de` (ardından `generateDue` → işlem `Diğer`).
  - `schema_test.dart` › mevcut "v1 → güncel" testine: yükseltmeden sonra `recurring_rules` tablosu var (`sqlite_master`), v1'de eklenen işlem yerinde; `AppDatabase.version == 3`.
  - `reset_test.dart`: kural ekle → `resetAll` → `SqliteRecurringRuleRepository(db).all()` boş. Fake için `FakeRepos.reset` sonrası boş (aynı testin fake'li hali ya da `fake_repositories_test`).
- [ ] **Step 2:** `flutter test test/core` → derleme hatası / kırmızı.
- [ ] **Step 3:** Uygula.
  - Tablo (`_migrationV3`):
    `CREATE TABLE recurring_rules(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, type TEXT NOT NULL CHECK(type IN ('expense','income')), amount INTEGER NOT NULL CHECK(amount > 0), category_id INTEGER NOT NULL REFERENCES categories(id), day_of_month INTEGER NOT NULL CHECK(day_of_month BETWEEN 1 AND 31), next_due TEXT NOT NULL, active INTEGER NOT NULL DEFAULT 1, created_at TEXT NOT NULL)`. `_create`: `[..._schemaV1, ..._migrationV2, ..._migrationV3]`; `_upgrade`: `if (oldVersion < 3)`.
  - `resetAll`: `recurring_rules` silinmesi `categories` silinmesinden önce.
  - `generateDue`: `db.transaction` içinde aktif ve `next_due <= toDbDate(today)` kuralları; her biri için vadeleri `nextDueAfter` ile `today`'i geçene kadar topla, son 24'ünü işlem olarak `transactions`'a ekle, `next_due`'yu ilk ileri vadeye güncelle. Kategori silme: `transactions` güncellemesinin yanına `recurring_rules` için aynı `UPDATE`.
  - Fake: aynı davranış `_Store` üzerinde (işlemler `_Store.transactions`'a, id'li).
- [ ] **Step 4:** `flutter test test/core test/fakes` → PASS, sonra tüm paket.
- [ ] **Step 5:** Commit `feat(recurring): düzenli işlem tablosu ve repository (DB sürüm 3)`.

### Task 3: Provider'lar

**Files:**
- Create: `lib/features/recurring/recurring_provider.dart`
- Modify: `lib/features/transactions/transaction_provider.dart`
- Test: `test/features/recurring/recurring_provider_test.dart`, `test/features/transactions/transaction_provider_test.dart`

**Interfaces:**
- Consumes: Task 1 (`firstDue`, `rescheduleDue`), Task 2 (`RecurringRuleRepository`, `RecurringRule`).
- Produces:
  - `TransactionProvider.addedExternally(List<DateTime> dates)` — `revision` bir artar, `onChanged` her farklı ay için bir kez çağrılır.
  - `class RecurringProvider extends ChangeNotifier { RecurringProvider(RecurringRuleRepository repo, {required TransactionProvider transactions, ValueListenable<int>? resets, DateTime Function() now = DateTime.now}); List<RecurringRule> get rules; Future<void> load(); Future<RecurringRule> add({required String name, required TxType type, required int amount, required int categoryId, required int dayOfMonth, bool active = true}); Future<void> update(RecurringRule edited); Future<void> delete(int id); Future<List<TransactionRecord>> runDue(); }`
  - `add` `nextDue = firstDue(dayOfMonth, now())` ile kaydeder ve kaydı döndürür. `update` eski kuralı `rules`'tan bulur; gün değiştiyse `nextDue = rescheduleDue(old.nextDue, edited.dayOfMonth, now())`. `resets` değişince `rules` boşalır ve `load()`.

- [ ] **Step 1: Failing testler** (fake repo'lar, `now: () => DateTime(2026, 12, 5, 10)`):
  - transaction_provider_test › `addedExternally revision'ı artırır ve her ay için bir kez kontrol eder`: tarihler `[11-10, 11-20, 12-01]` → `revision` +1, `onChanged` çağrıları `[2026-11, 2026-12]` aylarına bir kez.
  - recurring_provider_test:
    - `add ilk vadeyi hesaplar`: gün 1 → `nextDue == 2027-01-01`; gün 5 → `2026-12-05`.
    - `gün değişince aynı ay tekrar eklenmez`: `nextDue 2027-01-01, day 1` → `update(day: 20)` → `nextDue == 2027-01-20`.
    - `runDue işlemleri ekler ve TransactionProvider'a bildirir`: kural `nextDue 2026-11-05, day 5` → `runDue()` 2 işlem (`11-05`, `12-05`); `TransactionProvider.revision` arttı; `onChanged` çağrıldı.
    - `runDue iki kez beklenmeden çağrılınca çift kayıt yok`: `final a = p.runDue(); final b = p.runDue(); await Future.wait([a, b]);` → toplam eklenen 2, `txs.query()` 2.
    - `üretilecek yoksa bildirim yok`: revision değişmez.
    - `sıfırlamada kurallar boşalır`: `ValueNotifier<int>` artırılınca `rules` boş.
- [ ] **Step 2:** `flutter test test/features/recurring test/features/transactions/transaction_provider_test.dart` → kırmızı.
- [ ] **Step 3:** Uygula. `runDue`: `_queue = _queue.then((_) => _run())` ile sıraya al; `_run` `repo.generateDue(now())`, boş değilse `transactions.addedExternally(tarihler)`, `load()`; hata olursa `debugPrint('Düzenli işlemler üretilemedi (${e.runtimeType})')` ve boş liste.
- [ ] **Step 4:** Aynı komut → PASS, sonra tüm paket.
- [ ] **Step 5:** Commit `feat(recurring): RecurringProvider ve dışarıdan eklenen işlem bildirimi`.

### Task 4: Bağlama ve açılışta çalıştırma

**Files:**
- Create: `lib/features/recurring/recurring_runner.dart`
- Modify: `lib/app/providers.dart` (`AppDeps.recurring`, `AppDeps.now` (varsayılan `DateTime.now`), `AppDeps.sqlite`, provider), `lib/app/app.dart` (`home: RecurringRunner(child: AppShell(...))`), `test/helpers/pump_app.dart` (`TestDeps.recurring` → `repos.recurring`, `TestDeps({DateTime Function()? now, RecurringRuleRepository? recurringOverride})`, `AppDeps`'e geç)
- Test: `test/features/recurring/recurring_runner_test.dart`

**Interfaces:**
- Consumes: Task 3 (`RecurringProvider.runDue`).
- Produces: `class RecurringRunner extends StatefulWidget { const RecurringRunner({super.key, required Widget child}); }` — `WidgetsBindingObserver`; ilk karede ve `AppLifecycleState.resumed`'da `runDue()`; sonuç boş değilse `ScaffoldMessenger.maybeOf(context)?.showSnackBar(...)` (Global Constraints'teki metin).

- [ ] **Step 1: Failing testler** (`pumpApp(t, RecurringRunner(child: Scaffold(body: Text('x'))), deps: d)`; `d.recurring`'e kural ekle):
  - `açılışta vadesi gelen kaydedilir ve tek işlemde ad söylenir`: `nextDue` bugün, ad "Kira" → `pumpAndSettle` sonrası `find.text('Kira eklendi')`, `d.txs.query()` 1.
  - `birden çok işlemde sayı söylenir`: iki kural → `'2 düzenli işlem eklendi'`.
  - `öne gelince tekrar çalışır`: açılışta vade yok; kuralın `nextDue`'sunu bugüne çek (repo üzerinden), `t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed)` → işlem eklenir.
  - `üretim hatası açılışı bozmaz`: `generateDue` hata veren bir repo (`TestDeps(recurringOverride: ...)`) → `takeException()` null, SnackBar yok, `find.text('x')` var.
- [ ] **Step 2:** `flutter test test/features/recurring/recurring_runner_test.dart` → kırmızı.
- [ ] **Step 3:** Uygula; `TestDeps`'e `recurringOverride` ve `now` ekle. Provider: `ChangeNotifierProvider(create: (c) => RecurringProvider(deps.recurring, transactions: c.read<TransactionProvider>(), resets: c.read<DataResetter>().resets, now: deps.now))`.
- [ ] **Step 4:** Aynı komut → PASS; tüm paket (uygulama genelindeki widget testleri `RecurringRunner` ile de geçmeli).
- [ ] **Step 5:** Commit `feat(recurring): açılışta ve öne gelişte düzenli işlemleri kaydet`.

### Task 5: Ekranlar

**Files:**
- Create: `lib/features/recurring/recurring_screen.dart`, `lib/features/recurring/recurring_form_screen.dart`
- Modify: `lib/features/settings/settings_screen.dart` (ikinci karta "Düzenli işlemler" satırı, `Icons.event_repeat`), `test/accessibility/a11y_test.dart` (`_screens`'e iki ekran), `test/responsive/screens_matrix_test.dart` (iki `testScreens`)
- Test: `test/features/recurring/recurring_screen_test.dart`

**Interfaces:**
- Consumes: Task 3 (`RecurringProvider`), `CategoryProvider`, `AppCard`, `AmountText`, `CategoryAvatar`, `EmptyState`, `ContentWidth(maxWidth: kMaxFormWidth)`.
- Produces: `RecurringScreen()`, `RecurringFormScreen({RecurringRule? initial})`. Anahtarlar: `recurring-name`, `recurring-amount`, `recurring-category`, `recurring-day`, `recurring-active`; satır `ValueKey('rule-<id>')`.

- [ ] **Step 1: Failing testler**:
  - `Ayarlar'dan açılır`: SettingsScreen'de "Düzenli işlemler"e dokun → `find.byType(RecurringScreen)`.
  - `boşken boş durum ve ekle düğmesi`: `'Henüz düzenli işlem yok'`, `'Düzenli işlem ekle'`.
  - Bu dosyadaki testler `TestDeps(now: () => DateTime(2026, 12, 5, 10))` kullanır.
  - `kural ekle`: FAB → form; ad "Kira", tutar "7500", kategori "Faturalar", gün 1 → formda `'İlk kayıt: 1 Ocak 2027'` → Kaydet → listede "Kira", `"Her ayın 1'i · sonraki: 1 Ocak"`, tutar `'-₺7.500,00'`.
  - `29–31 seçilince not görünür`: gün 31 → `'Kısa aylarda ayın son günü'`.
  - `düzenle`: satıra dokun → form dolu gelir; tutarı değiştir → listede yeni tutar.
  - `kaydırınca onaylı sil`: sola kaydır → "Sil" → satır yok; "Vazgeç" seçilirse kalır.
  - `duraklatılmış satır`: `active: false` → `'Duraklatıldı'`.
  - `geçersiz form kaydedilmez`: tutar boş → hata metni, form açık.
  - a11y_test: `'Düzenli işlemler'` (bir kural eklenmiş veriyle) ve `'Düzenli işlem formu'` — dokunma alanı + iki tema kontrast.
  - screens_matrix: `testScreens('Düzenli işlemler listesi taşmaz', ...)`, `testScreens('Düzenli işlem formu taşmaz ve Kaydet erişilebilir', ...)` (Kaydet'e `ensureVisible` + `hitTestable`).
- [ ] **Step 2:** `flutter test test/features/recurring test/accessibility test/responsive` → kırmızı.
- [ ] **Step 3:** Uygula. Liste: `SafeArea` + `ContentWidth`, `ListView` içinde tek `AppCard` (padding zero), satırlar `Dismissible` (onaylı, İşlemler ekranındaki gibi) + `ListTile(leading: CategoryAvatar, title: ad, subtitle: "Her ayın N'i · sonraki: d MMMM" [+ " · Duraklatıldı"], trailing: AmountText(amount, type))`; 2× yazıda tutar alt satıra (İşlemler'deki kural). Ekran `initState`'te `load()`. Form: işlem formundaki düzen (SegmentedButton Gider/Gelir, ad, büyük ortalı tutar alanı `prefix: ExcludeSemantics(Text('₺ '))`, kategori `DropdownButtonFormField(isExpanded: true)` türe göre, gün `DropdownButtonFormField<int>` 1–31 ("Her ayın N'i"), `SwitchListTile` "Aktif", "İlk kayıt: …" bilgisi, Kaydet). Hata olursa SnackBar "Düzenli işlem kaydedilemedi", form açık kalır.
- [ ] **Step 4:** Aynı komut → PASS; tüm paket.
- [ ] **Step 5:** Commit `feat(recurring): Ayarlar'dan düzenli işlem listesi ve formu`.

### Task 6: Son kontrol ve PR

**Files:**
- Modify: `docs/gelistirme-kurallari.md` (Bölüm 4'e: "Düzenli işlemler `RecurringProvider.runDue` ile üretilir; işlem eklemek için `TransactionProvider` dışında tek istisna `addedExternally` bildirimidir.")

- [ ] **Step 1:** `flutter analyze` → `No issues found!`; `flutter test` → hepsi geçer.
- [ ] **Step 2:** `flutter build apk --release` → derlenir.
- [ ] **Step 3:** Telefonda (Mehmet bağlarsa): kuruluma mevcut veriler korunarak geçiş; Ayarlar → Düzenli işlemler → vadesi bugün olan bir kural ekle → uygulamayı arka plana al ve geri getir → "… eklendi" SnackBar ve İşlemler'de "Düzenli" etiketli kayıt; yatay ve koyu temada liste/form.
- [ ] **Step 4:** Kurallar belgesi, commit `docs: düzenli işlemler kuralı`.
- [ ] **Step 5:** Mehmet onaylarsa `mehmet-duzenli`'yi gönder, `main`'e PR aç (Berkay'a not: DB sürüm 3, onun dosyalarına dokunulmadı).

## Kesme sırası (spec'ten)

1. Formdaki "İlk kayıt: …" ve 29–31 notu (Task 5 testleriyle birlikte)
2. "Aktif" anahtarı ve "Duraklatıldı" (Task 2/3/5'teki `active` testleri kalır, form alanı kalkar)
3. SnackBar (Task 4'te yalnızca SnackBar testleri kalkar)
