# Tarayıcı eklentisi

Açılmayan bir sitedeyken tek tıkla **"EMYDPI'ye ekle"** diyebilmen için küçük bir eklenti. Kullanmak zorunda değilsin, aynı işi paneldeki **Siteler** sayfası da yapar.

**Gereken:** Windows'ta kurulu EMYDPI 3.0 veya üzeri, Chrome ya da Edge.

## Yükle

Eklenti mağazada yok, bu yüzden elle yüklenir. Klasörü EMYDPI ile birlikte gelir.

1. EMYDPI'yi çıkardığın klasörde **eklenti** klasörünü bul. Bu klasörü sonradan silme veya taşıma, tarayıcı eklentiyi oradan okur.
2. Tarayıcının adres çubuğuna yaz: Chrome'da `chrome://extensions`, Edge'de `edge://extensions`.
3. **Geliştirici modu**'nu aç.
4. **Paketlenmemiş öğe yükle**'ye bas ve **eklenti** klasörünü seç.
5. Yapboz simgesine bas, **EMYDPI'ye ekle**'yi sabitle.

Tarayıcı ara sıra geliştirici modunun açık olduğunu hatırlatabilir. Mağazada olmayan eklentilerde bu normaldir. Yalnızca bu depodan indirdiğin klasörü yükle.

## Kullan

1. Açılmayan siteye git.
2. Eklentinin simgesine bas. Sitenin adı görünür.
3. **EMYDPI'ye ekle**'ye bas. Tarayıcı sorarsa EMYDPI'yi açmasına izin ver.
4. Panel açılır ve siteyi eklemek isteyip istemediğini sorar. Onaylamadan hiçbir şey eklenmez.
5. Tarayıcıyı tamamen kapatıp yeniden aç.

EMYDPI yalnızca **adına göre** engellenen siteleri açar. Emin değilsen paneldeki **Siteler → Denetle** nedenini söyler: [Eklediğim site açılmıyor](SORUN-COZME.md#eklenen-site)

## Takılırsan

| Gördüğün | Anlamı |
| --- | --- |
| Düğmeye basınca bir şey açılmıyor | EMYDPI 3.0 bilgisayarında kurulu olmalı. Eski sürümdeysen önce güncelle. |
| "Bunu eklemene gerek yok" | Discord, Roblox ve Wattpad EMYDPI'de hazır gelir. Paneldeki **Durum** sayfasından açıp kapatırsın. |
| "Önce eklemek istediğin siteyi aç" | Boş sekmede ya da tarayıcının kendi sayfasındasın. |
| "Bu adres bir sayı (IP)" | Yalnızca adı olan siteler eklenir. |

## Neye erişir?

- Tek izni `activeTab`: yalnızca simgesine bastığında, yalnızca o sekmenin adresini görür.
- Sayfanın içini okumaz, hiçbir yere veri göndermez, arka planda çalışmaz.
- EMYDPI'ye kendisi site ekleyemez. Yalnızca site adını panele iletir, kararı sen verirsin.

**Kaldırmak için** `chrome://extensions` ya da `edge://extensions` sayfasında **Kaldır**'a bas.
