# Takvim ve Görev Yönetimi

İki parçalı takvim uygulaması: ortak bir Dart + PostgreSQL backend'i ve tek kodla hem masaüstünde (Linux) hem telefonda (Android/iOS) çalışan Flutter uygulaması.
Masaüstü ve telefon aynı REST API ile konuşur, bu yüzden ikisi de aynı takvimi gösterir.

## Klasörler

| Klasör | İçerik |
|---|---|
| `server/` | Dart + shelf REST API, PostgreSQL. Tekrar motoru ve doğrulama burada. |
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
- PostgreSQL 15+ (veya podman/docker ile konteyner)

## Çalıştırma

### 1. Veritabanı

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

### 2. Backend

```bash
cd server
dart pub get
dart run bin/seed.dart          # isteğe bağlı: örnek görevler ekler (--reset ile önce hepsini siler)
dart run bin/server.dart        # http://localhost:8080
dart test                       # birim + API testleri (veritabanı gerektirmez)
```

| Ortam değişkeni | Varsayılan |
|---|---|
| `DATABASE_URL` | `postgresql://takvim:takvim@localhost:5432/calendar?sslmode=disable` |
| `PORT` | `8080` |

### 3. Uygulama (masaüstü + mobil)

```bash
cd app
flutter pub get
flutter test
flutter run -d linux                                           # masaüstü, sunucu: http://localhost:8080
flutter run --dart-define=API_URL=http://10.0.2.2:8080        # Android emülatörü
flutter run --dart-define=API_URL=http://192.168.1.20:8080    # gerçek telefon: bilgisayarın yerel IP'si
```

`API_URL` verilmezse masaüstü `localhost:8080`'e, Android `10.0.2.2:8080`'e bağlanır.
Emülatör için `10.0.2.2` bilgisayarın `localhost`'udur. Gerçek telefonda bilgisayarın ağdaki IP'sini kullan;
sunucu `0.0.0.0` üzerinde dinlediği için aynı Wi-Fi'daki telefon erişebilir.
Android'de derlemek için Android Studio / Android SDK kurulu olmalı (`flutter doctor`).


Linux masaüstünde hatırlatmalar uygulama açıkken gelir (Linux bildirim sistemi zamanlanmış bildirim desteklemiyor, bu yüzden uygulama içi zamanlayıcı kullanılıyor).
