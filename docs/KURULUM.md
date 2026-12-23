# Kurulum rehberi

- [Windows](#windows)
- [Android](#android)
- [Linux](#linux)
- [macOS](#macos)
- [Dosyanın gerçek olduğunu kontrol et](#dosyanın-gerçek-olduğunu-kontrol-et)

Takılırsan: [Sorun çözme](SORUN-COZME.md)

## Windows

**Gereken:** 64 bit Windows 10 (1809 veya üzeri) ya da Windows 11, yönetici izni.

1. **[EMYDPI-Kurulum.exe](https://github.com/yigitislamoglu/EMYDPI/releases/latest/download/EMYDPI-Kurulum.exe)** dosyasını indir ve aç.
2. Windows izin isterse **Evet** de.
3. **İleri**, ardından **Kur**'a bas. Bitmesini bekle.
4. Discord veya Roblox açıksa kapatıp yeniden aç.

Discord ve Roblox hazır seçili gelir. Wattpad'i eklemek veya birini kapatmak için paneldeki anahtarı değiştirip **Uygula**'ya bas.

### "Windows kişisel bilgisayarınızı korudu" yazarsa

EMYDPI'nin ücretli imza sertifikası yok, bu yüzden Windows onu tanımadığını söyler. Dosyayı bu sayfadaki bağlantıdan indirdiysen **Ek bilgi → Yine de çalıştır** ile devam edebilirsin. Emin değilsen önce [dosyayı kontrol et](#dosyanın-gerçek-olduğunu-kontrol-et).

### Sonrasında

- **Paneli açmak:** Başlat menüsüne `EMYDPI` yaz.
- **Panel kapalıyken de çalışır.** Bilgisayar açılınca kendiliğinden başlar.
- **Güncellemek:** Yeni kurulum dosyasını indirip aç. Eskisini kaldırman gerekmez, ayarların korunur.
- **Kaldırmak:** Windows **Ayarlar → Uygulamalar → Yüklü uygulamalar → EMYDPI → Kaldır**. Yönlendirmeler ve Discord ayarı da geri alınır.

<details>
<summary><b>Kurulum programı olmadan (ZIP)</b></summary>

1. [EMYDPI.zip](https://github.com/yigitislamoglu/EMYDPI/releases/latest/download/EMYDPI.zip) dosyasını kalıcı bir klasöre çıkar. Zip'in içinden çalıştırma.
2. **EMYDPI.bat** dosyasını aç, yönetici iznini onayla.
3. Servisleri seç, **Kur**'a bas.

Güncellerken yeni zip'i ayrı bir klasöre çıkarıp **Onar**'a bas. Kaldırmak için paneldeki **Ayarlar → Bakım → EMYDPI'yi kaldır** seçeneğini kullan, sonra klasörü sil.

</details>

## Android

**Gereken:** Android 10 veya üzeri. Root gerekmez.

1. **[EMYDPI-Android.apk](https://github.com/yigitislamoglu/EMYDPI/releases/download/android-3.0.0-beta.2/EMYDPI-Android.apk)** dosyasını telefonuna indir ve aç.
2. Telefon izin isterse bu kurulum için aç, **Yükle**'ye dokun.
3. EMYDPI'yi aç, uygulamalarını seç, **Başlat**'a dokun ve VPN iznini onayla.
4. Discord'u veya Roblox'u tamamen kapatıp yeniden aç.

Ayrıntılar, otomatik başlatma ve telefon sorunları: **[Android rehberi](../android/KURULUM.md)**

## Linux

**Gereken:** systemd kullanan bir dağıtım ve Python 3. Bu satırları terminale yapıştır:

```bash
curl -fLO https://github.com/yigitislamoglu/EMYDPI/releases/latest/download/EMYDPI-Linux.tar.gz
tar xzf EMYDPI-Linux.tar.gz
cd linux
sudo ./emydpi.sh install
```

Diğer komutlar: [Linux sayfası](../linux/README.md)

## macOS

**Gereken:** macOS 13 veya üzeri. Beta sürümdür. İndirme ve kurulum: [macOS sayfası](../macos/README.md)

## Dosyanın gerçek olduğunu kontrol et

İndirdiğin dosyanın değiştirilmediğini görmek istersen, Windows'ta dosyanın bulunduğu klasörde PowerShell açıp şunu çalıştır:

```powershell
Get-FileHash .\EMYDPI-Kurulum.exe -Algorithm SHA256
```

Çıkan değer, [sürüm sayfasındaki](https://github.com/yigitislamoglu/EMYDPI/releases/latest) `SHA256SUMS.txt` dosyasında yazanla aynı olmalı. Büyük küçük harf fark etmez. Farklıysa dosyayı sil.

Kurulum programı GitHub'ın sunucularında, bu depodaki koddan derlenir. [GitHub CLI](https://cli.github.com) kullanıyorsan bunu da doğrulayabilirsin:

```powershell
gh attestation verify .\EMYDPI-Kurulum.exe -R yigitislamoglu/EMYDPI
```
