# Görev Haritası: Kod İnceleme, Yorumlama ve Rapor

Bu belge kodun tamamını hangi sırayla okuyacağını, her dosyada neye dikkat edeceğini ve sonunda
nasıl rapor vereceğini anlatır. **Kodda tek bir yorum satırı yok.** Yorumları sen yazacaksın.
Buradaki "küçük bilgiler" seni yönlendirmek için var, kodun içine kopyalanmak için değil.

Her dosyanın yanında `[ ]` kutusu var. Dosyayı okuyup yorumlarını yazınca `[x]` yap.

> **Bu harita bir kontrol listesi.** Asıl açıklamalar rehberlerde; kodu okurken rehberi yanda açık tut
> (VS Code: dosyaya sağ tıkla → "Open to the Side"):
>
> - [rehber/DART_CSHARP.md](rehber/DART_CSHARP.md): Dart yazımlarının C# karşılıkları. Tanımadığın sözdiziminde önce buraya bak.
> - [rehber/SERVER_REHBERI.md](rehber/SERVER_REHBERI.md): API.md ve sunucu dosyaları tek tek; alıntı, açıklama, cevaplı sorular.

---

## 0. Büyük resim

```
              ┌──────────────────────────── docs/API.md (sözleşme) ────────────────────────────┐
              │                                                                                │
                                      app/ (Flutter: masaüstü + mobil)
                                                  │ HTTP/JSON
                                                  ▼
                     server/ (Dart + shelf)
                     router  →  TaskService  →  TaskValidator / RecurrenceEngine
                                    │
                                    ▼
                          TaskRepository (arayüz)
                          ├─ PostgresTaskRepository  →  PostgreSQL
                          └─ MemoryTaskRepository    →  testler için
```

