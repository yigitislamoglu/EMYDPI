# Kurulum rehberi

- [Windows](#windows)
- [Android](#android)
- [Linux](#linux)
- [macOS](#macos)
- [Dosyanın gerçek olduğunu kontrol et](#dosyanın-gerçek-olduğunu-kontrol-et)

Takılırsan: [Sorun çözme](SORUN-COZME.md)

## Windows

**Gereken:** 64 bit Windows 10 (1809 veya üzeri) ya da Windows 11, yönetici izni.

### Tek tıkla

1. **[EMYDPI-Kur.bat](https://github.com/yigitislamoglu/EMYDPI/releases/latest/download/EMYDPI-Kur.bat)** dosyasını indir ve aç. Tarayıcı ya da Windows uyarırsa [aşağıya bak](#windows-kişisel-bilgisayarınızı-korudu-yazarsa).
2. Windows izin isterse **Evet** de. Dosya EMYDPI'nin son sürümünü GitHub'dan indirir, SHA-256 değerini doğrular, Discord ve Roblox için kurar, masaüstüne kısayol ekler ve paneli açar.

Bu dosya düz yazıdır: sağ tıklayıp **Düzenle** dersen ne yaptığını satır satır okuyabilirsin. Açılmazsa aşağıdaki yolu kullan.

### Klasörden

1. **[EMYDPI.zip](https://github.com/yigitislamoglu/EMYDPI/releases/latest/download/EMYDPI.zip)** dosyasını indir.
2. Dosyaya sağ tıkla, **Tümünü ayıkla** de ve silmeyeceğin bir klasör seç. Zip'in içinden çalıştırma.
3. Klasördeki **EMYDPI.bat** dosyasını aç, Windows izin isterse **Evet** de.
4. İlk açılışta üç kısa adım gelir: neler açılsın, ne zaman çalışsın, **Kur**. Bitmesini bekle.
5. Roblox açıksa kapatıp yeniden aç. Discord kendiliğinden yeniden açılır.

Discord ve Roblox hazır seçili gelir. Sonradan Wattpad'i eklemek veya birini kapatmak için paneldeki anahtarı değiştirip **Değişikliği uygula**'ya bas.

Kurulum bitince son satırlarda "Discord açılıyor", "Roblox açılıyor" yazmalı: kurulum, seçtiğin servislerin gerçekten açıldığını dener.

**Pakette `.exe` yok**, hepsi okunabilir metin dosyası. EMYDPI'nin Windows hizmeti kurulum sırasında bu dosyalardan senin bilgisayarında oluşturulur ve `C:\Program Files\EMYDPI` klasörüne konur.

### "Windows kişisel bilgisayarınızı korudu" yazarsa

Windows, internetten indirilen ve tanımadığı dosyalarda bunu gösterir. Dosyayı bu sayfadaki bağlantıdan indirdiysen **Ek bilgi → Yine de çalıştır** ile devam edebilirsin. Emin değilsen önce [dosyayı kontrol et](#dosyanın-gerçek-olduğunu-kontrol-et).

### Sonrasında

- **Paneli açmak:** Masaüstündeki ya da Başlat menüsündeki **EMYDPI** kısayolunu aç. Masaüstünde istemiyorsan sil, geri gelmez.
- **Panel kapalıyken de çalışır.** Bilgisayar açılınca kendiliğinden başlar.
- **Yalnızca istediğinde çalışsın:** **Durum** sayfasında **Bilgisayar açılınca → Ben başlatırım**'ı seç, **Değişikliği uygula**'ya bas. Bilgisayar açıldığında EMYDPI kapalı gelir, **Başlat** ile açarsın. **Durdur**'a bastığında yönlendirmeler de kalkar, internetin eski hâline döner.
- **Başka bir site eklemek:** **Siteler** sayfasına adresi yaz. **Denetle**, sitenin neden açılmadığını ve EMYDPI'nin açıp açamayacağını söyler. Açabiliyorsa **Ekle**'ye bas. Yalnızca adına göre engellenen siteler açılır. Site açılıp resimleri gelmiyorsa satırındaki büyütece bas.
- **Her siteyi açmak:** **Durum** sayfasında **Tüm siteler**'i aç, **Değişikliği uygula**'ya bas. Discord, Roblox ve Wattpad de kendiliğinden açılır. Tarayıcıda girdiğin her site EMYDPI'den geçer. Oyunlar etkilenmez. Windows'ta başka bir proxy ya da VPN ayarlıysa ona dokunulmaz. Aile filtresi gibi DNS ile çalışan engeller bu ayar açıkken çalışmaz.
- **Simgeden yönetmek:** Bildirim alanındaki EMYDPI simgesine tıklayınca panel açılır. Sağ tıklarsan başlatabilir, durdurabilir ya da onarabilirsin.
- **İngilizce, renk, küçük pencere:** **Ayarlar → Görünüm**.
- **PS5, Xbox, iPhone veya TV'de kullanmak:** **Ev Modu** sayfasını aç ve cihazını seç. Adımların hepsi: **[Ev Modu rehberi](EV-MODU.md)**
- **Güncellemek:** Yeni sürüm çıkınca panelin üstünde bir düğme belirir. Bas ve **Şimdi güncelle** de. Ayarların ve eklediğin siteler korunur. 2.8.0 veya daha eskisini kullanıyorsan bir kereliğine yeni zip'i ayrı bir klasöre çıkar, oradaki **EMYDPI.bat**'ı aç ve **Güncelle**'ye bas.
- **Bir şey çalışmıyorsa:** **Yardım** sayfasında neyin açılmadığını seç, panel bakar ve düzeltme düğmesini gösterir. Elle onarmak için: **Ayarlar → Bakım → Kurulumu onar**. Panelde kırmızı bir uyarı varsa yanındaki düğme aynı işi yapar.
- **Neyi değiştirdiğini görmek ve geri almak:** **Ayarlar → Değişiklikler**. **Geri al**, programı silmeden tüm değişiklikleri eski hâline getirir.
- **Kaldırmak:** Panelde **Ayarlar → Bakım → EMYDPI'yi kaldır**'a bas, sonra klasörü sil. Yönlendirmeler ve Discord ayarı da geri alınır.

**2.6.1'i `EMYDPI-Kurulum.exe` ile kurduysan** önce Windows **Ayarlar → Uygulamalar → Yüklü uygulamalar → EMYDPI → Kaldır** ile kaldır, sonra yukarıdaki adımları uygula.

## Android

**Gereken:** Android 10 veya üzeri. Root gerekmez.

1. **[EMYDPI-Android.apk](https://github.com/yigitislamoglu/EMYDPI/releases/download/android-3.1.1/EMYDPI-Android.apk)** dosyasını telefonuna indir ve aç.
2. Telefon izin isterse bu kurulum için aç, **Yükle**'ye dokun.
3. EMYDPI'yi aç, uygulamalarını seç, **Başlat**'a dokun ve VPN iznini onayla.
4. Discord'u veya Roblox'u tamamen kapatıp yeniden aç.

Ayrıntılar, otomatik başlatma ve telefon sorunları: **[Android rehberi](../android/KURULUM.md)**

## Linux

**Gereken:** systemd kullanan bir dağıtım (Ubuntu, Debian, Linux Mint, Fedora, Arch, Manjaro gibi) ve Python 3. Başka paket, sürücü veya derleme gerekmez.

### 1. Hazırlık

Terminali aç (çoğu masaüstünde Ctrl+Alt+T). Python 3 çoğu dağıtımda kurulu gelir, şu komutla bak:

```bash
python3 --version
```

"komut bulunamadı" derse kur:

| Dağıtım | Komut |
| --- | --- |
| Ubuntu, Debian, Linux Mint, Pop!_OS | `sudo apt update && sudo apt install -y python3 curl` |
| Fedora | `sudo dnf install -y python3 curl` |
| Arch, Manjaro, EndeavourOS | `sudo pacman -S --needed python curl` |
| openSUSE | `sudo zypper install -y python3 curl` |

### 2. İndir ve kur

Bu dört satırı sırayla terminale yapıştır:

```bash
curl -fLO https://github.com/yigitislamoglu/EMYDPI/releases/latest/download/EMYDPI-Linux.tar.gz
tar xzf EMYDPI-Linux.tar.gz
cd linux
sudo bash emydpi.sh install
```

`sudo` parolanı sorar. Yazarken ekranda görünmez, yazıp Enter'a bas. Sonunda şu satırı görmelisin:

```text
[+] systemd servisi (emydpi.service) kuruldu ve çalışıyor. Bilgisayar açılışında kendiliğinden başlar.
```

Discord ve Roblox seçili gelir. Farklı bir seçim için kurulum komutunu şöyle yaz:

```bash
sudo bash emydpi.sh install --services Discord,Roblox,Wattpad
sudo bash emydpi.sh install --services Discord
```

### 3. Uygulamayı yeniden aç

Discord'u, Roblox'u veya tarayıcını **tamamen** kapatıp yeniden aç. Discord simge durumunda çalışmaya devam ediyorsa tepsi simgesinden **Quit** de.

### 4. Çalıştığını kontrol et

```bash
./emydpi.sh status
```

Şuna benzer bir çıktı görmelisin:

```text
  /etc/hosts : aktif
  Servis     : active
```

Discord yine açılmıyorsa hattında çalışan yöntemi buldur, sonra Discord'u yeniden aç:

```bash
./emydpi.sh test
```

### Komutlar

Komutları indirdiğin `linux` klasörünün içinde çalıştır.

| Ne yapmak istiyorsun? | Komut |
| --- | --- |
| Çalışıyor mu bakmak | `./emydpi.sh status` |
| Hattında çalışan yöntemi bulmak | `./emydpi.sh test` |
| Son kayıtları görmek | `./emydpi.sh log` |
| Durdurmak veya başlatmak | `sudo bash emydpi.sh stop` · `sudo bash emydpi.sh start` |
| Başka bir site eklemek | `sudo bash emydpi.sh sites add ornek.com` |
| Eklediğin siteleri görmek | `./emydpi.sh sites` |
| Bir siteyi kapatmak, açmak, çıkarmak | `sudo bash emydpi.sh sites disable ornek.com` · `enable` · `remove` |
| Güncellemek | Yeni paketi indirip 2. adımı tekrarla |
| Kaldırmak | `sudo bash emydpi.sh uninstall` |

Hiçbir şey yazmadan `./emydpi.sh` çalıştırırsan numaralı bir menü açılır.

### Kurulum bilgisayarında neyi değiştirir?

- Programı `/opt/emydpi/emydpi.py` konumuna kopyalar.
- `/etc/hosts` dosyasına yalnızca seçtiğin servislerin adreslerini, işaretli bir blok içinde ekler. Dosyanın geri kalanına dokunmaz.
- `emydpi.service` adında bir systemd servisi kurar. Servis yalnızca bilgisayarın içinde (`127.0.0.1:443`) dinler.

Site eklediysen listen `/opt/emydpi/emydpi-sites.txt` dosyasında durur. `/etc/hosts` joker desteklemediği için yalnızca sitenin kendisi ve `www` adresi yönlendirilir. `cdn.ornek.com` gibi alt adresleri ayrıca eklersin. Yalnızca adına göre engellenen siteler açılır.

Sistem DNS ayarın, güvenlik duvarın ve diğer sitelerin trafiği değişmez. **Kaldır** komutu bu üçünü de geri alır.

EMYDPI durdurulduğunda `/etc/hosts` kayıtları yerinde kalır, bu yüzden seçili servisler bağlanamaz. Tekrar açmak için başlat, tamamen bırakmak için kaldır.

Kurulum hata verirse: [Sorun çözme → Linux](SORUN-COZME.md#linux)

## macOS

**Gereken:** macOS 13 Ventura veya üzeri. Beta sürümdür, Discord ve Roblox desteklenir.

1. **Apple menüsü → Bu Mac Hakkında** ekranından işlemcine bak.
   - Apple M serisi: **[EMYDPI-macOS-arm64.dmg](https://github.com/yigitislamoglu/EMYDPI/releases/download/macos-2.4.0-beta.1/EMYDPI-macOS-arm64.dmg)**
   - Intel: **[EMYDPI-macOS-x86_64.dmg](https://github.com/yigitislamoglu/EMYDPI/releases/download/macos-2.4.0-beta.1/EMYDPI-macOS-x86_64.dmg)**
2. DMG'yi aç, **EMYDPI**'yi **Uygulamalar** klasörüne sürükle ve oradan aç.
3. **Bağlantı** ekranında Discord veya Roblox'u seç, **Otomatik** ile **Başlat**'a bas ve yönetici onayını ver.
4. **Çalışıyor** yazınca Discord'u veya Roblox'u kapatıp yeniden aç.

**macOS açmayı engellerse:** Uygulamada Apple'ın ücretli imzası ve onayı yok. Dosyayı yukarıdaki bağlantıdan indirdiysen **Sistem Ayarları → Gizlilik ve Güvenlik** bölümündeki **Yine de Aç** seçeneğini kullanabilirsin. Kaynağından emin değilsen açma, sistem korumasını da kapatma.

EMYDPI, Mac'te uygulama açık kaldığı sürece çalışır. **Kaldırmak için** önce **Durdur**'a bas, menü çubuğundan çık, uygulamayı Çöp Sepeti'ne taşı. Ayrıntılar: [macOS sayfası](../macos/README.md)

## Dosyanın gerçek olduğunu kontrol et

İndirdiğin dosyanın değiştirilmediğini görmek istersen, Windows'ta dosyanın bulunduğu klasörde PowerShell açıp şunu çalıştır:

```powershell
Get-FileHash .\EMYDPI.zip -Algorithm SHA256
```

Çıkan değer, [sürüm sayfasındaki](https://github.com/yigitislamoglu/EMYDPI/releases/latest) `SHA256SUMS.txt` dosyasında yazanla aynı olmalı. Büyük küçük harf fark etmez. Farklıysa dosyayı sil. Paketin bu depodaki koddan üretildiğini görmek için: [Paketi doğrula](DOGRULAMA.md)
