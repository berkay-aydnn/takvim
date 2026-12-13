# Takvim API Sözleşmesi (v1 taslak)

Bu belge **backend (Dart)** ile **istemci (Flutter uygulaması: masaüstü + mobil)** arasındaki tek sözleşmedir.
Kural: Bir şey değişecekse önce bu belge değişir, sonra kod.

> **Uygulama:** Sözleşmenin tamamı `server/` içinde yazıldı. Uç noktalar `server/lib/src/api/router.dart`,
> kurallar `server/lib/src/domain/` altında. "Dart ipucu" notları ilk plandan kaldı; artık kodda karşılıklarını görebilirsin.

---

## 1. Genel kurallar

| Konu | Kural |
|---|---|
| Adres | Geliştirmede `http://localhost:8080` |
| Biçim | İstek ve yanıt gövdeleri JSON: `Content-Type: application/json; charset=utf-8` |
| Alan adları | `camelCase` (ör. `startAt`). Veritabanında `snake_case` (`start_at`) olabilir; çeviriyi backend yapar. |
| Kimlik (id) | UUID metni. **Sunucu üretir**; istemci POST'ta `id` göndermez. |
| Zaman | ISO 8601, **UTC**, sonu `Z`: `"2026-12-01T06:00:00Z"` (İstanbul'da 09:00). |
| Tarih (saatsiz) | `"2026-12-01"` biçimi. Görevin kendi saat dilimindeki gündür. |
| Saat dilimi | IANA adı: `"Europe/Istanbul"` |
| Kullanıcı | v1'de giriş yok, tek kullanıcı. |

**Neden UTC?** "09:00" tek başına belirsizdir: hangi ülkenin 09:00'u? UTC herkes için aynı andır.
Ekranda gösterirken istemci bunu yerel saate çevirir.

---

## 2. Veri biçimleri

### 2.0 Calendar (takvim katmanı) ve Template (şablon)

Her görev bir **katmana** aittir ("Ders", "Kişisel", "İş"). Ekranda katmanlar ayrı ayrı açılıp kapatılır,
görevin rengi yoksa katmanın rengi kullanılır.

```json
{ "id": "cal-ders", "name": "Ders", "kind": "course", "color": "#5DCAA5" }
```

| Alan | Tür | Açıklama |
|---|---|---|
| `kind` | `"course"` \| `"personal"` \| `"work"` | Ders katmanında formda "Yer" ve "Hoca" alanları çıkar |
| `color` | `"#RRGGBB"` | Katmanın varsayılan rengi |

**Template**, sadece formu doldurmaya yarayan hazır görevdir; kaydedilen görevin şablonla bağı kalmaz.

```json
{ "id": "tpl-spor", "title": "Spor", "durationMinutes": 60, "calendarId": "cal-kisisel", "color": null, "reminderMinutesBefore": 30, "defaultStartTime": "18:30" }
```

| Alan | Kural |
|---|---|
| `title` | Baştaki ve sondaki boşluklar alındıktan sonra 1–60 karakter |
| `durationMinutes` | 5–1440 arasında tam sayı |
| `calendarId` | Mevcut bir takvimin kimliği |
| `color` | `"#RRGGBB"` veya `null` |
| `description` | İsteğe bağlı açıklama metni veya `null` |
| `location` | İsteğe bağlı yer/sınıf bilgisi veya `null` |
| `instructor` | İsteğe bağlı hoca adı (ders katmanı) veya `null` |
| `reminderMinutesBefore` | 0 veya pozitif tam sayı ya da `null` |
| `defaultStartTime` | Yerel saat, `"HH:mm"` (00:00–23:59) ya da `null` |
| `subTemplates` | İsteğe bağlı alt şablon listesi (en fazla 20 kayıt); her biri `id`, `title`, `durationMinutes`, `color`, `description`, `location`, `instructor`, `reminderMinutesBefore`, `defaultStartTime` alanlarını taşır |

Hazır örnekler dahil en fazla 10 şablon bulunabilir. Kullanıcı şablon ekleyebilir, düzenleyebilir, kopyalayabilir, alt şablon tanımlayabilir ve silebilir.

> v1'de takvim katmanları sabit olabilir (veritabanına elle eklenir).

### 2.1 Task (görev)

```json
{
  "id": "3f1c2a4e-8b7d-4c1e-9a2f-6d5e4c3b2a10",
  "title": "Haftalık toplantı",
  "description": "Sprint değerlendirmesi",
  "startAt": "2026-12-01T06:00:00Z",
  "endAt": "2026-12-01T07:30:00Z",
  "timezone": "Europe/Istanbul",
  "status": "todo",
  "priority": "medium",
  "calendarId": "cal-is",
  "color": null,
  "location": "Toplantı odası 2",
  "instructor": null,
  "reminderMinutesBefore": 15,
  "recurrence": {
    "frequency": "weekly",
    "interval": 1,
    "byWeekday": ["MO", "WE"],
    "until": "2027-01-31"
  },
  "createdAt": "2026-11-27T10:00:00Z",
  "updatedAt": "2026-11-27T10:00:00Z"
}
```

| Alan | Tür | Zorunlu | Açıklama |
|---|---|---|---|
| `id` | string | sunucu üretir | UUID |
| `title` | string | evet | Boş olamaz, en fazla 200 karakter |
| `description` | string \| null | hayır | |
| `startAt` | string (UTC) | evet | |
| `endAt` | string (UTC) | evet | `startAt`'tan **sonra** olmalı |
| `timezone` | string | evet | Tekrarlar bu dilime göre hesaplanır |
| `status` | `"todo"` \| `"in_progress"` \| `"done"` \| `"cancelled"` | hayır | Varsayılan `"todo"` |
| `priority` | `"low"` \| `"medium"` \| `"high"` | hayır | Varsayılan `"medium"` |
| `calendarId` | string | evet | Var olan bir katmanın id'si |
| `color` | `"#RRGGBB"` \| null | hayır | `null` = katmanın rengi |
| `location` | string \| null | hayır | Sınıf / yer (ör. "B-204") |
| `instructor` | string \| null | hayır | Hoca adı (ders görevleri) |
| `reminderMinutesBefore` | int \| null | hayır | 0 veya pozitif. `null` = hatırlatma yok |
| `recurrence` | Recurrence \| null | hayır | `null` = tekrarlamaz |
| `createdAt`, `updatedAt` | string (UTC) | sunucu üretir | |

### 2.2 Recurrence (tekrar kuralı)

API'de görevin **içinde** gelir; veritabanında ayrı tabloda (`recurrence_rules`) durur.

| Alan | Tür | Açıklama |
|---|---|---|
| `frequency` | `"daily"` \| `"weekly"` \| `"monthly"` | Tekrar birimi |
| `interval` | int ≥ 1 | Kaç birimde bir. `2` + `weekly` = iki haftada bir |
| `byWeekday` | string[] \| null | Sadece `weekly` için: `"MO","TU","WE","TH","FR","SA","SU"`. `null` ise başlangıç günü kullanılır |
| `until` | tarih \| null | Son gün, **dahil**. `null` = sonsuz |

**Kararlaştırılmış kenar durumlar** (backend bunlara göre yazar, birim testleri bunları sınar):
- **Ayın 31'i:** `monthly` tekrarda o gün olmayan aylar **atlanır** (Şubat'ta görünmez). Google Takvim de böyle yapar.
- **Yaz saati:** Tekrar, `timezone`'daki **duvar saatini** korur. Saat 09:00 olan görev saat değişse de 09:00'da kalır; UTC karşılığı kayabilir.
- **Hafta başı:** Pazartesi.

