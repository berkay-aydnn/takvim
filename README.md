# Takvim ve Görev Yönetimi

Takvim, Linux masaüstünde ve Android/iOS telefonlarda sunucusuz çalışan bir Flutter uygulamasıdır.
Her cihaz planını kendi veri dosyasında saklar. Planı JSON olarak dışa aktarıp diğer cihazda içe aktarabilirsin.

## İndir (Android APK)

- **Güncel Android APK (çoğu telefon, ARM64):** [takvim-arm64.apk](https://github.com/berkay-aydnn/takvim/releases/latest/download/takvim-arm64.apk)
- **Eski telefonlar (ARMv7):** [takvim-eski-telefon-armv7.apk](https://github.com/berkay-aydnn/takvim/releases/latest/download/takvim-eski-telefon-armv7.apk)
- **Tüm sürümler ve değişiklik notları:** [GitHub Releases](https://github.com/berkay-aydnn/takvim/releases/latest)

> Test APK'ları debug anahtarıyla imzalanmıştır. İlk kurulumda Android'de "Bilinmeyen kaynaklardan yükleme" izni istenebilir.

## Klasörler

| Klasör | İçerik |
|---|---|
| `core/` | Yerel dosya deposu, tekrar motoru ve doğrulama |
| `server/` | İsteğe bağlı Dart + shelf REST API ve PostgreSQL aktarım aracı |
| `app/` | Flutter uygulaması: masaüstü (Linux) + mobil (Android/iOS), bildirimler |
| `docs/` | API sözleşmesi, görev haritası, yol haritası |

## Belgeler

- [docs/GOREV_HARITASI.md](docs/GOREV_HARITASI.md): kodu hangi sırayla inceleyeceğin, her dosyada neye bakacağın, rapor şablonu.
- [docs/API.md](docs/API.md): backend ile istemciler arasındaki sözleşme. **Önce burası değişir, sonra kod.**
- [docs/takvim_gorev_yol_haritasi_v2.docx](docs/takvim_gorev_yol_haritasi_v2.docx): yol haritası (v2).
- `docs/v1_PROJE_SISTEM_VE_GUNLUK_PLAN.txt`: ilk plan (IndexedDB'li, artık geçerli değil).
- `docs/arsiv/`: artık geçerli olmayan eski rehberler.

## Gereken araçlar

- Flutter SDK (Dart dahil): `~/development/flutter/bin` PATH'te olmalı
- Linux masaüstü derlemesi için: `clang cmake ninja-build gtk3-devel` (Fedora paket adları)
- Android derlemesi için Android SDK, iOS derlemesi için macOS ve Xcode

## Çalıştırma

### Uygulama (masaüstü + mobil)

Sunucu veya PostgreSQL başlatmadan uygulamayı çalıştırabilirsin.

```bash
cd app
flutter pub get
flutter run -d linux
```

Android veya iOS için `flutter devices` ile cihaz kimliğini bul ve `flutter run -d <cihaz-kimliği>` ile çalıştır.

Linux'ta plan varsayılan olarak `~/.local/share/com.berkay.takvim_app/takvim.json` dosyasına yazılır. `XDG_DATA_HOME` ayarlıysa uygulama o dizini kullanır. Android ve iOS'ta dosya uygulamanın özel veri dizininde tutulur.

- **Veri → Dışa aktar** ile planın tamamını `takvim-YYYY-MM-DD.json` olarak kaydet.
- **Veri → İçe aktar** ile JSON dosyasını seç. Onayladığında cihazdaki planın tamamı seçtiğin dosyayla değiştirilir. İstersen önce mevcut planını dışa aktarabilirsin.

Linux masaüstünde hatırlatmalar uygulama açıkken gelir (Linux bildirim sistemi zamanlanmış bildirim desteklemiyor, bu yüzden uygulama içi zamanlayıcı kullanılıyor).

### Eski PostgreSQL planını taşıma

Mevcut veritabanı çalışırken aşağıdaki komutu çalıştır. Bağlantı ayarların tablodaki varsayılandan farklıysa önce `DATABASE_URL` değişkenini ayarla.

```bash
cd server
dart pub get
dart run bin/export_snapshot.dart takvim-eski.json
```

Çıktı yolu vermezsen JSON standart çıktıya yazılır. Uygulamada **Veri → İçe aktar** ile `takvim-eski.json` dosyasını seç.

### İsteğe bağlı sunucu

REST API ileride senkronizasyon desteği için repoda duruyor. Yalnızca API'yi ayrıca çalıştırmak istersen PostgreSQL 15+ kur.

Konteynerle (sudo gerekmez):

```bash
podman run -d --name takvim-db -e POSTGRES_USER=takvim -e POSTGRES_PASSWORD=takvim \
  -e POSTGRES_DB=calendar -p 5432:5432 docker.io/library/postgres:17
```

Sonraki açılışlarda: `podman start takvim-db`.

Ya da sisteme kurarak (Fedora):

```bash
sudo dnf install postgresql-server
sudo postgresql-setup --initdb && sudo systemctl enable --now postgresql
sudo -u postgres psql -c "CREATE USER takvim WITH PASSWORD 'takvim';" -c "CREATE DATABASE calendar OWNER takvim;"
```

Tablolar sunucu her açıldığında kendiliğinden oluşturulur (`CREATE TABLE IF NOT EXISTS`).

```bash
cd server
dart pub get
dart run bin/seed.dart          # isteğe bağlı: örnek görevler ekler (--reset ile önce hepsini siler)
dart run bin/server.dart        # http://localhost:8080
dart test                       # birim + API testleri (veritabanı gerektirmez)
```

| Ortam değişkeni | Varsayılan | Açıklama |
|---|---|---|
| `DATABASE_URL` | `postgresql://takvim:takvim@localhost:5432/calendar?sslmode=disable` | |
| `PORT` | `8080` | |
| `HOST` | `127.0.0.1` | 0.0.0.0 verilirse ağdaki herkes erişebilir; kimlik doğrulama yok. |