Akılda tutulacak üç kural (yol haritası v2'den):

1. **Sözleşme tek kaynaktır.** Uygulama sunucunun koduna değil `docs/API.md`'ye bakar.
2. **Tekrarları backend hesaplar.** Tekrarlayan görev veritabanında tek satırdır; `GET /occurrences` günleri üretir.
3. **Zaman UTC saklanır.** Yerel saate çevirmek ekrandaki istemcinin işidir.

Rakamlarla proje:

| Parça | Uygulama kodu | Test |
|---|---|---|
| `server/` | ~1.800 satır, 20 dosya | 29 test (`dart test`) |
| `app/lib/` | ~2.100 satır, 18 dosya | 12 test (`flutter test`) |

---

## 1. Başlamadan önce (yarım gün)

- [x] README'deki adımlarla veritabanını, sunucuyu ve uygulamayı çalıştır. `dart run bin/seed.dart` ile örnek veri ekle.
- [x] `cd server && dart test` ve `cd app && flutter test` çalıştır, hepsinin geçtiğini gör.
- [x] Tarayıcıda `http://localhost:8080/health` ve `http://localhost:8080/calendars` aç. Ham JSON'u gör.
- [ ] `docs/API.md`'yi baştan sona oku. Her endpoint için kendine "bunu kim çağırıyor?" diye sor.
- [x] VS Code'a **Dart** ve **Flutter** eklentilerini kur. "Go to definition" (F12) bu incelemede en çok kullanacağın tuş.

> **Küçük bilgi:** `curl -s localhost:8080/occurrences?from=2026-11-30T21:00:00Z\&to=2026-12-07T21:00:00Z | python3 -m json.tool`
> ile bir haftanın tüm gerçekleşmelerini terminalde okunur görebilirsin.

---

## 2. Backend (`server/`): önerilen sıra

Backend'i içten dışa oku: önce veri şekilleri, sonra kurallar, sonra veritabanı, en son HTTP.
Böylece her dosyayı okurken kullandığı parçaları zaten tanıyor olursun.

> **Rehber:** Bu bölümün her maddesi [rehber/SERVER_REHBERI.md](rehber/SERVER_REHBERI.md)'de aynı sırayla açıklanıyor.
> Başlamadan önce rehberin "0. Bir istek nasıl akar?" kısmını oku; dosyalar arasında gidip gelmeni azaltır.

### 2.1 Temel tipler

- [ ] `lib/src/domain/local_date.dart` (63)
  - Saatsiz gün ("2026-12-08"). İçeride `DateTime.utc` tutar. UTC'de yaz saati olmadığı için gün eklemek hep tam 24 saattir.
  - `tryParse` sonunda tarihi geri yazıp karşılaştırıyor. Neden? `DateTime.utc(2026, 2, 31)` hata vermez, 3 Mart olur.
  - `weekday`: Dart'ta pazartesi=1, pazar=7. JavaScript'te pazar=0. Web ve mobil kodunda bu farkı göreceksin.
  - Yorum sorusu: `==` ve `hashCode` neden birlikte override edildi? (İpucu: `Map` anahtarı olarak kullanılıyor.)
- [ ] `lib/src/domain/time_format.dart` (15)
  - `parseInstant` sonu `Z` ya da `+03:00` olmayan zamanı **reddeder**. "09:00" tek başına hangi ülkenin saati?
  - `formatInstant` milisaniyeyi atar: `2026-12-01T06:00:00Z`. Web `.000Z` gönderir; ikisi de geçerli ISO 8601.
- [ ] `lib/src/models/task.dart` (152)
  - `abstract final class TaskStatus`: örneği oluşturulamayan, sadece sabit tutan sınıf. Dart'ta enum da olurdu. JSON'daki metinle birebir aynı kalsın diye sabit kullanıldı. Mobilde ise enum kullanıldı, karşılaştır.
  - `TaskDraft` → `Task` kalıtımı: draft "kaydedilmemiş görev", task "id'si olan görev".
  - `...super.toJson()` spread operatörü: üst sınıfın map'ini açıp yenisine ekler.
- [ ] `lib/src/models/occurrence.dart` (89)
  - `Occurrence` görevin tamamını (`task`) tutar ama JSON'a sadece gereken alanları yazar.
  - `OccurrenceOverrides.toJson` içinde `if (title != null) 'title': title` → **collection-if**. Null alanlar JSON'a hiç girmez.
- [ ] `lib/src/models/calendar_layer.dart` (42)

### 2.2 Kurallar (projenin kalbi)

- [ ] `lib/src/domain/task_validator.dart` (221)
  - Tüm hatalar `errors` map'inde **toplanır**, sonra tek seferde fırlatılır. Kullanıcı tek tek değil, hepsini birden görür.
  - `parseDraft` hem POST hem PATCH için kullanılır. PATCH'te eski görev ile gelen alanlar önce birleştirilir (task_service'te bak).
  - `byWeekday` sıralanıyor: `['FR','MO']` → `['MO','FR']`. Neden önemli olabilir?
  - `_isKnownTimezone`: `timezone` paketinin veritabanında olmayan isim `LocationNotFoundException` fırlatır.
  - Yorum sorusu: `parseOverrides` neden `static`? (Hangi alanı kullanmıyor?)
- [ ] `lib/src/domain/recurrence_engine.dart` (122) ⭐ **en önemli dosya**
  - `Iterable<...> startTimes(...) sync*` bir **generator**. `yield` her seferinde bir değer verir ve bekler. Döngüler sonsuz, ama tüketen taraf (`expand`) yeterince alınca `break` eder.
  - `tz.TZDateTime(location, y, m, d, saat, dk)`: "o şehirde o gün saat 09:00" anını üretir. Yaz saati değişse de 09:00 kalır. API.md §2.2'deki "duvar saati" kuralı budur.
  - `switch` ifadesinde `case Frequency.daily:` sonrası `break` yok çünkü döngü hiç bitmiyor. Dart buna izin verir.
  - `expand` içindeki sıra önemli: önce `to` sınırı, sonra `until`, sonra `from`, sonra istisna. Her `continue` ve `break` için "neden burada?" diye yorum yaz.
  - `maxIterations`: sonsuz döngü emniyeti.
  - Testi: `test/recurrence_engine_test.dart`. Önce testi oku, sonra kodu. Test, kodun "ne yapmalı" belgesidir.
