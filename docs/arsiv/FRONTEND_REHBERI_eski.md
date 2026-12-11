# Frontend İnceleme Rehberi

Web arayüzü (Vue) **sahte verilerle** tamamen çalışır durumda. Bu rehber kodu parça parça,
bir öncekinin üstüne kurarak okuman için yazıldı. Her adımda önce dosyayı oku, sonra
"Dene" kısmındakini tarayıcıda yap.

Çalıştırma:

```bash
cd ~/Desktop/Working/Calender/web
npm run dev        # http://localhost:5173
```

---

## Büyük resim

```
App.vue ─────────── kabuk: başlık + görünüm + pencereler
 ├─ AppHeader.vue    başlık, ‹ ›, Gün/Hafta/Ay, katman düğmeleri
 ├─ DayView.vue      "şu an / sıradaki" şeridi + TimeGrid (1 gün)
 ├─ WeekView.vue     TimeGrid (7 gün)
 ├─ MonthView.vue    6×7 ızgara + seçili günün listesi
 └─ BaseModal.vue    açılır pencere kabuğu
     ├─ TaskDetail.vue   göreve tıklayınca: tamamla / düzenle / sil
     └─ TaskForm.vue     yeni / düzenle / sadece bu gün

composables/useCalendar.ts   tüm ekranların PAYLAŞTIĞI durum (seçili gün, görünüm, görevler…)
services/taskService.ts      veriye giden TEK kapı (backend gelince sadece bu değişir)
mock/mockServer.ts           sahte backend — Dart'a taşıyacağın mantığın çalışan hâli
utils/                       saf hesaplar: tarih, yerleşim, tekrar metni
```

Veri akışı tek yönlüdür:

```
mockServer  →  taskService  →  useCalendar (durum)  →  ekranlar çizer
                                      ▲
ekranlar olay yollar (tıklandı, kaydedildi) ── App.vue karar verir ──┘
```

---

## Okuma sırası

### 1. Veri şekilleri — `src/types.ts`
Uygulamadaki her şeyin şekli. `Task` (veritabanındaki kayıt) ile `Occurrence` (takvimde çizilen
tek gün) arasındaki farkı anla: tekrarlayan görev **1 Task**, ama **çok Occurrence**.

### 2. Saf yardımcılar — `src/utils/`
- `date.ts` — gün/hafta/ay hesapları, Türkçe biçimlendirme. Hiç Vue yok.
- `layout.ts` — saatten piksele çeviri ve çakışan görevleri sütunlara dizme algoritması.
- `recurrenceText.ts` — tekrar kuralını "Her hafta Pzt, Çar" cümlesine çevirir.

**Dene:** Günlük görünümde 14:00–15:00 arasında iki görev yan yana duruyor. `layout.ts`'teki
"çakışma grubu" mantığı bunu sağlıyor.

