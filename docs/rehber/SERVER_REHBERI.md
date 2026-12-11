# Sunucu Rehberi (`server/`)

Bu rehberi kodun **yanında** açık tut. VS Code'da sağ tıkla → "Open to the Side", solda bu rehber, sağda kod dursun.
Sıra `GOREV_HARITASI.md` Bölüm 2 ile aynı. Her dosyada şunlar var:

- **Ne işe yarar:** Tek paragraf ve C#'taki benzeri.
- **Okurken:** Önemli parçaların alıntısı ve ne yaptığı.
- **Kendini test et:** Sorular. Cevaplar kapalı; önce kendin düşün, sonra "Cevap" yazısına tıkla.

Tanımadığın bir Dart yazımı görürsen: [DART_CSHARP.md](DART_CSHARP.md).

---

## 0. Önce büyük resmi otur: bir istek nasıl akar?

Kullanıcı uygulamada "Diş hekimi" görevini kaydetti. Uygulama şunu gönderir:

```
POST http://localhost:8080/tasks
{ "title": "Diş hekimi", "startAt": "2026-12-02T11:00:00.000Z", ... }
```

Sunucuda sırasıyla şunlar olur. Her ok bir dosyadan diğerine geçiştir:

```
bin/server.dart          Sunucuyu açan Main(). Her isteği aşağıdaki zincire verir.
   │
api/middleware.dart      errorHandler → aşağıda fırlatılan her hatayı yakalayıp JSON'a çevirir
   ▼
api/router.dart          "POST /tasks" → ilgili fonksiyonu bulur, gövdeyi JSON'dan Map'e çevirir
   │
domain/task_service.dart create()  → iş kuralları burada
   │                         ├─ domain/task_validator.dart  parseDraft() → alanları kontrol eder, TaskDraft üretir
   ▼                         │                              hata varsa ApiException fırlatır → errorHandler 400 döner
data/postgres_task_repository.dart insertTask() → SQL INSERT, transaction
   │
   ▼
PostgreSQL               satır yazılır, id üretilir
```

Cevap aynı yoldan geri döner: `Task` nesnesi → `toJson()` → `jsonEncode` → HTTP 201.

**ASP.NET karşılığı:** `router.dart` ≈ Controller, `task_service.dart` ≈ Service katmanı, `task_repository.dart` ≈ Repository arayüzü,
`postgres_task_repository.dart` ≈ Dapper ile yazılmış repository, `middleware.dart` ≈ ASP.NET middleware'leri.
Yani tanıdık bir katmanlı mimari; sadece dil farklı.

---

## 1. `docs/API.md`: sözleşme

Kod okumaya başlamadan önce bu belgeyi oku. Sunucunun **ne** yapması gerektiğini anlatır, kod ise **nasıl** yaptığını.

Okurken şu dört şeyi kafana yerleştir:

1. **Task ve Occurrence farkı.** "Her pazartesi Matematik" veritabanında **tek** Task satırıdır.
   Takvim ekranı ise o haftanın pazartesisini, yani tek bir **Occurrence**'ı çizer. Occurrence veritabanında yoktur; istendikçe hesaplanır.
2. **Exception.** "Sadece bu pazartesiyi iptal et" kuralı bozmaz. Yanına küçük bir not düşer: `{ tarih: 8 Aralık, type: cancelled }`.
3. **Zaman hep UTC.** İstanbul'da 09:00 = `06:00Z`. `Z` "UTC" demek.
4. **Hata biçimi tek.** Her hata `{ "error": { "code", "message", "fields" } }` şeklinde döner.

Kendini test et:

- Her salı ve perşembe tekrarlayan, 4 hafta süren bir ders veritabanında kaç Task satırı tutar? Takvimde kaç Occurrence görünür?
  <details><summary>Cevap</summary>1 Task (ve 1 tekrar kuralı satırı). Takvimde 8 Occurrence.</details>
- `PATCH /tasks/:id` gövdesine `{ "location": null }` göndermek ile `location`'ı hiç göndermemek arasındaki fark ne?
  <details><summary>Cevap</summary>null göndermek yeri <b>siler</b>. Hiç göndermemek yere <b>dokunmaz</b>.</details>

---

## 2.1 Temel tipler

### `lib/src/domain/local_date.dart`: saatsiz gün

