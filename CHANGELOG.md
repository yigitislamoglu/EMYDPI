# Değişiklik Günlüğü

## [Android 3.1.1] - 2027-01-02

- **Bir adres açılmazsa sıradaki yöntem akılda kalır.** Önceden uygulama bir adreste geçemeyen yöntemleri her yeni bağlantıda baştan deniyordu. Discord açılıp Roblox'un açılmadığı hatlarda işe yarayan yönteme hiç sıra gelmeyebiliyordu. Artık geçemeyen yöntemler o adres için atlanır.
- **Bağlantı testi daha doğru.** Bir adres seçilen yöntemle açılmazsa test diğer yöntemleri de dener ve hangisinin çalıştığını rapora yazar.

## [Android 3.1.0] - 2027-01-01

- **Yeni tasarım.** Windows paneliyle aynı görünüm: siyah zemin, ortada güç düğmesi, **Neler açılsın?** listesi ve son olaylar.
- **Tüm siteler.** Açarsan telefonundaki tarayıcılarda girdiğin her site EMYDPI'den geçer. Kapalı gelir. `gov.tr` ve `edu.tr` adreslerine dokunulmaz.
- **Siteler sayfası ve hazır paketler.** Kendi siteni ekleyebilir, Wattpad, Steam, Epic Games, Imgur, Pastebin ve 4shared'ı tek dokunuşla ekleyebilirsin.
- **Paylaşım kodu.** Site listeni `EMY1-` koduyla gönderebilir, sana gelen kodu ekleyebilirsin. Kod Windows'takiyle aynıdır.
- **Ping testi.** Test sayfasında hattının gecikmesini ve dalgalanmasını ölçer.
- Seçmediğin adresler artık olduğu gibi iletilir.

## [3.0.1] - 2027-01-02

Windows:

- **Panel artık tek kopya açılır.** Panel açıkken simgeye ya da kısayola yeniden basınca ikinci bir panel ve ikinci bir Windows izin penceresi açılıyordu. Artık açık olan panel öne gelir.
- **Ping testi indirme sırasındaki paket kaybını da sonuca katar.** Kayıp ölçtüğü hâlde "Hattın iyi görünüyor" diyebiliyordu.
- **İngilizce panelde Son olaylar** Türkçe kalıyordu, çevrildi.

## [3.0.0] - 2027-01-01

Şimdiye kadarki en büyük güncelleme.

Windows, önemli düzeltme:

