<p align="center">
  <img src="assets/banner.svg" alt="EMYDPI · Discord, Roblox, Wattpad, Steam ve Epic Games için yerel bağlantı aracı" width="100%">
</p>

<p align="center">
  <a href="https://github.com/yigitislamoglu/EMYDPI/releases/latest"><img src="https://img.shields.io/github/v/release/yigitislamoglu/EMYDPI?style=for-the-badge&color=5865F2&label=S%C3%BCr%C3%BCm" alt="Son sürüm"></a>
  <a href="https://github.com/yigitislamoglu/EMYDPI/releases"><img src="https://img.shields.io/github/downloads/yigitislamoglu/EMYDPI/total?style=for-the-badge&color=14161F&label=%C4%B0ndirme" alt="Toplam indirme"></a>
  <a href="https://github.com/yigitislamoglu/EMYDPI"><img src="https://img.shields.io/github/stars/yigitislamoglu/EMYDPI?style=for-the-badge&color=14161F&label=Y%C4%B1ld%C4%B1z" alt="Yıldız"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/Lisans-MIT-14161F?style=for-the-badge" alt="MIT lisansı"></a>
</p>

EMYDPI, Türkiye'de Discord, Roblox ve Wattpad'e bağlanmanı kolaylaştıran ücretsiz ve açık kaynaklı bir araçtır. Uzak bir VPN sunucusu kullanmaz. Bağlantıyı kendi cihazında hazırlar ve doğrudan servise gönderir.

Windows sürümünde Steam ve Epic Games profillerini de seçebilir, kendi sitelerini ekleyebilir ve bu sitelerin kullandığı kaynak adreslerini topluca bulabilirsin.

## İndir

