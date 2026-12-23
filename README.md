<p align="center">
  <img src="assets/banner.svg" alt="EMYDPI · Discord, Roblox ve Wattpad için yerel bağlantı aracı" width="100%">
</p>

<p align="center">
  <a href="https://github.com/yigitislamoglu/EMYDPI/releases/latest"><img src="https://img.shields.io/github/v/release/yigitislamoglu/EMYDPI?style=for-the-badge&color=5865F2&label=S%C3%BCr%C3%BCm" alt="Son sürüm"></a>
  <a href="https://github.com/yigitislamoglu/EMYDPI/releases"><img src="https://img.shields.io/github/downloads/yigitislamoglu/EMYDPI/total?style=for-the-badge&color=14161F&label=%C4%B0ndirme" alt="Toplam indirme"></a>
  <a href="https://github.com/yigitislamoglu/EMYDPI/stargazers"><img src="https://img.shields.io/github/stars/yigitislamoglu/EMYDPI?style=for-the-badge&color=14161F&label=Y%C4%B1ld%C4%B1z" alt="Yıldız"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/Lisans-MIT-14161F?style=for-the-badge" alt="MIT lisansı"></a>
</p>

<p align="center">
  <a href="#indir">İndir</a> ·
  <a href="#windows-kurulumu">Kurulum</a> ·
  <a href="#discord-açılmıyorsa">Discord açılmıyorsa</a> ·
  <a href="#sık-sorulanlar">Sık sorulanlar</a> ·
  <a href="NASIL-CALISIR.md">Nasıl çalışır?</a>
</p>

EMYDPI, Türkiye'de Discord, Roblox ve Wattpad'e bağlanmanı kolaylaştıran ücretsiz ve açık kaynaklı bir araçtır. Uzak bir VPN sunucusu kullanmaz. Bağlantıyı kendi cihazında hazırlar ve doğrudan servise gönderir.

- **Sadece seçtiğin servisler.** Diğer siteler ve oyunlar EMYDPI'den geçmez.
- **Yöntemi kendisi bulur.** 19 bağlantı yöntemini hattında dener, çalışanı kaydeder.
- **Bir kez kurarsın.** Windows'ta arka planda çalışır, bilgisayar açılınca başlar.
- **Hesabına dokunmaz.** Mesajlarını ve şifreni okuyamaz, sahte sertifika kurmaz.

## İndir