### 2.3 Occurrence (takvimde görünen tek bir gerçekleşme)

Veritabanında **yoktur**; backend `GET /occurrences` çağrısında kuraldan üretir.

```json
{
  "taskId": "3f1c2a4e-8b7d-4c1e-9a2f-6d5e4c3b2a10",
  "occurrenceDate": "2026-12-03",
  "startAt": "2026-12-03T06:00:00Z",
  "endAt": "2026-12-03T07:30:00Z",
  "title": "Haftalık toplantı",
  "status": "todo",
  "priority": "medium",
  "description": "Sprint değerlendirmesi",
  "calendarId": "cal-is",
  "color": null,
  "location": "Toplantı odası 2",
  "instructor": null,
  "reminderMinutesBefore": 15,
  "isRecurring": true,
  "isModified": false
}
```

- Görevin ekranda gösterilen alanları (`description`, `calendarId`, `color`, `location`, `instructor`, `reminderMinutesBefore`) occurrence'a kopyalanır; böylece takvim tek istekle çizilir.
- `title`, `startAt`, `endAt`, `status`: istisna varsa **istisnadaki** değer, yoksa görevinki.
- `occurrenceDate`: Bu gerçekleşmenin görevin saat dilimindeki günü. Tekrarlı görevde tek günü işaretlemek için **anahtar** budur.
- `isModified`: Bu gün bir istisna (exception) ile değiştirildiyse `true`.
- Tekrarlamayan görev de tek bir occurrence olarak döner (`isRecurring: false`, `occurrenceDate` = başlangıç günü).

