# EMYDPI Android

Discord, Roblox ve isteğe bağlı olarak tarayıcılar için yerel bağlantı aracı. Root gerekmez, uzak VPN sunucusu kullanılmaz.

> [!NOTE]
> Her telefon ve operatörde denenmedi. Sende çalışmazsa **Test → Bildir** ile haber ver.

## Kurulum

Adım adım anlatım ve sorun çözümleri: **[Kurulum rehberi](KURULUM.md)**

1. [Android sürümleri](https://github.com/yigitislamoglu/EMYDPI/releases?q=Android&expanded=true) sayfasından en yeni `EMYDPI-Android.apk` dosyasını indir.
2. Dosyayı aç. Android sorarsa tarayıcına veya dosya yöneticine bu kurulum için izin ver. Kurulum bitince izni geri kapatabilirsin.
3. EMYDPI'yi aç, uygulamalarını seç, **Başlat**'a dokun ve VPN iznini onayla.
4. Discord'u veya Roblox'u tamamen kapatıp yeniden aç.

**"Uygulama yüklenmedi" hatası:** `beta.1` farklı bir anahtarla imzalandı. Yeni sürümü kurmadan önce onu bir kez kaldır.

**Telefon açılınca başlasın:** **Ayarlar → Telefon açılınca başlat** anahtarını aç ve pil kısıtlamasını kaldır.

**Tek dokunuşla aç, kapat:** **Ayarlar → Bildirim paneline düğme ekle**.

**Yeni sürümler:** EMYDPI yeni sürüm çıkınca bildirim gönderir. GitHub'daki sürüm numarasına günde en fazla birkaç kez bakar, senin hakkında bilgi göndermez. **Ayarlar → Yeni sürüm çıkınca haber ver**'den kapatabilirsin.

## Bilmen gerekenler

- Android aynı anda tek VPN'e izin verir. Başka bir VPN kullanıyorsan önce kapat.
- Yalnızca seçtiğin uygulamalar EMYDPI'den geçer. Bankacılık ve diğer uygulamalar etkilenmez.
- Wi-Fi ile mobil veri arasında geçince yöntem yeniden kontrol edilir.
- Bağlanmıyorsa **Test** sekmesinde testi çalıştır ve **Bildir**'e dokun.

**Gereksinim:** Android 10 veya üzeri, ARM işlemci (`arm64-v8a` / `armeabi-v7a`).

## Kaynaktan derleme

JDK 17, Android SDK 35 ve Gradle 8.11.1 gerekir.

```bash
cd android
mkdir -p app/libs
curl -fsSL -o app/libs/hev-socks5-tunnel.aar \
  https://github.com/heiher/hev-socks5-tunnel/releases/download/2.21.0/hev-socks5-tunnel.aar
gradle assembleRelease
```

Çıktı: `app/build/outputs/apk/release/app-release.apk`