| Platform | Dosya | Durum |
| --- | --- | --- |
| **Windows 10 / 11** | [EMYDPI.zip](https://github.com/yigitislamoglu/EMYDPI/releases/latest/download/EMYDPI.zip) | Kararlı · [kurulum](#windows-kurulumu) |
| **Windows 2.6.0** (yeni panel, Vodafone denemesi) | [EMYDPI.zip](https://github.com/yigitislamoglu/EMYDPI/releases/download/v2.6.0/EMYDPI.zip) | Beta · [yenilikler](CHANGELOG.md) |
| **Linux** (systemd) | [EMYDPI-Linux.tar.gz](https://github.com/yigitislamoglu/EMYDPI/releases/latest/download/EMYDPI-Linux.tar.gz) | Kararlı · [kurulum](linux/README.md) |
| **Android 10+** | [Android sürümleri](https://github.com/yigitislamoglu/EMYDPI/releases?q=Android&expanded=true) | Beta · [kurulum](android/README.md) |
| **macOS 13+** | [Apple Silicon](https://github.com/yigitislamoglu/EMYDPI/releases/download/macos-2.4.0-beta.1/EMYDPI-macOS-arm64.dmg) · [Intel](https://github.com/yigitislamoglu/EMYDPI/releases/download/macos-2.4.0-beta.1/EMYDPI-macOS-x86_64.dmg) | Beta · [kurulum](macos/README.md) |

> [!WARNING]
> EMYDPI'yi yalnızca bu deponun **Releases** sayfasından indir. Yorumlarda veya özel mesajlarda gönderilen dosyaları ve komutları çalıştırma.

## Windows kurulumu

1. `EMYDPI.zip` dosyasını kalıcı bir klasöre çıkar. Arşivin içinden çalıştırma.
2. **EMYDPI.bat** dosyasını aç ve yönetici iznini onayla.
3. İstediğin servisleri seç, **Kur**'a bas.
4. **Çalışıyor** yazınca Discord'u, Roblox'u veya tarayıcını yeniden aç.

Pencereyi kapatabilirsin, bağlantı arka planda sürer. Aşağıdaki panel 2.6.0 beta sürümündendir.

<p align="center"><img src="assets/gui.png" alt="EMYDPI panelinin Durum sayfası, servislere giden bağlantı haritası" width="720"></p>

<details>
<summary><b>Güncelleme ve kaldırma</b></summary>

**Güncelleme:** Açık EMYDPI penceresini kapat, yeni paketi ayrı bir klasöre çıkar, `EMYDPI.bat` ile açıp **Onar**'a bas. Ayarların korunur.

**Kaldırma:** **Ayarlar → Bakım → EMYDPI'yi kaldır**. İşlem bitince klasörü silebilirsin.

</details>

<details>
<summary><b>Panelde neler var?</b></summary>

| Bölüm | Ne yapar? |
| --- | --- |
| **Durum** | Servisleri seçer, kurar, durdurur ve başlatır |
| **Bağlantı testi** | Hattında çalışan yöntemi bulur, paylaşabileceğin raporu hazırlar |
| **Günlük** | Son bağlantıları ve sorunları gösterir |
| **Ayarlar → Genel** | Discord güncelleme köprüsü, bildirim alanı simgesi, günlük düzeyi |
| **Ayarlar → DNS** | EMYDPI'nin DNS tercihi ve isteğe bağlı sistem DNS'i |
| **Ayarlar → Yöntem** | Otomatik veya elle bağlantı yöntemi |
| **Ayarlar → Bakım** | Discord'u onarma, günlüğü temizleme, varsayılanlar, kaldırma |

</details>

## Discord açılmıyorsa

**Tarayıcıda açılıyor ama uygulama "Checking for updates" ekranında kalıyorsa** sorun çoğunlukla Discord'un güncelleyicisindedir. Güncelleyici, tarayıcıdan farklı bir bağlantı türü (TLS 1.2) kullanır. Vodafone hatlarından gelen raporlarda bu bağlantının kesildiğini, TLS 1.3'ün ise geçtiğini gördük. EMYDPI güncellemeyi bu yüzden TLS 1.3 kullanan yerel bir köprüden geçirir.

1. [2.6.0 beta](https://github.com/yigitislamoglu/EMYDPI/releases/tag/v2.6.0) sürümünü kur. **Yöntem: Otomatik** ve **Ayarlar → Genel → Discord güncelleme köprüsü: açık** olsun.
2. **Bağlantı testi**'ni çalıştır.
3. **Ayarlar → Bakım → Discord'u onar**'a bas.
4. Hâlâ açılmıyorsa **Sorunu bize bildir** ile raporunu gönder.

> [!NOTE]
> Bu çözüm Vodafone hattında ve Windows 10'da henüz geliştirici tarafından denenmedi. Sonucunu [bildirmen](https://github.com/yigitislamoglu/EMYDPI/issues/new/choose) çok işimize yarar, çalıştıysa da yaz.

## Sık sorulanlar

<details>
<summary><b>Bu bir VPN mi? Pingim artar mı?</b></summary>

Uzak bir sunucudan geçmezsin. Android'de sistemin VPN özelliği kullanılır ama yalnızca trafiği telefonun içindeki EMYDPI'ye vermek için. Windows ve Linux'ta oyunların UDP trafiği EMYDPI'den geçmez. Testteki "ms" değeri bağlantı kurma süresidir, oyun içi ping değildir.

</details>

<details>
<summary><b>Antivirüsüm uyarı verdi, ne yapmalıyım?</b></summary>

EMYDPI bağlantı paketlerini böler, `hosts` dosyasına satır ekler ve bir Windows hizmeti kurar. Zararlı yazılımlar da benzer işler yapabildiği için bazı antivirüsler uyarı verebilir. Programın imza sertifikası da henüz yok. Uyarıyı körü körüne geçme:

1. Dosyayı bu deponun Releases sayfasından indirdiğinden emin ol.
2. PowerShell'de `Get-FileHash .\EMYDPI.zip -Algorithm SHA256` çalıştır, sonucu sürümdeki `SHA256SUMS.txt` ile karşılaştır.
3. Değer tutmuyorsa dosyayı sil. Tutuyorsa uyarının adını ve gösterdiği dosyayı [bize bildir](https://github.com/yigitislamoglu/EMYDPI/issues/new/choose).

Kaynak kodun tamamı buradadır. Güvenmek istemezsen programı `build.ps1` ile kendin derleyebilirsin.

Antivirüsünü kapatma.

</details>

<details>
<summary><b>GoodbyeDPI, zapret veya SplitWire kullanıyorum</b></summary>

EMYDPI ile aynı anda çalışmazlar. Önce diğerini kaldır, sonra EMYDPI'de **Onar**'a bas.

</details>

<details>
<summary><b>"443 portu dolu" diyor</b></summary>

Başka bir program EMYDPI'nin kullandığı portu tutuyor. Panel programın adını gösterir. Onu kapatıp tekrar dene.

</details>

<details>
<summary><b>Diğer siteler de açılmıyor</b></summary>

EMYDPI'yi **Durdur** ve tekrar dene. Sorun sürüyorsa kaynağı EMYDPI değildir. Sistem DNS'ini EMYDPI'den değiştirdiysen **Ayarlar → DNS** bölümünden geri al.

</details>

## Güvenlik ve gizlilik

- Mesajlaşma ve giriş trafiğinin şifresi EMYDPI'de çözülmez. Bağlantı senin uygulamanla servis arasında şifreli kalır.
- **Tek istisna Discord güncelleme dosyalarıdır.** Köprü bunları sunucu sertifikasını doğrulayarak indirir ve bilgisayarının içinden Discord'a verir. Hesap verisi içermezler.
- Telemetri yoktur. Panel yalnızca yeni sürüm var mı diye GitHub'a bakar.
- Günlükler cihazında kalır. Rapor paylaşmadan önce içeriğini gözden geçir.
- Windows'ta `hosts`, seçili servislere özel DNS kuralları ve bir Windows hizmeti eklenir. Kaldırınca geri alınır.

Tüm ayrıntılar: [EMYDPI nasıl çalışır?](NASIL-CALISIR.md)

## Katkı

[Sorun bildir](https://github.com/yigitislamoglu/EMYDPI/issues/new/choose) · [Değişiklik günlüğü](CHANGELOG.md) · [Tüm sürümler](https://github.com/yigitislamoglu/EMYDPI/releases)

Raporunda operatörünü, sürümünü ve hangi adımda takıldığını yazman yeterli. Hesap bilgisi veya ham günlük paylaşma.

<sub>EMYDPI'nin Discord, Roblox veya Wattpad ile bağlantısı yoktur. [MIT lisansı](LICENSE) © Yiğit Can İslamoğlu</sub>