**Ne işe yarar:** "2026-12-08" gibi saati olmayan bir gün. .NET'teki `DateOnly` ile aynı fikir. Dart'ta hazır `DateOnly` olmadığı için kendimiz yazdık.

**Okurken:**

```dart
class LocalDate implements Comparable<LocalDate> {
  LocalDate(int year, int month, int day) : _utc = DateTime.utc(year, month, day);
  LocalDate._(this._utc);
  ...
  final DateTime _utc;
```

- İçeride bir `DateTime` saklıyoruz ama her zaman **UTC gece yarısı**. UTC'de yaz saati yok, bu yüzden "bir gün ekle" her zaman tam bir gün eder.
- `: _utc = ...` kısmı initializer list. Alanı constructor gövdesinden önce doldurur.
- `LocalDate._(this._utc)` sadece bu dosyanın kullandığı gizli constructor. `addDays` hazır bir `DateTime`'dan nesne yapmak için kullanır.

```dart
static LocalDate? tryParse(String text) {
  final match = _pattern.firstMatch(text);
  if (match == null) return null;
  ...
  final candidate = LocalDate(year, month, day);
  if (candidate.year != year || candidate.month != month || candidate.day != day) {
    return null;
  }
```

- `DateTime.utc(2026, 2, 31)` hata **vermez**, sessizce 3 Mart'a taşar. Bu yüzden ürettiğimiz tarihi geri okuyup girilenle karşılaştırıyoruz. Tutmuyorsa tarih geçersizdir.
- C#'taki `DateOnly.TryParse` ile aynı sözleşme: başarısızsa null.

```dart
LocalDate addDays(int days) => LocalDate._(DateTime.utc(year, month, day + days));
static int daysInMonth(int year, int month) => DateTime.utc(year, month + 1, 0).day;
```

- `day + days` ayın sınırını aşarsa `DateTime` kendisi düzeltir: 30 Kasım + 3 → 3 Aralık.
- `daysInMonth`: Bir sonraki ayın **0. günü**, bu ayın son günüdür. Klasik bir hile.

```dart
@override
bool operator ==(Object other) => other is LocalDate && other._utc == _utc;
@override
int get hashCode => _utc.hashCode;
```

- C#'ta `Equals` + `GetHashCode` override etmekle aynı şey. Bunu yazmasaydık iki ayrı `LocalDate(2026,12,8)` nesnesi "farklı" sayılırdı.
  Tekrar motoru `Map<LocalDate, RecurrenceException>` kullandığı için bu şart.

**Kendini test et:**

- `LocalDate.tryParse('2026-13-01')` ne döner? Ya `'2026-1-5'`?
  <details><summary>Cevap</summary>İkisi de <code>null</code>. Birincisi 13. ay olduğu için kontrolden geçemez (taşıp 2027 Ocak olur, yıl tutmaz). İkincisi regex'e uymaz, çünkü regex ay ve gün için iki hane ister.</details>
- `weekday` pazartesi için kaç döner? `weekdayCode` neden `weekday - 1` ile indeksliyor?
  <details><summary>Cevap</summary>Dart'ta pazartesi = 1, pazar = 7. Liste 0'dan başladığı için 1 çıkarıyoruz.</details>

---

### `lib/src/domain/time_format.dart`: UTC zaman okuma/yazma

**Ne işe yarar:** API'deki zaman metinlerini (`"2026-12-01T06:00:00Z"`) `DateTime`'a çevirir ve geri yazar.

```dart
final _isoWithZone = RegExp(r'^\d{4}-...(Z|[+-]\d{2}:\d{2})$');

DateTime? parseInstant(Object? value) {
  if (value is! String || !_isoWithZone.hasMatch(value)) return null;
  return DateTime.tryParse(value)?.toUtc();
}
```

- Parametre türü `Object?`, çünkü JSON'dan ne geleceği belli değil: sayı, null, metin olabilir. `value is! String` hepsini eler.
- Regex'in sonu `Z` ya da `+03:00` gibi bir saat dilimi **ister**. `"2026-12-01T09:00"` reddedilir, çünkü "hangi ülkenin 09:00'u?" sorusunun cevabı yok.
- `?.toUtc()`: `tryParse` null dönerse null kalır, değilse UTC'ye çevrilir.
- Dosyada sınıf yok, sadece üst seviye fonksiyonlar var. Dart'ta fonksiyonun bir sınıfın içinde olması gerekmez (C#'ta olsa `static class TimeFormat` yazardık).