- **Şifreli DNS yalnızca tek sunucuyla çalışıyordu.** Arka plan hizmeti Cloudflare, Google ve AdGuard'a hiç bağlanamıyor, yalnızca Quad9'u kullanabiliyordu. Quad9'un da kapalı olduğu hatlarda EMYDPI adres bulamıyordu. Artık hepsi kullanılıyor. Operatörün tanınmaması da bundan kaynaklanıyordu.
- **Roblox Studio ve Creator sayfaları açılmıyordu, sorun bizdeydi.** Roblox'un farklı sunucuları aynı yerel adresi paylaşınca tarayıcı ve Studio isteği yanlış sunucuya gönderip 404 alıyordu. Artık her sunucunun kendi adresi var. (Windows ve Linux)
- **Roblox'ta ms yükselmesine yol açabilen bir hata düzeldi.** Roblox, yakın oyun sunucusunu bulmak için dünyadaki sunucularına bağlanıp süre ölçer. Bu bağlantılar EMYDPI'den geçince hepsi 11–26 ms görünüyordu, oyun uzak bir sunucuya düşebilirdi. Operatörün izin veriyorsa ölçüm artık doğrudan yapılır. (Windows, Linux'ta Ev Modu)
- **Kurulum, güncelleme ve onarım artık yarıda kalmaz.** Antivirüs programın dosyasını o an tutuyorsa EMYDPI 20 saniyeye kadar bekler. Yine olmazsa önceki sürümü geri koyar ve nedeni yazar. Önceden bu durumda EMYDPI kapalı kalabiliyordu. (#45, #47)
- Panel, güncel sürüm kuruluyken de "Güncelleme hazır" diyebiliyordu.

Windows, yenilikler:

- **Ev Modu: PS5, PS4, Xbox, iPhone, iPad ve TV.** Bu cihazlara EMYDPI kurulamaz. Ev Modunu açınca bilgisayarın onlar için geçit olur. Panelde cihazını seçersin, kurulum ve geri alma adımları senin adresinle yazılı gelir. Cihaz bağlanınca panel haber verir. Bilgisayar açık kaldığı sürece çalışır. [Ev Modu rehberi](docs/EV-MODU.md)
- **Tüm siteler.** Açınca tarayıcıda girdiğin her site EMYDPI'den geçer, tek tek eklemen gerekmez. Önce normal bağlanır, engel görürse yöntemleri dener ve sonucu bir gün hatırlar. Girdiğin sitelerin adı kaydedilmez. Kapalı gelir, **Durum** sayfasındaki **Neler açılsın?** listesinin başındadır. Açınca Discord, Roblox ve Wattpad de açılır.
- **Sorunumu çöz.** Yardım sayfasında neyin açılmadığını seç: EMYDPI sırayla bakar, takılan yeri söyler, düzeltme düğmesini gösterir ve sonra yeniden denetler. Olmazsa sıradaki adımı verir.
- **Yurt, okul ve otel Wi-Fi'ı.** Giriş sayfası doldurulmamışsa **Sorunumu çöz** bunu söyler ve sayfayı açar. Tüm siteler açıkken `gov.tr` ve `edu.tr` siteleri doğrudan açılır, yurdun giriş sayfası bozulmaz. [Yurtta çalışır mı?](docs/SORUN-COZME.md#yurt-ve-okul-interneti)
- **Ping testi.** Gecikmenin modemden mi, hattan mı, yoksa evdeki indirmeden mi geldiğini ve ne yapacağını söyler. En yakın Roblox bölgesini ve DNS hızını da gösterir. Wi-Fi'da güç tasarrufunu kapatan bir ayar da var.
- **Tek tıkla kurulum.** Yalnızca `EMYDPI-Kur.bat`'ı indirip açman yeter: paketi indirir, doğrular ve kurar.
- **Masaüstü ve Başlat menüsü kısayolu.** Paneli açmak için klasörü aramana gerek yok. Windows izni verilmezse panel sessizce kapanmaz, ne yapacağını yazar.
- **Kendini onarıyor.** Çalışan yöntem bozulursa EMYDPI diğerlerini dener, çalışanı kaydeder ve simgesinden haber verir. Ev, okul ve telefon interneti için çalışan yöntemi ayrı ayrı hatırlar.
- **En hızlı yöntemi seçiyor.** Bağlantı testi, çalışan ilk yöntem yerine çalışanların en hızlısını kaydeder.
- **Operatör tarifleri.** Hangi operatörde önce hangi yöntemin deneneceği [tarifler.txt](tarifler.txt) dosyasında durur ve yeni sürüm çıkmadan düzeltilebilir. Liste günde bir kez GitHub'dan okunur, senden veri gönderilmez. **Ayarlar → Genel**'den kapatılabilir.
- **Hazır paketler:** Steam, Epic Games, Imgur, Pastebin ve 4shared tek tıkla eklenir.
- **Resimleri gelmeyen site.** Sitenin satırındaki büyüteç, resim ve dosya sunucularından engelli olanları bulur ve eklemeyi sorar.
- **Site listeni paylaş.** Listeni kısa bir koda çevirip arkadaşına gönderebilirsin. Kodu ekleyen kişi önce hangi sitelerin geleceğini görür.
- **Discord ses testi.** Ses sunucularına ulaşılıyor mu, ağın ses bağlantısına izin veriyor mu ayrı ayrı söyler.
- **Discord'u kur.** Discord'u hiç indiremeyenler için resmî kurulum dosyasını indirir, imzasını doğrular ve açar.
- **Discord yeniden açılsın mı?** Kurduktan ya da başlattıktan sonra Discord'un kapanıp açılması artık bir ayar.
- **Simgeden yönet.** Bildirim alanındaki simgeye tıklayınca panel açılır. Sağ tıklayıp EMYDPI'yi açabilir, kapatabilir ya da onarabilirsin.
- **Haftalık özet.** Günlük sayfasında kaç bağlantı açıldığı ve kaç kez onarıldığı yazar. Yalnızca bilgisayarında durur.
- **Yeni panel ve yeni logo.** Siyah, beyaz ve gri düz tasarım, 4K ekranda net yazılar, üç adımlık ilk kurulum, altı vurgu rengi ve ekranın köşesinde duran küçük pencere.
- **İngilizce panel.** **Ayarlar → Görünüm**'den seçilir.
- **Tarayıcı eklentisi (isteğe bağlı).** Açılmayan sitede "EMYDPI'ye ekle" düğmesi. Chrome ve Edge. [Nasıl yüklenir?](docs/EKLENTI.md)
- **Ev Modu sağlamlaştı.** Cihazlar kullanırken bilgisayar uyumaz, bilgisayarın adresi değişirse haber verir, **Kontrol et** düğmesi cihazın yaşayacağı bağlantıyı bilgisayarda dener.
- Ev Modunu kapatırken, EMYDPI'yi durdururken veya kaldırırken panel, ayarladığın cihazları hatırlatır.
- Komut satırı: `emydpi.ps1 -Action install -Lan on|off -AppRestart on|off -Recipes on|off`, `-Action voice`, `-Action related -Site ornek.com`, `-Action share`, `-Action getdiscord`, `-Action install -AllSites on|off -Awake on|off -Desktop on|off -WifiBoost on|off`, `-Action ping`, `-Action solve -Problem discord|roblox|site|device`.

Linux:

- **Ev Modu:** `sudo ./emydpi.sh lan on`. Raspberry Pi gibi sürekli açık bir cihazda çalışırsa bilgisayarının açık kalması gerekmez. Ubuntu'da denendi, Raspberry Pi'de ve gerçek bir konsolla henüz denenmedi.
- Kısa sürede art arda site ekleyip çıkarınca arka plan servisi kapalı kalabiliyordu, düzeltildi. Düzeltme için `sudo ./emydpi.sh install` ile yeniden kur.

GitHub:

- [Durum sayfası](docs/DURUM.md): hangi operatörde çalıştığı, gönüllü bildirimlerle.
- Paketler artık GitHub Actions'ta bu koddan üretilir. [Nasıl doğrulanır?](docs/DOGRULAMA.md)

Bilinen sınırlar:

- **Tüm siteler**, Windows'un proxy ayarını kullanan programlarda çalışır: tarayıcıların çoğu buna dahildir, oyunlar değildir. Açıkken site adresleri şifreli DNS ile sorulur, DNS ile çalışan aile filtresi devre dışı kalır.
- EMYDPI oyun sunucusuna olan pingi düşüremez, oyun trafiği içinden geçmez.
- Ev Modu ve site ekleme yalnızca adına göre engellenen servisleri açar. Oyunların ve sesli sohbetin kendi (UDP) bağlantısı doğrudan gider.
- Ev Modunun menü adları üreticilerin sayfalarından derlendi, cihazında farklı yazabilir.

## [2.9.0] - 2026-12-31

Windows:

- **Panelden tek tıkla güncelleme.** Yeni sürüm çıkınca panelin üstünde bir düğme belirir. **Şimdi güncelle** dersen panel paketi GitHub'dan indirir, SHA-256 değerini doğrular, kurar ve kendini yeniden açar. Ayarların ve sitelerin korunur, Discord kapatılmaz. İstemezsen aynı sürümde kalırsın.
- İndirilen dosya doğrulanamazsa kurulmaz. Yeni sürüm kurulamazsa önceki sürüm geri yüklenir.
- Eski bir klasördeki **EMYDPI.bat** açılırsa artık kurulu olan yeni panel açılır.
- Yazı menüsüne **[U] Güncelle** eklendi.

## [2.8.0] - 2026-12-30

Büyük güncelleme. Kısa ve sade anlatımı: [2.8.0 sürüm notları](https://github.com/yigitislamoglu/EMYDPI/releases/tag/v2.8.0)

Windows:

- **Kendi siteni ekleyebilirsin.** Paneldeki yeni **Siteler** sayfasına adresi yaz, **Ekle**'ye bas. Site, Discord ve Roblox ile aynı yoldan açılır. İstediğin zaman kapatabilir ya da listeden çıkarabilirsin. En fazla 50 site eklenir.
- **"Bu site neden açılmıyor?" denetimi.** **Denetle**, birkaç saniyede sitenin engelli olup olmadığını ve EMYDPI'nin açıp açamayacağını söyler: engelli değil, adından engelli (açılır), operatör DNS'i yanlış adres veriyor (açılır) ya da sunucuya ulaşılamıyor (açılmaz).
- **Açılışta başlasın mı, sen mi başlatacaksın?** Durum sayfasındaki **Bilgisayar açılınca** seçimiyle EMYDPI'yi yalnızca istediğinde çalıştırabilirsin. "Ben başlatırım" seçiliyken **Durdur**, yönlendirmeleri de kaldırır: EMYDPI kapalıyken internetin hiç kurulmamış gibi çalışır.
- **Panel baştan tasarlandı.** Ortada tek büyük güç düğmesi var (Kur, Başlat ya da Durdur): çalışırken yeşil yanar, çevresinde halka döner. Menü sola taşındı. Her servisin kutusunda canlı durumu yazar ("Bağlı · 138 ms"), altında son olaylar akar. Renkler koyu griye döndü, sayfalar kayarak açılır. Windows'ta animasyonları kapattıysan ya da uzak masaüstündeysen panel hareketsiz kalır.
- **Sorun kutusunda çözüm düğmesi.** Çakışan program, dolu port ve eski `hosts` kaydı uyarılarının yanında artık ne yapılacağını başlatan tek bir düğme var.
- **Ayarlar → Değişiklikler: EMYDPI bilgisayarında neye dokunuyor?** `hosts` satırları, DNS kuralı, Windows hizmeti, zamanlanmış görevler ve Discord ayarı tek sayfada. **Geri al**, hepsini eski hâline getirir ve programı silmeden EMYDPI'yi kapatır.
- **Güncellemek kolaylaştı.** Yeni paketteki `EMYDPI.bat`'ı açınca panel eski kurulumu görür ve **Güncelle** düğmesini gösterir.
- **Tek tıkla sorun bildirme.** Yardım sayfasındaki düğme bağlantı testini çalıştırır, raporu hazırlar ve GitHub sayfasını açar. Raporda ne olduğu önceden yazar. Kendi eklediğin sitelerin adları rapora girmez.
- **Kurulum sonunda gerçek deneme.** Kurulum ve başlatma, seçili servislerin EMYDPI üzerinden gerçekten açıldığını dener ve sonucu yazar.
- Bağlantı testi, bildiğimiz operatörler için kısa bir not gösterir (çalıştığı bildirildi, bilinen sorun var gibi).
- Düzeltme: tek DNS kuralı varken panel kuralı yok sanıyordu. `hosts` dosyası hiç yazılamayan bilgisayarlarda EMYDPI çalıştığı hâlde "Onarım gerekli" görünebiliyordu.
- Eklenen sitelerin alt adresleri ayrı yerel adresler (`127.53.53.56` – `127.53.53.79`) kullanır. Böylece aynı sertifikayı paylaşan alt adresler tek bağlantıya düşüp yanlış sunucuya gitmez.
- Komut satırı: `emydpi.ps1 -Action sites -SiteOp add|remove|enable|disable -Site ornek.com`, `-Action checksite -Site ornek.com`, `-Action restore`, `-Action install -Startup manual`. `EMYDPI.bat` menüsüne **[S] Sitelerim**, **[A] Açılış** ve **[G] Geri al** eklendi.

Linux:

- **Site ekleme komut satırından:** `sudo ./emydpi.sh sites add ornek.com`, `remove`, `enable`, `disable` ve `./emydpi.sh sites` (liste). `/etc/hosts` joker desteklemediği için yalnızca sitenin kendisi ve `www` adresi yönlendirilir, alt adresleri ayrıca eklersin.

Bilinen sınırlar:

- Site ekleme yalnızca **adına göre** engellenen sitelerde işe yarar. Adresi (IP) engellenen sitelerde ve oyunların kendi (UDP) bağlantılarında çalışmaz.
- Tarayıcıda **Güvenli DNS** açıksa eklenen sitenin alt adresleri açılmayabilir. Sitenin kendisi ve `www` adresi `hosts` dosyasından açılır.
- Antivirüs `hosts` dosyasını koruyorsa "Ben başlatırım" seçeneğinde yönlendirmeler kaldırılamayabilir. Panel bunu söyler ve EMYDPI'yi açık bırakır.
- macOS sürümü bu güncellemede değişmedi.

## [2.7.2] - 2026-12-28

Windows:

- **EMYDPI artık Apache gibi yerel web sunucularıyla aynı anda çalışabilir.** Kendi yerel adresini (`127.53.53.55`) kullanır, `https://localhost` senin sunucunda kalır, port değiştirmen gerekmez. EMYDPI'nin önce açılması gerekir: kurulumda program açıksa panel onu kapatmayı teklif eder, sonra yeniden açabilirsin. (#42)
- **Panel, `hosts` dosyasında kalan eski kayıtları artık söyler.** Antivirüs dosyayı koruyorsa güncelleme eski kayıtları değiştiremiyor, create.roblox.com 404 vermeye devam ediyor ve panel yine de "Sorun değil" yazıyordu. Artık açılmayabilecek adresler ve yapman gereken ana ekranda görünür, kayıtlar düzelince uyarı kalkar.
- `hosts` dosyasına yazılamazsa nedeni ekranda yazar. Kalan eski kayıtlar bağlantı raporunda da görünür.

Linux paketinde yalnızca sürüm numarası değişti.

## [2.7.1] - 2026-12-28

Windows ve Linux:

- **create.roblox.com artık tarayıcıda açılır.** Bu sayfa "404 File Not Found" veriyordu. Tarayıcı, Roblox adreslerinin hepsini aynı yerel adreste görünce tek bağlantıyı paylaşıp sayfayı yanlış sunucudan istiyordu. Aynı sorun `devforum`, `events`, `blog`, `corp`, `talent`, `about` ve `careers` adreslerinde de vardı.

Windows:

- **Kurulum "Yeni hizmet başlatılamadı" hatasında bir kez daha dener.** Yine olmazsa Windows'un verdiği neden ekranda ve raporda yazar.
- 53 numaralı portu başka bir program tutuyorsa (Windows internet paylaşımı gibi) EMYDPI artık yine de başlar. Port boşalınca yerel DNS kendiliğinden açılır.
- Roblox'un cevap vermeyen tek bir sunucusu için günlükte artık "İnternet kesik olabilir" yazmaz ve bağlantı yöntemi boşuna yeniden ölçülmez.
- Elle seçilen yöntem hatta geçemezse günlük, Otomatik'e dönmeyi önerir.

## [2.7.0] - 2026-12-27

Windows:

- **443 portu doluysa** panel artık portu tutan programı ve bağlı olduğu Windows hizmetini adıyla gösterir, **Durdur ve kur** ile onu kapatmayı teklif eder. Onay vermeden hiçbir programa dokunulmaz. Windows'un ortak işlemleri kapatılmaz.
- **Panel daha hızlı açılır.** Durum sorgusu denediğimiz bilgisayarda 10 saniyeden yaklaşık 2 saniyeye indi.
- **"Hizmet veya tepsi işlemi hâlâ açık" hatası giderildi.** Bildirim alanı simgesi kapanmadığında kurulum ve güncelleme yarıda kalıyordu.
- Kurulum başarısız olursa nedeni ekranda yazar ve bağlantı raporuna **Kurulum durumu** bölümü olarak eklenir.
- Hizmet çalışmıyorsa ve 443 portunu başka bir program tutuyorsa panel bunu ana ekranda bildirir.

Windows ve Linux:

- Roblox'un adresi adının içinde yazan sunucu adları (`sin2-128-116-97-3.roblox.com` gibi) DNS beklenmeden çözülür. Bu adlar için görülen "adresi bulunamadı" hataları ve bekleme süresi ortadan kalkar.

Linux:

- Kurulum, 443 portunu başka bir program kullanıyorsa adını yazar ve hiçbir şeyi değiştirmeden durur.
- systemd çalışmayan sistemlerde anlaşılır bir mesaj verir.
- Servis başladıktan sonra portu dinlediği kontrol edilir, dinlemiyorsa bakılacak komut yazılır.
- Kurulum rehberi dağıtım dağıtım, adım adım yeniden yazıldı.

## [Android 3.0.0] - 2026-12-25

Android sürümü betadan çıktı.

- **Yeni sürüm bildirimi:** Yeni sürüm çıkınca bildirim gelir, ana ekranda **İndir** düğmesi görünür. Ayarlar'dan kapatılabilir.
- **Telefon açılınca başlat** anahtarı Ayarlar'a eklendi. Telefon açılıp kilidi açıldıktan sonra EMYDPI kendiliğinden başlar.
- Uygulama güncellendiğinde, öncesinde açıksa EMYDPI geri açılır.
- Bildirim paneline tek dokunuşla açıp kapatan **EMYDPI düğmesi** eklendi.
- Pil kısıtlamasını kaldırma düğmesi ve hatırlatması eklendi.
- İnternet gelmeden başlatılırsa, bağlantı kurulunca yöntem yeniden kontrol edilir.
- EMYDPI açıkken Android'in Wi-Fi bağlantısını sınırlı veri sayması giderildi.
- Android arka planda başlatmaya izin vermezse uygulama çökmez.
- Bağlantı raporuna telefon modeli eklendi.
- Ayarlar ekranı küçük telefonlarda kaydırılabilir.

## [2.6.2] - 2026-12-24

- **Pakette artık `.exe` yok.** `EMYDPI-Kurulum.exe` kaldırıldı, 2.6.0'da pakete eklenen hazır `emy-service.exe` de çıkarıldı. Bu imzasız dosyaları VirusTotal'da birkaç motor şüpheli buluyordu.
- Kurulum yine `EMYDPI.bat` ile yapılır. Windows hizmeti, 2.5.0'daki gibi kurulum sırasında kaynak koddan bilgisayarında oluşturulur.
- Bağlantı motoru değişmedi.

## [2.6.1] - 2026-12-23

- **Tek dosyayla Windows kurulumu:** `EMYDPI-Kurulum.exe` indirilir, açılır ve kurar. Zip çıkarmak gerekmez. Başlat menüsüne kısayol, Windows'un uygulama listesine kaldırma seçeneği eklenir. Güncellemede ayarlar korunur.
- Kurulum programı her derlemede temiz Windows sunucularına kurulup kaldırılarak denenir.
- Ayrıntılı [kurulum rehberi](docs/KURULUM.md) ve [sorun çözme](docs/SORUN-COZME.md) sayfaları eklendi, ana sayfa yenilendi.
- 2.6.0 betadaki yenilikler artık ana sürümde.

## [2.6.0] - 2026-12-23 (beta)

- **Discord'un yeni istemcisi ve kurulum programı:** Bunlar güncelleme adresini `settings.json` yerine `launcher_settings.toml` dosyasından okuyor. 2.5.0'daki köprü ayarı bu yüzden onlara ulaşmıyordu. EMYDPI artık iki dosyayı da ayarlıyor, durdurulunca veya kaldırılınca yalnızca kendi satırını siliyor.
- **Windows 10'da TLS 1.3 köprüsü:** Windows 10'un kendi TLS altyapısı TLS 1.3 desteklemediği için köprü orada açılmıyordu. Köprü artık Windows'un şifreleme bileşenlerini kullanan yerleşik bir TLS 1.3 istemcisiyle çalışır. Sertifika zinciri, sunucu adı ve sunucu imzası doğrulanır.
- Discord, EMYDPI'den sonra kurulursa güncelleme ayarı bildirim alanı uygulaması tarafından tamamlanır.
- **Panel yeniden tasarlandı:** Durum sayfasında bilgisayarından servislere giden bağlantı haritası var. Üst menü, yeni renkler ve açılır yardım soruları eklendi.
- **Ayarlar yenilendi:** Genel, DNS, Yöntem ve Bakım bölümleri. Köprü, simge, günlük düzeyi ve DNS tercihi seçilebilir. Discord'u onarma, günlüğü temizleme ve varsayılanlara dönme eklendi.
- Windows programı artık pakette hazır gelir. Kurulum ve bağlantı testi sırasında PowerShell içinde kod derlenmez. Programda ürün ve sürüm bilgisi bulunur.
- Yeni logo: bildirim alanı, program dosyası ve panel.
- README ve kurulum anlatımı yenilendi.

Vodafone hattında ve Windows 10'da gerçek istemci sonucu henüz doğrulanmadı.

## [Android 3.0.0-beta.2] - 2026-12-23

- VPN açıkken bağlantıların başarısız olmasına yol açabilecek soket koruma hatası giderildi.
- Wi-Fi ile mobil veri arasında geçişte DNS ve yöntem yeniden kontrol edilir.
- Seçili uygulama yüklü değilse tüm telefon trafiği yönlendirilmez, uygulama nedenini gösterir.
- 443 dışındaki bağlantılar istemciden veri beklemeden kurulur. QUIC yerine TCP kullanılır.
- Bağlantı testi sunucu adını da doğrular.
- Yeni uygulama ve bildirim simgesi.
- Kalıcı imza anahtarı: bundan sonraki sürümler üzerine kurulabilir. `beta.1` yüklüyse önce kaldırılmalı.
- DNS tercihi ve VPN ayarlarına kısayol eklendi. Android 15'te ekranın sistem çubuklarının altında kalması giderildi.

Bir telefonda denendi. Diğer telefon ve operatörlerden sonuç bekleniyor.

## [2.5.0] - 2026-12-23

- **Vodafone Net ve TLS 1.2 sertifika engelli hatlar için Discord masaüstü çözümü (Windows 11):** Discord'un kendi güncelleyicisi (`updater.node` / `schannel`) Windows 11'de bile TLS 1.2 gönderdiği için sunucunun düz metin sertifikasını okuyan DPI'larda takılıyordu. EMYDPI artık yalnızca `127.0.0.1:44380` üzerinde çalışan yerel bir **TLS 1.3 güncelleme köprüsü** açar ve Discord'un `NEW_UPDATE_ENDPOINT` ayarını buraya bağlar. Dışarıya yalnızca gerçek sertifika doğrulamalı TLS 1.3 trafiği çıkar (MITM veya sahte kök sertifika gerekmez). EMYDPI durdurulunca veya kaldırılınca `settings.json` temizce eski hâline döner.
- **Discord açılış fail-open ayarı (Windows 10 + 11):** Discord'un resmi `DESKTOP_TTI_UPDATE_CHECK_DEADLINE_MS` ayarı ile güncelleme kontrolü süre aşımına uğrarsa uygulama `"Update failed"` döngüsünde takılmadan ana Electron (TLS 1.3) penceresini açar.
- **Windows 10 için ham TLS 1.3 yöntem testi:** Windows 10'da `.NET SslStream` yalnızca TLS 1.2 desteklediği için TLS 1.2 engelli hatlarda otomatik yöntem seçimi ve bağlantı testi tüm yöntemleri başarısız sayabiliyordu. Artık TLS 1.2 başarısız olduğunda tarayıcı/Discord'un kullandığı ham TLS 1.3 el sıkışmasıyla doğru yöntem (`tlsrec`, `tlsrecmid`, `split2`, `oob` vb.) otomatik bulunur.

## [2.4.5] - 2026-12-23

- Windows Discord masaüstü güncelleme uçlarında (`updates.discord.com`, `*.dl2.discordapp.net`) engellenen ilk yöntemin 5 DNS adresinde art arda denenip 11 saniyelik süre sınırını tüketmesi düzeltildi. Proxy artık ilk başarısızlığın ardından farklı yöntem ve adresleri dönüşümlü dener.
- Güncelleme bağlantısı kurulamazsa engellenen yöntemler 60 saniyeliğine o alan adı için geçici olarak atlanır; sonraki istemci denemesi aynı engelli yöntemde takılı kalmadan sıradaki yöntemlere geçer.

## [2.4.4] - 2026-12-23

- Windows proxy’si otomatik başlayan bir Windows hizmeti olarak kurulur. Arayüz kapanınca hizmet çalışmaya devam eder.
- Oturum açıldığında ayrı bir bildirim alanı simgesi başlar. Simge arayüzü açar.
- Kurulum eski zamanlanmış proxy görevinden hizmete geçer. Başlatma başarısızsa önceki hizmet veya görev geri yüklenmeye çalışılır.
- 2.4.3’teki başlangıçta ek yöntem ölçümü kaldırıldı. Çalışan yöntem sırf bu ölçüm nedeniyle değiştirilmez.

## [2.4.3] - 2026-12-23

- Windows proxy başlatma yalnızca zamanlanmış görev üzerinden yapılır. Eksik veya eski görev onarılır, önceki görevin durması beklenir.
- Otomatik seçim, kayıtlı yöntem çalışırken hızlı adayları yeniden ölçer. Yöntem değişikliği iki başarılı ölçüm ve belirgin süre farkı gerektirir.
- Linux tanısı sertifika ve HTTP yanıtını doğrular. Arka plan seçiminde ölçümler yeniden kontrol edilir ve yerel aktarım bir iş parçacığı daha az kullanır. Kurulum mevcut systemd servisini yeniden başlatır.
- Ölçülen süre HTTPS bağlantı kurulumuna aittir. Oyun içi ping ve sağlayıcıya özgü istemci sonuçları gerçek hat üzerinde doğrulanmalıdır.

## [2.4.2] - 2026-12-23

- Windows arka plan görevi doğrudan PowerShell ile başlatılır. Görev ayarları geçerli yeniden başlatma sınırlarını kullanır.
- Windows arayüzü eksik, devre dışı veya eski klasöre bağlı görevleri onarım gerektiriyor olarak gösterir. Proxy durumu dinleyen işlemin kimliğiyle doğrulanır.
- Otomatik yöntem seçiminde ölçülen HTTPS süresi daha fazla ağırlık taşır. Yavaş parçalama yöntemleri yeniden ölçülür ve küçük farklarda yöntem değiştirilmez.
- Bağlantı bekleme tanıtıcısının erken kapatılmasından kaynaklanan aralıklı bağlantı hatası düzeltildi.
- Tekrarlanan başarılı bağlantı kayıtları seyreltilerek dosya yazma yükü azaltıldı. Başlangıç hataları günlüğe eklenir.

Oyun içi ping, HTTPS test süresinden farklıdır. Vodafone ve diğer sağlayıcılarda gerçek istemci sonucu henüz doğrulanmadı. macOS beta paketleri değişmedi.

## [2.4.1] - 2026-12-23

- Windows Discord güncelleme bağlantılarında yöntemler DNS adresleri arasında daha kapsamlı denenir. Denemeler süre ve sayı sınırını korur.
- Windows tanısı seçili servisleri ayrı kontrol eder ve yöntem testlerinde en fazla beş DNS adresini inceler.
- Wattpad seçimi Windows ve Linux'a eklendi. Giriş ve içerik erişimi için kullanıcı hattında doğrulama gerekir.
- Windows proxy aktarımı ve günlük arayüzünde bellek kullanımı iyileştirildi.
- Codex için proje becerileri ve ilgili doğrulama testleri eklendi.

Vodafone/KOCNET dahil sağlayıcılarda gerçek istemci açılışı henüz doğrulanmadı. macOS için mevcut beta indirmeleri değişmedi.

## [2.4.0] - 2026-12-21

- Windows kurulumunda ağ bağdaştırıcısının DNS ayarı korunur. Cloudflare seçeneği Ayarlar bölümünde kalır.
- Ağ değiştiğinde Windows üzerinde EMYDPI kendi DNS önbelleğini temizler.
- Discord güncellemelerinde hızlı bağlantı sıfırlamaları ve uzun zaman aşımları ayrı ele alınır. Parçalı TLS başlangıç mesajları işlenir.
- Windows tanısı, yerel proxy ile doğrudan HTTPS sonuçlarını karşılaştırır. Güncelleme listesi isteği sistemin TLS ayarını kullanır.
- Linux motorunda ilk TLS hata yanıtının başarılı sayılması düzeltildi.
- macOS paketleri ayrı beta kanalında kalır.

Vodafone ve Linyit hatlarında masaüstü istemcisinin açılışı henüz doğrulanmadı.

## [macOS 2.4.0-beta.1] - 2026-12-21

- Apple Silicon ve Intel için ayrı DMG paketleri, SwiftUI arayüzü ve menü çubuğu eklendi.
- Discord ve Roblox seçimi, 19 bağlantı yöntemi, HTTPS testi ve Discord tanı özeti eklendi.
- Oturum açılışında uygulamayı açma, sürüm kontrolü ve yönlendirme temizleme seçenekleri eklendi.
- Paylaşılan Linux ve macOS motoru ilk TLS yanıtında hata uyarısını başarılı bağlantı saymıyor.

## [2.3.4] - 2026-12-21

- Windows otomatik modunda Discord güncellemesi sırasında TLS kesilirse proxy, DNS yanıtında varsa ikinci adresi aynı yöntemle dener. Son çalışan adresi önceliklendirir.
- Güncelleme isteği artık 19 ayrı ön testin tamamlanmasını beklemez.
- Bağlantı testi Windows kararlı sürümünün güncelleme listesini kontrol eder. Discord tanısı son beş dakikadaki güncelleyici ve proxy olaylarını yerel saatte gösterir.
- İlk adresin bağlantıyı sıfırladığı senaryo yerel testlere eklendi.

## [2.3.3] - 2026-12-21

### Düzeltilenler
- Windows Discord güncelleme bağlantılarında ilk TLS kaydından sonra kesilen yanıtlar için yöntem seçimi iyileştirildi. Sunucunun başlangıç yanıtı istemciye iletilmeden önce kontrol edilir.
- TLS denemelerinin hata nedenleri günlüğe eklenir. TLS 1.2 ve 1.3 için yerel testler eklendi.
- Vodafone AS8386 üzerinde istemci açılışı henüz doğrulanmadı.

## [2.3.2] - 2026-12-21

### Düzeltilenler
- Windows masaüstü güncelleyicisinin "updates.discord.com" ve "*.dl2.discordapp.net" uçları için TLS/HTTP doğrulamasına dayalı ayrı yöntem sıralaması eklendi.
- Geçici bağlantı hatalarının yöntemleri kalıcı olarak devre dışı bırakması önlendi. Ağ değişince güncelleme profilleri temizlenir.
- İkinci doğrulamayı geçemeyen yöntem artık başarılı kabul edilmiyor.

## [2.3.1] - 2026-12-21

### Yeni
- 📡 **`tlsrecmid` ve `tlsrec2` eklendi (toplam 19 yöntem):** Hiperonline ve sıkı DPI hatları için SNI ortasından (`tlsrecmid`) ve 5. bayttan (`tlsrec2`) iki TLS kaydına bölme yöntemleri eklendi (Windows ve Linux).

### Düzeltilenler
- **Vodafone Net `AS15924` için `tlsrec` önceliği (`StrategyScore`):** Eski `idx * 60` puanlaması indeks 13'teki `tlsrec` (82 ms) yerine `oob` (86 ms) seçtiriyordu. Yeni puanlama OOB'siz çalışan yöntemleri (ör. `splitsni`, `split2`, `tlsrec`) önceliklendirir; böylece hem Cloudflare hem Google Cloud (`stable.dl2.discordapp.net`) uyumu sağlanır.
- **`HostDead` döngü hatası giderildi:** `updates.discord.com` gibi bir adreste `oob` bağlantı sonrası kesildiğinde `Handle()` içindeki yedek döngü artık `IsDeadForHost()` kontrolü yaparak aynı yöntemi tekrar denemiyor.
- **Google Cloud yedek listesi genişletildi:** `*.dl2.discordapp.net` OOB'siz yedek listesine `tlsrec`, `tlsrecmid`, `tlsrec2`, `disordertls`, `recfrag`, `multi` eklendi.

## [2.3.0] - 2026-12-21

### Yeni
- ☁️ **Otomatik güvenli Cloudflare sistem DNS (`1.1.1.1` / `1.0.0.1` + Windows 11 şifreli DoH):**
  - Kurulum (`install`) aktif ağ bağdaştırıcısını otomatik olarak **Cloudflare DNS** (`1.1.1.1`, `1.0.0.1` + IPv6 varsa `2606:4700:4700::1111` / `::1001`) ve Windows 11 şifreli DoH (`AutoUpgrade`) ayarına geçirir.
  - **Otomatik geri alma:** Değişiklikten hemen sonra `Resolve-DnsName` ile doğrulama yapılır; operatör `1.1.1.1`'i engelliyorsa internet kesilmesin diye önceki DNS/DHCP ayarına otomatik dönülür.
  - **Ayarlar & Konsol kontrolü:** Arayüzde **Ayarlar → Sistem DNS (Cloudflare 1.1.1.1)** kartından tek tıkla açıp kapatabilirsin; `EMYDPI.bat konsol` menüsüne **`[9] Cloudflare DNS`** eklendi.
  - **Temiz kaldırma (`uninstall`):** Önceki DNS ayarını (`emydpi-sysdns.json` yedeğinden) veya otomatik DHCP'yi geri yükler.
  - İstemeyenler için `emydpi.ps1 -Action install -SkipSystemDns` seçeneği eklendi.

### Düzeltilenler
- `EMYDPI.bat konsol` içindeki `:yontem` menüsündeki eski `fake`/`mix` girdileri güncel 17 yöntemle eşitlendi.

## [2.2.0] - 2026-12-21

### Yeni
- 🚀 **Gerçek ByeDPI/Zapret motoru (17 çalışan yöntem):** Windows 11'de `%0` çalışan kırık `TransmitFile` / `fake*` / `mix*` yöntemleri kaldırıldı (artık `%TEMP%` geçici dosya ve 2-slot darboğazı yok). Yerine gerçek `hufrea/byedpi` (`send_oob`: tek `MSG_OOB` paketi + `'a'`) ve Vodafone topluluk profilleri eklendi:
  - `splitsni`, `split2` (hem Cloudflare hem Google Cloud'da çalışan en hızlı yöntemler)
  - `oob2` (`-o1`), `oob` (`-o1+s`), `oobmid`
  - `oobdis` (`-o1+s -d3+s`, Vodafone profili)
  - `disoob` (`-q1`), `disoobsni` (`-q1+s`)
  - `splitdis` (`-s1 -d2+s`), `oobtls` (`--tlsrec 1+s --oob 1+s`)
  - `disordersni`, `disordertls`, `disorder`, `tlsrec`, `recfrag`, `multi`, `frag`
- 🐧 **Linux / Fedora motoru (`linux/emydpi.py`):** Aynı 17 stratejiyle güncellendi.

### Düzeltilenler
- **Google Cloud (`stable.dl2.discordapp.net`) OOB uyumsuzluğu çözüldü:** Discord masaüstü güncelleyicisinin bağlandığı Google Cloud (`34.126.226.51`) tüm TCP `URG`/`OOB` yöntemlerini reddettiği için `splitsni` / `split2` en başa alındı; `BuildOrder()` ve `Diagnose()` içinde `*.dl2.discordapp.net` için otomatik OOB'siz yedek deneme eklendi.
- **Bağlantı testi doğrulaması:** `updates.discord.com` ve `stable.dl2.discordapp.net` artık `Bağlantı testi` uç noktalarında da doğrulanıyor (9/9 Discord + Roblox).

## [2.1.3] - 2026-12-21

### Düzeltilenler
- **TLS 1.3 ile yöntem testi (`Probe`):** `Bağlantı testi` ve açılış kontrolü (`Tune`) artık TLS 1.2'ye zorlamak yerine **TLS 1.3** (`Tls13 | Tls12`) kullanıyor. Vodafone Net gibi TLS 1.2 açık sunucu sertifikasını okuyan DPI'larda testin tüm yöntemlere yanlışlıkla "geçemedi" demesi giderildi.
- **Alan adı bazlı başarısız yöntem atlama (`HostDead`):** Örneğin `updates.discord.com` `oob` ile bağlantı sonrası kesilirse bir sonraki denemede aynı yöntemde dönmek yerine otomatik olarak `split2`, `splitsni`, `disordersni` gibi sıradaki yönteme geçer.

## [2.1.2] - 2026-12-21

### Düzeltilenler
- **Discord masaüstü istemcisi ("Update Failed"):** `updates.discord.com`'un yönlendirdiği `stable.dl2.discordapp.net`, `canary.dl2.discordapp.net`, `ptb.dl2.discordapp.net`, `dl2.discordapp.net` ve `router.discordapp.net` alan adları `hosts` listesine eklendi (hem Windows hem Linux). Tarayıcıda Discord açılırken masaüstü uygulamasının güncelleme indirmesinin takılması giderildi.

## [2.1.1] - 2026-12-21

### Yeni
- 📡 **`split2` ve `splitsni` yöntemleri (toplam 21 yöntem):** Vodafone Net (`AS8386` / `AS15924`) için `zapret --dpi-desync=multisplit` karşılığı olan `split2` (2. bayttan TCP bölme) ve `splitsni` (2. bayt + SNI ortasından 3 TCP parçası) eklendi (Linux sürümüne de eklendi).

### Düzeltilenler
- **Bağlantı sonrası DPI kesintisi tespiti:** `ServerHello` (`0x16`) geldikten hemen sonra DPI bağlantıyı keserse (`Discord Update Failed` döngüsü), proxy artık o yönteme takılı kalmayıp `FailStreak` artırır ve sonraki bağlantıda sıradaki yöntemi dener.
- **`Tune()` yedek IP denemesi:** Açılışta ilk IP'de tüm yöntemler başarısız olursa varsa ikinci IP üzerinden tekrar dener.

## [2.1.0] - 2026-12-21

### Yeni
- 🐧 **Fedora ve Linux desteği ([`linux/`](linux/README.md)):** Windows'taki aynı sıfır-bağımlılıklı mantıkla çalışan **Python 3** motoru (`linux/emydpi.py`) ve tek komutluk kurulum betiği (`linux/emydpi.sh`) eklendi.
  - **Fedora SELinux uyumlu:** `/etc/hosts` dosyasını yerinde güncelleyerek `net_conf_t` etiketini korur.
  - **`systemd` servisi:** `emydpi.service` olarak arka planda ve sistem açılışında otomatik çalışır.
  - **9 şifreli DNS (DoH + Quad9 9953) + 9 DPI atlatma yöntemi:** `oob2`, `oob`, `disordersni`, `disordertls`, `disorder`, `tlsrec`, `recfrag`, `multi`, `frag` ve `./emydpi.sh test` bağlantı testi.

## [2.0.1] - 2026-12-21

### Yeni
- 📡 **8 yeni DPI atlatma yöntemi (toplam 19 yöntem):**
  - `disordersni`: Alan adının 1. harfine kadar `TTL=1` ile düşürülür; alan adının devamı DPI'ya önce ulaşır (Vodafone için).
  - `disordertls`: `tlsrec` + `disordersni` (iki TLS kaydı, ilk kayıt `TTL=1` ile düşürülüp ters sırayla gider).
  - `fake4`, `fake6`, `fake7`: `TTL=4`, `TTL=6`, `TTL=7` sahte paket seçenekleri (mevcut `fake3`, `fake`, `fake8` yanına).
  - `mix4`, `mix6`, `mix7`: `TTL=4`, `TTL=6`, `TTL=7` `mix` seçenekleri.

### Düzeltilenler
- **Daha hızlı sahte paket (TCP Fast Retransmit):** `fake*` ve `mix*` yöntemlerinde son 3 bayt 1'er baytlık ayrı parçalarla gönderilerek sunucudan 3 DupACK tetiklenir ve gerçek paket anında yeniden iletilir.
- **Paralel testte `TransmitFile` sınırı:** Windows aynı anda en fazla 2 `TransmitFile` çağrısını desteklediği için `ProbeAll` artık `fake*` ve `mix*` yöntemlerini 2'şerli işçi kuyruğuyla dener; `fake` bekleme süresi artırıldı.

## [2.0.0] - 2026-12-20

### Yeni
- 📡 **Vodafone Net ve Vodafone Mobil desteği:** 5 yeni atlatma yöntemi eklendi (`disorder`, `fake`, `fake8`, `fake3`, `mix`) — toplam **11 yöntem**.
  - `fake` / `fake8` / `fake3`: Önce düşük TTL'li sahte bir ClientHello gönderir; DPI sahte pakete izin verirken gerçek paket sunucuya ulaşır (Vodafone Net vb.).
  - `disorder`: Paketin başını ters sırayla ulaştırır (Vodafone Mobil vb.).
  - `mix`: `fake`, `disorder` ve `tlsrec` bir arada.
- ⚡ **Paralel yöntem öğrenme:** Otomatik mod artık tüm yöntemleri aynı anda dener ve sertifikası doğrulanmış gerçek bağlantı kurabilen en hızlı yöntemi **~2,5 saniyede** bulup kaydeder.
- 🌐 **Cloudflare öncelikli şifreli DNS (NRPT kuralı):** Kurulum, Windows'un NRPT özelliğiyle sadece Discord ve Roblox DNS sorgularını EMYDPI'nin yerel şifreli DNS sunucusuna (`127.53.53.53`) yönlendirir. Diğer sitelere ve sistem DNS ayarına dokunmaz.
  - Cloudflare (`1.1.1.1`, `1.0.0.1`, `162.159.36.1`, `162.159.46.1`), Google (`8.8.8.8`, `8.8.4.4`), AdGuard (`94.140.14.140`) ve Quad9 (`9.9.9.10:9953`, `149.112.112.10:9953`) olmak üzere **9 şifreli DNS (DoH)** sunucusu. Vodafone'da `1.1.1.1` veya AdGuard engellense bile otomatik yedeğe geçer.
  - Antivirüs `hosts` dosyasını kilitlese bile DNS kuralı sayesinde kurulum tamamlanabilir.
- 🖥️ **Yeni 5 sayfalı arayüz:** Sol menülü yeni koyu tema tasarım: **Durum**, **Bağlantı testi**, **Günlük**, **Ayarlar**, **Yardım**.
- 🩺 **Tek tuşla Bağlantı testi:** Tüm DNS sunucularını, 11 atlatma yöntemini ve Discord/Roblox uç noktalarını ~10-15 saniyede test eder; en uygun yöntemi kaydeder ve IP adresi içermeyen raporu tek tıkla kopyalamanı veya GitHub'da sorun bildirmeni sağlar.
- 📋 **Gelişmiş Günlük ekranı:** Renkli durum simgeleri, saat damgası, başarılı/sorunlu bağlantı özeti, **Sadece sorunları göster** filtresi ve tek tıkla kopyalama.
- 🔔 **Yeni sürüm bildirimi:** Açılışta GitHub'daki son sürümü kontrol eder; güncelleme varsa sol altta bildirim butonu çıkar.

### Düzeltilenler
- **`oob2` yeni varsayılan:** Kaspersky HTTPS taraması ve Roblox sertifika doğrulama hatalarına (`TlsVerificationFail`) takılmayan `oob2` varsayılan yöntem oldu.
- **DNS ve ilk öğrenme hızı:** Var olmayan alan adlarında gereksiz DNS beklemesi kaldırıldı; ilk yöntem öğrenmesi 9,7 sn'den ~2,5 sn'ye indirildi.
- **Antivirüs dayanıklılığı:** `hosts` dosyası korumalıysa net yönlendirme verilir; DNS kuralı çalışıyorsa kurulum bloke olmadan tamamlanır.

## [1.4.0] - 2026-11-20

### Yeni
- ⚡ **`oob` yöntemi (yeni varsayılan):** Alan adının ortasına TCP acil verisi (OOB) ile 1 bayt eklenir; sunucu
  baytı atar, DPI alan adını yanlış okur. Test edilen operatörde `tlsrec`, `multi` ve `recfrag` engellenince
  96/96 denemede ~0,25 saniyede bağlandı. Yedek olarak `oob2` da eklendi.
- 🔌 **İnternet gidip gelince otomatik toparlanma:** Sunucuya hiç ulaşılamıyorsa bu internet kesintisi sayılır,
  yöntem değiştirilmez. Kayıtlı IP'ler çalışmazsa taze DNS sorgusuyla hemen tekrar denenir. Wi-Fi/modem
  değişikliği algılanır ve en hızlı yöntem tekrar denenir.
- DNS kayıtları diske yazılır. Süresi dolan kayıt beklemeden kullanılır ve arka planda yenilenir.
- 🔒 Proxy sadece Discord ve Roblox adreslerine aracılık eder. Yerel/özel ağ adresi dönen DNS cevapları reddedilir.

### Düzeltilenler
- **Yavaşlama:** İnternet kesintisi sırasında tüm yöntemler başarısız sayılıyor ve proxy en yavaş yöntem `frag`'a
  geçip öyle kalıyordu. Artık bir yöntem en az iki kez gerçekten engellenmeden değiştirilmez. Daha yavaş bir
  yöntem öğrenildiyse 10 dakikada bir en hızlısı tekrar denenir.
- **Resim / dosya gönderememe:** Discord'un yükleme sunucusu (`storage.googleapis.com`) engelli olmadığı halde
  proxy'den geçiyordu ve kesintilerde yüklemeler düşüyordu. Artık doğrudan gider.
- Bağlantı başına bekleme 16 saniyeden en fazla ~6 saniyeye indi (cevap bekleme 4 → 3 sn, DNS 3 → 2,5 sn).
- Proxy çökerse veya 443 portu geçici olarak meşgulse kendini yeniden başlatır.

## [1.3.0] - 2026-11-07

### Yeni
- 🖱️ **Arayüz:** `EMYDPI.bat`'a çift tıklayınca numaralı menü yerine butonlu, koyu temalı bir pencere açılır.
  Canlı durum kartı (çalışıyor / eksik / kurulu değil), servis seçimi, Kur / Başlat / Durdur / Kaldır butonları,
  gelişmiş ayarlarda yöntem seçimi ve log, işlem çıktısı paneli. Çakışan program ve antivirüs engeli için
  açıklamalı uyarı pencereleri.
- Arayüz Windows'un kendi WPF bileşeniyle yazıldı; yine `.exe`/`.dll` yok.
- Eski yazı menüsü `EMYDPI.bat konsol` ile kullanılmaya devam edebilir.

## [1.2.0] - 2026-11-07

### Yeni
- 🌐 **Otomatik mod (varsayılan):** 4 atlatma yöntemi (`tlsrec`, `multi`, `recfrag`, `frag`). Bir yöntem cevap
  almazsa bağlantı sıradaki yöntemle tekrar denenir; işe yarayan kaydedilir ve sonraki açılışlarda doğrudan
  kullanılır. Farklı operatörlerin farklı DPI cihazlarına uyum için.
- 🧹 **Çakışan program kontrolü:** Kurulum GoodbyeDPI, zapret, DPIscord, SpoofDPI, ByeDPI, GreenTunnel, PowerTunnel
  ve WinDivert sürücülerini tespit eder, uyarır ve onay verilirse durdurur. Durum ekranında da uyarı gösterilir.
- `hosts` içinde başka araçlardan kalmış Discord/Roblox satırları temizlenir.
- Ön kontroller: Windows sürümü, PowerShell kısıtlaması, 443 portu.
- `[6] Yöntem seç`: gelişmiş kullanıcılar için yöntemi elle sabitleme.

### Değişenler
- Şifreli DNS 6 sunucuya çıkarıldı (Cloudflare, Google, AdGuard) ve RFC 8484 standart formatına geçildi.
  3 saniye zaman aşımı; hepsi erişilemezse son bilinen IP kullanılır.
- Sunucunun birden fazla IP'si varsa yeniden denemede farklı IP kullanılır.
- `frag` yöntemi artık sadece alan adı bitene kadar parçalar (eskisinden çok daha hızlı).

## [1.1.0] - 2026-11-07

### Yeni
- 🎮 **Roblox desteği.** Roblox'un site, giriş, API ve oyuna katılma bağlantıları (62 alan adı) artık açılıyor.
  Roblox da Discord gibi SNI tabanlı engellendiği için aynı yöntem kullanılır.
- **`[7] Servis seç`:** Discord + Roblox, sadece Discord veya sadece Roblox.
- Durum ekranında kurulu servisler gösteriliyor.

### Değişenler
- İlk kurulum varsayılan olarak Discord + Roblox kurar. `[1] Kur / Onar` mevcut servis seçimini korur.
- v1.0.0 kurulumları otomatik olarak "Discord" olarak tanınır.
- Servis seçimi değişmedikçe `hosts` dosyasına dokunulmaz (antivirüs duraklatmaya gerek kalmaz).

## [1.0.0] - 2026-11-07

İlk sürüm.

### Özellikler
- Yerel SNI proxy: TLS ClientHello'yu SNI'nin ortasından iki TLS kaydına bölerek DPI'yi atlatır (`tlsrec` modu).
- Yedek mod: ClientHello'yu küçük TCP parçalarına bölerek gönderir (`frag` modu).
- Gerçek IP adresleri için şifreli DNS (DoH): Cloudflare 1.1.1.1 / 1.0.0.1, Google 8.8.8.8.
- Sadece Discord alan adlarını `hosts` ile yönlendirir; diğer trafiğe dokunmaz.
- Oturum açılışında pencere açmadan otomatik başlatma (Görev Zamanlayıcı + `conhost --headless`).
- Tek menülü `.bat`: kur, kaldır, başlat, durdur, log.
- Antivirüs `hosts` dosyasını koruyorsa anlaşılır hata mesajı verir; `hosts` zaten doğruysa dosyaya dokunmaz.

[2.3.4]: https://github.com/yigitislamoglu/EMYDPI/releases/tag/v2.3.4
[2.3.3]: https://github.com/yigitislamoglu/EMYDPI/releases/tag/v2.3.3
[2.3.2]: https://github.com/yigitislamoglu/EMYDPI/releases/tag/v2.3.2
[2.3.1]: https://github.com/yigitislamoglu/EMYDPI/releases/tag/v2.3.1
[2.3.0]: https://github.com/yigitislamoglu/EMYDPI/releases/tag/v2.3.0
[2.2.0]: https://github.com/yigitislamoglu/EMYDPI/releases/tag/v2.2.0
[2.1.3]: https://github.com/yigitislamoglu/EMYDPI/releases/tag/v2.1.3
[2.1.2]: https://github.com/yigitislamoglu/EMYDPI/releases/tag/v2.1.2
[2.1.1]: https://github.com/yigitislamoglu/EMYDPI/releases/tag/v2.1.1
[2.1.0]: https://github.com/yigitislamoglu/EMYDPI/releases/tag/v2.1.0
[2.0.1]: https://github.com/yigitislamoglu/EMYDPI/releases/tag/v2.0.1
[2.0.0]: https://github.com/yigitislamoglu/EMYDPI/releases/tag/v2.0.0
[1.4.0]: https://github.com/yigitislamoglu/EMYDPI/releases/tag/v1.4.0
[1.3.0]: https://github.com/yigitislamoglu/EMYDPI/releases/tag/v1.3.0
[1.2.0]: https://github.com/yigitislamoglu/EMYDPI/releases/tag/v1.2.0
[1.1.0]: https://github.com/yigitislamoglu/EMYDPI/releases/tag/v1.1.0
[1.0.0]: https://github.com/yigitislamoglu/EMYDPI/releases/tag/v1.0.0
