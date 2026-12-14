# App Store'a gönderim kılavuzu

Bu belge, uygulamayı **Mac ya da Xcode olmadan** App Store'a göndermek için gerekenleri anlatır.
Derleme, imzalama ve yükleme GitHub Actions üzerinde yapılır; sizin yapmanız gerekenler Apple
hesabı tarafındaki birkaç adım ve GitHub'a dört sır (secret) eklemektir.

> **Durum:** Yayın iş akışı (`.github/workflows/release.yml`) Apple hesabıyla çalıştırıldı;
> 1.0.0 (101) derlemesi imzalanıp App Store Connect'e yüklendi. Mağaza metinlerini yükleme ve
> incelemeye gönderme adımları henüz denenmedi.

## 1. Apple tarafında yapılacaklar (bir kez)

1. **Apple Developer Program üyeliği** — <https://developer.apple.com/programs/> (yıllık 99 USD).
   Bireysel hesapta mağazada adınız, kurumsal hesapta kurum adı görünür (kurumsal için D-U-N-S numarası gerekir).
2. **Paket kimliğini kaydedin** — <https://developer.apple.com/account/resources/identifiers/list>
   → **+** → *App IDs* → *App* → Bundle ID: **Explicit** → `com.nurradyo.radyo`.
   Ek yetenek (capability) seçmeniz gerekmez.
3. **Uygulama kaydını oluşturun** — <https://appstoreconnect.apple.com/apps> → **+** → *New App*
   - Platform: iOS
   - Name: `Risale-i Nur Radyo` (mağazada benzersiz olmalı; alınmışsa ör. `Nur Radyo – Risale-i Nur`)
   - Primary language: Turkish
   - Bundle ID: `com.nurradyo.radyo`
   - SKU: `nurradyo-ios` (serbest bir kod)
4. **API anahtarı oluşturun** — App Store Connect → *Users and Access* → *Integrations* →
   *App Store Connect API* → *Team Keys* → **+**
   - Access: **Admin** (bulutta yönetilen imzalama için gerekir)
   - Oluşan `.p8` dosyasını indirin (yalnızca bir kez indirilebilir).
   - Sayfadaki **Key ID** ve **Issuer ID** değerlerini not alın.
5. **Team ID** — <https://developer.apple.com/account> → *Membership details* → *Team ID* (10 karakter).

## 2. GitHub'a sırları ekleyin

Depo → *Settings* → *Secrets and variables* → *Actions* → *New repository secret*:

| Ad | Değer |
| --- | --- |
| `APPLE_TEAM_ID` | Team ID (ör. `AB12CD34EF`) |
| `ASC_KEY_ID` | API anahtarının Key ID'si |
| `ASC_ISSUER_ID` | Issuer ID |
| `ASC_KEY_P8` | `.p8` dosyasının **tüm içeriği** (`-----BEGIN PRIVATE KEY-----` satırı dahil) |

Bu değerleri sohbet ya da e-posta ile paylaşmayın; yalnızca GitHub'ın sır alanına yapıştırın.
Sırlar kaydedildikten sonra kimse (GitHub dahil) içeriğini göremez, yalnızca iş akışı kullanabilir.

### Bağlantıyı denetleyin

GitHub → *Actions* → **Apple hesabını denetle** → *Run workflow*

Birkaç saniyede biter ve dört sırrın doğru girildiğini, anahtarın geçerli olduğunu, uygulama
kaydının ve paket kimliğinin bulunduğunu satır satır yazar. Bir şey eksikse ne yapılacağını söyler.
Aynı denetim yükleme iş akışının ilk adımıdır; eksik varsa derleme başlamadan durur.

## 3. Yükleme

GitHub → *Actions* → **App Store'a gönder** → *Run workflow*

- İlk çalıştırmada iki kutuyu da boş bırakın: uygulama derlenir, imzalanır ve TestFlight'a yüklenir.
- Derleme 10–30 dakika içinde App Store Connect → *TestFlight* sekmesinde görünür.
  Kendi iPhone'unuza **TestFlight** uygulamasıyla kurup deneyebilirsiniz (önerilir).
- *Mağaza metinlerini de yükle* kutusu `fastlane/metadata/tr/` içindeki ad, açıklama, anahtar
  sözcükler vb. metinleri App Store Connect'e yazar.
- *İncelemeye gönder* kutusu, aşağıdaki bilgiler tamamlandıktan sonra kullanılmalıdır.

Sürüm numarası `project.yml` → `MARKETING_VERSION` (şu an `1.0.0`); derleme numarası her
çalıştırmada kendiliğinden artar.

## 4. App Store Connect'te doldurulacak bilgiler

### Ekran görüntüleri