- [ ] `lib/src/domain/task_service.dart` (182)
  - Router ile depo (repository) arasındaki katman. HTTP bilmez, SQL bilmez. Sadece iş kuralları.
  - `update`: `{...existing.toJson(), ...patch}`. Sağdaki map soldakinin üstüne yazar. "Gönderilmeyen alan değişmez, `null` gönderilen temizlenir" kuralı tek satırda burada.
  - `occurrences`: aralıktan önce başlayan **tüm** görevleri çeker, motoru her birine uygular, sonra sıralar.
  - `addException` içindeki `_baseStartOn`: değiştirilmiş günde "bitiş başlangıçtan sonra mı?" kontrolü için o günün kural saatini hesaplar.
  - `_isUuid`: geçersiz id'yi veritabanına hiç göndermez. Göndersek ne olurdu? (PostgreSQL `uuid` dönüşüm hatası → 500.)

### 2.3 Veri katmanı

- [ ] `lib/src/data/task_repository.dart` (35)
  - `abstract interface class`: sadece "ne yapılabilir" listesi. İki uygulaması var. C#'taki `interface` ile aynı fikir.
- [ ] `lib/src/data/schema.dart` (79)
  - Şema SQL'i Dart sabiti olarak duruyor ve sunucu her açılışta çalıştırıyor (`IF NOT EXISTS` sayesinde zararsız).
  - `recurrence_rules.repeat_interval`: `interval` PostgreSQL'de bir tür adı olduğu için kullanılmadı.
  - `ON DELETE CASCADE`: görev silinince kuralı ve istisnaları da silinir. API'deki "DELETE tüm seriyi siler" kuralının veritabanı karşılığı.
  - `UNIQUE (task_id, occurrence_date)`: bir güne tek istisna. `upsertException`'daki `ON CONFLICT` buna dayanır.
  - `CHECK` kısıtları: validator'ı atlayan bir hata olsa bile veritabanı bozuk veriyi kabul etmez. İkinci savunma hattı.
- [ ] `lib/src/data/postgres_task_repository.dart` (289)
  - `Sql.named('... @id:uuid')`: `@ad:tür` parametre sözdizimi. Değerler SQL metnine **gömülmez**, ayrı gönderilir. SQL injection buna karşı korunur.
  - `runTx`: görev + tekrar kuralı tek **transaction**. Biri başarısız olursa ikisi de geri alınır.
  - `_writeRecurrence`: önce sil, sonra ekle. Güncellemeyi basitleştiren bir yöntem.
  - `LEFT JOIN recurrence_rules`: kuralı olmayan görev de gelir, `r.*` sütunları `null` olur.
- [ ] `lib/src/data/memory_task_repository.dart` (122)
  - Aynı arayüzün bellek içi hâli. Testler bununla veritabanısız çalışır. `_uuid()` gerçek UUID üretmez, sadece biçimini taklit eder.

### 2.4 HTTP katmanı ve giriş noktaları

- [ ] `lib/src/api/api_exception.dart` (25)
  - API.md §4'teki hata biçiminin sınıf hâli. Named constructor'lar (`.notFound`, `.validation`) okunabilirlik için.
- [ ] `lib/src/api/json.dart` (8)
- [ ] `lib/src/api/middleware.dart` (67)
  - Middleware = handler'ı saran fonksiyon. `Handler Function(Handler)`. Sıra önemli: `errorHandler` en dışta.
  - `errorHandler`: tüm hatalar burada JSON'a çevrilir. Beklenmeyen hata **istemciye değil**, `stderr`'e yazılır (API.md §4).
- [ ] `lib/src/api/router.dart` (52)
  - `..get(...)..post(...)` **cascade** operatörü: aynı nesne üzerinde art arda çağrı.
  - `'/tasks/<id>'` içindeki `<id>` handler'a ikinci parametre olarak gelir.