| Cihazın | İndir | Nasıl kurulur? |
| --- | --- | --- |
| **Windows 10 / 11** | **[EMYDPI.zip](https://github.com/yigitislamoglu/EMYDPI/releases/latest/download/EMYDPI.zip)** | İndir, klasöre çıkar, **EMYDPI.bat**'ı aç, **Kur**'a bas |
| **Android 10+** | **[EMYDPI-Android.apk](https://github.com/yigitislamoglu/EMYDPI/releases/download/android-3.0.0/EMYDPI-Android.apk)** | İndir, yükle, **Başlat**'a dokun |
| **Linux** | [EMYDPI-Linux.tar.gz](https://github.com/yigitislamoglu/EMYDPI/releases/latest/download/EMYDPI-Linux.tar.gz) | [Üç satır komut](docs/KURULUM.md#linux) |
| **macOS 13+** (beta) | [Apple Silicon](https://github.com/yigitislamoglu/EMYDPI/releases/download/macos-2.4.0-beta.1/EMYDPI-macOS-arm64.dmg) · [Intel](https://github.com/yigitislamoglu/EMYDPI/releases/download/macos-2.4.0-beta.1/EMYDPI-macOS-x86_64.dmg) | [macOS sayfası](macos/README.md) |

Adım adım anlatım: **[Kurulum rehberi](docs/KURULUM.md)** · Takıldıysan: **[Sorun çözme](docs/SORUN-COZME.md)**

> [!WARNING]
> EMYDPI'yi yalnızca bu sayfadan indir. Yorumlarda, videolarda veya özel mesajlarda gönderilen dosyaları ve komutları çalıştırma.

## Kurulum

### Windows 10 / 11

1. **[EMYDPI.zip](https://github.com/yigitislamoglu/EMYDPI/releases/latest/download/EMYDPI.zip)** dosyasını indir ve masaüstü gibi bir yere klasör olarak çıkar.
2. Klasördeki **EMYDPI.bat** dosyasını aç, izin isterse **Evet** de.
3. **Kur**'a bas ve bitmesini bekle.
4. Discord, Roblox, Wattpad, Steam veya Epic Games açıksa kapatıp yeniden aç.

EMYDPI arka planda çalışır ve bilgisayar açılınca kendiliğinden başlar. Paneli açmak için yine **EMYDPI.bat**'ı kullan.

**Pakette `.exe` yok.** İndirdiğin her şey açıp okuyabileceğin metin dosyalarıdır. Arka plan hizmeti, kurulum sırasında bu dosyalardan senin bilgisayarında oluşturulur.

<p align="center"><img src="assets/gui.png" alt="EMYDPI panelinin Durum sayfası, servislere giden bağlantı haritası" width="720"></p>

### Android 10 ve üzeri

1. **[EMYDPI-Android.apk](https://github.com/yigitislamoglu/EMYDPI/releases/download/android-3.0.0/EMYDPI-Android.apk)** dosyasını telefonuna indir, aç ve **Yükle**'ye dokun.
2. EMYDPI'yi aç, uygulamalarını seç, **Başlat**'a dokun ve VPN iznini onayla.
3. Discord'u veya Roblox'u tamamen kapatıp yeniden aç.

### Linux

systemd ve Python 3 gerekir. Terminale yapıştır:

```bash
curl -fLO https://github.com/yigitislamoglu/EMYDPI/releases/latest/download/EMYDPI-Linux.tar.gz
tar xzf EMYDPI-Linux.tar.gz
cd linux
sudo ./emydpi.sh install
```

### macOS 13 ve üzeri

1. Mac'ine uygun dosyayı indir: M serisi için [Apple Silicon](https://github.com/yigitislamoglu/EMYDPI/releases/download/macos-2.4.0-beta.1/EMYDPI-macOS-arm64.dmg), Intel için [Intel](https://github.com/yigitislamoglu/EMYDPI/releases/download/macos-2.4.0-beta.1/EMYDPI-macOS-x86_64.dmg).
2. DMG'yi aç, **EMYDPI**'yi **Uygulamalar** klasörüne sürükle ve oradan aç.
3. Discord veya Roblox'u seç, **Başlat**'a bas ve yönetici onayını ver.
4. **Çalışıyor** yazınca Discord'u veya Roblox'u kapatıp yeniden aç.

Güncelleme, kaldırma ve ilk açılış uyarıları: **[Kurulum rehberi](docs/KURULUM.md)**

## Antivirüs "Trojan" uyarısı verirse

EMYDPI bağlantı paketlerini böler, `hosts` dosyasını değiştirir ve bir Windows hizmeti kurar. Dijital imzası da yok. Antivirüsler bu davranışları şüpheli bulup `PDM:Trojan.Win32.Generic` gibi genel bir uyarı gösterebilir.

Uyarı yanlış da olabilir, eline sahte bir dosya geçmiş de olabilir. **Antivirüsünü kapatma**, önce uyarıdaki **Konum** satırına bak ve [dosyanın bize ait olduğunu kontrol et](docs/SORUN-COZME.md#antivirüs-uyarısı).

## Neler yapar?

- **Windows’ta servis seçimi.** Discord, Roblox, Wattpad, Steam (mağaza ve topluluk) ve Epic Games (launcher ve mağaza) arasından seçim yapabilirsin. Varsayılan olarak Discord ve Roblox seçilidir.
- **Yöntemi kendisi bulur.** 19 bağlantı yöntemini hattında dener, çalışanı kaydeder.
- **Özel alan adları.** Engelli siteleri kendi alan adı listene ekleyebilirsin; liste her zaman etkindir. Yalnızca HTTPS/443 (TCP) kapsanır; HTTP/80 ve UDP çalışmaz, alt alanlar NRPT kuralıyla çözülür (tarayıcıda Güvenli DNS/DoH kapalı olmalı).
- **Discord uygulamasının güncellemesini de taşır.** Tarayıcıda açılıp uygulamada takılan hatlar için ayrı bir güncelleme köprüsü vardır.
- **Hesabına dokunmaz.** Mesajlarını ve şifreni okuyamaz, bilgisayarına sertifika kurmaz.

## Sık karşılaşılan sorunlar

| Sorun | Kısa çözüm |
| --- | --- |
| Discord "Checking for updates" ekranında kalıyor | **Ayarlar → Bakım → Discord'u onar** · [ayrıntı](docs/SORUN-COZME.md#discord-güncellemede-kalıyor) |
| Vodafone'da bağlanmıyor | **Bağlantı testi**'ni çalıştır, sonra **Discord'u onar** · [ayrıntı](docs/SORUN-COZME.md#vodafone) |
| Tarayıcıda açılmıyor | Tarayıcının **Güvenli DNS** ayarını kapat · [ayrıntı](docs/SORUN-COZME.md#tarayıcıda-açılmıyor) |
| Antivirüs "Trojan" uyarısı verdi | Antivirüsünü kapatma, dosyayı doğrula · [adımlar](docs/SORUN-COZME.md#antivirüs-uyarısı) |
| "443 portu dolu" | Mesajda adı yazan programı kapat, **Onar**'a bas · [ayrıntı](docs/SORUN-COZME.md#443-portu-dolu) |
| GoodbyeDPI, zapret veya SplitWire yüklü | Önce onu kaldır, sonra **Onar**'a bas · [ayrıntı](docs/SORUN-COZME.md#goodbyedpi-zapret-splitwire) |

Çözülmediyse paneldeki **Sorunu bize bildir** düğmesiyle [raporunu gönder](https://github.com/yigitislamoglu/EMYDPI/issues/new/choose).

> [!NOTE]
> Vodafone Net kullanan iki kişi 2.5.0'dan sonra Discord'un açıldığını bildirdi. Yeni sürümün Vodafone sonuçlarını hâlâ topluyoruz, çalıştıysa da yazman çok işimize yarar.

## Sık sorulanlar

<details>
<summary><b>Bu bir VPN mi? Pingim artar mı?</b></summary>

Uzak bir sunucudan geçmezsin. Android'de sistemin VPN özelliği kullanılır ama yalnızca trafiği telefonun içindeki EMYDPI'ye vermek için. Windows ve Linux'ta oyunların UDP trafiği EMYDPI'den geçmez. Testteki "ms" değeri bağlantı kurma süresidir, oyun içi ping değildir.

</details>

<details>
<summary><b>Nasıl güncellerim?</b></summary>

Panel yeni sürüm çıkınca haber verir. Yeni **EMYDPI.zip** dosyasını ayrı bir klasöre çıkar, **EMYDPI.bat**'ı açıp **Onar**'a bas. Ayarların korunur.

</details>

<details>
<summary><b>Nasıl kaldırırım?</b></summary>

Panelde **Ayarlar → Bakım → EMYDPI'yi kaldır**'a bas, sonra klasörü sil. Eklediği yönlendirmeler ve Discord ayarı da geri alınır.

</details>

<details>
<summary><b>iPhone'da çalışır mı?</b></summary>

Hayır, iPhone sürümü yok.

</details>

<details>
<summary><b>Başka site veya oyun eklenebilir mi?</b></summary>

Windows’ta Discord, Roblox, Wattpad, Steam (mağaza/topluluk) ve Epic Games (launcher/mağaza) destekleniyor. Listede olmayan engelli siteler için **Ayarlar → Genel → Özel alan adları** kutusuna alan adını ekleyebilirsin (aşağıya bak). İsteğini [öneri olarak yazabilirsin](https://github.com/yigitislamoglu/EMYDPI/issues/new/choose).

</details>

<details>
<summary><b>Özel alan adı nasıl eklerim, neler kapsanır?</b></summary>

1. **Ayarlar → Genel → Özel alan adları** bölümüne siteleri topluca yapıştır. Her site ayrı bir satıra yerleşir. Tam bağlantılardan yalnızca alan adı alınır. Aynı alan adı bir kez işlenir.
2. Listeyi değiştirdikten sonra **Uygula**'ya bas. EMYDPI tüm satırları tarar ve bulduğu içerik dağıtım ağı (CDN) adreslerini otomatik kaydeder. Aynı anda en fazla dört ana sayfayı çerez ve oturum bilgisi olmadan okur. Bir site yanıt vermezse diğerleri işlenir ve o sitenin önceki kayıtları korunur.
3. **CDN listesi** tüm sitelerin kaynaklarını satır sırasına göre gruplar. Listeye dokunmadan tekrar taramak için **Tümünü yenile**'ye bas. Yalnızca bir siteyi yenilemek için imleci ilgili satıra getirip **CDN listesi** içindeki numaralı düğmeyi kullan.

- Bir siteyi listeden çıkardığında onun otomatik kayıtları kalkar. Başka bir sitenin kullandığı veya elle yazdığın adresler korunur.
- Site başına en fazla 40 kaynak adı kaydedilir. Oynatıcı ayarlarında veya sayfada görünen video ve akış bağlantıları da taranır. Medya içeriği indirilmez. Yalnızca girişten veya oynatma başladıktan sonra görünen kaynaklar eksik kalabilir.
- Ortak CDN servislerinde yalnızca bulunan sunucu adı eklenir. Bir alan adının tüm alt alanlarını da eklemek istiyorsan ana alan adını ayrı bir satıra yaz.
- Yalnızca HTTPS üzerinden 443 portu desteklenir. HTTP/80 ve UDP kapsam dışındadır.
- Windows, alan adı ve `www.` biçimi için `hosts` kayıtlarını kullanır. Alt alanlar Windows DNS kurallarıyla yönlendirilir. Tarayıcı kendi şifreli DNS sunucusunu kullanıyorsa alt alanlar için sistem DNS'ini seç veya gereken adları listeye ayrıca ekle.
- Komut satırında `-CustomDomains "example.com,site.org"` yalnız alan adı kabul eder. Parametreyi atlamak listeyi korur. Boş değer listeyi temizler. Kurulumda kayıtlı siteleri topluca yeniden taramak için `-RefreshAllCdn`, tek site için `-RefreshCdn example.com` kullan.
- Proxy trafiğin şifresini çözmez; liste yalnızca yönlendirme için kullanılır.

</details>

## Güvenlik ve gizlilik

- Mesajlaşma ve giriş trafiğinin şifresi EMYDPI'de çözülmez. Bağlantı senin uygulamanla servis arasında şifreli kalır.
- **Tek istisna Discord güncelleme dosyalarıdır.** Köprü bunları sunucu sertifikasını doğrulayarak indirir ve bilgisayarının içinden Discord'a verir. Hesap verisi içermezler.
- Telemetri yoktur. Panel sürüm kontrolü için GitHub'a bağlanır. Özel listeyi değiştirip uyguladığında veya toplu yenileme yaptığında her sitenin ana sayfası okunur. Tek site yenilemede yalnızca seçtiğin siteye istek gönderilir. Kaynak listesi oluşturulurken üçüncü taraf adreslerine istek gönderilmez.
- Günlükler cihazında kalır. Rapor paylaşmadan önce içeriğini gözden geçir.
- Windows'ta `hosts` kayıtları, seçili servislere özel DNS kuralları ve bir Windows hizmeti eklenir. Kaldırınca geri alınır.

## Kaynak kod

Programın tamamı bu depoda, istediğin dosyayı açıp okuyabilirsin:

| Dosya | Görevi |
| --- | --- |
| [emydpi-proxy.cs](emydpi-proxy.cs) | Bağlantı motoru: yöntemler, şifreli DNS, Discord güncelleme köprüsü |
| [emydpi-service.cs](emydpi-service.cs) | Windows hizmeti ve bildirim alanı simgesi |
| [emydpi.ps1](emydpi.ps1) · [emydpi-service-install.ps1](emydpi-service-install.ps1) | Kurma, kaldırma, onarma ve bağlantı testi |
| [emydpi-gui.ps1](emydpi-gui.ps1) | Panel |
| [android/](android) · [linux/](linux) · [macos/](macos) | Diğer platformlar |

Windows paketinde derlenmiş dosya bulunmaz, kurulumda çalışan kod burada gördüğün koddur. Kurulum, her değişiklikte temiz bir Windows'a kurulup kaldırılarak [GitHub Actions](https://github.com/yigitislamoglu/EMYDPI/actions)'ta denenir. Android uygulaması da orada bu koddan derlenir: [derleme adımları](android/README.md#kaynaktan-derleme).

Bağlantının nasıl çalıştığını merak ediyorsan: **[EMYDPI nasıl çalışır?](NASIL-CALISIR.md)**

## Bağlantılar

[Kurulum rehberi](docs/KURULUM.md) · [Sorun çözme](docs/SORUN-COZME.md) · [Değişiklik günlüğü](CHANGELOG.md) · [Tüm sürümler](https://github.com/yigitislamoglu/EMYDPI/releases) · [Sorun bildir](https://github.com/yigitislamoglu/EMYDPI/issues/new/choose)

<sub>EMYDPI'nin Discord, Roblox, Wattpad, Steam veya Epic Games ile bağlantısı yoktur. [MIT lisansı](LICENSE) © Yiğit Can İslamoğlu</sub>