**Kendini test et:**

- `parseInstant(1234)` ne döner? `parseInstant('2026-12-01T09:00:00+03:00')`?
  <details><summary>Cevap</summary>İlki <code>null</code>, çünkü metin değil. İkincisi <code>2026-12-01 06:00:00.000Z</code>, yani UTC'ye çevrilmiş hâli.</details>

---

### `lib/src/models/task.dart`: görev modeli

**Ne işe yarar:** Veritabanındaki görevin Dart'taki şekli. C#'taki bir `record` / DTO gibi.

```dart
abstract final class TaskStatus {
  static const todo = 'todo';
  ...
  static const all = {todo, inProgress, done, cancelled};
}
```

- C#'ta `public static class TaskStatus { public const string Todo = "todo"; }` yazmakla aynı.
- Neden enum değil? Değerler JSON'da ve veritabanında **metin** olarak duruyor. Sabit metin kullanınca çeviri gerekmez.
- `all` bir `Set`. Doğrulamada `TaskStatus.all.contains(gelen)` diye kullanılır.

```dart
class TaskDraft { ... }          
class Task extends TaskDraft {   
  final String id;
  final DateTime createdAt;
  ...
}
```

- **TaskDraft** = kaydedilmemiş görev, yani kullanıcının gönderdiği alanlar. **Task** = kaydedilmiş görev; üstüne `id` ve tarihler eklenir.
- `required super.title`: "Bu parametreyi doğrudan üst sınıfın constructor'ına ver." C#'ta `: base(title, ...)` yazmanın kısası.
- Tüm alanlar `final`: nesne bir kez oluşur, değişmez (immutable). Değişiklik gerekince yenisi üretilir.

```dart
@override
Map<String, Object?> toJson() => {
  'id': id,
  ...super.toJson(),
  'createdAt': formatInstant(createdAt),
  ...
};
```

- `...super.toJson()` üst sınıfın map'ini olduğu gibi buraya döker (spread). Böylece alanları iki kez yazmıyoruz.
- `toJson` döndürdüğü `Map`'i `jsonEncode` alıp metne çevirir. C#'taki `JsonSerializer.Serialize`'ın elle yazılmış hâli.

**Kendini test et:**

- `Task.fromDraft` neden `factory`? Normal constructor olsa ne fark ederdi?
  <details><summary>Cevap</summary>Burada pratikte fark yok; "hazır bir draft'tan Task üret" diyen okunaklı bir isim vermek için factory kullanıldı. C#'ta <code>static Task FromDraft(...)</code> ile aynı.</details>

---

### `lib/src/models/occurrence.dart`: takvimde görünen tek gün

- **`OccurrenceOverrides`**: "Sadece bu gün" için değiştirilen alanlar. Hepsi null olabilir; null olan alan "değişmedi" demektir.
  ```dart
  Map<String, Object?> toJson() => {
    if (title != null) 'title': title,
    ...
  };
  ```
  Collection-if: null alanlar JSON'a hiç yazılmaz.
- **`RecurrenceException`**: Bir göreve ait bir günün istisnası. `type` ya `cancelled` ya da `modified` olur.
- **`Occurrence`**: Görevin kendisini (`task`) de tutar. `toJson` ise sadece ekranın ihtiyaç duyduğu alanları yazar.
  `'isRecurring': task.recurrence != null` gibi hesaplanan alanlar da var.

---

## 2.2 Kurallar

### `lib/src/domain/task_validator.dart`: doğrulama

**Ne işe yarar:** Gelen JSON'u (`Map`) kontrol eder ve temiz bir `TaskDraft`'a çevirir. FluentValidation + model binding'in elle yazılmış hâli.

Ana fikir: **hatalar toplanır, sonra tek seferde fırlatılır.**

```dart
TaskDraft parseDraft(Map<String, Object?> json) {
  final errors = <String, String>{};

  final title = _string(json, 'title', errors);
  if (title == null || title.trim().isEmpty) {
    errors['title'] = 'Başlık boş olamaz';
  }
  ...
  if (errors.isNotEmpty) throw ApiException.validation(errors);

  return TaskDraft(title: title!.trim(), ...);
}
```