- [ ] `lib/src/config.dart` (24): ortam değişkenleri ve varsayılanlar.
- [ ] `lib/takvim_server.dart` (14): "barrel" dosyası. Dışarıya tek import noktası açar.
- [ ] `bin/server.dart` (37): `tzdata.initializeTimeZones()` çağrılmadan hiçbir saat dilimi çalışmaz.
- [ ] `bin/seed.dart` (167): örnek veriyi `TaskService` üzerinden ekler, yani doğrulamadan geçer.

### 2.5 Backend testleri

- [ ] `test/test_helpers.dart`, `test/recurrence_engine_test.dart`, `test/task_validator_test.dart`, `test/api_test.dart`
  - `api_test.dart` gerçek HTTP sunucusu açmaz. `handler(Request(...))` ile router'ı doğrudan çağırır.
  - `(int, Object?)` bir **record**. Fonksiyondan iki değeri birlikte döndürmenin hafif yolu.
  - Yaz saati testi (`Europe/Berlin`, Mart 2027): UTC saati 08:00'den 07:00'ye kayıyor, yerel saat 09:00'da kalıyor.

---

## 3. Uygulama (`app/lib/`): önerilen sıra

Uygulama (masaüstü ve telefonda aynı kod): hafta şeridi + günün listesi, görev formu, ayrıntı paneli
ve bildirimler. Takvim mantığı yok, hepsi sunucudan gelir.

> **Önemli:** Bu Flutter sürümünde Material bileşenleri ayrı pakete taşındı. Import `package:flutter/material.dart` değil,
> `package:material_ui/material_ui.dart`. İnternetteki eski örneklerde ilkini göreceksin; ikisi aynı şey.

- [ ] `config.dart` (3): `String.fromEnvironment` → `--dart-define=API_URL=...` ile derleme anında verilir.
- [ ] `models/task.dart`, `models/occurrence.dart`, `models/calendar_layer.dart`
  - `fromJson` factory'leri. `Occurrence.fromJson` UTC'yi `.toLocal()` ile **telefonun** saatine çevirir.
  - Enum'lar değerli (`enum Frequency { daily('daily') ... }`). Sunucudaki sabit sınıflarla karşılaştır.
- [ ] `services/api_exceptions.dart`, `services/calendar_api.dart` (118)
  - `abstract interface class CalendarApi` + `HttpCalendarApi`. Testler `test/fake_api.dart` ile sahte API kullanır. Sunucudaki repository deseninin aynısı.
  - `utf8.decode(response.bodyBytes)`: `response.body` Türkçe karakterleri bozabilir, bu yüzden baytlardan çözülüyor.
- [ ] `services/reminder_service.dart` (93)
  - Hatırlatıcılar **telefonda** kurulur (`flutter_local_notifications`). Uygulama her yenilendiğinde önümüzdeki 7 günün bildirimleri silinip yeniden kurulur.
  - `inexactAllowWhileIdle`: Android birkaç dakika kaydırabilir ama "kesin alarm" izni istemez.
  - `occurrence.key.hashCode & 0x7fffffff`: bildirim id'si pozitif 32 bit tam sayı olmalı.
- [ ] `utils/dates.dart`, `utils/colors.dart`, `utils/recurrence_text.dart`
- [ ] `state/calendar_controller.dart` (119)
  - `ChangeNotifier`: değişince `notifyListeners()` der, `ListenableBuilder` ekranı yeniden çizer.
  - Bir haftalık veri tek istekle gelir. Aynı hafta içinde gün değiştirmek yeni istek atmaz (testte doğrulanıyor).
- [ ] `main.dart` (17), `app.dart` (28): `GlobalMaterialLocalizations.delegates` tarih seçiciyi Türkçe yapar.
- [ ] `widgets/week_strip.dart`, `widgets/occurrence_tile.dart`
- [ ] `widgets/occurrence_sheet.dart` (283)
  - `sealed class OccurrenceAction`: panel kapanırken ana ekrana "ne yapılsın?" cevabı döner. `home_screen.dart`'taki `switch` bütün alt türleri ele almak **zorunda**. Biri eksik kalırsa derlenmez.
