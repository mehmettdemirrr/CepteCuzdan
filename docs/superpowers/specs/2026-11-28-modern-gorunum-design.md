# Modern görünüm (A · Canlı gradyan) – tasarım

Tarih: 28 Kasım 2026 · Sahibi: Mehmet · Durum: onaylandı (28 Kasım)

## Neden

Uygulama Material 3'ün hazır temasıyla çalışıyor (tek tohum renk, varsayılan yazı tipi, köşe ve gölge ayarı yok). Mehmet'e göre "biraz eski duruyor"; amaç hocaya ve demoya **daha etkileyici** görünmesi. Tarayıcıda gösterilen üç yönden **A · Canlı gradyan** seçildi: bankacılık uygulamalarındaki gibi renkli, gölgeli bir ana kart, beyaz yuvarlak kutular ve kalın yazı tipi. Kapsam olarak **tüm ekranlar** seçildi.

## Hedefler

- Uygulamanın her ekranı aynı yeni görsel dili konuşur: turkuaz → mavi gradyan, Plus Jakarta Sans, 20–24 dp yuvarlak kartlar, yumuşak gölge, açık gri zemin.
- Ana Sayfa ve Raporlar'da gradyanlı "kahraman" kart, demoda ilk göze çarpan şey olur.
- Küçük, ölçülü hareket: kahraman kartındaki tutar sayarak yükselir, kartlar sırayla belirir.
- Açık ve koyu temanın ikisi de bu dilde.

## Hedef dışı

- Yeni özellik, yeni ekran, yeni veri yok. Ekranların ne gösterdiği değişmez, nasıl gösterdiği değişir.
- Gezinme yapısı (alt çubuk / yatayda yan çubuk) ve sekme sırası aynı kalır.
- Berkay'ın ekranlarının (Asistan, onay kartı) **düzeni** değişmez; onlar yalnızca temayı otomatik alır.

## Başarısızlık sayılacaklar (çalışsa bile)

- Kontrast, 48 dp dokunma alanı, 2× yazı, yatay ve küçük ekran testlerinden biri kırılırsa.
- TalkBack'in bugün doğru okuduğu bir şey (sözlü tutarlar, grafik özetleri) bozulursa.
- İnternet yokken yazı tipi yüklenemeyip görünüm değişirse.
- Animasyonlar "Animasyonları kaldır" ayarı açıkken de oynarsa ya da testleri yavaşlatırsa.
- 6 Aralık özellik kapanışını kaçırırsa.

## Kısıtlar

- Flutter 3.47, Material 3, mevcut `provider` yapısı. Yeni paket gerekmez (`google_fonts` kullanılmaz; yazı tipi uygulamaya gömülür).
- Kurallar: `docs/gelistirme-kurallari.md` (renk temadan alınır, sabit renk yok; bilgi yalnızca renkle verilmez; her ekran beş ekran durumu + iki tema kontrast + dokunma alanı testinden geçer).
- Gradyan üzerindeki beyaz metin en az 4,5:1 kontrastta olmalı (küçük yazılar dahil).
- Takvim: 29 Kasım Berkay ile entegrasyon günü; iş 30 Kasım – 3 Aralık arasında yapılır, 4–5 Aralık tampon.

## Yaklaşımlar

| | Ne | Artısı | Eksisi |
|---|---|---|---|
| 1 | Tema + yalnızca Ana Sayfa'ya özel dokunuş | 1–2 gün, düşük risk | Raporlar ve İşlemler sade kalır |
| **2 (seçildi)** | Tema + **tüm ekranlarda** yeniden düzen ve küçük animasyonlar | Bütünlüklü, demoda en etkileyici | 3–4 gün, takvim sıkı, Berkay'a haber gerekli |
| 3 | Yalnızca Ana Sayfa | Yarım gün | Ekranlar arası tutarsızlık; önerilmedi |

Mehmet 2'yi seçti. 1, 2'nin ilk adımı olarak yer alır; takvim kayarsa 2'nin ekran adımları sırayla kesilebilir (aşağıda "Kesme sırası").

## Tasarım

### 1. Tema (`lib/core/ui/app_theme.dart`)