- Her kontrol hatayı `errors` sözlüğüne yazar ve **devam eder**. Böylece kullanıcı başlık, saat ve takvim hatalarının hepsini aynı anda görür.
- En sonda `title!` yazılabiliyor, çünkü buraya gelindiyse hata yoktur, yani `title` null değildir.

```dart
final status = json['status'] ?? TaskStatus.todo;
if (status is! String || !TaskStatus.all.contains(status)) { ... }
```

- Gelmeyen alan için varsayılan değer `??` ile verilir.

Tekrar kuralı (`_parseRecurrence`) aynı mantıkla çalışır. Haftalık tekrarda günleri sıraya koyar:

```dart
byWeekday = LocalDate.weekdayCodes.where(rawWeekdays.contains).toList();
```

Pazartesiden pazara giden listeyi süzer, gelenleri **doğru sırada** alır: `['FR','MO']` → `['MO','FR']`.

`_isKnownTimezone`: `tz.getLocation('Mars/Olympus')` istisna fırlatır, biz de bunu yakalayıp `false` döneriz.
C#'taki `try { TimeZoneInfo.FindSystemTimeZoneById(...) } catch { }` ile aynı.

**Kendini test et:**

- Başlığı 250 karakter, bitişi başlangıçtan önce olan bir istek gelirse kullanıcıya kaç hata döner?
  <details><summary>Cevap</summary>İki tane: <code>title</code> ve <code>endAt</code>, ikisi aynı cevapta.</details>
- `parseOverrides` neden `static`?
  <details><summary>Cevap</summary>Sınıfın tek alanı olan <code>calendarIds</code>'i kullanmıyor. Nesne oluşturmadan çağrılabilsin diye static yapıldı.</details>

---

### `lib/src/domain/recurrence_engine.dart`: tekrar motoru ⭐

**Ne işe yarar:** "Her salı 09:00" kuralından somut tarihleri üretir. Projenin en önemli ve en öğretici dosyası.

İki adımda çalışır:

1. `startTimes(task)`: kuraldan **sonsuz** bir başlangıç zamanı dizisi üretir.
2. `expand(task, istisnalar, from, to)`: bu diziden istenen aralığa düşenleri alır ve istisnaları uygular.

#### Adım 1: `startTimes`, sonsuz üretici

```dart
Iterable<tz.TZDateTime> startTimes(Task task) sync* {
  final location = tz.getLocation(task.timezone);
  final first = tz.TZDateTime.from(task.startAt, location);
```

- `sync*` + `yield` = C#'taki `IEnumerable` + `yield return`. Birebir aynı.
- `TZDateTime.from(utc, istanbul)`: UTC anını İstanbul saatine çevirir. Örneğin `06:00Z` İstanbul'da 09:00 olur.

```dart
tz.TZDateTime at(LocalDate day) => tz.TZDateTime(location, day.year, day.month, day.day,
    first.hour, first.minute, first.second);
```