- [ ] `screens/home_screen.dart` (213)
- [ ] `screens/task_form_screen.dart` (652)
  - `(DateTime, DateTime) _times()` bir record döndürür.
  - `for (final (label, value) in _reminderOptions)`: record'u döngüde parçalara ayırma (destructuring).
- [ ] `test/` klasörü: `fake_api.dart`, `models_test.dart`, `calendar_controller_test.dart`, `home_screen_test.dart`

Platform klasörleri (`android/`, `ios/`) Flutter'ın ürettiği dosyalardır. İncelemen gereken sadece şunlar:

- [ ] `android/app/src/main/AndroidManifest.xml`: internet ve bildirim izinleri, hatırlatıcı alıcıları (`receiver`), `usesCleartextTraffic` (geliştirmede `http://` için).
- [ ] `android/app/build.gradle.kts`: `isCoreLibraryDesugaringEnabled` bildirim paketi için gerekli.
- [ ] `ios/Runner/Info.plist` (`NSAllowsLocalNetworking`) ve `ios/Runner/AppDelegate.swift` (bildirim delegesi).

`GeneratedPluginRegistrant.*`, `ios/Flutter/ephemeral/`, `.metadata` gibi dosyalar her derlemede yeniden üretilir. Onlara yorum yazma.

---

## 4. Uçtan uca iz sürme alıştırmaları

Her biri için ilgili dosyaları sırayla açıp akışı kâğıda yaz. Raporda en az ikisini anlat.

1. **Tekrarlayan dersin sadece bu gününü silmek:**
   `OccurrenceSheet` → `HttpCalendarApi.cancelOccurrence` → `POST /tasks/:id/exceptions` → `router.dart` →
   `TaskService.addException` → `RecurrenceEngine.occursOn` → `PostgresTaskRepository.upsertException` →
   `CalendarController.refresh` → `GET /occurrences` → `RecurrenceEngine.expand` (`cancelled` → `continue`).
2. **Telefonda yeni görev ekleyip hatırlatma kurmak:**
   `HomeScreen._createAtNextHour` → `TaskFormScreen._save` → `HttpCalendarApi.createTask` → `TaskValidator.parseDraft` →
   `insertTask` (transaction) → `CalendarController.refresh` → `_syncReminders` → `LocalReminderService.schedule`.
3. **Gece vardiyası (22:00–06:00) iki günde nasıl görünür?**
   Uygulama: `Occurrence.touches`.
4. **Bir PATCH'te `"location": null` göndermek:** uygulama → `TaskService.update` (map birleştirme) → `parseDraft` → SQL `UPDATE`.

---

## 5. Bilinen sınırlar ve senin için geliştirme görevleri

Bunlar bilerek basit bırakıldı. İncelemeyi bitirdikten sonra kendi başına yapabileceğin işler:

| # | Konu | Nerede | Zorluk |
|---|---|---|---|
| 1 | Motor her seferinde ilk günden saymaya başlıyor. Çok eski günlük görevlerde `from`'a "atlayarak" hızlandır. | `recurrence_engine.dart › startTimes` | Orta |
| 2 | Başka bir güne taşınmış istisna, asıl günü aralık dışındaysa görünmez. | `expand` + `task_service.occurrences` | Zor |
| 3 | Tekrar kuralı değişince eski istisnalar yetim kalıyor (kural kaldırılınca siliniyor, değişince silinmiyor). | `TaskService.update` | Kolay |
| 4 | Katman ve şablon ekleme/silme uçları yok (`POST /calendars` vb.). | API.md + router + schema | Orta |
| 5 | Ay görünümü yok (masaüstünde geniş ekran için de gerekli). | `app/lib/screens/` | Orta |
| 6 | Uygulama 7 günden uzun açılmazsa hatırlatma kurulmaz. | `reminder_service.dart`, `config.dart` | Kolay |
| 7 | Giriş sistemi (JWT) ve kullanıcıya bağlı görevler. | Yol haritası Aşama 9 | Zor |
| 8 | Ana ekran widget'ı (`home_widget` paketi). | Yol haritası Aşama 7 | Orta |

