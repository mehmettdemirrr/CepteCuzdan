# Modern görünüm (A · Canlı gradyan) – uygulama planı

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Uygulamanın her ekranını turkuaz → mavi gradyanlı, Plus Jakarta Sans yazı tipli, yuvarlak kartlı yeni görsel dile taşımak; ekranların gösterdiği bilgi değişmeden.

**Architecture:** Görsel dil tek yerde tanımlanır: `AppTheme` + yeni `BrandColors` tema eklentisi + gömülü yazı tipi. Ekranlar bunu dört yeni ortak bileşen (`AppCard`, `HeroCard`, `AnimatedAmount`, `FadeSlideIn`) üzerinden kullanır. Ekran görevleri yalnızca bu bileşenleri yerleştirir; düzen (dar/geniş, `ContentWidth`, `SafeArea`) aynı kalır.

**Tech Stack:** Flutter 3.47.5, Dart 3.13, Material 3, provider, fl_chart. Yeni paket yok.

**Spec:** `docs/superpowers/specs/2026-11-28-modern-gorunum-design.md`

**Dal:** `mehmet-gorunum` (şimdiki `mehmet`'ten açıldı). Commit mesajlarına Claude atfı eklenmez.

## Global Constraints

- Renkler temadan alınır (`Theme.of(context).colorScheme`, `MoneyColors.of`, `BrandColors.of`); ekran dosyalarında `Color(0x...)` yok.
- Gradyan üzerindeki beyaz metin her iki temada ≥ 4,5:1.
- Açık: zemin `#F4F6FB`, kart `#FFFFFF`, birincil `#3B5BDB`, ikincil `#0B7A70`, kenar `#E8EAF2`, gradyan `#0B7A70 → #3B5BDB` 135°.
- Koyu: zemin `#0F1220`, kart `#181C2B`, birincil `#91A7FF`, ikincil `#63E6BE`, kenar `#2A2F42`, gradyan `#0A5F57 → #2F4AC0` 135°.
- Yazı tipi Plus Jakarta Sans 400/600/700/800, `assets/fonts/` altında gömülü, aile adı `PlusJakartaSans`.
- Kart köşesi 20 dp (`AppCard`), kahraman kart 24 dp; giriş alanı dolgulu, köşe 16 dp; `FilledButton` stadium, yükseklik 52 dp.
- `AnimatedAmount` 600 ms; `FadeSlideIn` 250 ms, 12 dp kayma, sıra başına 40 ms gecikme; `MediaQuery.disableAnimations` açıkken ikisi de animasyonsuz.
- Berkay'ın dosyaları (`lib/features/assistant/**`) değiştirilmez.
- Bilgi yalnızca renkle verilmez; ekran okuyucu etiketleri (sözlü tutar, grafik özetleri, b372679'daki kart etiketleri) korunur.
- Her görevin sonunda: `flutter analyze` → `No issues found!`, `flutter test` → hepsi geçer.

## Review Focus

1. **Bütçe aşılmışken kahraman kart** (kalan < 0): tutar beyaz kalır (gradyanda kırmızı okunmaz), altında "Bütçe aşıldı" yazısı görünür. → Görev 3, Adım 1'deki `kahraman kart bütçe aşılınca` testi.
2. **2× yazı + 320 dp genişlikte büyük tutar**: kahraman kartındaki tutar taşmaz, küçülerek sığar (`FittedBox(fit: BoxFit.scaleDown)`). → Görev 3 ve Görev 4'te `testScreens` ile `takeException` null.
3. **Veri yenilenince sayan tutar**: yeni işlem eklenince tutar 0'dan değil eski değerden yeni değere gider; ekran okuyucu baştan yeni değeri söyler. → Görev 2 `AnimatedAmount değer değişince` testi.
4. **Para birimi görünümü "TL kodu" seçiliyken** `AnimatedAmount` da `CurrencyStyle`'a uyar. → Görev 2 testi.
5. **Koyu temada gradyan ve kartlar**: kontrast testleri koyu temada da geçer; gölge koyu zeminde görünmez olmaz (kart rengi zeminden ayrışır). → Görev 1 kontrast testi + her ekran görevinde `a11y_test.dart`.

---

### Task 1: Tema, renkler ve yazı tipi

**Files:**
- Create: `assets/fonts/PlusJakartaSans-Regular.ttf`, `-SemiBold.ttf`, `-Bold.ttf`, `-ExtraBold.ttf`, `assets/fonts/OFL.txt`
- Modify: `pubspec.yaml` (flutter › fonts), `lib/core/ui/app_theme.dart`
- Test: `test/core/ui/app_theme_test.dart` (yeni)

**Interfaces:**
- Produces:
  - `class BrandColors extends ThemeExtension<BrandColors>` — alanlar `LinearGradient heroGradient`, `Color shadow`, `Color incomeTint`, `Color expenseTint`; `static const light`, `static const dark`; `static BrandColors of(BuildContext context)` (yoksa `light`).
  - `AppTheme.fontFamily` = `'PlusJakartaSans'`.
  - `AppTheme.light()` / `AppTheme.dark()` imzaları aynı.

- [ ] **Step 1: Yazı tipi dosyalarını indirmek için Mehmet'ten izin al.** Kaynak: `github.com/google/fonts/tree/main/ofl/plusjakartasans` (değişken yazı tipi `PlusJakartaSans[wght].ttf` ve `OFL.txt`). Dosya adını ve boyutunu söyle. Değişken dosya tek başına yeterliyse dört statik dosya yerine o kullanılır ve `pubspec.yaml`'da ağırlıklar için aynı dosya listelenir.
- [ ] **Step 2: Failing test yaz** — `test/core/ui/app_theme_test.dart`:

```dart
test('yazı tipi pubspec\'te kayıtlı ve temada kullanılıyor', () {
  expect(File('pubspec.yaml').readAsStringSync(), contains('family: PlusJakartaSans'));
  expect(AppTheme.light().textTheme.bodyMedium!.fontFamily, AppTheme.fontFamily);
  expect(AppTheme.dark().textTheme.bodyMedium!.fontFamily, AppTheme.fontFamily);
});
test('zemin, kart ve birincil renkler', () {
  final l = AppTheme.light().colorScheme, d = AppTheme.dark().colorScheme;
  expect(l.surface, const Color(0xFFF4F6FB));
  expect(l.surfaceContainerLow, const Color(0xFFFFFFFF));
  expect(l.primary, const Color(0xFF3B5BDB));
  expect(d.surface, const Color(0xFF0F1220));
  expect(d.surfaceContainerLow, const Color(0xFF181C2B));
});
for (final (name, b) in [('açık', BrandColors.light), ('koyu', BrandColors.dark)]) {
  test('$name temada gradyan uçları beyazla ≥ 4.5:1', () {
    for (final c in b.heroGradient.colors) {
      expect(contrastRatio(Colors.white, c), greaterThanOrEqualTo(4.5));
    }
  });
}
test('buton stadium, giriş dolgulu, temada BrandColors var', () {
  final t = AppTheme.light();
  expect(t.extension<BrandColors>(), isNotNull);
  expect(t.inputDecorationTheme.filled, isTrue);
  expect(t.filledButtonTheme.style!.shape!.resolve({}), isA<StadiumBorder>());
});
```

`contrastRatio(Color a, Color b)` test dosyasında yardımcı: `(max(La,Lb)+0.05)/(min(La,Lb)+0.05)`, `computeLuminance()` ile.

- [ ] **Step 3: Çalıştır, kırmızı olduğunu gör** — `flutter test test/core/ui/app_theme_test.dart` → `BrandColors` / `fontFamily` tanımsız hatası.
- [ ] **Step 4: Uygula.** `pubspec.yaml`'a `fonts:` bölümü (aile `PlusJakartaSans`, ağırlıklar 400/600/700/800). `app_theme.dart`: `ColorScheme.fromSeed(seedColor: Color(0xFF3B5BDB), brightness: …).copyWith(...)` ile Global Constraints'teki renkler; `fontFamily`; `extensions: [money, brand]`; `CardThemeData` (elevation 0, köşe 20, `color: surfaceContainerLow`, margin 0); `InputDecorationTheme` (filled, `fillColor: surfaceContainerLow`, köşe 16, kenarsız, odakta 2 dp `primary`); `FilledButtonThemeData` (stadium, `minimumSize: Size.fromHeight(52)`); `NavigationBarThemeData` / `NavigationRailThemeData` (zemin `surfaceContainerLow`, gösterge `primary` %15); `AppBarTheme` (zemin `surface`, `scrolledUnderElevation: 2`, başlık w800); `SegmentedButtonThemeData` stadium. `BrandColors.shadow`: açık `#3B5BDB` %22, koyu siyah %40; `incomeTint`/`expenseTint`: gelir/gider renginin %15'i. Tohum renk yanındaki "Berkay ile onaylanacak" yorumu kaldırılır.
- [ ] **Step 5: Çalıştır** — yeni test ve tüm paket geçer: `flutter test`. Kırılan bir test olursa nedeni (ör. tema rengine bağlı beklenti) incelenir; davranış değil yalnızca renk değeri beklentisiyse güncellenir ve commit mesajında yazılır.
- [ ] **Step 6: Commit** — `feat(ui): yeni tema, BrandColors ve Plus Jakarta Sans`

### Task 2: Ortak bileşenler

**Files:**
- Create: `lib/core/ui/widgets/app_card.dart`, `hero_card.dart`, `animated_amount.dart`, `fade_slide_in.dart`
- Modify: `lib/core/ui/widgets/category_avatar.dart`, `lib/core/ui/widgets/empty_state.dart`
- Test: `test/core/ui/brand_widgets_test.dart` (yeni)

**Interfaces:**
- Consumes: `BrandColors.of`, `spokenAmount`, `formatKurus`, `CurrencyStyle` (Task 1 ve mevcut).
- Produces:
  - `AppCard({Key? key, required Widget child, EdgeInsetsGeometry padding = const EdgeInsets.all(16), VoidCallback? onTap})` — içinde bir `Card` vardır (mevcut `find.byType(Card)` testleri için), etrafında `BrandColors.shadow` ile `BoxShadow(blurRadius: 16, offset: Offset(0, 4))`.
  - `HeroCard({Key? key, required Widget child, EdgeInsetsGeometry padding = const EdgeInsets.all(20)})` — içinde `Card` + `Ink(decoration: BoxDecoration(gradient: heroGradient))`, köşe 24, gölge `heroGradient.colors.last` %35; çocuklara `DefaultTextStyle` ve `IconTheme` beyaz.
  - `AnimatedAmount(int kurus, {Key? key, TxType? type, TextStyle? style})` — `AmountText` ile aynı metin/işaret/renk kuralları; `semanticsLabel: spokenAmount(kurus, type: type)` her karede hedef değer.
  - `FadeSlideIn({Key? key, required Widget child, int index = 0})`.
  - `CategoryAvatar` imzası aynı; görünüm 12 dp köşeli kare.

- [ ] **Step 1: Failing testler yaz** — `brand_widgets_test.dart`, `pumpApp` ile:
  - `AnimatedAmount ilk karede ekran okuyucuya son değeri verir`: `ensureSemantics`; pump(AnimatedAmount(15000, type: expense)); ilk `pump()` sonrası `find.bySemanticsLabel('150,00 lira gider')` bulunur; `pumpAndSettle` sonrası `find.text('-₺150,00')`.
  - `AnimatedAmount disableAnimations açıkken hemen son değer`: `MediaQuery(data: …copyWith(disableAnimations: true))` içinde ilk `pump()` sonrası `find.text('-₺150,00')`.
  - `AnimatedAmount değer değişince eskiden yeniye gider`: 10000 → 20000; değişimden sonra `pump(Duration(milliseconds: 300))` iken görünen değer 100,00 ile 200,00 arasında (0 değil); `pumpAndSettle` sonrası `₺200,00`.
  - `AnimatedAmount TL kodu görünümüne uyar`: `Provider<CurrencyStyle?>.value(value: CurrencyStyle.code, …)` → `pumpAndSettle` sonrası metin `formatKurus(15000, style: CurrencyStyle.code)` ile aynı.
  - `FadeSlideIn disableAnimations açıkken ilk karede tam görünür`: `Opacity`/`FadeTransition` değeri 1.
  - `FadeSlideIn sonunda tam görünür`: `pumpAndSettle` sonrası opaklık 1, kayma 0.
  - `HeroCard içindeki metin beyaz`: `DefaultTextStyle.of(text context).style.color == Colors.white`.
  - `AppCard Card içerir ve onTap çalışır`.
- [ ] **Step 2: Çalıştır, kırmızı** — `flutter test test/core/ui/brand_widgets_test.dart`.
- [ ] **Step 3: Uygula** — dört yeni dosya; `AnimatedAmount` = `TweenAnimationBuilder<int>(tween: IntTween(end: kurus), duration: disable ? Duration.zero : 600ms, curve: Curves.easeOutCubic)` (end değişince Flutter mevcut değerden başlar), görünen metin `ExcludeSemantics` içinde, dışta `Semantics(label: spokenAmount(...))`. `FadeSlideIn`: `StatefulWidget` + tek `AnimationController`, `Future.delayed(index × 40 ms)` yerine `Interval` ile gecikme (zamanlayıcı testte asılı kalmasın). `CategoryAvatar`: `Container(width/height: size, decoration: BoxDecoration(color: renk %15, borderRadius: 12))`. `EmptyState`: ikon, `heroGradient` zeminli 72 dp yuvarlak rozette beyaz.
- [ ] **Step 4: Çalıştır** — yeni testler ve tüm paket geçer.
- [ ] **Step 5: Commit** — `feat(ui): AppCard, HeroCard, AnimatedAmount, FadeSlideIn`

### Task 3: Ana Sayfa

**Files:**
- Modify: `lib/features/dashboard/dashboard_screen.dart`, `widgets/summary_cards.dart`, `widgets/category_pie_card.dart`, `widgets/recent_card.dart`
- Test: `test/features/dashboard/dashboard_screen_test.dart`

**Interfaces:**
- Consumes: `AppCard`, `HeroCard`, `AnimatedAmount`, `FadeSlideIn`, `BrandColors` (Task 1–2).

- [ ] **Step 1: Failing testler** (`dashboard_screen_test.dart`'a):
  - `kalan bütçe gradyanlı kahraman kartta`: `find.ancestor(of: find.text('Kalan bütçe'), matching: find.byType(HeroCard))` bulunur.
  - `kahraman kart bütçe aşılınca`: limit 1.000 ₺, gider 1.500 ₺ → `find.text('Bütçe aşıldı')` bulunur; kalan tutarın `Text` rengi `Colors.white`.
  - `son işlemler her satır ayrı kart`: 3 işlem → `find.descendant(of: find.byKey(Key('recent-card')), matching: find.byType(AppCard))` 3 tane.
  - `testScreens('Ana Sayfa yeni düzende taşmaz', …)`: tam veriyle `pumpAndSettle`, `takeException` null.
- [ ] **Step 2: Çalıştır, kırmızı.**
- [ ] **Step 3: Uygula.**
  - `_Section` → `AppCard`; başlık `titleMedium` w800.
  - `_RemainingCard` → `HeroCard`: "Kalan bütçe" (küçük, %85 opak beyaz), `FittedBox(scaleDown)` içinde `AnimatedAmount(remaining)` `headlineMedium` w800 beyaz, 8 dp yuvarlak beyaz ilerleme çubuğu (zemin beyaz %25), altında `Wrap`: "₺X harcandı" · "₺Y bütçe"; kalan < 0 iken ek satır "Bütçe aşıldı". b372679'daki `Semantics(container, excludeSemantics, label: 'Kalan bütçe: …')` korunur. Bütçe yoksa: aynı `HeroCard` içinde "Bütçe tanımlanmadı" + beyaz zeminli `FilledButton.tonal` "Bütçe belirle".
  - Gelir/Gider kutuları → `AppCard`; etiket önünde 28 dp yuvarlak rozet (`incomeTint`/`expenseTint` zemin, ok ikonu gelir/gider renginde); tutar `AnimatedAmount` w800 gelir/gider renginde. 2× yazıda alt alta dizilme kuralı aynı.
  - Limit uyarıları → `Wrap` içinde stadium çipler: zemin `expenseTint` (aşıldı) ya da `colorScheme.tertiaryContainer` (%90'a yaklaştı), metin ve uyarı ikonu; metin aynı ("Market aşıldı").
  - Son işlemler → `Key('recent-card')` olan sütun; her işlem `AppCard(padding: EdgeInsets.zero, onTap: …)` içinde mevcut `TransactionTile`; aralarında 8 dp.
  - Sol ve sağ sütundaki her kart `FadeSlideIn(index: sıra)` ile sarılır.
- [ ] **Step 4: Çalıştır** — `flutter test test/features/dashboard test/responsive test/accessibility` sonra tüm paket.
- [ ] **Step 5: Commit** — `feat(ui): Ana Sayfa yeni görünüm`

### Task 4: Raporlar

**Files:**
- Modify: `lib/features/reports/report_screen.dart`, `widgets/totals_card.dart`, `widgets/comparison_chart.dart`, `widgets/category_breakdown.dart`
- Test: `test/features/reports/report_screen_test.dart`

- [ ] **Step 1: Failing testler:**
  - `toplam gider kahraman kartta`: `find.ancestor(of: find.text('Toplam gider'), matching: find.byType(HeroCard))`.
  - `çubuk grafikte bu dönem birincil renk, önceki %30`: `BarChart` verisinin ilk grubundaki iki çubuğun rengi `colorScheme.primary` ve `primary.withValues(alpha: 0.3)`; `borderRadius` sıfır değil.
  - `testScreens('Raporlar yeni düzende taşmaz', …)`.
- [ ] **Step 2: Çalıştır, kırmızı.**
- [ ] **Step 3: Uygula.** `_TotalsCard` → `HeroCard`: "Toplam gider" ve `AnimatedAmount` beyaz, değişim rozeti beyaz %20 zeminli stadium çip içinde beyaz metin (ekran okuyucu etiketi `spokenChange` aynı), Gelir sütunu beyaz. Grafik ve döküm `Card` → `AppCard`. Çubuklar: `BarChartRodData(color: …, borderRadius: BorderRadius.vertical(top: Radius.circular(6)))`. Boş durum `Card` → `AppCard`.
- [ ] **Step 4: Çalıştır** — rapor, responsive, a11y, sonra tüm paket.
- [ ] **Step 5: Commit** — `feat(ui): Raporlar yeni görünüm`

### Task 5: İşlemler ve Kategoriler

**Files:**
- Modify: `lib/features/transactions/transactions_screen.dart`, `transaction_tile.dart`, `category_management_screen.dart`, `category_editor_sheet.dart`
- Test: `test/features/transactions/transactions_screen_test.dart`, `category_management_test.dart`

- [ ] **Step 1: Failing testler:**
  - `aynı günün işlemleri tek kartta`: aynı gün 2, önceki gün 1 işlem → `find.byKey(Key('day-card-<yyyy-MM-dd>'))` iki tane; ilkinin içinde 2 `TransactionTile`.
  - `kaydırarak silme gün kartının içinde çalışır`: mevcut silme testi (onay → "İşlem silindi") yeni düzende geçer; günün son işlemi silinince o günün kartı kaybolur.
  - `kategoriler tek kartta`: `CategoryManagementScreen`'de `ListTile`'ların ortak atası bir `AppCard`.
- [ ] **Step 2: Çalıştır, kırmızı.**
- [ ] **Step 3: Uygula.** `_buildList`: günlere göre grupla; her gün için `_DayHeader` + `AppCard(padding: EdgeInsets.zero, key: ValueKey('day-card-$tarih'))` içinde `Dismissible`'lar ve aralarında `Divider(indent: 72)`. `Dismissible` anahtarı (`tx-id-sürüm`) aynı kalır. Kategoriler: gelir ve gider bölümleri ayrı `AppCard`. Editör sayfası yalnızca temadan etkilenir; renk noktası 48 dp kuralı aynı.
- [ ] **Step 4: Çalıştır** — transactions, responsive, a11y, `review_berkay_notes_test.dart`, sonra tüm paket.
- [ ] **Step 5: Commit** — `feat(ui): İşlemler gün kartları ve Kategoriler`

### Task 6: İşlem formu

**Files:**
- Modify: `lib/features/transactions/transaction_form_screen.dart`
- Test: `test/features/transactions/transaction_form_test.dart`

- [ ] **Step 1: Failing testler:**
  - `tutar alanı büyük ve ortada`: `amount-field` içindeki `EditableText`'in stili w800 ve `fontSize ≥ 32`, `textAlign == TextAlign.center`.
  - `₺ öneki ekran okuyucuda ayrı öğe değil`: `ensureSemantics`; `find.bySemanticsLabel(RegExp(r'^₺\s*$'))` bulunmaz.
  - Mevcut form testleri (kaydet, düzenle, hata, eski tarih) değişmeden geçer.
- [ ] **Step 2: Çalıştır, kırmızı.**
- [ ] **Step 3: Uygula.** Tutar alanı (şu an `prefixText: '₺ '`, satır ~165): `displaySmall` w800, ortalı, kenarsız; `prefixText` yerine `prefix: ExcludeSemantics(child: Text('₺', aynı stil))`, alan etiketi "Tutar" kalır. Mevcut `SegmentedButton<TxType>` (satır ~136) yalnızca temadan stadium olur, kodu değişmez. Kaydet tam genişlik (`minimumSize` temadan).
- [ ] **Step 4: Çalıştır** — form, `review_berkay_notes_test.dart`, responsive, a11y, sonra tüm paket.
- [ ] **Step 5: Commit** — `feat(ui): İşlem formu büyük tutar alanı`

### Task 7: Ayarlar ve Bütçe limitleri

**Files:**
- Modify: `lib/features/settings/settings_screen.dart`, `budget_settings_screen.dart`
- Test: `test/features/settings/settings_screen_test.dart`

- [ ] **Step 1: Failing test:** `ayarlar üç kart grubunda` — Ayarlar ekranı bugün `Divider(height: 32)` ile ayrılmış üç gruptan oluşuyor; bunlar üç `AppCard` olur:
  - Grup 1: "Tema" ve para birimi seçimleri → `find.ancestor(of: find.text('Tema'), matching: find.byType(AppCard))` bulunur.
  - Grup 2: "Bütçe limitleri" ve "Kategoriler" aynı `AppCard`'ın içinde (iki metnin `AppCard` atası aynı element).
  - Grup 3: "Verileri sıfırla" ayrı bir `AppCard`'da (Grup 2'ninkinden farklı).
  - Ekranda `Divider` kalmaz.
  - Bütçe limitleri ekranı: `budget-overall` alanının bir `AppCard` atası var.
- [ ] **Step 2: Çalıştır, kırmızı.**
- [ ] **Step 3: Uygula.** Üç grup `AppCard(padding: EdgeInsets.symmetric(vertical: 8))`, aralarında 12 dp; davranış aynı.
- [ ] **Step 4: Çalıştır** — settings, responsive, a11y, sonra tüm paket.
- [ ] **Step 5: Commit** — `feat(ui): Ayarlar kart grupları`

### Task 8: Son kontrol, kurallar ve PR

**Files:**
- Modify: `docs/gelistirme-kurallari.md` (yeni bileşenler: `AppCard`, `HeroCard`, `AnimatedAmount`, `FadeSlideIn`; "Card yerine AppCard", "gradyanda beyaz metin", "animasyon disableAnimations'a uyar")

- [ ] **Step 1:** `flutter analyze` → `No issues found!`; `flutter test` → hepsi geçer (413 + yeniler).
- [ ] **Step 2:** `flutter build apk --release` → `build\app\outputs\flutter-apk\app-release.apk`.
- [ ] **Step 3:** APK'yı telefona yükle; dikey, yatay, 2× yazı, koyu tema ekran görüntüleriyle Ana Sayfa, Raporlar, İşlemler, form ve Ayarlar'ı kontrol et (adb `screencap`). Yazı boyutu, döndürme ve tema ayarlarını Mehmet değiştirir.
- [ ] **Step 4:** Kurallar belgesini güncelle, commit: `docs: yeni görsel dil kuralları`.
- [ ] **Step 5:** Mehmet onaylarsa `mehmet-gorunum`'u gönder ve `main`'e PR aç (PR #5 birleşmemişse önce o; değilse taban `mehmet`). PR açıklamasında Berkay için not: Asistan ve onay kartı yalnızca temayı aldı, dosyalarına dokunulmadı; telefondan önce/sonra görüntüleri.

## Kesme sırası (spec'ten)

Takvim kayarsa sırayla: Task 2'nin `FadeSlideIn` kısmı ve Task 3'teki kullanımı → Task 7 → Task 6 → Task 5. Task 1–4 kesilmez.
