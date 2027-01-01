# EMYDPI — Fedora ve Linux Kurulumu

Windows sürümündeki aynı sıfır-bağımlılıklı mantıkla çalışır: yalnızca **Python 3 standart kütüphanesi** kullanır, harici paket/sürücü gerektirmez.

## Kurulum (Fedora / Ubuntu / Arch)

```bash
cd linux
sudo bash emydpi.sh install
```

Dağıtıma göre hazırlık, kontrol ve sorun giderme adımları: [Kurulum rehberi → Linux](../docs/KURULUM.md#linux)

Kurulum şunları yapar:
1. `/opt/emydpi/emydpi.py` dosyasına kopyalar.
2. `/etc/hosts` içine yalnızca **Discord, Roblox ve Wattpad** alan adlarını ekler (Fedora SELinux `net_conf_t` etiketini koruyarak yerinde yazar).
3. `emydpi.service` (`systemd`) servisini etkinleştirir ve `127.0.0.1:443` üzerinde başlatır.

Kurulum, 443 portunu başka bir program kullanıyorsa adını yazıp durur. Servis başladıktan sonra portu gerçekten dinlediğini de kontrol eder.

## Komutlar

```bash
./emydpi.sh test        # 9 DNS sunucusunu ve 19 DPI yöntemini hattında dener
./emydpi.sh status      # Durum ve öğrenilen yöntemi gösterir
sudo ./emydpi.sh stop   # Durdurur
sudo ./emydpi.sh start  # Başlatır
sudo ./emydpi.sh lan on # Ev Modunu açar (PS5, Xbox, TV, iPhone)
sudo ./emydpi.sh uninstall  # /etc/hosts ve systemd servisini temizler
```

## Başka bir site eklemek

```bash
sudo ./emydpi.sh sites add ornek.com       # ekler, /etc/hosts'u ve servisi yeniler
./emydpi.sh sites                          # listeyi gösterir
sudo ./emydpi.sh sites disable ornek.com   # kapatır (enable ile açılır)
sudo ./emydpi.sh sites remove ornek.com    # listeden çıkarır
```

Liste `/opt/emydpi/emydpi-sites.txt` dosyasında durur. `/etc/hosts` joker desteklemediği için yalnızca sitenin kendisi ve `www` adresi yönlendirilir, `cdn.ornek.com` gibi alt adresleri ayrıca eklersin. Yalnızca adına göre engellenen siteler açılır. Adresi (IP) engellenen sitelerde işe yaramaz.

## Ev Modu (EMYDPI Kutu)

Raspberry Pi veya eski bir dizüstü gibi hep açık duran bir Linux bilgisayarı, evdeki PS5, Xbox, TV ve iPhone'lar için geçit yapar. Cihazlara hiçbir şey yüklenmez, yalnızca DNS ayarına bu bilgisayarın adresi yazılır. Kurulumda kapalı gelir.

```bash
sudo ./emydpi.sh lan on    # açar ve cihazlara yazacağın adresi gösterir
./emydpi.sh lan            # açık mı, adres ne
sudo ./emydpi.sh lan off   # kapatır
```

1. Önce EMYDPI'yi kur, sonra `lan on` yaz.
2. Güvenlik duvarın (ufw veya firewalld) açıksa komut, çalıştırman gereken izinleri yazar. EMYDPI kuralları kendisi değiştirmez. Yazılan izinler yalnızca ev ağını kapsar.
3. Modeminde bu bilgisayara sabit adres ver (statik DHCP), yoksa adres bir gün değişebilir.
4. Cihazında DNS olarak gösterilen adresi yaz. Adımlar: [Ev Modu rehberi](../docs/EV-MODU.md)

- **Bu bilgisayar kapanırsa ayarladığın cihazlarda internet durur.** Kapatmadan veya EMYDPI'yi kaldırmadan önce cihazlarda DNS'i yeniden otomatik yap.
- Yalnızca aynı ev ağındaki cihazlar kabul edilir. Seçtiğin servisler ve eklediğin siteler EMYDPI'den geçer, diğer site adları şifreli DNS ile çözülür ve günlüğe yazılmaz.
- Pi-hole, dnsmasq veya AdGuard Home aynı bilgisayarda 53 portunu kullanıyorsa Ev Modu açılmaz. `systemd-resolved` sorun çıkarmaz.
- Oyunun kendisi ve ses EMYDPI'den geçmez, doğrudan bağlanır.
- Docker, VPN ve sanal ağ adresleri kullanılmaz. Bu yüzden LXC gibi kapsayıcıların içinde çalışmaz.

## Tek servis seçimi

```bash
sudo python3 emydpi.py install --services Discord
sudo python3 emydpi.py install --services Roblox
sudo python3 emydpi.py install --services Wattpad
```