**Doğrulanamayanlar:** Bu bilgisayarda Android SDK olmadığı için Android/iOS derlemesi denenmedi. `flutter analyze` ve
`flutter test` temiz geçiyor. İlk derlemede `flutter doctor` ile Android Studio kurulumunu tamamla.
Gerçek telefonda bildirim izni ve zamanlanmış bildirim de denenmeli.

---

## 6. Yorum yazarken öneriler

- **Neden**'i yaz, **ne**'yi değil. `i++ // i'yi artır` gereksiz. `// until dahil olduğu için ertesi günü sınır alıyoruz` değerli.
- Dart'ta public sınıf ve fonksiyonlar için `///` (doc comment) kullan. VS Code üzerine gelince gösterir. İçeride `//`.
- TypeScript'te dışa açılan fonksiyonlar için `/** ... */` (JSDoc).
- Her dosyanın başına 2-3 satırlık "bu dosya ne işe yarar, kim kullanır" özeti yaz.
- Anlamadığın yere `// SORU:` yaz ve rapora taşı. Anlamadığın yeri anlamış gibi yorumlama.
- Yorum ekledikten sonra testleri tekrar çalıştır. Yorum kodu bozmaz ama yanlışlıkla bir karakter silmiş olabilirsin.
- Bitirdiğin her klasör için ayrı commit at: `docs: server/domain yorumları`.

---

## 7. Rapor şablonu

İnceleme bitince `docs/INCELEME_RAPORU.md` adıyla aşağıdaki şablonu doldur.

```markdown
# İnceleme Raporu

Tarih: …   Toplam süre: …

## 1. Özet
Üç cümleyle: sistem nasıl çalışıyor?

## 2. Parça parça
### Backend
- En iyi anladığım dosya ve neden:
- En zorlandığım dosya ve neden:
- Tekrar motorunu kendi cümlelerimle anlatıyorum:

### Uygulama
- …

## 3. Uçtan uca akışlar
(Bölüm 4'teki alıştırmalardan en az ikisi, adım adım)

## 4. Bulduğum hatalar / şüpheli yerler
| Dosya:satır | Ne gördüm | Nasıl denedim | Önerim |
|---|---|---|---|

## 5. Sorularım
(Kodda `SORU:` diye işaretlediklerim)

## 6. Öğrendiklerim
Dart / Flutter / SQL için yeni öğrendiğim kavramlar:

## 7. Sıradaki adım
Bölüm 5'teki görevlerden hangisini yapacağım, neden?
```

---

## 8. Kavram sözlüğü (kodda karşına çıkacaklar)

| Kavram | Dil | İlk göreceğin yer |
|---|---|---|
| `sync*` / `yield` (generator) | Dart | `recurrence_engine.dart` |
| `abstract interface class` | Dart | `task_repository.dart`, `calendar_api.dart` |
| `sealed class` + `switch` kapsamı | Dart | `occurrence_sheet.dart`, `home_screen.dart` |
| Record `(a, b)` ve destructuring | Dart | `api_test.dart`, `task_form_screen.dart` |
| Collection-if / spread `...` | Dart | `occurrence.dart`, `task_service.dart` |
| Cascade `..` | Dart | `router.dart` |
| `factory` constructor | Dart | `local_date.dart`, `models/*.dart` |
| `late` | Dart | `task_form_screen.dart`, `api_test.dart` |
| Middleware | shelf | `middleware.dart` |
| Transaction | SQL | `postgres_task_repository.dart › runTx` |
| `ON CONFLICT … DO UPDATE` (upsert) | SQL | `upsertException` |
| `ChangeNotifier` / `ListenableBuilder` | Flutter | `calendar_controller.dart`, `home_screen.dart` |
| `StatefulWidget` + `setState` | Flutter | `task_form_screen.dart` |
| `showModalBottomSheet` dönüş değeri | Flutter | `home_screen.dart › _showDetail` |