**Renkler.** `ColorScheme.fromSeed` yerine elle ayarlanmış şema (fromSeed'den başlayıp üzerine yazılır):

| Rol | Açık | Koyu |
|---|---|---|
| Zemin (`surface`) | `#F4F6FB` | `#0F1220` |
| Kart (`surfaceContainerLow`) | `#FFFFFF` | `#181C2B` |
| Birincil (`primary`) | `#3B5BDB` (mavi) | `#91A7FF` |
| İkincil (`secondary`) | `#0B7A70` (turkuaz) | `#63E6BE` |
| Gradyan | `#0B7A70 → #3B5BDB`, 135° | `#0A5F57 → #2F4AC0`, 135° |
| Kenar (`outlineVariant`) | `#E8EAF2` | `#2A2F42` |

Gradyan ve gölge rengi yeni bir `ThemeExtension` (`BrandColors`: `heroGradient`, `shadow`, `incomeTint`, `expenseTint`) olarak tanımlanır; `MoneyColors` aynen kalır. Gradyan uçları beyaz metinle 4,5:1'i geçecek şekilde seçildi (yukarıdaki değerler); uygulanırken bir birim testle doğrulanır.

**Yazı tipi.** Plus Jakarta Sans (OFL lisanslı) 400, 600, 700, 800 ağırlıklarıyla `assets/fonts/` altına gömülür, `pubspec.yaml`'a eklenir, `ThemeData.fontFamily` olarak verilir. Başlıklar 800, tutarlar 800 + `tabularFigures`.

**Biçim.**
- `CardTheme`: köşe 20 dp, gölge yok ama `BrandColors.shadow` ile yumuşak `BoxShadow` (Card yerine ortak `AppCard` bileşeni, bkz. 2).
- `InputDecorationTheme`: dolgulu (`filled: true`), köşe 16 dp, kenarsız; odakta 2 dp birincil kenar.
- `FilledButton`: tam yuvarlak (stadium), yükseklik 52 dp.
- `NavigationBar` / `NavigationRail`: beyaz (koyuda kart rengi) zemin, seçili göstergesi birincil renk %15 opaklık, seçili ikon ve etiket birincil renk.
- `AppBar`: zeminle aynı renk, gölgesiz, başlık 800 ağırlık; kaydırınca hafif ton (`scrolledUnderElevation`).
- `SegmentedButton`, `Chip`: stadium biçim.

### 2. Ortak bileşenler (`lib/core/ui/widgets/`)

- **`AppCard`**: 20 dp köşe, kart rengi, yumuşak gölge, iç boşluk 16 dp. Mevcut `Card` kullanımlarının yerini alır.
- **`HeroCard`**: gradyan zeminli, 24 dp köşe, renkli gölgeli kart; içindeki metin ve ikonlar beyaz. Ana Sayfa ve Raporlar kullanır.
- **`AnimatedAmount`**: tutarı 0'dan hedefe 600 ms'de sayarak gösterir (`TweenAnimationBuilder<int>`); ekran okuyucuya her zaman son değeri verir (`spokenAmount`); `MediaQuery.disableAnimations` açıkken doğrudan son değeri gösterir.
- **`FadeSlideIn`**: çocuğunu 250 ms'de 12 dp aşağıdan yukarı ve saydamdan görünüre getirir, sıra numarasına göre 40 ms gecikmeli; `disableAnimations` açıkken hiçbir şey yapmaz.
- **`CategoryAvatar`**: daire yerine 12 dp köşeli kare, kategori renginin %15'i zemin, ikon kategori renginde.
- **`EmptyState`**: ikon, gradyanlı yuvarlak bir rozetin içinde.

### 3. Ekranlar

| Ekran | Değişiklik |
|---|---|
| **Kabuk** | Temadan gelen yeni çubuk görünümü. Yapı aynı. |
| **Ana Sayfa** | Kalın ay başlığı (selam satırı yok; Mehmet istemedi). Kalan Bütçe → `HeroCard` (tutar `AnimatedAmount`, beyaz ilerleme çubuğu, altında "₺X harcandı · ₺Y bütçe"). Gelir/Gider → renkli yuvarlak ok rozetli beyaz kutular. Limit uyarıları → yuvarlak renkli çip. Gelir-gider dengesi ve Harcama dağılımı → `AppCard`. Son işlemler → her satır ayrı yuvarlak kutu. Kartlar `FadeSlideIn` ile sırayla belirir. |
| **İşlemler** | Gün başlığının altındaki satırlar tek bir `AppCard` içinde gruplanır (gün başına bir kart), satırlar arasında ince ayraç. Kaydırarak silme aynı. |
| **İşlem formu** | Üstte büyük, ortalanmış tutar alanı (800 ağırlık); Gelir/Gider seçimi stadium `SegmentedButton`; diğer alanlar dolgulu yeni giriş stili; Kaydet tam genişlik stadium. |
| **Kategoriler** | Satırlar tek `AppCard` içinde; yeni `CategoryAvatar`. Editör sayfası yeni giriş stiliyle. |
| **Raporlar** | Toplam gider kartı → `HeroCard` (tutar `AnimatedAmount`, değişim rozeti beyaz çip). Grafik ve döküm `AppCard`. Çubuk grafikte bu dönem birincil renk, önceki dönem birincilin %30'u; çubuk köşeleri yuvarlak. |
| **Ayarlar / Bütçe limitleri** | Bölümler `AppCard` grupları; yeni giriş ve buton stili. |
| **Asistan, onay kartı (Berkay)** | Yalnızca temayı alır; dosyalarına dokunulmaz. Berkay isterse aynı bileşenleri kendisi kullanır. |

Geniş ekran ve yatay düzen (iki sütun, `ContentWidth`) olduğu gibi kalır; yeni bileşenler bu kutuların içine yerleşir.

### 4. Testler

- Mevcut tüm testler (413) geçmeye devam eder. Değişmesi gereken test olursa nedeni commit mesajında yazılır.
- Yeni: `BrandColors` gradyan uçlarının beyazla kontrastı ≥ 4,5 (birim test, iki tema).
- Yeni: `AnimatedAmount` ve `FadeSlideIn` — `disableAnimations: true` iken ilk karede son değer / tam görünür; normalde `pumpAndSettle` sonrası son değer; ekran okuyucu etiketi baştan son değer.
- Yeni: yazı tipi `pubspec.yaml`'da kayıtlı ve tema `fontFamily`'si o (birim test).
- Her ekran adımından sonra `testScreens` matrisi + `a11y_test.dart` çalıştırılır.
- Bitince telefonda (Samsung, Android 17) dikey, yatay, 2× yazı ve koyu tema ekran görüntüleriyle kontrol.

### 5. Teslim ve iş birliği

- İş, şimdiki `mehmet` dalından açılan `mehmet-gorunum` dalında yapılır ve ayrı bir PR olur (PR #5'in incelemesini büyütmemek için). PR #5'in birleşmesini beklemeden başlanır; PR #5 birleşince yeni dal main'in üzerine alınır.
- Başlamadan Berkay'a kısa bir not: tema değişiyor, onun ekranları yalnızca renk/yazı tipi/köşe olarak etkilenir; tohum renk notundaki "Berkay ile onaylanacak" bununla kapanır.
- Yazı tipi dosyaları Google Fonts'un GitHub deposundan indirilir; indirmeden önce Mehmet'e dosya adları ve boyutlarıyla sorulur.

### 6. Kesme sırası (takvim kayarsa, ilk kesilen başta)

1. `FadeSlideIn` (kartların sırayla belirmesi)
2. Kategoriler ve Ayarlar ekranlarının özel düzeni (tema yine uygulanır)
3. İşlem formundaki büyük tutar alanı
4. İşlemler'de gün kartları

Tema, `HeroCard`, `AnimatedAmount` ve Ana Sayfa/Raporlar düzeni kesilmez.

## Uygulayıcıya bırakılanlar

- Gölge değerlerinin ince ayarı, boşluklar, ikon boyutları (kurallara ve testlere uyduğu sürece).
- Koyu tema renk tonlarında kontrast testine göre küçük düzeltmeler.
