# Sorun çözme

**En kolayı:** panelde **Yardım** sayfasını aç ve neyin açılmadığını seç. EMYDPI sırayla kontrol eder, takılan yeri söyler ve düzeltme düğmesini gösterir.

Olmadıysa şu üçünü dene:

1. [En son sürümü](https://github.com/yigitislamoglu/EMYDPI/releases/latest) kur.
2. Panelde **Bağlantı testi → Testi başlat**'a bas. Hattında çalışan yöntemi bulup kaydeder.
3. Discord'u veya Roblox'u tamamen kapatıp yeniden aç.

| Sorun | |
| --- | --- |
| Discord "Checking for updates" veya "Update failed" ekranında kalıyor | [Çözüm](#discord-güncellemede-kalıyor) |
| Vodafone kullanıyorum, bağlanmıyor | [Çözüm](#vodafone) |
| Tarayıcıda açılmıyor | [Çözüm](#tarayıcıda-açılmıyor) |
| Discord açılıyor ama sese giremiyorum | [Çözüm](#ses) |
| Discord'u hiç indiremiyorum | [Çözüm](#discordu-indir) |
| Roblox açılmıyor veya oyuna girmiyor | [Çözüm](#roblox) |
| Antivirüs "Trojan" dedi veya dosyayı sildi | [Çözüm](#antivirüs-uyarısı) |
| Kurulum yarım kaldı | [Çözüm](#kurulum-tamamlanmadı) |
| "443 portu dolu" | [Çözüm](#443-portu-dolu) |
| Oyunda veya seste ping yükseldi | [Çözüm](#ping-yükseldi) |
| Panel geç açılıyor | [Çözüm](#panel-geç-açılıyor) |
| Linux'ta kuramadım | [Çözüm](#linux) |
| Mac'te çalışmıyor | [Çözüm](#macos) |
| GoodbyeDPI, zapret veya SplitWire kullanıyordum | [Çözüm](#goodbyedpi-zapret-splitwire) |
| Başka siteler de açılmıyor | [Çözüm](#diğer-siteler-de-açılmıyor) |
| Telefonda sorun var | [Android rehberi](../android/KURULUM.md#sorun-mu-var) |

## Discord güncellemede kalıyor

Discord'un güncelleyicisi tarayıcıdan farklı bir bağlantı türü kullanır. Bu yüzden Discord tarayıcıda açılırken uygulama takılabilir. EMYDPI bunun için bir **güncelleme köprüsü** açar.

1. Panelde **Ayarlar → Genel → Discord güncelleme köprüsü** açık olsun.
2. **Ayarlar → Bakım → Discord'u onar**'a bas.
3. Discord kendiliğinden yeniden açılır. İlk güncelleme birkaç dakika sürebilir.

Discord'un kurulum programı hata veriyorsa önce onu bir kez çalıştır, hata verince **Discord'u onar**'a bas ve kurulumu tekrar dene.

<a name="ses"></a>

## Discord'da sese giremiyorum

Ses, mesajlardan farklı bir yoldan (UDP) gider ve EMYDPI'den geçmez. Panelde **Test → Ses testi**'ne bas:

| Sonuç | Ne yapmalı? |
| --- | --- |
| Ses sunucularına ulaşılıyor | Hat uygun. Discord'da **Ayarlar → Ses ve Görüntü** bölümünden mikrofon ve çıkış cihazına bak, kanalın bölgesini değiştirmeyi dene. |
| Ses sunucuları cevap vermiyor | Güvenlik duvarın, antivirüsün ya da operatörün ses bağlantısını kesiyor olabilir. Önce başka bir ağda (telefon interneti gibi) dene. |
| Ağın UDP'ye izin vermiyor | Okul, yurt ve iş ağlarında olur. EMYDPI bunu açamaz. |

<a name="discordu-indir"></a>

## Discord'u hiç indiremiyorum

EMYDPI çalışırken **Ayarlar → Bakım → Discord'u kur**'a bas. Kurulum dosyası Discord'un kendi sitesinden iner (yaklaşık 160 MB), imzası doğrulanır ve açılır.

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

## Yurt ve okul interneti

EMYDPI yurtta çalışabilir ama söz veremeyiz: burada engeli operatör değil, çoğunlukla yurdun kendi cihazı koyar ve her yurtta farklıdır. Yurtta henüz denemedik.

1. Önce Wi-Fi'ın giriş sayfasından giriş yap. Sayfa gelmiyorsa panelde **Yardım → Sorunumu çöz** giriş sayfasını açar.
2. GoodbyeDPI ya da benzeri bir program kullandıysan kaldır. İkisi birlikte çalışmaz.
3. **Test** sayfasından bağlantı testini, sonra **Ses testi**'ni çalıştır.

| Yurdun engeli | Sonuç |
| --- | --- |
| Siteyi adına göre engelliyor | EMYDPI açabilir |
| Sitenin adresini (IP) engelliyor | Açılmaz |
| Sesi (UDP) kapatıyor | Yazışma açılabilir, sese girilmez |
| Bağlantının arasına kendi sertifikasıyla giriyor | EMYDPI çalışmaz |

Yurdunun ya da okulunun internet kurallarını oku. Bu tür programları yasaklıyor olabilir, sorumluluk sende.

Denediysen sonucu (olumlu ya da olumsuz) [bize yaz](https://github.com/yigitislamoglu/EMYDPI/issues).

## Roblox

1. Panelin **Durum** sayfasında **Roblox** kutusu açık olsun, değiştirdiysen **Değişikliği uygula**'ya bas.
2. Görev Yöneticisi'nden Roblox'u kapatıp yeniden aç.
3. **Roblox Studio ya da create.roblox.com** açılmıyorsa 3.0.0'a geç. Önceki sürümlerde bu sayfalar bizim hatamız yüzünden 404 verebiliyordu. Güncelledikten sonra tarayıcıyı ve Studio'yu tamamen kapatıp aç.
4. Site açılıyor ama oyuna giremiyorsan raporunda bunu belirt. İkisi farklı bağlantılardır.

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

**Tek tık kurulum dosyası virüs mü?** `EMYDPI-Kur.bat` düz yazıdır, Not Defteri ile açıp okuyabilirsin. Tarayıcılar ve Windows, internetten inen `.bat` dosyalarında kim yazarsa yazsın uyarır. Uyarı istemiyorsan **EMYDPI.zip** ile kur, sonuç aynıdır. Uyarıları gerçekten azaltacak olan dijital imzadır, henüz yok.

**VirusTotal'da neden tespit çıkmıştı?** 2.6.0 ve 2.6.1'de paketin içinde hazır, imzasız bir `.exe` vardı ve birkaç motor bunu şüpheli buldu. 2.6.2'den itibaren `.exe` dağıtmıyoruz, paket yalnızca okunabilir metin dosyalarından oluşuyor. Hizmet yine de bilgisayarında oluşturulup çalıştığı için antivirüsün davranışına uyarı verme ihtimali sürer.

<a name="hosts"></a>

## hosts dosyasına yazılamıyor

Panel "Windows hosts dosyasında eski kayıtlar kaldı" diyorsa ya da kurulum "hosts dosyasına yazılamadı: erişim engellendi" yazıyorsa bir güvenlik programı dosyayı koruyordur. EMYDPI yönetici izniyle bile yazamaz.

Ne olur? Yeni kurulumda çoğu zaman sorun çıkmaz, yönlendirme DNS kuralıyla yapılır. Eski bir sürümden güncellediysen eski satırlar kalır ve o satırlardaki adresler (örneğin `create.roblox.com`) bir açılıp bir açılmayabilir.

1. Uyarının yanındaki **Onar**'a bir kez bas. Geçici bir kilitse düzelir.
2. Uyarı kalırsa antivirüsünün **Raporlar** ya da **Koruma geçmişi** bölümüne bak. `hosts` dosyasıyla ilgili bir engel görürsen yalnızca o işleme izin ver, sonra **Onar**'a yeniden bas.
3. Raporda bir şey yoksa satırları elle sil: Başlat'a **Not Defteri** yaz, sağ tıkla, **Yönetici olarak çalıştır** de. **Dosya → Aç** ile `C:\Windows\System32\drivers\etc\hosts` dosyasını aç, `# >>> EMYDPI BASLANGIC` ile `# <<< EMYDPI BITIS` arasındaki satırları sil ve kaydet. Sonra panelde **Onar**'a bas.

Korumayı tamamen kapatma ve `powershell.exe` için genel bir istisna ekleme: ikisi de bilgisayarını gereksiz yere açık bırakır.

**Kaspersky hakkında bildiğimiz:** Bir bilgisayarda Kaspersky Standard yüklüyken dosyaya yönetici izniyle de yazılamadı. `hosts` dosyasını **Tehditler ve İstisnalar** listesine eklemek sonucu değiştirmedi. Kaspersky forumundaki kullanıcılar engelin **Saldırı Önleme** bölümünden geldiğini yazıyor. Bunu kendimiz doğrulayamadık. Sende çözen ayarı bulursan [bize yaz](https://github.com/yigitislamoglu/EMYDPI/issues/new/choose), buraya ekleyelim.

<a name="eklenen-site"></a>

## Eklediğim site açılmıyor

**Siteler** sayfasında adresi yazıp **Denetle**'ye bas. Sonuç dört şeyden biridir:

| Denetle ne dedi? | Anlamı |
| --- | --- |
| Engelli görünmüyor | Site bu hatta açık. Sorun tarayıcıda ya da sitenin kendisinde. Eklemen gerekmiyor. |
| Adından engellenmiş, EMYDPI açabiliyor | **Ekle**'ye bas. |
| Operatörünün DNS'i yanlış adres veriyor | **Ekle**'ye bas, EMYDPI doğru adresi kullanır. |
| Sunucuya ulaşılamıyor | Site kapalı ya da adresi (IP) engellenmiş. EMYDPI bu tür engeli açamaz. |

Ekledikten sonra hâlâ açılmıyorsa:

- Tarayıcıyı tamamen kapatıp aç.
- Tarayıcının **Güvenli DNS** ayarını kapat. Açıkken sitenin alt adresleri (`cdn.ornek.com` gibi) EMYDPI'ye gelmez.
- Site, içeriğini başka bir alan adından yüklüyorsa (örneğin `ornekcdn.net`) onu da ekle. Sitenin satırındaki büyüteç bunları kendisi bulmaya çalışır. Bulamazsa tarayıcıda F12 → **Ağ** sekmesinde kırmızı satırlardaki alan adlarına bakabilirsin.
- Oyunlar ve sesli sohbetler çoğu zaman adla değil doğrudan adresle (UDP) bağlanır. Site ekleme bunlarda işe yaramaz.

## Kurulum tamamlanmadı

Panel nedenini ekranda yazar. En sık görülenler:

| Mesaj | Ne yapmalı? |
| --- | --- |
| 443 portunu başka bir program kullanıyor | [443 portu dolu](#443-portu-dolu) |
| Hizmet veya tepsi işlemi hâlâ açık | 2.7.0'da düzeltildi. [Son sürümü](https://github.com/yigitislamoglu/EMYDPI/releases/latest) indirip **Onar**'a bas. |
| Yeni hizmet başlatılamadı | 2.7.1'de kurulum bir kez daha dener ve nedeni yazar. Güncelleyip **Onar**'a bas, yine olursa ekrandaki nedeni bize gönder |
| create.roblox.com "404 File Not Found" | Son sürüme güncelleyip **Onar**'a bas, sonra tarayıcıyı tamamen kapatıp aç. Panel eski `hosts` kaydı uyarısı veriyorsa aşağıdaki `hosts` satırına bak. |
| Windows hizmeti kurulamadı | Mesajın devamında neden yazar. **Bağlantı testi**'ni çalıştırıp raporu bize gönder, neden raporun sonundaki **Kurulum durumu** bölümünde de yer alır. |
| hosts dosyasına yazılamadı veya eski kayıtlar kaldı | Antivirüsünün raporlarında `hosts` engeli var mı bak. Varsa EMYDPI'ye izin ver ve **Onar**'a bas. Korumayı tamamen kapatma. Yeni kurulumda EMYDPI mümkünse DNS kuralıyla devam eder. |
| Bu Windows sürümü desteklenmiyor | Windows'u güncelle. En az Windows 10 1809 gerekir. |
| PowerShell bu bilgisayarda kısıtlanmış | Okul veya iş bilgisayarı kuralıdır. EMYDPI bu bilgisayarda çalışmaz. |

Sorunu giderdikten sonra EMYDPI panelinde **Kur** veya **Onar**'a bas.

## 443 portu dolu

2.7.2'den itibaren EMYDPI kendi yerel adresini kullanır ve Apache gibi yerel web sunucularının çoğuyla aynı anda çalışır. `https://localhost` senin sunucunda kalır. Tek şart, **EMYDPI'nin önce açılmasıdır**. Eski bir sürüm kullanıyorsan önce güncelle.

Bu uyarı, EMYDPI kurulurken veya başlatılırken portu başka bir programın tuttuğunu söyler. O programı kapat, EMYDPI'yi kur veya başlat, sonra programı yeniden aç.

Panel bu programın adını, varsa bağlı olduğu Windows hizmetini yazar ve ne yapacağını sorar:

- **Durdur ve kur:** Program bir Windows hizmetiyse EMYDPI onu durdurur ve Windows açılışında kendiliğinden başlamasını kapatır. Hizmet silinmez, **Hizmetler** ekranından yeniden başlatabilirsin. Sıradan bir programsa yalnızca kapatılır.
- **Vazgeç:** Hiçbir şeye dokunulmaz.

EMYDPI senin onayın olmadan hiçbir programı kapatmaz. Windows'un ortak işlemlerine (IIS'in çekirdek tarafı gibi) hiç dokunmaz, o durumda portu kullanan özelliği kendin kapatman gerekir.

Program EMYDPI'den sonra da açılmıyorsa portu paylaşmıyordur. O zaman programın kendi ayarından portunu değiştir. Örneğin XAMPP'ta Apache'nin SSL portunu 443 yerine 4433 yapabilirsin. Bilgisayar açılışında kendiliğinden başlayan bir sunucun EMYDPI'den önce açılıyorsa hizmetini **El ile** veya **Otomatik (Gecikmeli Başlatma)** yap.

## Ping yükseldi

EMYDPI yalnızca Discord, Roblox ve Wattpad'in site ve giriş bağlantılarını (HTTPS) taşır. Roblox'un oyun içi bağlantısı ve Discord'un ses bağlantısı EMYDPI'nin içinden geçmez, doğrudan gider. Bu yüzden oyun içi ping'i ve ses gecikmesini EMYDPI değiştirmez.

Önce **Test → Ping testi**'ne bas. Gecikmenin modemden mi, operatör hattından mı, yoksa evde biri indirme yaptığı için mi oluştuğunu ve ne yapacağını söyler. Wi-Fi kullanıyorsan **Ayarlar → Genel → Wi-Fi güç tasarrufunu kapat** da dalgalanmayı azaltabilir.

Yine de fark ettiysen şunlara bak:

1. Panelde **Bağlantı testi**'ni çalıştır. **İnternet ve DNS** bölümündeki süreler 150 ms'nin üzerindeyse veya "cevap yok" yazıyorsa sorun hattın kendisindedir, modemi yeniden başlatıp tekrar dene.
2. **Ayarlar → Yöntem**'de **Otomatik** seçili olsun. `frag` gibi bazı yöntemler bağlantı kurulurken belirgin gecikme ekler, Otomatik hattında en hızlı çalışanı seçer.
3. Roblox'ta uzak bir sunucuya düştüysen oyundan çıkıp yeniden gir. 2.7.0'dan itibaren Roblox'un sunucu adresleri DNS beklenmeden çözülür.

Raporunda ping'in EMYDPI açıkken ve kapalıyken kaç olduğunu yazarsan karşılaştırabiliriz.

## Panel açılmıyor

Panel açılırken Windows izin ister. İzin penceresi bazen öne çıkmaz, görev çubuğunda yanıp sönen sarı-mavi bir kalkan olarak bekler. Ona tıkla ve **Evet**'e bas.

İzin verilmezse EMYDPI bunu yazar ve yeniden denemeni ister. Panel kapalıyken de EMYDPI çalışmaya devam eder.

## Panel geç açılıyor

2.6.2 ve öncesinde panel açılırken durumu okumak uzun sürüyordu, denediğimiz bilgisayarda 10 saniye. 2.7.0'da aynı bilgisayarda yaklaşık 2 saniyeye indi. [Son sürümü](https://github.com/yigitislamoglu/EMYDPI/releases/latest) indirip **Onar**'a bas.

Panelin açık kalması gerekmez. EMYDPI kurulduktan sonra arka planda çalışır, bilgisayar açılınca kendiliğinden başlar.

## Linux

| Gördüğün | Ne yapmalı? |
| --- | --- |
| `443 portunu başka bir program kullanıyor` | Mesajda programın adı yazar. nginx, Apache veya Caddy ise `sudo systemctl disable --now nginx` gibi durdur ya da portunu değiştir, sonra kurulumu yeniden çalıştır. |
| `Bu sistemde systemd çalışmıyor` | EMYDPI arka plan servisini systemd ile kurar. WSL, Docker kabı ve systemd kullanmayan dağıtımlarda kurulum yapılamaz. |
| `Servis kuruldu ancak 443 portunu dinlemiyor` | `sudo journalctl -u emydpi.service -n 30 --no-pager` çıktısını bize gönder. |
| `python3 bulunamadı` | Ubuntu/Debian: `sudo apt install python3` · Fedora: `sudo dnf install python3` · Arch: `sudo pacman -S python` |
| `Permission denied` | Komutu `sudo bash emydpi.sh install` şeklinde çalıştır. |
| Kurulum tamam ama Discord açılmıyor | `./emydpi.sh test` ile hattında çalışan yöntemi buldur, ardından Discord'u tamamen kapatıp aç. Sonuç değişmezse test çıktısını bize gönder. |

Adım adım kurulum: [Kurulum rehberi → Linux](KURULUM.md#linux)

## macOS

macOS sürümü betadır (2.4.0-beta.1) ve Windows sürümü kadar denenmedi.

| Gördüğün | Ne yapmalı? |
| --- | --- |
| macOS uygulamayı açmıyor | **Sistem Ayarları → Gizlilik ve Güvenlik** bölümünün altındaki **Yine de Aç**'a bas. Uygulamada Apple'ın ücretli imzası yok. |
| "Yönetici iznini, sistem Ruby kurulumunu ve 443 portunun boş olduğunu kontrol et" | Üç nedenden biri olur. Parola penceresinde vazgeçtiysen **Başlat**'a yeniden basıp Mac parolanı gir. Yerel bir web sunucusu veya başka bir DPI aracı açıksa kapat. İkisi de değilse Terminal'de `ls /usr/bin/ruby` yazıp çıktısını bize gönder. |
| Çalışıyor yazıyor ama Discord açılmıyor | **Tanı ve günlük → Bağlantı testi**'ni çalıştır, sonra Discord'u Cmd+Q ile tamamen kapatıp aç. |

Bunlardan hiçbiri değilse [sorun bildirirken](https://github.com/yigitislamoglu/EMYDPI/issues/new/choose) macOS sürümünü, işlemcini (Apple M veya Intel) ve ekranda yazan mesajı ekle. Mac'ten gelen ayrıntılı bildirim henüz çok az, her rapor işe yarıyor.

## GoodbyeDPI, zapret, SplitWire

Bunlar EMYDPI ile aynı anda çalışamaz, ikisi de aynı paketleri değiştirmeye çalışır. Önce diğer programı kaldır, sonra EMYDPI'de **Onar**'a bas. Panel çakışan programı görürse adını yazar ve onayınla durdurabilir.

## Diğer siteler de açılmıyor

1. Panelde **Durdur**'a bas ve siteyi yeniden dene. Hâlâ açılmıyorsa sorun EMYDPI'den değildir.
2. **Ayarlar → DNS** bölümünden sistem DNS'ini Cloudflare yaptıysan geri al.

**Durum** sayfasında **Tüm siteler** açıksa onu kapatıp dene. Açık kalmasını istiyorsan **Yardım → Site açılmıyor** nedenini arar.

EMYDPI durduğunda seçili servisler de bağlanamaz. Tekrar açmak için **Başlat**'a bas.

## PS5, Xbox, iPhone veya TV bağlanmıyor

Önce panelde **Yardım → Konsol, telefon, TV**'ye bas: bilgisayarın cihazlara cevap verip vermediğini dener ve takılan yeri söyler.

Ev Modu ile ayarladığın cihazda internet tamamen gittiyse bilgisayarın kapalı ya da EMYDPI durmuş olabilir. Acilse cihazın DNS ayarını **Otomatik** yap, internet hemen geri gelir. Cihaza göre adımlar: [Ev Modu rehberi](EV-MODU.md#çalışmıyorsa)

## Hâlâ olmuyor

1. **Bağlantı testi**'ni çalıştır, bitince **Sorunu bize bildir**'e bas.
2. Açılan sayfaya raporu yapıştır (Ctrl+V).
3. Operatörünü, Windows sürümünü ve hangi ekranda takıldığını yaz.

Şifre, hesap bilgisi veya ham günlük paylaşma. Yorumlarda gönderilen dosyaları ve komutları çalıştırma.

[Sorun bildir](https://github.com/yigitislamoglu/EMYDPI/issues/new/choose)
