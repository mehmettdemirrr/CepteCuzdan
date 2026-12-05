# Düzenli işlemler – tasarım

Tarih: 5 Aralık 2026 · Sahibi: Mehmet · Durum: onaylandı (5 Aralık) · Teslim: 6 Aralık (özellik kapanışı)

## Neden

Mehmet ve Berkay uygulamayı kullanırken kira, maaş, abonelik, fatura gibi her ay aynı günde tekrar eden gelir ve giderleri her seferinde elle girmek zorunda kaldı. İstenen: bu işlemler bir kez tanımlansın, uygulama her ay o günde kendisi kaydetsin.

## Hedefler

- Kullanıcı Ayarlar'dan bir "düzenli işlem" tanımlar: tür (gelir/gider), tutar, kategori, ad (ör. "Kira"), ayın günü (1–31).
- Gün geldiğinde işlem kendiliğinden kaydedilir. Kaydedilen işlem diğerleri gibi düzenlenip silinebilir; Ana Sayfa, Raporlar ve bütçe bildirimleri onu normal işlem gibi görür.
- Uygulama birkaç gün ya da ay açılmadıysa, kaçan her ayın işlemi açılışta eklenir (tarihi kendi günü olarak).
- Kullanıcı ne eklendiğini görür: açılışta "2 düzenli işlem eklendi" bildirimi; listede işlemin altında "Düzenli" etiketi.

## Hedef dışı

- Haftalık, yıllık ya da "her 2 ayda bir" gibi başka sıklıklar. Yalnızca aylık.
- Arka planda (uygulama kapalıyken) tam gününde kayıt ve bildirim.
- Önceden onay isteme ("Bu ayki kirayı ekleyeyim mi?").
- Bitiş tarihi, belirli sayıda tekrar.

## Başarısızlık sayılacaklar (çalışsa bile)

- Aynı ayın işlemi iki kez eklenirse (uygulama açılışta çökse, iki kez açılsa, gece yarısı açık kalsa bile).
- Uygulama açılışı belirgin şekilde yavaşlarsa ya da düzenli işlem hatası açılışı engellerse.
- Telefonlardaki mevcut veriler veritabanı güncellemesinde silinirse.
- "Verileri sıfırla" düzenli işlemleri bırakırsa.
- Berkay'ın Asistan dosyaları ya da ortak `TxSource` / `TransactionRecord` sözleşmesi değişmek zorunda kalırsa.
- Yeni ekran yatay, küçük ekran, 2× yazı ya da erişilebilirlik testlerinden geçmezse.

## Kısıtlar

- Yarın (6 Aralık) bitmeli; 7 Aralık'ta telefon testleri başlıyor.
- Uygulamada arka planda çalışan iş yok; yeni paket eklenmez.
- Kurallar: `docs/gelistirme-kurallari.md` (işlem yazmanın tek yolu `TransactionProvider`, şema değişikliğinde sürüm + geçiş, sabit renk yok, beş ekran durumu + iki tema kontrast + 48 dp testleri, yeni görsel dil bileşenleri).

## Yaklaşımlar

| | Ne | Artısı | Eksisi |
|---|---|---|---|
| **A (seçildi)** | Uygulama açılınca ve öne gelince vadesi gelenleri **kendiliğinden kaydet**, kaçan ayları telafi et | Kullanıcı hiçbir şey yapmaz; yarına sığar; arka plan gerekmez | Tutarı her ay değişen faturada kullanıcı eklenen işlemi düzeltir |
| B | Vadesi gelenleri Ana Sayfa'da "bekleyen" kartta göster, kullanıcı "Ekle / Atla" desin | Değişken tutarlı faturalar için daha doğru | Her ay dokunmak gerekir; ek kart, durum ve testler yarına sığmaz |
| C | Arka planda (WorkManager) tam gününde kaydet ve bildirim gönder | Gün geldiği an kayıt | Yeni paket, Android arka plan kısıtları, telefonda test zor; yarına sığmaz |

Mehmet nasıl yapılacağını Claude'a bıraktı ("bunun için bir plan oluştur"); A, Claude'un seçimi. B ileride A'nın üzerine eklenebilir (kurala "onay iste" seçeneği).

## Tasarım