- Metodun içinde tanımlı küçük bir fonksiyon (C#: local function). "Verilen güne, ilk görevin saatini koy" der.
- **Duvar saati kuralı buradadır:** Saat UTC'den değil, yerel `first.hour`'dan alınıyor. Yaz saati değişse bile ders 09:00'da kalır.

```dart
case Frequency.daily:
  for (var offset = 0; ; offset += rule.interval) {
    yield at(firstDay.addDays(offset));
  }
```

- Döngünün çıkış koşulu yok (`; ;`). Normal, çünkü `yield` her seferinde durur ve tüketen taraf yeterince alınca bırakır.
- `interval = 2` ise 0, 2, 4, ... gün sonrası üretilir.

```dart
case Frequency.weekly:
  for (var week = firstDay.startOfWeek; ; week = week.addDays(7 * rule.interval)) {
    for (var i = 0; i < 7; i++) {
      final day = week.addDays(i);
      if (!day.isBefore(firstDay) && codes.contains(day.weekdayCode)) {
        yield at(day);
      }
    }
  }
```

- Haftalar arasında `interval` hafta zıplar. Her haftanın 7 gününe bakar, seçili günleri (`codes`) üretir.
- `!day.isBefore(firstDay)`: Görev çarşamba başladıysa o haftanın pazartesisini **üretme**.

```dart
case Frequency.monthly:
  ...
  if (dayOfMonth <= LocalDate.daysInMonth(monthStart.year, monthStart.month)) {
    yield at(...);
  }
```

- 31'inde başlayan görev: o ay 31 çekmiyorsa hiçbir şey üretmez, o ayı **atlar**. API.md'de yazan karar budur.

#### Adım 2: `expand`, aralığa süz ve istisnaları uygula

```dart
for (final start in startTimes(task)) {
  if (++count > maxIterations) break;           
  if (!start.isBefore(to)) break;               
  final day = LocalDate(start.year, start.month, start.day);
  if (until != null && day.isAfter(until)) break;
  final end = start.add(task.duration);
  if (!end.isAfter(from)) continue;              

  final exception = byDate[day];
  if (exception?.type == ExceptionType.cancelled) continue;

  final occurrence = _build(task, day, start.toUtc(), end.toUtc(), exception);
  if (occurrence.startAt.isBefore(to) && occurrence.endAt.isAfter(from)) {
    result.add(occurrence);
  }
}
```

Bunu "bir sıradan gelen zamanları eleyen bir süzgeç" gibi düşün. Her satır ne yapıyor:

| Satır | Anlamı | Neden `break`, neden `continue`? |
|---|---|---|
| `++count > maxIterations` | Emniyet kemeri | Bir hata olsa bile sonsuza kadar dönmesin |
| `!start.isBefore(to)` | Aralığın sonunu geçtik | Zamanlar sıralı geldiği için sonrakiler de geçer → **break** |
| `day.isAfter(until)` | Kuralın bitiş günü geçti | Sonrakiler de geçer → **break** |
| `!end.isAfter(from)` | Bu gerçekleşme aralık başlamadan bitmiş | Sonraki aralığa girebilir → **continue** |
| `cancelled` | Bu gün iptal | Sadece bu gün atlanır → **continue** |
| Son `if` | Değiştirilmiş gün başka saate taşınmış olabilir | Yeni saatiyle hâlâ aralıkta mı, tekrar bak |

`final byDate = {for (final e in exceptions) e.occurrenceDate: e};` → istisna listesinden "tarih → istisna" sözlüğü kurar.
C#: `exceptions.ToDictionary(e => e.OccurrenceDate)`.

`_build` içinde `overrides?.title ?? task.title`: "İstisnada başlık varsa onu, yoksa görevinkini kullan."

**Kendini test et:**

- 1 Aralık'ta başlayan, her gün tekrarlayan bir görev için `expand(from: 5 Aralık, to: 7 Aralık)` çağrılıyor. Döngü kaç kez döner, kaç sonuç çıkar?
  <details><summary>Cevap</summary>1, 2, 3 ve 4 Aralık için <code>continue</code> çalışır (aralıktan önce bitiyorlar). 5 ve 6 Aralık sonuca eklenir. 7 Aralık'ta <code>!start.isBefore(to)</code> doğru olur ve <code>break</code>. Toplam 7 tur, 2 sonuç. Haritadaki "geliştirme görevi #1" bu israfı azaltmakla ilgili.</details>
- `until` kontrolünde neden `continue` değil `break` kullanılıyor?
  <details><summary>Cevap</summary>Zamanlar sıralı üretiliyor. Bir gün until'i geçtiyse ondan sonraki her gün de geçer; bakmaya devam etmek boşuna.</details>
- Testlerde (`test/recurrence_engine_test.dart`) yaz saati testi hangi şehri kullanıyor ve neden İstanbul değil?
  <details><summary>Cevap</summary>Europe/Berlin. Türkiye 2016'dan beri yaz saati uygulamıyor, yani İstanbul'la bu durum test edilemez.</details>

---

### `lib/src/domain/task_service.dart`: iş kuralları

**Ne işe yarar:** Router'dan gelen isteği alır; doğrulayıcıyı, motoru ve depoyu sırayla çağırır. HTTP'den de SQL'den de habersizdir. ASP.NET'teki Service katmanı.

```dart
TaskService(this._repository, {RecurrenceEngine engine = const RecurrenceEngine()})
  : _engine = engine;
```

- Dependency injection'ın elle yapılmış hâli: depo dışarıdan verilir. Testlerde `MemoryTaskRepository`, gerçekte `PostgresTaskRepository` verilir.

```dart
Future<Task> update(String id, Map<String, Object?> patch) async {
  final existing = await task(id);
  final merged = {...existing.toJson(), ...patch};
  final draft = (await _validator()).parseDraft(merged);
```

- **PATCH'in bütün sırrı ikinci satırda.** Önce eski görevin tüm alanları dökülür, üstüne gelen alanlar dökülür. Aynı anahtarda sağdaki kazanır.
  - `patch = {status: 'done'}` → sadece status değişir.
  - `patch = {location: null}` → location null'a ezilir, yani silinir.
  - `patch` içinde olmayan alan → eskisi kalır.
- Sonra birleşmiş hâl **baştan** doğrulanır. Bitiş saatini değiştiren biri başlangıçtan önceye çekemez.

```dart
Future<List<Occurrence>> occurrences(String? fromText, String? toText) async {
  ...
  final candidates = await _repository.listTasksStartingBefore(to);
  ...
  for (final t in candidates) {
    final own = [for (final e in exceptions) if (e.taskId == t.id) e];
    result.addAll(_engine.expand(t, own, from, to));
  }
  result.sort(...);
```

- Aralığın **sonundan önce başlayan** tüm görevleri çeker. Tekrarlayan görev 3 ay önce başlamış olabilir ama bugün de gerçekleşiyor olabilir; bu yüzden "aralığın başından sonra" diye süzemeyiz.
- Her görev için motoru çalıştırır, sonuçları birleştirir, başlangıca göre sıralar.

`_isUuid(id)`: Adres çubuğuna `/tasks/abc` yazılırsa veritabanına hiç gitmeden 404 döner. Gitseydi PostgreSQL "bu bir uuid değil" hatası verirdi ve kullanıcı 500 görürdü.

**Kendini test et:**

- Bir görevin tekrar kuralı kaldırılınca (`recurrence: null`) istisnalarına ne olur? Hangi satır yapıyor?
  <details><summary>Cevap</summary>Silinir. <code>update</code> içindeki <code>if (draft.recurrence == null &amp;&amp; existing.recurrence != null)</code> bloğu <code>deleteExceptionsOf</code>'u çağırır.</details>

---

## 2.3 Veri katmanı

### `lib/src/data/task_repository.dart`: arayüz

C#'ta `public interface ITaskRepository { Task<List<Task>> ListTasks(); ... }` yazmakla aynı. Sadece imzalar var.
İki uygulaması var: PostgreSQL ve bellek içi. Servis hangisiyle çalıştığını bilmez.

### `lib/src/data/schema.dart`: tablolar

SQL komutlarını tutan bir liste. Sunucu her açılışta hepsini çalıştırır; `IF NOT EXISTS` ve `ON CONFLICT DO NOTHING` sayesinde ikinci çalıştırma zarar vermez.
EF Core migration'ının çok basit bir hâli.

Tablolar arası ilişki:

```
calendars (Ders, Kişisel, İş)
   ▲ calendar_id
tasks ──1:0..1──► recurrence_rules   (görevin tekrar kuralı, varsa)
   └───1:N──────► recurrence_exceptions (tek gün istisnaları)
```

`ON DELETE CASCADE`: Görev silinince kuralı ve istisnaları da silinir.
`CHECK (end_at > start_at)`: Doğrulayıcı bir hatayı kaçırsa bile veritabanı bozuk veriyi kabul etmez.

### `lib/src/data/postgres_task_repository.dart`: SQL

Dapper kullanıyormuş gibi düşün: elle SQL yazılır, sonuç satırları nesneye çevrilir.

```dart
await _db.execute(
  Sql.named('DELETE FROM tasks WHERE id = @id:uuid'),
  parameters: {'id': id},
);
```

- `@id:uuid`: parametre adı ve PostgreSQL türü. Değer SQL metnine **gömülmez**, ayrı gönderilir, bu yüzden SQL injection olmaz.
  Dapper'daki `@id` + `new { id }` ile aynı.

```dart
return _db.runTx((tx) async {
  final rows = await tx.execute(... INSERT INTO tasks ... RETURNING id);
  final id = rows.first[0] as String;
  await _writeRecurrence(tx, id, draft.recurrence);
  return (await _findTask(tx, id))!;
});
```

- `runTx` = transaction. İçindeki her şey ya hep birlikte olur ya hiç olmaz. Görev yazılıp tekrar kuralı yazılamazsa görev de geri alınır.
  C#: `using var tx = conn.BeginTransaction(); ... tx.Commit();`.

`_taskFromRow`: Bir satırı (`row.toColumnMap()` → sütun adı → değer) `Task` nesnesine çevirir. `LEFT JOIN` yüzünden kuralı olmayan görevde `frequency` null gelir, o zaman `recurrence: null` olur.

### `lib/src/data/memory_task_repository.dart`

Aynı arayüzün listelerle yazılmış hâli. Sadece testler kullanır. Veritabanı olmadan test yazabilmek için var.

---

## 2.4 HTTP katmanı

### `lib/src/api/api_exception.dart`

API.md'deki hata JSON'unun sınıfı. `const ApiException.notFound([String message = ...])` gibi named constructor'lar sadece kısayol.
`throw const ApiException.notFound('Görev bulunamadı.')` yazınca `errorHandler` bunu yakalar ve 404 JSON'u üretir.

### `lib/src/api/middleware.dart`

**Middleware nedir?** Her isteğin geçtiği bir sargı. "Bir handler al, onu saran yeni bir handler döndür."

```dart
Middleware errorHandler() {
  return (Handler inner) {
    return (Request request) async {
      try {
        return await inner(request);
      } on ApiException catch (e) {
        return jsonResponse(e.toJson(), status: e.statusCode);
      } ...
```

- Fonksiyon döndüren fonksiyon döndüren fonksiyon; ilk bakışta karışık görünür. Basitçe: `inner` bir sonraki katmandır; onu `try` içinde çağırıyoruz.
- ASP.NET'teki `app.Use(async (context, next) => { try { await next(); } catch ... })` ile **aynı**.
- `on ApiException catch (e)` = C#'taki `catch (ApiException e)`.

Not: Eskiden burada bir de `cors` middleware'i vardı. CORS'u yalnızca tarayıcılar sorar; web arayüzü kaldırılınca gereksiz kaldı ve silindi.

### `lib/src/api/router.dart`

```dart
final router = Router(notFoundHandler: _notFound)
  ..get('/health', (Request _) => jsonResponse({'status': 'ok'}))
  ..get('/tasks/<id>', (Request _, String id) async => jsonResponse(await service.task(id)))
```

- `..` cascade, aynı `router` üzerinde art arda `get`/`post` çağırır.
- `'/tasks/<id>'` → adresteki parça ikinci parametre olarak (`String id`) gelir. ASP.NET'te `[HttpGet("tasks/{id}")]` ile aynı.
- `Request _`: Kullanılmayan parametreye `_` adı verilir.

En altta middleware'ler sırayla eklenir:

```dart
const Pipeline().addMiddleware(errorHandler()).addHandler(router.call);
```

İstek önce `errorHandler`'dan geçer, sonra router'a ulaşır.

### `bin/server.dart` ve `bin/seed.dart`

- `server.dart` = `Program.cs`. Saat dilimi verisini yükler (`initializeTimeZones`, yoksa hiçbir şehir bulunamaz), veritabanına bağlanır, tabloları kurar ve 8080'de dinlemeye başlar.
- `seed.dart` örnek görevleri `TaskService` üzerinden ekler; yani örnek veri de doğrulamadan geçer.

---

## 2.5 Testler

Testleri okumak kodu anlamanın en hızlı yoludur, çünkü her test "şu girdiye şu çıktı" der.

- `test/recurrence_engine_test.dart`: Her `test('...')` başlığı Türkçe bir cümle. Önce başlığı oku, sonucu tahmin et, sonra `expect` satırına bak.
- `test/api_test.dart`: Gerçek sunucu açmadan `handler(Request(...))` ile router'ı doğrudan çağırır. ASP.NET'teki `WebApplicationFactory` ile yazılmış entegrasyon testine benzer.
- Tek bir testi çalıştırmak için: `dart test test/recurrence_engine_test.dart -n "ayın 31"`.

**Alıştırma:** `recurrence_engine_test.dart`'a kendi testini ekle. Örnek: "3 günde bir tekrarlayan görev 1–10 Aralık arasında 1, 4, 7 ve 10'da görünür."
Kırmızı (başarısız) görürsen önce testinden şüphelen, sonra koddan.