### 3. Sahte backend — `src/mock/`
- `data.ts` — başlangıç verileri (bugüne göre üretilir).
- `mockServer.ts` — ⭐ **en önemli dosya senin için.** İçinde:
  - `validateTask` → POST/PATCH doğrulaması
  - `startTimes` + `expandTask` → **tekrar motoru** (GET /occurrences'ın kalbi)
  - `insertTask`, `patchTask`, `removeTask`, `upsertException`, `removeException` → CRUD

Veriler tarayıcının `localStorage`'ında saklanır; sayfa yenilenince kaybolmaz.
Sıfırlamak için sayfanın altındaki **"Örnek verileri sıfırla"**.

### 4. Servis katmanı — `src/services/`
- `taskService.ts` — her fonksiyonun üstünde gerçek endpoint ve backend gelince yazılacak
  tek satır (`GERÇEK:`) var. Dosyanın başındaki `request()` fonksiyonu yorumda bekliyor.
- `apiErrors.ts` — 400 ve 404 yanıtlarının karşılığı olan hata sınıfları.

### 5. Ortak durum — `src/composables/useCalendar.ts`
Neden gerekli olduğu dosyanın başında anlatılıyor. Burada öğrenilecek Vue kavramları:
`ref`, `computed`, `watch`. Ayrıca `refresh()` içinde "eski cevabı yok sayma" tekniği var.

> Not: Bileşenlerde `const cal = useCalendar()` yazıp template'te `cal.view.value` kullanıyoruz.
> Template'te `.value` sadece **en üst seviyedeki** ref'lerde otomatik açılır; `cal` bir nesne
> olduğu için içindeki ref'lerde `.value` yazmak gerekiyor.

### 6. Ekranlar — `src/components/` ve `src/views/`
Önerilen sıra:
1. `BaseModal.vue` — en basit bileşen; `slot` ve `emit` burada.
2. `AppHeader.vue` — `v-for`, `:class`, `:style`, `@click`.
3. `TimeGrid.vue` — `props`, olayları yukarı yollamak, `@click.stop`.
4. `DayView.vue`, `WeekView.vue` — aynı TimeGrid'i farklı gün sayısıyla kullanmak.
5. `MonthView.vue` — ızgara hesabı.
6. `TaskDetail.vue` — "sadece bu gün / tüm seri" kararı.
7. `TaskForm.vue` — en uzunu: `reactive`, `v-model`, üç mod, doğrulama hatalarını gösterme.
8. `App.vue` — hepsini birleştiren kabuk; hangi pencerenin açık olduğunu tek değişken söylüyor.

---

## Tarayıcıda denenecekler (kontrol listesi)

- [ ] Boş bir saate tıkla → form o saatte açılır. Şablon seç → alanlar dolar. Kaydet.
- [ ] Başlığı boş bırakıp kaydet → "Başlık boş olamaz".
- [ ] Bitişi başlangıçtan küçük yap (22:00–06:00) → "(ertesi gün)" yazısı; kaydedince iki güne bölünür.
- [ ] "Her hafta" seç, tüm günleri kaldır, kaydet → "en az bir gün seçilmeli".
- [ ] Tekrarlayan bir derse tıkla → ✓ Tamamlandı → sadece bugün işaretlenir, gelecek hafta işaretsiz.
- [ ] Tekrarlayan derste Sil → "Sadece bu gün" → o gün kaybolur, seri devam eder.
- [ ] Düzenle → "Tüm seri" → saati değiştir → bütün haftalarda değişir.
- [ ] Düzenle → "Sadece bu gün" → başlığı değiştir → sadece o gün değişir.
- [ ] Katman düğmesine bas (Ders) → dersler gizlenir.
- [ ] Hafta görünümünde gün başlığına tıkla → o gün açılır.
- [ ] Ay görünümünde bir güne tıkla → liste alta gelir; "Günü aç →".
- [ ] Sayfayı yenile → eklediğin görevler duruyor.
- [ ] Bilgisayarda bir görevin üzerine gel → açıklama, hoca ve hatırlatma bilgisi çıkar.

---

## Backend'e geçiş

1. Dart sunucusunu `docs/API.md`'ye göre yaz. `mockServer.ts`'i yan yana açıp fonksiyon fonksiyon taşı.
2. `taskService.ts`'te `request()`'i yorumdan çıkar, her fonksiyonda `mock.xxx` satırını `GERÇEK:` satırıyla değiştir.
3. `mock/` klasörünü ve App.vue'daki "Örnek verileri sıfırla" satırını sil.

Ekranların hiçbirine dokunman gerekmez.

## Bilinen sınırlar (bilerek ertelendi)

- Bildirim gönderilmiyor: hatırlatıcı sadece kaydediliyor ve gösteriliyor. Gerçek bildirim Flutter tarafında.
- Sahte modda tekrarlar tarayıcının saat diliminde hesaplanıyor; gerçek backend görevin `timezone`'unu kullanmalı.
- Katman ve şablonları kullanıcı ekleyemiyor (sabit liste).
- Giriş sistemi yok.
