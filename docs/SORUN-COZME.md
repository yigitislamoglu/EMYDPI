# Sorun çözme

**Önce şu üçünü dene.** Sorunların çoğu bunlardan biriyle çözülür:

1. [En son sürümü](https://github.com/yigitislamoglu/EMYDPI/releases/latest) kur.
2. Panelde **Bağlantı testi → Testi başlat**'a bas. Hattında çalışan yöntemi bulup kaydeder.
3. Discord'u veya Roblox'u tamamen kapatıp yeniden aç.

| Sorun | |
| --- | --- |
| Discord "Checking for updates" veya "Update failed" ekranında kalıyor | [Çözüm](#discord-güncellemede-kalıyor) |
| Vodafone kullanıyorum, bağlanmıyor | [Çözüm](#vodafone) |
| Tarayıcıda açılmıyor | [Çözüm](#tarayıcıda-açılmıyor) |
| Roblox açılmıyor veya oyuna girmiyor | [Çözüm](#roblox) |
| Antivirüs "Trojan" dedi veya dosyayı sildi | [Çözüm](#antivirüs-uyarısı) |
| Kurulum yarım kaldı | [Çözüm](#kurulum-tamamlanmadı) |
| "443 portu dolu" | [Çözüm](#443-portu-dolu) |
| GoodbyeDPI, zapret veya SplitWire kullanıyordum | [Çözüm](#goodbyedpi-zapret-splitwire) |
| Başka siteler de açılmıyor | [Çözüm](#diğer-siteler-de-açılmıyor) |
| Telefonda sorun var | [Android rehberi](../android/KURULUM.md#sorun-mu-var) |

## Discord güncellemede kalıyor

Discord'un güncelleyicisi tarayıcıdan farklı bir bağlantı türü kullanır. Bu yüzden Discord tarayıcıda açılırken uygulama takılabilir. EMYDPI bunun için bir **güncelleme köprüsü** açar.

1. Panelde **Ayarlar → Genel → Discord güncelleme köprüsü** açık olsun.
2. **Ayarlar → Bakım → Discord'u onar**'a bas.
3. Discord kendiliğinden yeniden açılır. İlk güncelleme birkaç dakika sürebilir.

Discord'un kurulum programı hata veriyorsa önce onu bir kez çalıştır, hata verince **Discord'u onar**'a bas ve kurulumu tekrar dene.

## Vodafone

1. **Ayarlar → Yöntem**'de **Otomatik** seçili olsun.
2. **Bağlantı testi**'ni çalıştır.
3. **Discord'u onar**'a bas.

2.5.0'dan sonra Vodafone Net kullanan iki kişi Discord'un açıldığını bildirdi. Her Vodafone hattında çalıştığını henüz söyleyemiyoruz. Olmazsa [raporunu gönder](#hâlâ-olmuyor).

## Tarayıcıda açılmıyor

Tarayıcının kendi DNS ayarı EMYDPI'yi atlıyor olabilir:

- **Chrome, Edge, Brave:** Ayarlar → Gizlilik ve güvenlik → Güvenlik → **Güvenli DNS kullan** seçeneğini kapat.
- **Firefox:** Ayarlar → Gizlilik ve Güvenlik → **HTTPS üzerinden DNS** → Kapalı.

Sonra tarayıcıyı tamamen kapatıp aç.

## Roblox

1. Paneldeki haritada **Roblox** açık olsun, değiştirdiysen **Uygula**'ya bas.
2. Görev Yöneticisi'nden Roblox'u kapatıp yeniden aç.
3. Site açılıyor ama oyuna giremiyorsan raporunda bunu belirt. İkisi farklı bağlantılardır.

## Antivirüs uyarısı

Kaspersky'de şöyle görünebilir:

> Uygulamanın kötü amaçlı yazılıma benzer şüpheli etkinliği tespit edildi
> Tespit edilen: `PDM:Trojan.Win32.Generic`

**Bu ne demek?** `PDM` ve `Generic`, bilinen bir virüsün bulunduğunu değil, programın davranışının şüpheli görüldüğünü anlatan genel etiketlerdir. EMYDPI bağlantı paketlerini böler, `hosts` dosyasına satır ekler ve bir Windows hizmeti kurar. Zararlı yazılımlar da benzer şeyler yapabilir. EMYDPI'nin dijital imzası olmaması da güveni düşürür.

Yani uyarı yanlış olabilir, ama eline sahte bir dosya geçmiş de olabilir. **Antivirüsünü kapatma**, şöyle ayır:

1. **Uyarıdaki Konum satırına bak.** EMYDPI'nin dosyaları `C:\Program Files\EMYDPI` klasöründe veya indirdiğin yerdedir. Başka bir programı gösteriyorsa konu EMYDPI değildir, antivirüsünün önerdiği temizliği yap.
2. **Dosyayı nereden indirdiğini hatırla.** Yalnızca [bu deponun Releases sayfası](https://github.com/yigitislamoglu/EMYDPI/releases) bize aittir. Başka yerden aldıysan antivirüsünün temizlemesine izin ver.
3. **[SHA-256 değerini karşılaştır](KURULUM.md#dosyanın-gerçek-olduğunu-kontrol-et).**
   - **Tutmuyorsa** dosya bizim değildir. Çalıştırma, antivirüsün temizlesin.
   - **Tutuyorsa** dosya yayımladığımız dosyadır, yolda değiştirilmemiştir.
4. **Bize ve antivirüs firmasına bildir.** Uyarının adını ve Konum satırını [buraya yaz](https://github.com/yigitislamoglu/EMYDPI/issues/new/choose). Firma dosyayı inceleyip yanlış uyarı olduğuna karar verirse düzeltme herkese gider: [Kaspersky](https://opentip.kaspersky.com) · [Microsoft Defender](https://www.microsoft.com/wdsi/filesubmission)

Emin olamadıysan temizletmek her zaman güvenli seçenektir. EMYDPI'yi sonra yeniden kurabilirsin.

**Temizlikten sonra Discord hiç açılmıyorsa** EMYDPI'nin dosyaları silinmiş ama yönlendirmeleri kalmış olabilir. EMYDPI.zip'i yeniden indirip **Onar**'a bas. EMYDPI'yi artık istemiyorsan ardından **Ayarlar → Bakım → EMYDPI'yi kaldır**'ı kullan, yönlendirmeler de silinir.

**VirusTotal'da neden tespit çıkmıştı?** 2.6.0 ve 2.6.1'de paketin içinde hazır, imzasız bir `.exe` vardı ve birkaç motor bunu şüpheli buldu. 2.6.2'den itibaren `.exe` dağıtmıyoruz, paket yalnızca okunabilir metin dosyalarından oluşuyor. Hizmet yine de bilgisayarında oluşturulup çalıştığı için antivirüsün davranışına uyarı verme ihtimali sürer.

## Kurulum tamamlanmadı

Panel nedenini ekranda yazar. En sık görülenler:

| Mesaj | Ne yapmalı? |
| --- | --- |
| 443 portunu başka bir program kullanıyor | [443 portu dolu](#443-portu-dolu) |
| hosts dosyası değiştirilemedi | Antivirüsün `hosts` korumasının uyarı kaydına bak ve bize bildir. EMYDPI mümkünse DNS kuralıyla devam eder. |
| Bu Windows sürümü desteklenmiyor | Windows'u güncelle. En az Windows 10 1809 gerekir. |
| PowerShell bu bilgisayarda kısıtlanmış | Okul veya iş bilgisayarı kuralıdır. EMYDPI bu bilgisayarda çalışmaz. |

Sorunu giderdikten sonra EMYDPI panelinde **Kur** veya **Onar**'a bas.

## 443 portu dolu

EMYDPI bilgisayarının içindeki 443 numaralı kapıyı kullanır. XAMPP, Apache, IIS veya VMware aynı kapıyı tutuyor olabilir. Mesajda programın adı yazar. Onu kapat, sonra **Onar**'a bas.

## GoodbyeDPI, zapret, SplitWire

Bunlar EMYDPI ile aynı anda çalışamaz, ikisi de aynı paketleri değiştirmeye çalışır. Önce diğer programı kaldır, sonra EMYDPI'de **Onar**'a bas. Panel çakışan programı görürse adını yazar ve onayınla durdurabilir.

## Diğer siteler de açılmıyor

1. Panelde **Durdur**'a bas ve siteyi yeniden dene. Hâlâ açılmıyorsa sorun EMYDPI'den değildir.
2. **Ayarlar → DNS** bölümünden sistem DNS'ini Cloudflare yaptıysan geri al.

EMYDPI durduğunda seçili servisler de bağlanamaz. Tekrar açmak için **Başlat**'a bas.

## Hâlâ olmuyor

1. **Bağlantı testi**'ni çalıştır, bitince **Sorunu bize bildir**'e bas.
2. Açılan sayfaya raporu yapıştır (Ctrl+V).
3. Operatörünü, Windows sürümünü ve hangi ekranda takıldığını yaz.

Şifre, hesap bilgisi veya ham günlük paylaşma. Yorumlarda gönderilen dosyaları ve komutları çalıştırma.

[Sorun bildir](https://github.com/yigitislamoglu/EMYDPI/issues/new/choose)
