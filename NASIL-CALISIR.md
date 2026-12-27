# EMYDPI nasıl çalışır?

Bu doküman EMYDPI'nin arka planda tam olarak ne yaptığını adım adım anlatır. Kısa özet için
[README](README.md)'ye, kurulum için [kurulum rehberine](docs/KURULUM.md) bakabilirsin.

- [1. Engel nasıl uygulanıyor?](#1-engel-nasıl-uygulanıyor)
- [2. EMYDPI engeli nasıl aşıyor?](#2-emydpi-engeli-nasıl-aşıyor)
- [3. Bir bağlantının yolculuğu](#3-bir-bağlantının-yolculuğu)
- [4. Kurulumda ne oluyor?](#4-kurulumda-ne-oluyor)
- [5. Bilgisayar açıldığında ne oluyor?](#5-bilgisayar-açıldığında-ne-oluyor)
- [6. Bellek kullanımını nasıl kontrol ederim?](#6-bellek-kullanımını-nasıl-kontrol-ederim)
- [7. Güvenlik: ne yapar, ne yapmaz?](#7-güvenlik-ne-yapar-ne-yapmaz)

---

## 1. Engel nasıl uygulanıyor?

Bir uygulama HTTPS ile bir sunucuya bağlanırken önce bir **TLS el sıkışması** yapılır. Bu el sıkışmanın ilk
paketi olan **ClientHello**, bağlanılmak istenen sitenin adını **SNI** (Server Name Indication) alanında
**şifrelenmemiş** olarak taşır:

```
TLS ClientHello
 ├─ Sürüm, rastgele sayı, şifreleme listesi ...
 └─ Uzantılar
     └─ server_name (SNI): "discord.com"   ← açık metin
```

Operatörün **DPI** (Derin Paket İnceleme) cihazı bu paketi okur. SNI alanında yasaklı bir ad görürse
(`discord.com`, `roblox.com` ...) bağlantıyı düşürür. Uygulama sonsuza kadar yanıt bekler.

Bunu EMYDPI geliştirilirken yaptığımız testlerle doğruladık:

| Test | Sonuç |
|---|---|
| Discord IP'sine `discord.com` adıyla bağlan | ❌ zaman aşımı |
| **Aynı IP'ye** başka bir adla bağlan | ✅ bağlanıyor |
| Başka bir IP'ye `discord.com` adıyla bağlan | ❌ zaman aşımı |

Yani engel **IP'ye göre değil, paketteki ada göre** uygulanıyor. Discord'da buna ek olarak operatör DNS'i yanlış
adres döndürüyor; Roblox'ta DNS doğru, sadece SNI engeli var.

## 2. EMYDPI engeli nasıl aşıyor?

DPI cihazları saniyede milyonlarca paketi incelemek zorunda oldukları için her bağlantının tamamını yeniden
birleştirip çözümleyemezler; genelde ilk paketi hızlıca tarayıp karar verirler. EMYDPI bundan faydalanır.

ClientHello'yu **SNI adının tam ortasından ikiye böler** ve iki ayrı **TLS kaydı** olarak, iki ayrı TCP paketiyle
gönderir:

```
Normal:     [ TLS kaydı: ...server_name="discord.com"... ]          → DPI "discord.com" görür → keser

EMYDPI:     [ TLS kaydı 1: ...server_name="d ]                      → DPI: tam ad yok
            [ TLS kaydı 2: iscord.com"...    ]                      → DPI: tam ad yok → geçirir
```

TLS standardı (RFC 8446) bir el sıkışma mesajının birden fazla kayda bölünmesine izin verir. Bu yüzden Discord ve
Roblox sunucuları iki parçayı sorunsuz birleştirir ve bağlantı normal şekilde kurulur. DPI cihazı ise iki parçanın
hiçbirinde tam adı göremez.

Bu yöntem testlerde **~250 ms**'de bağlantı kurdu. Bu, normal bir bağlantıyla aynı süre.

### Farklı operatörler: 19 yöntem ve otomatik mod

Her operatör farklı bir DPI cihazı kullanabilir. Bu yüzden EMYDPI'de 19 yöntem vardır. Hepsi aynı dört fikrin
birleşimidir:

| Grup | Yöntemler | Paket nasıl gönderilir |
|---|---|---|
| TCP bölme | `splitsni`, `split2`, `frag` | ClientHello birden fazla TCP parçasına bölünür |
| TLS kaydı bölme | `tlsrec`, `tlsrecmid`, `tlsrec2`, `recfrag`, `multi` | Site adı birden fazla TLS kaydına dağıtılır |
| Acil veri (OOB) | `oob`, `oob2`, `oobmid`, `oobtls`, `oobdis`, `disoob`, `disoobsni` | Araya sunucunun atladığı 1 bayt TCP acil verisi girer |
| Ters sıra | `disorder`, `disordersni`, `disordertls`, `splitdis` | İlk parça kısa ömürlü (TTL=1) gönderilir, işletim sistemi onu sonradan yeniden yollar |

**Otomatik mod** (varsayılan):

1. Başlangıçta kayıtlı yöntemi dener. Çalışıyorsa değiştirmez.
2. Çalışmıyorsa tüm yöntemleri aynı anda dener ve sertifikası doğrulanmış bağlantı kurabilenlerden uygun olanı kaydeder.
3. Çalışma sırasında bir yöntem engellenirse aynı bağlantıyı sıradaki yöntemle tekrar dener.

### Discord güncelleme köprüsü

Discord'un güncelleyicisi TLS 1.2 kullanır. TLS 1.2'de sunucunun sertifikası açık metin gelir. Bazı hatlardan gelen
raporlarda TLS 1.2 bağlantıları bu aşamada kesiliyor, aynı adrese TLS 1.3 ile bağlanılabiliyor. ClientHello'yu bölmek
bu durumda yetmez, çünkü kesilen kısım sunucunun cevabıdır.

EMYDPI bunun için yalnızca `127.0.0.1:44380` adresinde dinleyen küçük bir köprü açar:

```
Discord güncelleyici  →  127.0.0.1:44380 (köprü)  →  TLS 1.3  →  updates.discord.com / *.dl2.discordapp.net
```

- Köprü yalnızca Discord'un güncelleme listesine ve paket sunucularına gider, başka adresi reddeder.
- Sunucunun sertifikasını, adını ve imzasını doğrular. Geçmezse dosyayı vermez.
- Bilgisayarına sertifika kurmaz.
- Adres, Discord'un kendi ayar dosyalarına yazılır: `settings.json` (`NEW_UPDATE_ENDPOINT`) ve
  `launcher_settings.toml` (`new_update_endpoint`). Durdurunca veya kaldırınca geri alınır. Kendin bir adres
  yazdıysan ona dokunulmaz.
- Windows 11 kendi TLS altyapısını, Windows 10 ise EMYDPI'nin Windows CNG ile çalışan TLS 1.3 istemcisini kullanır.

**İnternet kesintisi DPI ile karıştırılmaz.** Sunucuya TCP bağlantısı hiç kurulamıyorsa sorun yöntemde değil
ağdadır. Bu durumda proxy yöntem değiştirmez. Wi-Fi değişimi, modem yeniden başlaması gibi ağ değişiklikleri
algılanır ve öğrenilenler yenilenir.

**Cloudflare öncelikli şifreli DNS (NRPT + DoH):** Kurulum, Windows'un NRPT özelliğiyle yalnızca seçilen servislerin (Discord, Roblox, Wattpad, Steam, Epic)
DNS sorgularını EMYDPI'nin yerel DNS sunucusuna (`127.53.53.53`) yönlendirir; sistemin genel DNS ayarına ve diğer
sitelere dokunmaz. Gerçek IP'ler **7 DoH ve 2 UDP** sunucusundan çözülür: Cloudflare (`1.1.1.1`, `1.0.0.1`,
`162.159.36.1`, `162.159.46.1`), Google (`8.8.8.8`, `8.8.4.4`), AdGuard (`94.140.14.140`) ve Quad9 (şifresiz UDP, `9.9.9.10:9953`,
`149.112.112.10:9953`). Vodafone gibi hatlarda `1.1.1.1` veya AdGuard engellense bile otomatik yedeğe geçer. Bulunan
IP'ler `emydpi-dns.txt` dosyasına önbelleklenir.

**Özel alan adları (`-CustomDomains`):** Panelden veya komut satırından girilen liste her zaman etkindir; ayrı bir anahtar yoktur. `hosts` dosyasına alan adının kendisi ve `www.` biçimi (`127.0.0.1`), NRPT'ye alan adının kendisi ve `.alanadi` biçimi (`DisplayName: EMYDPI:ozel`) eklenir; proxy izin listesine girer. Ayar `service.conf` dosyasındaki `custom=` satırında saklanır. Yalnızca HTTPS/443 (TCP) kapsanır; HTTP/80 ve UDP kapsam dışıdır. Tarayıcı kendi DoH/Şifreli DNS ayarını kullanıyorsa NRPT devre dışı kalır: alan adı ve `www.` hosts üzerinden yine açılır, diğer alt alanlar için tarayıcıda Güvenli DNS kapatılmalı veya sistem DNS'i kullanılmalıdır.

**Otomatik kaynak keşfi**

Listeyi değiştirip uyguladığında veya toplu yenilemeyi seçtiğinde EMYDPI her sitenin ana sayfasını çerez göndermeden okur. Tek site yenilemede yalnızca seçtiğin siteye bağlanır. Bulduğu kaynakları ilgili siteyle eşleştirerek yerel yapılandırmanın `cdn=` satırında saklar. Bir site yanıt vermezse önceki kayıtlarını korur. Sayfa açıldıktan sonra JavaScript ile üretilen bağlantılar bulunamayabilir.

**Güvenlik:** Proxy seçili servislere, elle eklenen alan adları ile alt alanlarına ve otomatik bulunan kaynakların tam sunucu adlarına izin verir.
DNS cevabında yerel/özel ağ adresi (`10.x`, `192.168.x`, `127.x` vb.) gelirse kabul etmez.

### Neden diğer DPI araçlarıyla birlikte çalışmaz?

GoodbyeDPI ve zapret, WinDivert sürücüsüyle ağ kartından geçen paketleri yakalayıp değiştirir. EMYDPI'nin bölüp
gönderdiği paketler de o sürücüden geçer ve ikinci kez değiştirilir. Sonuç bozuk paketler ve kopan bağlantılardır.
Başka araçların `hosts` dosyasına eklediği Discord satırları da EMYDPI'nin yönlendirmesini ezer.

Bu yüzden `Kur / Onar` kurulumdan önce GoodbyeDPI, zapret (`winws`), DPIscord, SpoofDPI, ByeDPI, GreenTunnel,
PowerTunnel ve çalışan WinDivert sürücülerini arar. Bulursa uyarır ve onay verirsen durdurup otomatik başlamalarını
kapatır. `hosts` içindeki eski Discord/Roblox satırlarını da temizler (önce yedek alınır).

### Neden hosts + yerel proxy?

Paketi bölebilmek için bağlantının bir şekilde bizim elimizden geçmesi gerekiyor. Bunun iki yolu var:

| Yöntem | Kullanan | Dezavantajı |
|---|---|---|
| Ağ sürücüsü (WinDivert) ile tüm trafiği yakalamak | GoodbyeDPI, zapret | Sürücü kurulur, sistemin **tüm** trafiği incelenir |
| Uygulamaya DLL enjekte edip proxy'ye zorlamak | DPIscord | Uygulama dosyalarına müdahale edilir, sadece tek uygulama |
| **hosts ile sadece hedef adları yerel proxy'ye yönlendirmek** | **EMYDPI** | 443 portu boş olmalı |

EMYDPI üçüncü yolu seçer: Windows'un kendi `hosts` dosyası, **sadece** listedeki alan adlarını `127.0.0.1`'e
(bilgisayarın kendisine) yönlendirir. Böylece Discord, Roblox, tarayıcı ve güncelleyiciler gibi o adlara giden
**her program** otomatik olarak proxy'den geçer, başka hiçbir trafik geçmez.

## 3. Bir bağlantının yolculuğu

Discord açılıp `gateway.discord.gg` adresine bağlanmak istediğinde:

```
1. Discord       "gateway.discord.gg nerede?"
2. Windows       hosts dosyasına bakar → 127.0.0.1
3. Discord       127.0.0.1:443'e bağlanır, ClientHello gönderir
4. EMYDPI proxy  ClientHello'yu okur, SNI = "gateway.discord.gg"
5. EMYDPI proxy  Gerçek IP'yi sorar → https://1.1.1.1/dns-query (şifreli DNS)
                 → 162.159.130.234  (DNS kaydının süresi kadar önbellekte tutulur)
6. EMYDPI proxy  162.159.130.234:443'e bağlanır
7. EMYDPI proxy  ClientHello'yu öğrenilmiş yöntemle bölüp gönderir  ← DPI'nin atlatıldığı an
                 (cevap gelmezse sıradaki yöntemle tekrar dener)
8. Sonrası       Proxy iki taraf arasında baytları olduğu gibi aktarır.
                 Şifreli trafiği çözemez, okumaz, değiştirmez.
```

Proxy logunda (arayüzde **Günlük** sayfasında) bu şöyle görünür:

```
21:19:41 [+] Discord: discord.com bağlandı · oob2 · 138 ms
21:20:58 [+] Discord: media.discordapp.net bağlandı · oob2 · 146 ms
21:25:08 [+] Discord: gateway.discord.gg bağlandı · oob2 · 138 ms
```

> **Neden sertifika hatası olmuyor?** Proxy TLS'i sonlandırmaz, yani araya girip kendi sertifikasını sunmaz.
> Şifreleme doğrudan Discord/Roblox/Wattpad/Steam/Epic sunucusu ile senin uygulaman arasında kurulur, proxy sadece "kablo" görevi
> görür. Bu yüzden sertifika kurmaya gerek yoktur ve proxy trafiğin içeriğini göremez.

## 4. Kurulumda ne oluyor?

`Kur / Onar` sırasıyla şunları yapar:

0. **Ön kontroller:** Windows sürümü (10 1809+ / 11), PowerShell kısıtlaması, çakışan DPI programları
   (GoodbyeDPI, zapret vb.) ve 443 portunun boş olup olmadığı kontrol edilir. Sorun varsa Türkçe açıklamayla durur.
1. **Windows hizmeti:** Ürün dosyaları `C:\Program Files\EMYDPI` klasörüne kurulur.
   Proxy, otomatik başlayan `EMYDPIProxy` hizmeti olarak `LocalService` hesabıyla çalışır.
   Hizmet başlatılamazsa önceki kurulum geri yüklenmeye çalışılır.
2. **hosts dosyası:** İlk değişiklikten önce yedek alınır (`hosts.emydpi.bak`). Ardından şu blok eklenir:
   ```
   # >>> EMYDPI BASLANGIC (otomatik - elle duzenlemeyin)
   # Servisler: Discord,Roblox,Wattpad,Steam,Epic
   127.0.0.1	discord.com
   127.0.0.1	gateway.discord.gg
   ...
   # <<< EMYDPI BITIS
   ```
   Özel alan adı listesi doluysa aynı bloğa her alan adı için `127.0.0.1	ornek.com` ve `127.0.0.1	www.ornek.com` satırları da eklenir.
   Başka araçlardan kalmış aynı alan adlarına ait satırlar silinir; dosyanın geri kalanına dokunulmaz. Blok zaten
   doğruysa dosya hiç yazılmaz.
3. **DNS ve tepsi:** Seçilen servisler için NRPT kuralları eklenir; özel alan adları da `EMYDPI:ozel` görünen adıyla hem `alanadi` hem `.alanadi` olarak eklenir. Ayrı bir `EMYDPI Tray` görevi,
   oturum açıldığında yalnızca bildirim alanı simgesini başlatır. Hizmetin çalışması bu göreve bağlı değildir.
4. DNS önbelleği temizlenir ve seçili uygulamalar yeniden açılır.

Hizmetin ve yönlendirmelerin kurulumu yönetici izni gerektirir. Proxy, yönetici hesabıyla çalışmaz.

`Kaldır` yönlendirmeleri temizler, ardından hizmeti ve tepsi görevini kaldırır. Yönlendirmeler temizlenemezse hizmet korunur.

## 5. Bilgisayar açıldığında ne oluyor?

1. Windows, `EMYDPIProxy` hizmetini otomatik başlatır. Hizmet oturum açılmadan da çalışabilir.
2. Proxy `127.0.0.1:443` üzerinde, yerel DNS ise `127.53.53.53:53` üzerinde dinler.
3. Oturum açıldığında görev zamanlayıcı tepsi simgesini başlatır. Simgeye çift tıklamak arayüzü açar.

Windows simgeyi gizli simgeler menüsüne alabilir. Arayüzü veya simgeyi kapatmak hizmeti durdurmaz.

## 6. Bellek kullanımını nasıl kontrol ederim?

Windows’ta arayüz PowerShell ile, proxy ve tepsi ise ayrı `emy-service.exe` işlemleriyle çalışır. Bağlantı testinde geçici bir işlem açılır.

Görev Yöneticisi → Ayrıntılar ekranında **Komut satırı** sütunuyla `--tray` simge işlemini ayırt edebilirsin. Hizmetler sekmesinde `EMYDPIProxy` durumuna bakabilirsin.

- Belleği karşılaştırırken her ölçümde aynı sütunu kullan. Çalışma kümesi (WS) fiziksel bellekteki sayfaları, özel baytlar (Private Bytes) işlem için ayrılan özel belleği gösterir. Bu iki değer toplanmaz.
- Bellek sürekli artıyorsa işlem adını, sürümü, arayüz açıkken ve kapatıldıktan birkaç dakika sonraki değerleri bildir. Komut satırını paylaşmana gerek yok.

## 7. Güvenlik: ne yapar, ne yapmaz?

**Yapar:**

- `hosts` dosyasına sadece listedeki alan adları için `127.0.0.1` satırları ve Windows DNS istemcisine sadece bu servisler ile özel alan adları için NRPT kuralı (`127.53.53.53`) ekler. Özel alan adı listesi doluysa hosts'a alan adı + `www.`, NRPT'ye `alanadi` + `.alanadi` (`EMYDPI:ozel`) eklenir.
- Discord seçiliyse güncelleme adresini Discord'un `settings.json` ve `launcher_settings.toml` ayar dosyalarına yazar.
- Gerçek IP adreslerini öğrenmek için Cloudflare, Google, AdGuard üzerinden DoH veya Quad9 üzerinden UDP sunucularına sorgu gönderir.
  Sorguda sadece alan adı bulunur (ör. `discord.com`).
- Arayüz açıldığında yeni sürüm olup olmadığını göstermek için GitHub Releases API'sinden yalnızca son sürüm numarasını okur (kişisel veri veya cihaz bilgisi göndermez).
- Windows hizmeti `C:\Program Files\EMYDPI\Data` klasörüne `emydpi.log` (yaklaşık 512 KB), `emydpi-strategy.txt` ve `emydpi-dns.txt` yazar. Bağlantı testi ayrıca `emydpi-rapor.txt` oluşturabilir.
- Kurulumda GoodbyeDPI, zapret, SplitWire gibi çakışan programları **sadece sen onay verirsen** durdurur ve otomatik başlamalarını kapatır. Onları silmez.

**Yapmaz:**

- ❌ EMYDPI kendini otomatik güncellemez. Discord'un istediği güncelleme dosyalarını yalnızca Discord'a iletir.
- ❌ Mesaj, ses ve giriş trafiğini çözmez, okumaz, kaydetmez. Yalnızca Discord güncelleme dosyaları köprüden açık hâlde geçer.
- ❌ Sürücü kurmaz, DLL enjekte etmez, Discord, Roblox, Wattpad, Steam veya Epic Games program dosyalarını değiştirmez.
- ❌ Kurulum genel DNS ayarını korur. Cloudflare sistem DNS seçeneğini Ayarlar’dan ayrıca açabilirsin.
- ❌ Kullanım istatistiği toplamaz ve telemetri göndermez.
- ❌ Yönetici yetkisiyle sürekli çalışmaz (sadece kurulum/kaldırma anında).

Windows kaynak kodunun tamamı pakettedir, istersen her satırını okuyabilirsin:
[`EMYDPI.bat`](EMYDPI.bat) · [`emydpi-gui.ps1`](emydpi-gui.ps1) · [`emydpi.ps1`](emydpi.ps1) · [`emydpi-proxy.ps1`](emydpi-proxy.ps1) ·
[`emydpi-proxy.cs`](emydpi-proxy.cs) · [`emydpi-service.cs`](emydpi-service.cs) · [`emydpi-service-install.ps1`](emydpi-service-install.ps1)

Pakette `.exe` yoktur. Windows hizmeti olarak çalışan `emy-service.exe`, kurulumda `emydpi-proxy.cs` ve `emydpi-service.cs`
dosyalarından Windows'un kendi .NET derleyicisiyle bilgisayarında oluşturulur.

Paketi doğrulamak için dosyanın SHA-256 değerini sürümdeki `SHA256SUMS.txt` ile karşılaştır.
