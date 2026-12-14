# Risale-i Nur Radyo — iOS

Risale-i Nur Radyo'nun iPhone ve iPad uygulaması. Swift ve SwiftUI ile yazılmıştır; web sitesi
(`rrnur`) ve Android uygulaması (`rrnurmobil`) ile aynı sunucuyu (`rrnurb`, `api.nurradyo.com`),
aynı tasarımı ve aynı davranışı kullanır.

- **En düşük sürüm:** iOS 16 · iPhone ve iPad · dikey ve yatay
- **Dış bağımlılık yok:** yalnızca Apple'ın kendi kitaplıkları (AVFoundation, SwiftUI, Network…)
- **Paket kimliği:** `com.nurradyo.radyo` · ana ekrandaki ad: *Nur Radyo*

## Özellikler

- Canlı yayın (`/stream`); açılışta besmele ile birlikte her zaman güncel yayına bağlanır
- Arka planda çalma; kilit ekranı, Denetim Merkezi, kulaklık / Bluetooth / araç kumandaları
- Bağlantı koptuğunda kendiliğinden yeniden bağlanma (arka planda ve tünel çıkışında da)
- Arama, Siri, bildirim sesi gibi kesintilerden sonra devam; uzun kesintiden sonra güncel yayına
  geçiş ve sesin yumuşak açılması
- Kulaklık çıkınca / araç bağlantısı kopunca durma
- Yayın çalarken hareket eden dalga grafiği (besmelede gerçek ses seviyesi)
- Okuyan, eser adı, kalan süre, dinleyici sayısı; Socket.IO ile anlık güncelleme
- Uyku zamanlayıcısı (15 dk · 30 dk · 2 saat · özel süre, +15 dk, ses kısılarak kapanma)
- Resim modu (slaytlar), okuyanlar, hakkında, "Bize Ulaşın" formu, kayan duyurular
- İçerik önbelleği: menü içerikleri internet yokken de açılışta hazır
- VoiceOver etiketleri, "Hareketi Azalt" desteği

## Klasörler

```
NurRadyo/
  App/        Uygulama girişi, bağımlılıkların kurulumu, metinler
  Core/       Ağ modelleri, REST istemcisi, Socket.IO çözümleyici, hesaplar (Linux'ta da derlenir)
  Data/       Yayın durumu deposu, soket bağlantısı, önbellek, ağ izleyici, resim yükleyici
  Playback/   Oynatıcı (AVPlayer), uyku zamanlayıcısı
  UI/         SwiftUI ekranları ve bileşenleri
  Resources/  İkon, renkler, besmele sesi, Info.plist, gizlilik bildirimi
NurRadyoTests/     Birim testleri + gerçek sunucuya karşı uçtan uca testler
NurRadyoUITests/   Arayüz testleri ve App Store ekran görüntüleri
fastlane/          Mağaza metinleri ve App Store Connect işlemleri
docs/APP_STORE.md  App Store'a gönderim kılavuzu
```

## Derleme ve test

Mac gerekmez; her şey GitHub Actions'ta çalışır.

| İş akışı | Ne yapar | Nasıl başlar |
| --- | --- | --- |
| **CI** (`ci.yml`) | Derler; birim testlerini ve arayüz testlerini iPhone simülatöründe çalıştırır | Kod değişince kendiliğinden |
| CI — tam | Ek olarak iPad, iOS 18 ve yayın (Release) derlemesi; mağaza ekran görüntüleri | Commit iletisinde `[ci full]` ya da *Run workflow* |
| **App Store'a gönder** (`release.yml`) | İmzalar ve App Store Connect'e yükler | Elle — bkz. [docs/APP_STORE.md](docs/APP_STORE.md) |

> Depo özel (private) olduğu sürece macOS dakikaları GitHub kotasından **10 kat** düşer.
> Bu yüzden CI yalnızca uygulama kodu değişince çalışır; belge değişiklikleri tetiklemez.

Çekirdek mantık (modeller, soket protokolü, hesaplar) Linux'ta da sınanabilir:

```bash
swift test
```

Mac'iniz varsa `NurRadyo.xcodeproj` dosyasını Xcode 26 ile açıp çalıştırabilirsiniz. Proje dosyası
`project.yml`'den üretilir; dosya ekleyip çıkardıktan sonra:

```bash
xcodegen generate
```

## Arayüz testleri için başlatma seçenekleri (yalnızca Debug)

| Seçenek | Etki |
| --- | --- |
| `-uiFixtures` | Ağa çıkmaz; sabit içerik ve sahte oynatıcı kullanır |
| `-uiScenario live\|offline\|contact-error` | Sabit içeriğin türü |

## Android / web sürümünden bilinçli farklar

- Play Store, Android ve APK bağlantıları ile "iPhone Ekran Kısa Yol" bağlantısı gösterilmez
  (App Store kuralı 2.3.10; `LinkRules.isHiddenOnIOS`).
- Hakkında sayfasında gizlilik politikası bağlantısı ve sürüm numarası vardır.
- Radyo açıkken bağlantı bekleniyorsa oynat düğmesinin çevresinde dönen bir halka görünür.
- Dalga grafiği canlı yayında sesin gerçek seviyesini ölçmez. iOS'un oynatıcısı (AVPlayer) canlı
  akışın ses örneklerine erişim vermiyor (iOS 18 ve 26'da sınandı). Yayının kesintisiz çalması
  öncelikli olduğu için AVPlayer korunmuş, grafik konuşma ritmine benzeyen bir eğriyle
  çizilmiştir (`ListenerMath.speechLikeLevel`). Gerçek seviye için akışı uygulamanın kendisinin
  çözmesi (AVAudioEngine) gerekir; bu, gerçek cihazda uzun süre sınanmadan yapılmamalıdır.
- Menü ya da resim modu açıkken arkadaki kayan yazılar ve dalga grafiği durur (pil tasarrufu).