CI, `[ci full]` içeren commit'lerde (ya da *Actions → CI → Run workflow* ile) gerçek yayından
ekran görüntüleri üretir ve `ci-output` yapıtına koyar:

- `iphone/store-*.png` — 6,9" iPhone (zorunlu boyut)
- `ipad/store-*.png` — 13" iPad (uygulama iPad'i desteklediği için zorunlu)

Bunları App Store Connect'te sürüm sayfasına sürükleyin ya da `fastlane/screenshots/tr/` klasörüne
koyup *Mağaza metinlerini de yükle* seçeneğiyle gönderin.

### Uygulama Gizliliği (App Privacy)

Uygulamada izleme, reklam ve analiz yoktur. Tek veri girişi isteğe bağlı "Bize Ulaşın" formudur.
Önerilen yanıt: **"Yes, we collect data"** ve yalnızca şunlar:

| Veri türü | Amaç | Kullanıcıya bağlı mı | İzleme |
| --- | --- | --- | --- |
| Name | App Functionality | Evet | Hayır |
| Email Address | App Functionality | Evet | Hayır |
| Phone Number | App Functionality | Evet | Hayır |
| Customer Support (mesaj metni) | App Functionality | Evet | Hayır |

(Uygulamadaki `PrivacyInfo.xcprivacy` dosyası da bu şekilde doldurulmuştur.)

> **Gizlilik politikası güncellenmeli.** <https://nurradyo.com/privacy-policy> sayfasında
> "hiçbir kişisel veri toplanmaz, e-posta istenmez" yazıyor; oysa sitede ve uygulamada iletişim
> formu var. Apple inceleme sırasında politika ile uygulamayı karşılaştırır. "Toplanan Veriler"
> bölümüne şuna benzer bir paragraf eklenmesi yeterlidir:
>
> *"Bize Ulaşın formunu kullanırsanız yazdığınız mesaj ile isteğe bağlı olarak verdiğiniz ad,
> e-posta ve telefon bilgisi sunucumuzda saklanır ve yalnızca mesajınızı değerlendirmek ve size
> dönüş yapmak için kullanılır; üçüncü taraflarla paylaşılmaz. Silinmesini istediğinizde aynı
> form üzerinden bize bildirebilirsiniz."*

### Diğer alanlar

| Alan | Öneri |
| --- | --- |
| Category | Primary: **Music**, Secondary: **Education** |
| Age Rating | Tüm sorulara "None/No" → 4+ |
| Content Rights | Yayınlanan okumaların yayın hakkı sizde olmalı; "contains third-party content" sorusunu buna göre yanıtlayın |
| Price | Free |
| Encryption | Uygulama yalnızca standart HTTPS kullanır; `ITSAppUsesNonExemptEncryption = NO` olarak işaretlidir, ek belge gerekmez |
| Support URL | <https://nurradyo.com> |
| Privacy Policy URL | <https://nurradyo.com/privacy-policy> |
| App Review → Sign-in required | Hayır |
| App Review → Notes | `fastlane/metadata/review_information/notes.txt` içindeki metin |
| App Review → Contact | Adınız, telefonunuz, e-postanız (Apple yalnızca inceleme sırasında kullanır) |

## 5. İncelemede dikkat edilenler

- **Başka platformların bağlantıları** (kural 2.3.10): Yönetim panelinden eklenen Play Store /
  Android / APK bağlantıları iOS uygulamasında kendiliğinden gizlenir (`LinkRules.isHiddenOnIOS`).
  "iPhone Ekran Kısa Yol" bağlantısı da gizlenir (uygulama zaten kurulu).
- **Arka planda ses**: Uygulama `audio` arka plan kipini yalnızca radyo çalarken kullanır.
- **Yayın açık olmalı**: İnceleme sırasında yayın kapalıysa uygulama "çalışmıyor" sayılabilir.
- **İçerik hakları** (kural 5.2): Apple yayın hakkını sorabilir; yanıt olarak yayının kendi
  radyonuza ait olduğunu belirtmeniz yeterlidir.

## 6. Sonraya bırakılanlar

- **CarPlay**: Apple'dan ayrıca "CarPlay Audio" yetkisi istenmesi gerekir
  (<https://developer.apple.com/contact/carplay/>). Yetki gelince eklenebilir. Bluetooth ve araç
  kumandaları (oynat / duraklat, parça bilgisi) şimdiden çalışır.
- **Uygulama ikonu**: Elimizdeki en büyük ikon 512×512 olduğundan 1024×1024'e büyütülerek
  kullanıldı. Özgün tasarımın 1024×1024 (ya da vektör) hali varsa
  `NurRadyo/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png` dosyasıyla değiştirin
  (saydamlık içermemeli).
