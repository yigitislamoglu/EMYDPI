# İndirdiğin dosya gerçekten bizim mi?

Bunu yapmak zorunda değilsin. Dosyayı başka bir yerden aldıysan, antivirüsün uyarı verdiyse ya da emin olmak istiyorsan iki yol var:

| Yol | Neyi gösterir? | Ne gerekir? |
| --- | --- | --- |
| [SHA-256](#1-sha-256-değerini-karşılaştır) | Dosya, sürüm sayfasındakiyle aynı mı? | Yalnızca Windows ya da Linux |
| [Üretim kanıtı](#2-üretim-kanıtına-bak) | Dosya bu depodaki koddan, GitHub'ın kendi bilgisayarında mı üretildi? | GitHub CLI ve GitHub hesabı |

EMYDPI'nin tek resmî adresi [bu deponun Releases sayfasıdır](https://github.com/yigitislamoglu/EMYDPI/releases).

## 1. SHA-256 değerini karşılaştır

SHA-256, dosyanın parmak izidir. Dosyanın tek harfi değişse bile bambaşka çıkar.

**Windows:** `EMYDPI.zip` dosyasının bulunduğu klasörde boş bir yere sağ tıkla, **Terminalde aç** de ve şunu yaz:

```powershell
Get-FileHash .\EMYDPI.zip -Algorithm SHA256
```

**Linux:** `SHA256SUMS.txt` dosyasını da aynı klasöre indir ve şunu yaz:

```bash
sha256sum --check --ignore-missing SHA256SUMS.txt
```

Windows'ta çıkan değeri, [indirdiğin sürümün sayfasındaki](https://github.com/yigitislamoglu/EMYDPI/releases) `SHA256SUMS.txt` dosyasında **EMYDPI.zip** satırında yazanla karşılaştır. Büyük küçük harf fark etmez. Linux'ta dosya adının yanında **OK** ya da **TAMAM** yazmalı.

- **Aynıysa** dosya, sürüm sayfasındaki dosyadır.
- **Farklıysa** önce aynı sürüme baktığından emin ol. Yine farklıysa dosyayı açma, sil ve [Releases sayfasından](https://github.com/yigitislamoglu/EMYDPI/releases/latest) yeniden indir.

Panelden güncellerken EMYDPI bu karşılaştırmayı kendisi yapar.

## 2. Üretim kanıtına bak

Kanıtı olan paketler elle hazırlanmaz. GitHub Actions onları bu depodaki koddan üretir ve hangi koddan, hangi adımla ürettiğini imzalayıp kaydeder. Sonradan başka bir dosya konursa kanıt tutmaz.

> 2.9.0 ve önceki sürümlerin kanıtı yoktur. Yeni bir sürümün kanıtı olup olmadığını aşağıdaki komut söyler.

1. [GitHub CLI](https://cli.github.com)'ı kur, bir kez `gh auth login` yazıp GitHub hesabınla giriş yap.
2. Dosyanın bulunduğu klasörde şunu yaz:

```bash
gh attestation verify EMYDPI.zip --repo yigitislamoglu/EMYDPI --signer-workflow yigitislamoglu/EMYDPI/.github/workflows/paket.yml
```

Linux paketi için dosya adını `EMYDPI-Linux.tar.gz` yap.

**Verification succeeded** yazarsa dosya bu deponun koduyla üretilmiştir. Üretim adımları: [paket.yml](../.github/workflows/paket.yml) · [paketle.py](../.github/scripts/paketle.py)

Hata verirse dosya eski bir sürümden ya da başka bir yerden olabilir. Eski sürümlerde SHA-256 değerini karşılaştır.

## Bunlar neyi göstermez?

İkisi de dosyanın **nereden geldiğini** gösterir, içinde hata olmadığını değil. Kanıt, Windows'un "bilinmeyen yayımcı" uyarısını ya da antivirüs uyarısını da kaldırmaz. Paketteki dosyaların hepsi okunabilir, istediğini açıp bakabilirsin.

## Paketi kendin üret

Python 3 yeter. Kodu indir, klasöründe şunu yaz:

```bash
python3 .github/scripts/paketle.py --source . --output paket
```

Dosya sırası, tarihler ve satır sonları sabittir, yani aynı bilgisayarda her üretim aynı sonucu verir. Farklı bir Python sürümü dosyaları biraz farklı sıkıştırabilir. O durumda SHA-256 değişir ama zip'in içindeki dosyalar aynı kalır.

Antivirüs uyarısı için: [Sorun çözme](SORUN-COZME.md#antivirüs-uyarısı)
