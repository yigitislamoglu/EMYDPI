# EMYDPI Android (Beta)

Root gerektirmeden, uzak VPN sunucusu kullanmadan yalnızca seçtiğin uygulamaların (**Discord**, **Roblox**, isteğe bağlı tarayıcılar) trafiğini yerel DPI/DNS atlatmadan geçiren açık kaynak Android uygulaması.

## Özellikler
- **Sadece seçili uygulamalar (`VpnService.addAllowedApplication`):** Bankacılık, YouTube, WhatsApp ve oyun pingine dokunmaz.
- **Uzak VPN sunucusu yok:** Trafik telefonun içinde yerel olarak işlenir ve doğrudan Discord/Roblox'a gider.
- **19 DPI atlatma yöntemi:** Windows/Linux sürümüyle aynı 19 yöntem (`splitsni`, `split2`, `tlsrec`, `tlsrecmid`, `tlsrec2`, `oob2`, `oob`, `oobmid`, `oobdis`, `disoob`, `disoobsni`, `splitdis`, `oobtls`, `disordersni`, `disordertls`, `disorder`, `recfrag`, `multi`, `frag`).
- **9 şifreli DNS (DoH + Quad9 9953):** Operatör DNS zehirlemesini aşar.
- **Discord sesli sohbet & Roblox UDP desteği:** `hev-socks5-tunnel` + RFC 1928 `UDP ASSOCIATE`.
- **Gereksinim:** Android 10+ (API 29+, `arm64-v8a` ve `armeabi-v7a`).

## Kendin Derleme
```bash
cd android
mkdir -p app/libs
curl -fsSL -o app/libs/hev-socks5-tunnel.aar \
  https://github.com/heiher/hev-socks5-tunnel/releases/download/2.21.0/hev-socks5-tunnel.aar
gradle assembleRelease
```
APK çıktısı: `android/app/build/outputs/apk/release/app-release.apk`