### 2.4 Exception (tekrarda tek gün istisnası)

```json
{
  "id": "b2c3…",
  "taskId": "3f1c2a4e-…",
  "occurrenceDate": "2026-12-08",
  "type": "modified",
  "overrides": { "startAt": "2026-12-08T08:00:00Z", "endAt": "2026-12-08T09:00:00Z", "status": "done" }
}
```

- `type: "cancelled"` → o gün takvimde görünmez. `overrides` gönderilmez.
- `type: "modified"` → o gün `overrides` içindeki alanlarla görünür. İzinli alanlar: `title`, `startAt`, `endAt`, `status`.
- Tekrarlı bir görevin **sadece bir gününü tamamlamak** da böyle yapılır: `overrides: { "status": "done" }`.
- Aynı `taskId` + `occurrenceDate` için tek istisna olur; ikinci POST öncekinin yerine geçer.

---

## 3. Endpoint'ler

### `GET /health`
Sunucu ayakta mı? İlk yazılacak endpoint.

Yanıt `200`: `{ "status": "ok" }`

> **Dart ipucu:** `shelf_router` ile `router.get('/health', (Request r) => Response.ok(jsonEncode({...}), headers: {...}))`.

### `GET /calendars`
Takvim katmanları. Yanıt `200`: `Calendar[]`.

### `GET /templates`
Hazır görev şablonları. Yanıt `200`: `Template[]`.

Şablonlar önce `sort_order`, sonra `title` alanına göre sıralanır.

### `POST /templates`
Yeni şablon oluşturur ve listenin sonuna ekler. Gövdeye `id` dışındaki Template alanları gönderilir. Nullable alanlar atlanabilir.

Yanıt `201` ile `Template`, doğrulama hatasında `400` ile `validation_failed` ve `fields` döner.
Sınır doluysa yanıt `409` olur.

```json
{ "error": { "code": "template_limit", "message": "En fazla 10 şablon oluşturabilirsin." } }
```

### `PUT /templates/order`

Gövde `{"ids":["tpl-spor","tpl-calis","tpl-alisveris","tpl-toplanti"]}` biçimindedir.
Mevcut şablon kimliklerinin her biri istenen sırada bir kez yer almalıdır.
Başarılı yanıtta gövdesiz `204`, geçersiz listede `400`, `validation_failed` ve `fields.ids` döner.

### `PATCH /templates/:id`
Yalnız gönderilen alanları değiştirir. `color`, `reminderMinutesBefore` ve `defaultStartTime` için `null` değeri alanı temizler.

Yanıt `200` ile güncel `Template`, doğrulama hatasında `400` ile `validation_failed` ve `fields`, şablon yoksa `404` döner.

### `DELETE /templates/:id`
Yanıt şablon silinirse `204`, şablon yoksa `404` döner.

### `GET /tasks`
Tüm ana görev kayıtları (tekrarlar **açılmamış** hâlde). Görev listesi ekranları ve düzenleme formu için.

Yanıt `200`: `Task[]`, `startAt`'a göre artan sırada.

### `GET /tasks/:id`
Yanıt `200`: `Task` · `404` yoksa.

### `POST /tasks`
Yeni görev. Gövde: Task alanları (`id`, `createdAt`, `updatedAt` hariç).

