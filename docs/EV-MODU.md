# Ev Modu rehberi

PS5, PS4, Xbox, iPhone, iPad ve TV'lere EMYDPI kurulamaz. Ev Modu, bilgisayarını bu cihazlar için geçit yapar: cihaza hiçbir şey yüklemezsin, yalnızca bir ağ ayarına bilgisayarının adresini yazarsın.

**En kolayı panel:** soldaki **Ev Modu** sayfasında cihazını seçersin, aynı adımlar senin adresinle yazılı gelir. Bu sayfa, adımlara telefondan bakmak isteyenler için.

- [Başlamadan önce bil](#başlamadan-önce-bil)
- [Bilgisayarda hazırlık](#bilgisayarda-hazırlık)
- Cihazını seç: [PlayStation 5](#playstation-5) · [PlayStation 4](#playstation-4) · [Xbox](#xbox) · [iPhone ve iPad](#iphone-ve-ipad) · [Samsung TV](#samsung-tv) · [LG TV](#lg-tv) · [Google TV, Android TV](#google-tv-android-tv) · [Başka bir cihaz](#başka-bir-cihaz)
- [Linux veya Raspberry Pi kullanıyorsan](#linux-veya-raspberry-pi)
- [Çalışmıyorsa](#çalışmıyorsa)
- [Kapatırken](#kapatırken)

## Başlamadan önce bil

| Konu | Durum |
| --- | --- |
| Neler açılır? | Seçtiğin servislerin girişi, menüleri ve siteleri. Siteler sayfasında eklediklerin de. |
| Oyun ve ses | EMYDPI'den geçmez, doğrudan bağlanır. Operatörün oyunun kendi bağlantısını engelliyorsa Ev Modu çözmez. |
| Bilgisayar kapanırsa | Ayarladığın cihazlarda **internet tamamen durur**. Bilgisayar açık kalmalı ve uyumamalı. |
| Ev dışında | Çalışmaz. Android telefonda bunun yerine [Android uygulamasını](../android/KURULUM.md) kullan. |
| Güvenlik | Cihaza sertifika yüklenmez, şifreli içerik açılmaz. Güvenlik duvarı izni yalnızca kendi ev ağına açıktır. |

Menü adları cihazın yazılım sürümüne göre biraz değişebilir. Bu yüzden önemli yerlerde İngilizcesi de yazıyor.

> Ev Modu gerçek konsol ve TV'lerde henüz geniş ölçüde denenmedi. Cihazında çalıştıysa ya da takıldıysan [bize yaz](https://github.com/yigitislamoglu/EMYDPI/issues/new/choose).

## Bilgisayarda hazırlık

1. EMYDPI kurulu olsun ve **Durum** sayfasında **Çalışıyor** yazsın.
2. **Ev Modu** sayfasını aç, **Ev Modunu aç**'a bas ve onayla.
3. **Hazırlık** listesindeki maddelerin hepsi tamam olsun:
   - **Ağ türü Özel.** Değilse: Windows **Ayarlar > Ağ ve İnternet**, bağlı ağın özellikleri, **Ağ profili türü > Özel ağ**. Yalnızca kendi ev ağında yap.
   - **Bilgisayar uyumasın.** **Ayarlar > Sistem > Güç** bölümünde, prize takılıyken uyku süresini **Hiçbir zaman** yap. Cihazlar bağlıyken bilgisayar zaten uyumaz (**Ayarlar → Genel → Cihazlar kullanırken uyuma**), ama kimse kullanmazken uyursa cihazlar yeniden bağlanamaz.
   - **Kendisi başlasın.** Durum sayfasındaki **Bilgisayar açılınca** seçimi böyle kalsın.
4. Sayfada yazan adresi not et (örnek: `192.168.1.35`). Cihazlara bunu yazacaksın. Bir cihaz bağlandığında panel, o cihazın sayfasında bunu haber verir.
5. **Adresi sabitle.** Modem bir gün bilgisayarına başka adres verebilir, o zaman cihazlar bağlanamaz. Modem arayüzünde (çoğunlukla `192.168.1.1`) DHCP bölümüne gir ve bilgisayarının MAC adresini bu adrese bağla. Menünün adı modeme göre **Statik DHCP**, **Adres rezervasyonu** ya da **IP rezervasyonu** olur. MAC adresin Hazırlık listesinde yazıyor.

Aşağıda **bilgisayarının adresi** yazan her yere bu adresi yaz. **Bu bilgisayar**, EMYDPI'nin kurulu olduğu bilgisayardır.

<p align="center"><img src="../assets/gui-ev-modu.png" alt="EMYDPI panelinin Ev Modu sayfası: solda cihaz listesi, sağda PlayStation 5 için yazılacak adres ve kurulum adımları" width="720"></p>

## PlayStation 5

PS5'te Roblox'un girişi ve menüleri, Discord'un hesap bağlantısı EMYDPI üzerinden gider. Oyunun kendisi ve ses doğrudan bağlanır.

**Kurulum**

1. PS5'i bu bilgisayarla **aynı modeme** bağla. Misafir ağını kullanma.
2. Sağ üstten **Ayarlar > Ağ > Ayarlar > İnternet Bağlantısını Ayarla** yoluna gir.<br>(Settings > Network > Settings > Set Up Internet Connection)
3. Bağlı olduğun ağın üzerine gel, koldaki **Seçenekler** (Options) düğmesine bas ve **Gelişmiş Ayarlar**'ı (Advanced Settings) aç.
4. **DNS Ayarları**'nı (DNS Settings) **Manuel** yap.
5. **Birincil DNS** kutusuna **bilgisayarının adresini** yaz. **İkincil DNS** boş kalsın.
6. Kaydet. Aynı ağ menüsündeki **İnternet Bağlantısını Test Et** ile internetin geldiğini gör.
7. Oyunu tamamen kapatıp yeniden aç.

**Geri alma**

1. **Ayarlar > Ağ > Ayarlar > İnternet Bağlantısını Ayarla** yoluna gir.
2. Ağının üzerinde **Seçenekler** (Options) düğmesine bas, **Gelişmiş Ayarlar**'ı aç.
3. **DNS Ayarları**'nı **Manuel**'den **Otomatik**'e (Automatic) çevir ve kaydet.
4. **İnternet Bağlantısını Test Et**. PS5 artık bu bilgisayara bağlı değil.

- **İkincil DNS boş kalamıyorsa** oraya da bilgisayarının adresini yaz. Başka bir adres yazarsan PS5 bazen onu kullanır ve engel geri gelir.

## PlayStation 4

PS4'te Roblox'un girişi ve menüleri EMYDPI üzerinden gider. Oyunun kendisi doğrudan bağlanır.

**Kurulum**

1. PS4'ü bu bilgisayarla **aynı modeme** bağla.
2. **Ayarlar > Ağ > İnternet Bağlantısını Ayarla** yoluna gir.<br>(Settings > Network > Set Up Internet Connection)
3. **Wi-Fi Kullan** ya da **LAN Kablosu Kullan**'ı seç, sonra **Özel**'i (Custom) seç.
4. IP Adresi Ayarları: **Otomatik**. DHCP Ana Bilgisayar Adı: **Belirtme**.
5. **DNS Ayarları: Manuel**. Birincil DNS'e **bilgisayarının adresini** yaz, ikincil boş kalsın.
6. MTU Ayarları: **Otomatik**. Proxy Sunucu: **Kullanma**.
7. **İnternet Bağlantısını Test Et**'i seç, sonra oyunu yeniden aç.

**Geri alma**

1. **Ayarlar > Ağ > İnternet Bağlantısını Ayarla** yoluna gir.
2. **Wi-Fi Kullan** ya da **LAN Kablosu Kullan**'ı seç, bu kez **Kolay**'ı (Easy) seç.
3. Kurulumu bitir. DNS yeniden otomatik olur.
4. **İnternet Bağlantısını Test Et** ile kontrol et.

- **İkincil DNS boş kalamıyorsa** oraya da bilgisayarının adresini yaz.

## Xbox

Xbox Series X|S ve Xbox One için. Roblox'un girişi ve menüleri EMYDPI üzerinden gider. Oyunun kendisi ve ses doğrudan bağlanır.

**Kurulum**

1. Xbox'ı bu bilgisayarla **aynı modeme** bağla.
2. Koldaki Xbox düğmesine bas, **Profil ve sistem > Ayarlar > Genel > Ağ ayarları** yoluna gir.<br>(Profile & system > Settings > General > Network settings)
3. **Gelişmiş ayarlar > DNS ayarları**'nı aç ve **Manuel**'i seç.<br>(Advanced settings > DNS settings > Manual)
4. **Birincil IPv4 DNS** için **bilgisayarının adresini** yaz. **İkincil** için de aynı adresi yaz.
5. **B** ile geri çık. Xbox bağlantıyı kendisi dener.
6. Oyunu tamamen kapatıp yeniden aç.

**Geri alma**

1. **Ayarlar > Genel > Ağ ayarları > Gelişmiş ayarlar > DNS ayarları** yoluna gir.
2. **Otomatik**'i (Automatic) seç.
3. **B** ile geri çık ve bağlantının geldiğini gör.

- **DNS adresi 0.0.0.0'a dönüyorsa** adresi yeniden yaz, sonra Xbox'ı güç düğmesine 10 saniye basarak kapatıp aç.

## iPhone ve iPad

Yalnızca evdeki Wi-Fi'da çalışır. Mobil veride ve başka ağlarda etkisi olmaz, telefonun normal çalışır.

**Kurulum**

1. iPhone'u bu bilgisayarla **aynı modemin Wi-Fi ağına** bağla.
2. **Ayarlar > Wi-Fi** yoluna gir, bağlı ağın yanındaki **(i)** simgesine dokun.
3. Aynı ekranda **IP Adresi Takibini Sınırla** açıksa kapat.
4. Aşağı in, **DNS'i Ayarla**'ya dokun ve **Elle**'yi seç.
5. Listedeki eski sunucuları kırmızı eksiyle sil. **Sunucu Ekle**'ye dokunup **bilgisayarının adresini** yaz.
6. **Kaydet**'e dokun.
7. Discord'u uygulama geçişinden yukarı atıp kapat, yeniden aç.

**Geri alma**

1. **Ayarlar > Wi-Fi** yoluna gir, ağın yanındaki **(i)** simgesine dokun.
2. **DNS'i Ayarla > Otomatik**'i seç ve **Kaydet**'e dokun.
3. **IP Adresi Takibini Sınırla**'yı kapattıysan yeniden aç.

- **iCloud Özel Geçişi veya VPN açıksa** telefon yazdığın DNS'i kullanmaz. Evdeyken kapat.
- **Birden çok modem ağın varsa** (2.4 ve 5 GHz gibi) adresi kullandığın ağın her birine ayrı yazman gerekir.

## Samsung TV

TV'nin tarayıcısı ve DNS ayarına uyan uygulamalar için.

**Kurulum**

1. TV'yi bu bilgisayarla **aynı modeme** bağla.
2. Kumandadan **Ayarlar > Tüm Ayarlar > Bağlantı > Ağ > Ağ Durumu** yoluna gir. Bazı modellerde Bağlantı yerine **Genel** yazar.<br>(Settings > All Settings > Connection > Network > Network Status)
3. **IP Ayarları**'nı (IP Settings) aç.
4. **DNS Ayarı**'nı (DNS Setting) elle girişe (**Enter manually**) çevir.
5. **Bilgisayarının adresini** yaz ve **Tamam**'a bas.
6. TV'yi kapatıp aç.

**Geri alma**

1. **Ayarlar > Tüm Ayarlar > Bağlantı** (veya Genel) **> Ağ > Ağ Durumu > IP Ayarları** yoluna gir.
2. **DNS Ayarı**'nı otomatiğe (**Get automatically**) çevir ve **Tamam**'a bas.
3. Ağ Durumu ekranında internetin geldiğini gör.

## LG TV

TV'nin tarayıcısı ve DNS ayarına uyan uygulamalar için.

**Kurulum**

1. TV'yi bu bilgisayarla **aynı modeme** bağla.
2. Kumandadan **Ayarlar > Tüm Ayarlar > Genel > Ağ** yoluna gir. Eski modellerde Genel yerine **Bağlantı** yazar.<br>(Settings > All Settings > General > Network)
3. Kabloluysa **Kablolu Bağlantı > Düzenle**. Wi-Fi ise **Wi-Fi Bağlantısı > Gelişmiş Wi-Fi Ayarları > Düzenle**.<br>(Wired Connection / Wi-Fi Connection > Advanced Wi-Fi Settings > Edit)
4. **Otomatik Ayarla** (Set Automatically) işaretini kaldır.
5. **DNS Sunucusu** satırına **bilgisayarının adresini** yaz. Diğer satırlara dokunma.
6. **Bağlan**'a (Connect) bas, sonra TV'yi kapatıp aç.

**Geri alma**

1. Aynı düzenleme ekranına gir: **Ayarlar > Tüm Ayarlar > Genel > Ağ**.
2. **Otomatik Ayarla** (Set Automatically) işaretini yeniden koy.
3. **Bağlan**'a bas.

## Google TV, Android TV

Bu TV'lerde DNS yazmak için IP ayarının da elle girilmesi gerekir. Önce şu anki değerlerin fotoğrafını çek.

**Kurulum**

1. TV'yi bu bilgisayarla **aynı modeme** bağla.
2. **Ayarlar > Ağ ve İnternet** yoluna gir, bağlı ağı seç. Yazan **IP adresini** ve **ağ geçidini** not et.<br>(Settings > Network & Internet)
3. **IP ayarları**'nı (IP settings) aç ve **Statik**'i (Static) seç.
4. **IP adresi:** not ettiğin adresi aynen yaz.
5. **Ağ geçidi:** not ettiğin adres. Senin modeminde büyük olasılıkla **192.168.1.1**.
6. **Ağ ön eki uzunluğu:** 24.
7. **DNS 1:** **bilgisayarının adresi**. **DNS 2:** aynı adresi yaz ya da boş geç.
8. Bağlanınca TV'yi kapatıp aç.

**Geri alma**

1. **Ayarlar > Ağ ve İnternet** yoluna gir, bağlı ağı seç.
2. **IP ayarları**'nı **Statik**'ten **DHCP**'ye çevir.
3. Bağlantının geldiğini gör. Yazdığın adreslerin hepsi silinir.

- **IP adresi kullanımda hatası çıkarsa** TV'nin eski adresini yanlış yazmışsındır. DHCP'ye dönüp adresi yeniden not et.

## Başka bir cihaz

DNS adresi yazılabilen her cihazda mantık aynı: DNS'i elle yap, bu bilgisayarın adresini yaz. Android telefonlarda bunun yerine EMYDPI'nin Android uygulamasını kullan, evin dışında da çalışır.

**Kurulum**

1. Cihazı bu bilgisayarla **aynı modeme** bağla.
2. Cihazın **ağ** veya **Wi-Fi ayarlarını** aç, bağlı ağın ayrıntısına gir.
3. **DNS** ayarını **elle** / **manuel** / **manual** seçeneğine çevir.
4. Şu anki değeri not et. Birinci DNS'e **bilgisayarının adresini** yaz.
5. İkinci DNS'i boş bırak. Boş kalamıyorsa aynı adresi yaz.
6. Kaydet ve cihazı yeniden başlat.

**Geri alma**

1. Aynı ağ ayarını aç.
2. **DNS** ayarını **otomatik** / **automatic** / **DHCP** seçeneğine çevir.
3. Kaydet ve internetin geldiğini gör.

- **Cihazda VPN, Özel DNS veya Güvenli DNS açıksa** kapat. Açıkken yazdığın DNS kullanılmaz.

## Linux veya Raspberry Pi

EMYDPI'nin Linux sürümü de Ev Modu açabilir. Raspberry Pi gibi sürekli açık bir cihaza kurarsan Windows bilgisayarının açık kalması gerekmez.

```bash
sudo ./emydpi.sh lan on    # açar ve cihazlara yazacağın adresi gösterir
sudo ./emydpi.sh lan off   # kapatır
```

Eski sürümden geliyorsan önce `sudo ./emydpi.sh install` ile güncelle. Cihazlardaki adımlar yukarıdakilerle aynıdır. Ayrıntı: [Linux sayfası](../linux/README.md)

> Ubuntu 22.04 ve 24.04'te denendi. Raspberry Pi'de ve gerçek bir konsolla henüz denenmedi, sonucunu yazarsan seviniriz.

## Çalışmıyorsa

- **Önce otomatik kontrolü çalıştır:** Ev Modu sayfasında **Çalışmıyorsa → Kontrol et**. Ağ türüne, güvenlik duvarına, DNS'e ve adrese bakar, takılan yeri söyler.
- **Cihazda internet tamamen gittiyse** bu bilgisayar kapalı, uykuda ya da EMYDPI durdurulmuştur. Bilgisayarı aç, Durum sayfasında Çalışıyor yazdığını gör. Acelen varsa Geri alma adımlarını yap, internet hemen gelir.
- **İnternet var ama site açılmıyorsa** Hazırlık sayfasındaki maddelerin hepsinin tamam olduğuna bak, sonra cihazı kapatıp aç.
- **Dün çalışıyordu, bugün çalışmıyorsa** modem bu bilgisayara yeni bir adres vermiş olabilir. Buradaki adresi cihazda yazanla karşılaştır.
- **Cihaz bağlanamıyorsa** aynı ağda olduğundan emin ol. Misafir Wi-Fi, bazı ağ tekrarlayıcıları ve modemdeki 'istemci yalıtımı' ayarı cihazların birbirini görmesini engeller.
- **Oyuna girince kopuyorsa** engel oyunun kendi bağlantısındadır. Ev Modu yalnızca giriş, menü ve site bağlantılarını açar.

## Kapatırken

Sıra önemli: **önce cihazlar, sonra bilgisayar.**

1. Ayarladığın **her cihazda** yukarıdaki **Geri alma** adımlarını yap.
2. Panelde o cihazı seç, **Geri alma > Geri aldım**'a bas.
3. **Ev Modunu kapat**'a bas. Güvenlik duvarı izni de silinir.

EMYDPI'yi durduracak, kaldıracak ya da bilgisayarı uzun süre kapatacaksan da önce cihazları geri al. Unutursan panel, işaretlediğin cihazları hatırlatır. Bilgisayara ulaşamıyorsan yalnızca birinci adım yeter: cihazın interneti hemen geri gelir.