### 1. Veri

**Yeni tablo `recurring_rules`** (veritabanı sürümü 2 → 3; `_upgrade` içinde `if (oldVersion < 3)` ile oluşturulur, `_create`'e de eklenir):

| Sütun | Tür | Açıklama |
|---|---|---|
| `id` | INTEGER PK | |
| `name` | TEXT NOT NULL | "Kira"; işlemde `merchant` olur |
| `type` | TEXT NOT NULL | `expense` / `income` |
| `amount` | INTEGER NOT NULL | kuruş, > 0 |
| `category_id` | INTEGER NOT NULL | `categories(id)` |
| `day_of_month` | INTEGER NOT NULL | 1–31 |
| `next_due` | TEXT NOT NULL | `yyyy-MM-dd`; bir sonraki eklenecek tarih |
| `active` | INTEGER NOT NULL | 1/0; duraklatma için |
| `created_at` | TEXT NOT NULL | |

**Model** `RecurringRule` (`lib/core/models/recurring_rule.dart`) ve **repository** `RecurringRuleRepository` (`lib/core/repositories/recurring_rule_repository.dart`, yeni dosya): `all()`, `add`, `update`, `delete`, `generateDue(DateTime today)`. SQLite ve sahte (fake) uygulaması aynı sözleşme testlerinden geçer. Mevcut sözleşme dosyalarına ve `TxSource`'a dokunulmaz.

**Kaydedilen işlem:** `source: manual`, `merchant: kural adı`, `note: 'Düzenli'`, `date: vade günü`. İşlem listesi `note`'u zaten alt satırda gösteriyor, böylece "Düzenli" etiketi ek kod gerektirmez. İşlemle kural arasında kalıcı bağ yok: işlemi silmek kuralı etkilemez, kuralı silmek geçmiş işlemleri silmez.

### 2. Vade hesabı (saf fonksiyon)

`nextDueAfter(DateTime due, int dayOfMonth)`: bir sonraki ayın aynı günü; ay o kadar uzun değilse ayın son günü (31 → 28/29 Şubat → 31 Mart). `firstDue(int dayOfMonth, DateTime today)`: gün bu ay henüz gelmediyse ya da bugünse bu ay, geçtiyse gelecek ay.

Kural oluşturulurken `next_due = firstDue(...)`. Kullanıcı ayın 5'inde "her ayın 1'i" kuralı eklerse ilk kayıt gelecek ayın 1'inde olur; bu ay geriye dönük eklenmez.

**Kural düzenlenince:** ad, tutar, kategori ve tür yalnızca bundan sonraki kayıtları etkiler; geçmiş işlemler değişmez. `next_due` formdan değil kayıttan alınır. Gün değişirse `next_due` henüz kaydedilmemiş ayda kalır, yalnızca günü yeni güne alınır (kısa ayda son gün): bu ay kaydedildiyse aynı ay ikinci kez eklenmez, kaydedilmediyse yeni gün geçmiş olsa bile bu ay atlanmaz. Duraklatılmış kural yeniden açılırsa `next_due = firstDue(...)`: duraklatılan aylar geriye dönük eklenmez. Ekleme ve düzenlemeden sonra üretim hemen çalışır; vadesi bugün olan kural hemen kaydedilir. Formda gün varsayılan olarak boştur. (5 Aralık inceleme sonrası güncellendi.)

### 3. Üretim (çift kayıt olmadan)

`generateDue(today)` **tek veritabanı işleminde (transaction)** her aktif kural için `next_due <= today` olduğu sürece: işlemi ekler, `next_due`'yu ilerletir. Ya hepsi yazılır ya hiçbiri; çökme ya da ikinci çağrı çift kayıt üretmez. Güvenlik sınırı: bir kural için tek seferde en fazla 24 ay telafi edilir. Dönen değer: eklenen işlemlerin listesi.

**Ne zaman çalışır:** uygulama açılışında (provider'lar kurulduktan sonra) ve uygulama öne geldiğinde (`AppLifecycleState.resumed`), böylece gece yarısını açık geçiren uygulama da yakalar. Aynı anda iki çalıştırma olmasın diye tek bir kuyruk.

**Yan etkiler:** `TransactionProvider`'a `addedExternally(List<DateTime> dates)` gibi bir yol eklenir: `revision` artar ve eklenen her ay için bütçe kontrolü çalışır (bildirim mevcut kurallarla gelir). Hata olursa loglanır (`${e.runtimeType}`), açılış devam eder.

**Kullanıcıya bildirim:** bir şey eklendiyse kabukta SnackBar: "Kira eklendi" ya da "3 düzenli işlem eklendi".

### 4. Ekranlar

- **Ayarlar:** "Bütçe limitleri" ve "Kategoriler" ile aynı kartta yeni satır **"Düzenli işlemler"** (ikon `event_repeat`, alt yazı "Her ay tekrarlanan gelir ve giderler").
- **Düzenli işlemler ekranı:** kurallar tek `AppCard` içinde liste. Her satır: kategori ikonu, ad, "Her ayın 5'i · sonraki: 5 Ocak", sağda tutar (`AmountText`, gelir/gider rengi ve işareti), duraklatılmışsa "Duraklatıldı". Dokununca düzenle; kaydırınca onaylı sil. Boşken `EmptyState` ("Henüz düzenli işlem yok") ve "Düzenli işlem ekle" düğmesi. FAB: "Düzenli işlem ekle".
- **Ekle/düzenle sayfası** (işlem formunun bileşenleriyle): Gider/Gelir, ad, tutar, kategori, "Ayın günü" (1–31 açılır liste; 29–31 seçilince "Kısa aylarda ayın son günü" notu), "Aktif" anahtarı. Kaydet sonrası "İlk kayıt: 1 Ocak 2027" bilgisi.

```
┌ Düzenli işlemler ───────────────────┐
│ [🏠] Kira                 −₺7.500,00 │
│      Her ayın 1'i · sonraki: 1 Ocak  │
│ ──────────────────────────────────── │
│ [💼] Maaş                +₺32.000,00 │
│      Her ayın 15'i · sonraki: 15 Ara │
└──────────────────────────────────────┘
                     [ + Düzenli işlem ekle ]
```

### 5. Diğer yerler

- **Verileri sıfırla:** `AppDatabase.resetAll` `recurring_rules`'ı da siler (kategorilerden önce).
- **Kategori silme:** SQLite kategori silme işlemi, silinen kategoriye bağlı kuralları da "Diğer"e taşır (işlemlerde olduğu gibi). Fake aynı davranışı yapar.
- **Berkay:** hiçbir dosyasına dokunulmaz. `providers.dart`'a bir provider satırı eklenir (Mehmet'in dosyası).

### 6. Testler

- Vade hesabı: 31 → Şubat sonu (artık yıl dahil), 30/31 geçişleri, yılbaşı, `firstDue` bugün/geçmiş/gelecek.
- `generateDue`: kaçan 3 ay → 3 işlem doğru tarihlerle; ikinci çağrı 0 ekler; duraklatılmış kural eklemez; 24 ay sınırı; sözleşme testi SQLite ve fake'te.
- Veritabanı geçişi: sürüm 2 veritabanı 3'e yükselir, mevcut işlemler yerinde.
- Sıfırlama ve kategori silme kuralları etkiler.
- Açılışta üretim: işlem eklenir, `revision` artar, bütçe kontrolü çağrılır, SnackBar görünür; hata açılışı bozmaz.
- Yeni ekranlar: beş ekran durumu (`testScreens`) + iki tema kontrast + dokunma alanı (`a11y_test.dart` listesine eklenir).

### 7. Kesme sırası (vakit yetmezse, ilk kesilen başta)

1. Ekle/düzenle sayfasındaki "İlk kayıt: …" bilgisi ve 29–31 notu
2. "Aktif" anahtarı (duraklatma; kural silinerek durdurulur)
3. Açılış SnackBar'ı ("Düzenli" etiketi listede yine görünür)

Veri, vade hesabı, tek işlemde üretim, Ayarlar girişi ve liste/ekle/sil kesilmez.

## Uygulayıcıya bırakılanlar

- Ekran içi boşluklar, ikon seçimi, metinlerin küçük ayarı (kurallara ve testlere uyduğu sürece).
- Üretim kuyruğunun nerede durduğu (kabuk ya da ayrı servis).