```json
{
  "title": "Diş hekimi",
  "startAt": "2026-12-02T11:00:00Z",
  "endAt": "2026-12-02T11:30:00Z",
  "timezone": "Europe/Istanbul",
  "priority": "high",
  "reminderMinutesBefore": 60
}
```

Yanıt `201`: Oluşan tam `Task` (sunucunun ürettiği `id` ile) · `400` doğrulama hatası.

> **Dart ipucu:** Gövdeyi `await request.readAsString()` ile oku, `jsonDecode` ile Map'e çevir. Önce doğrula, sonra veritabanına yaz.

### `PATCH /tasks/:id`
Görevin **bir kısmını** değiştirir. Sadece gönderilen alanlar değişir.
- Alan hiç gönderilmezse → dokunulmaz.
- Alan `null` gönderilirse → temizlenir (ör. `"recurrence": null` tekrarı kaldırır).

```json
{ "status": "done" }
```

Yanıt `200`: Güncel tam `Task` · `400` · `404`.

> **Dart ipucu:** "Gönderilmedi" ile "null gönderildi" farkını `map.containsKey('alan')` ile ayırt edersin.

### `DELETE /tasks/:id`
Görevi **tüm serisiyle** (kuralı ve istisnaları dahil) siler.

Yanıt `204` (gövde yok) · `404`.

### `GET /occurrences?from=…&to=…`
Takvim ekranlarının asıl kullandığı endpoint. Aralığa **değen** tüm gerçekleşmeleri döndürür; tekrarlar açılmış ve iptal edilen günler çıkarılmış olur.

| Parametre | Örnek | Not |
|---|---|---|
| `from` | `2026-11-30T21:00:00Z` | Dahil |
| `to` | `2026-12-07T21:00:00Z` | Hariç. `to - from` en fazla 62 gün |

"Değen" = `occurrence.startAt < to` **ve** `occurrence.endAt > from`. Gece yarısını aşan görevler böylece iki günde de görünür.

Yanıt `200`: `Occurrence[]`, `startAt`'a göre sıralı · `400` (eksik/yanlış parametre, aralık çok uzun).

> **Dart ipucu:** Projenin en öğretici kısmı. Önce sadece tekrarlamayan görevlerle yaz, sonra `daily`, sonra `weekly`, en son `monthly` ekle. Her adımda `dart test` ile sına.

### `GET /tasks/:id/exceptions`
Görevin istisnaları. Yanıt `200`: `Exception[]` · `404`.

### `POST /tasks/:id/exceptions`
Tekrarlı görevin bir gününü iptal eder veya değiştirir.

```json
{ "occurrenceDate": "2026-12-08", "type": "cancelled" }
```

Yanıt `201`: Oluşan `Exception` · `400` (görev tekrarlamıyorsa veya o gün kurala uymuyorsa) · `404`.

### `DELETE /tasks/:id/exceptions/:occurrenceDate`
İstisnayı kaldırır; o gün kurala göre tekrar görünür. Yanıt `204` · `404`.

---

## 4. Hatalar

Tüm hatalar aynı biçimde döner:

```json
{
  "error": {
    "code": "validation_failed",
    "message": "Bitiş saati başlangıçtan sonra olmalı.",
    "fields": { "endAt": "startAt'tan sonra olmalı" }
  }
}
```

| HTTP | `code` | Ne zaman |
|---|---|---|
| 400 | `validation_failed` | Alan eksik/yanlış. `fields` hangi alanın sorunlu olduğunu söyler |
| 400 | `bad_request` | JSON bozuk, parametre eksik |
| 404 | `not_found` | Bu `id` ile kayıt yok |
| 500 | `internal_error` | Beklenmeyen hata. Ayrıntı **sunucu loguna** yazılır, istemciye değil |

`message` kullanıcıya gösterilebilecek Türkçe bir cümledir.

---

## 5. Açık sorular (ileride karar verilecek)

- Giriş sistemi gelince her isteğe `Authorization: Bearer <token>` eklenecek; tüm görevler bir `userId`'ye bağlanacak.
- Tekrarlı görevde "bu ve sonraki tüm günleri değiştir" (seriyi bölme) v1'de yok.
- `GET /tasks` için sayfalama (çok görev olursa) v1'de yok.
