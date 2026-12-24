# Kurulum rehberi

- [Windows](#windows)
- [Android](#android)
- [Linux](#linux)
- [macOS](#macos)
- [Dosyanın gerçek olduğunu kontrol et](#dosyanın-gerçek-olduğunu-kontrol-et)

Takılırsan: [Sorun çözme](SORUN-COZME.md)

## Windows

**Gereken:** 64 bit Windows 10 (1809 veya üzeri) ya da Windows 11, yönetici izni.

1. **[EMYDPI.zip](https://github.com/yigitislamoglu/EMYDPI/releases/latest/download/EMYDPI.zip)** dosyasını indir.
2. Dosyaya sağ tıkla, **Tümünü ayıkla** de ve silmeyeceğin bir klasör seç. Zip'in içinden çalıştırma.
3. Klasördeki **EMYDPI.bat** dosyasını aç, Windows izin isterse **Evet** de.
4. **Kur**'a bas ve bitmesini bekle.
5. Discord veya Roblox açıksa kapatıp yeniden aç.

Discord ve Roblox hazır seçili gelir. Wattpad'i eklemek veya birini kapatmak için paneldeki anahtarı değiştirip **Uygula**'ya bas.

**Pakette `.exe` yok**, hepsi okunabilir metin dosyası. EMYDPI'nin Windows hizmeti kurulum sırasında bu dosyalardan senin bilgisayarında oluşturulur ve `C:\Program Files\EMYDPI` klasörüne konur.

### "Windows kişisel bilgisayarınızı korudu" yazarsa

Windows, internetten indirilen ve tanımadığı dosyalarda bunu gösterir. Dosyayı bu sayfadaki bağlantıdan indirdiysen **Ek bilgi → Yine de çalıştır** ile devam edebilirsin. Emin değilsen önce [dosyayı kontrol et](#dosyanın-gerçek-olduğunu-kontrol-et).

### Sonrasında

- **Paneli açmak:** **EMYDPI.bat** dosyasını aç.
- **Panel kapalıyken de çalışır.** Bilgisayar açılınca kendiliğinden başlar.
- **Güncellemek:** Yeni zip'i ayrı bir klasöre çıkar, **EMYDPI.bat**'ı açıp **Onar**'a bas. Ayarların korunur.
- **Kaldırmak:** Panelde **Ayarlar → Bakım → EMYDPI'yi kaldır**'a bas, sonra klasörü sil. Yönlendirmeler ve Discord ayarı da geri alınır.

**2.6.1'i `EMYDPI-Kurulum.exe` ile kurduysan** önce Windows **Ayarlar → Uygulamalar → Yüklü uygulamalar → EMYDPI → Kaldır** ile kaldır, sonra yukarıdaki adımları uygula.

## Android

**Gereken:** Android 10 veya üzeri. Root gerekmez.

1. **[EMYDPI-Android.apk](https://github.com/yigitislamoglu/EMYDPI/releases/download/android-3.0.0-beta.2/EMYDPI-Android.apk)** dosyasını telefonuna indir ve aç.
2. Telefon izin isterse bu kurulum için aç, **Yükle**'ye dokun.
3. EMYDPI'yi aç, uygulamalarını seç, **Başlat**'a dokun ve VPN iznini onayla.
4. Discord'u veya Roblox'u tamamen kapatıp yeniden aç.

Ayrıntılar, otomatik başlatma ve telefon sorunları: **[Android rehberi](../android/KURULUM.md)**

## Linux

**Gereken:** systemd kullanan bir dağıtım (Fedora, Ubuntu, Arch gibi) ve Python 3. Başka paket gerekmez.

1. Bu satırları terminale yapıştır:

   ```bash
   curl -fLO https://github.com/yigitislamoglu/EMYDPI/releases/latest/download/EMYDPI-Linux.tar.gz
   tar xzf EMYDPI-Linux.tar.gz
   cd linux
   sudo ./emydpi.sh install
   ```

2. Discord'u veya tarayıcını kapatıp yeniden aç.

Discord ve Roblox seçili gelir. Üçünü birden kurmak için:

```bash
sudo ./emydpi.sh install --services Discord,Roblox,Wattpad
```

| Ne yapmak istiyorsun? | Komut |
| --- | --- |
| Çalışıyor mu bakmak | `./emydpi.sh status` |
| Hattında çalışan yöntemi bulmak | `./emydpi.sh test` |
| Durdurmak veya başlatmak | `sudo ./emydpi.sh stop` · `sudo ./emydpi.sh start` |
| Güncellemek | Yeni paketi indirip kurulum adımlarını tekrarla |
| Kaldırmak | `sudo ./emydpi.sh uninstall` |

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

Çıkan değer, [sürüm sayfasındaki](https://github.com/yigitislamoglu/EMYDPI/releases/latest) `SHA256SUMS.txt` dosyasında yazanla aynı olmalı. Büyük küçük harf fark etmez. Farklıysa dosyayı sil.
