# Takvim ve Görev Yönetimi

Takvim, tamamen yerel çalışan, sunucu veya veritabanı gerektirmeyen bir Flutter takvim ve görev yönetimi uygulamasıdır.
Tüm veriler cihazdaki yerel `takvim.json` dosyasında saklanır; planını JSON olarak dışa aktarıp başka bir cihaza veya yedeğe kolayca taşıyabilirsin.

## İndir (Android APK)

- **Güncel Android APK (çoğu telefon, ARM64):** [takvim-arm64.apk](https://github.com/berkay-aydnn/takvim/releases/latest/download/takvim-arm64.apk)
- **Eski telefonlar (ARMv7):** [takvim-eski-telefon-armv7.apk](https://github.com/berkay-aydnn/takvim/releases/latest/download/takvim-eski-telefon-armv7.apk)
- **Tüm sürümler ve değişiklik notları:** [GitHub Releases](https://github.com/berkay-aydnn/takvim/releases/latest)

> Test APK'ları debug anahtarıyla imzalanmıştır. İlk kurulumda Android'de "Bilinmeyen kaynaklardan yükleme" izni istenebilir.

## Özellikler

- **Tam takvim yakınlaştırma (Zoom / Ters Zoom):** İki parmakla kıstırarak (veya araç çubuğundaki `-` / `+` düğmeleriyle) saat yüksekliğiyle birlikte görünen gün sayısını `1 gün`den tam haftaya (`7 gün` / `14 gün`) ve en son **Ay görünümüne** kadar daraltıp genişletebilirsin.
- **Şablonlar ve alt şablonlar:** Takvim kategorisine uygun `Yer`, `Hoca` ve `Açıklama` alanlarıyla şablonlar ve alt şablonlar oluştur, düzenle, kopyala ve tek dokunuşla takvime damgala.
- **Plandan şablon kaydetme & kopyalama:** Yeni görev oluştururken tek işaretle planı şablon/alt şablon olarak kaydet; mevcut görevleri ve şablonları tek tıkla kopyala.
- **Tekrarlayan görevler & çetele görünümü:** Günlük/haftalık/aylık tekrar kuralları, tekil gün istisnaları ve haftalık çetele takibi.
- **Android ana ekran widget'ı:** Telefonun **Araçlar / Widget'lar** menüsünden **Takvim — Yaklaşanlar** widget'ını ana ekrana ekleyerek bugünkü ve yaklaşan planlarını anında gör.
- **Tamamen yerel & yedeklenebilir:** **Veri → Dışa aktar / İçe aktar** ile tüm planını JSON dosyası olarak yedekle veya geri yükle.

## Klasörler

| Klasör | İçerik |
|---|---|
| `core/` | Yerel JSON dosya deposu, tekrar motoru ve doğrulama |
| `app/` | Flutter uygulaması (Android, Linux masaüstü, iOS), bildirimler ve Android ana ekran widget'ı |
| `docs/` | Proje dokümantasyonu ve yol haritası |

## Gereken araçlar

- Flutter SDK (Dart dahil)
- Android derlemesi için Android SDK (iOS için macOS + Xcode)
- Linux masaüstü derlemesi için: `clang cmake ninja-build gtk3-devel`

## Geliştirme ve Çalıştırma

```bash
cd app
flutter pub get
flutter run -d linux   # veya Android cihaz/emülatör için: flutter run
```

### Android APK derleme

```bash
cd app
flutter build apk --release --split-per-abi
```

### Testler

```bash
cd core && dart analyze && dart test
cd ../app && flutter analyze && flutter test
```

## Veri Konumu ve Yedekleme

- **Android / iOS:** Uygulamanın özel veri dizininde `takvim.json`.
- **Linux:** `~/.local/share/com.berkay.takvim_app/takvim.json` (`XDG_DATA_HOME` ayarlıysa o dizin).
- **Veri → Dışa aktar** ile planın tamamını `takvim-YYYY-MM-DD.json` olarak kaydedebilir, **Veri → İçe aktar** ile geri yükleyebilirsin.
