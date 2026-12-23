# EMYDPI — Fedora ve Linux Kurulumu

Windows sürümündeki aynı sıfır-bağımlılıklı mantıkla çalışır: yalnızca **Python 3 standart kütüphanesi** kullanır, harici paket/sürücü gerektirmez.

## Kurulum (Fedora / Ubuntu / Arch)

```bash
cd linux
chmod +x emydpi.sh emydpi.py
sudo ./emydpi.sh install
```

Kurulum şunları yapar:
1. `/opt/emydpi/emydpi.py` dosyasına kopyalar.
2. `/etc/hosts` içine yalnızca **Discord, Roblox ve Wattpad** alan adlarını ekler (Fedora SELinux `net_conf_t` etiketini koruyarak yerinde yazar).
3. `emydpi.service` (`systemd`) servisini etkinleştirir ve `127.0.0.1:443` üzerinde başlatır.

## Komutlar

```bash
./emydpi.sh test        # 9 DNS sunucusunu ve 19 DPI yöntemini hattında dener
./emydpi.sh status      # Durum ve öğrenilen yöntemi gösterir
sudo ./emydpi.sh stop   # Durdurur
sudo ./emydpi.sh start  # Başlatır
sudo ./emydpi.sh uninstall  # /etc/hosts ve systemd servisini temizler
```

## Tek servis seçimi

```bash
sudo python3 emydpi.py install --services Discord
sudo python3 emydpi.py install --services Roblox
sudo python3 emydpi.py install --services Wattpad
```

## Ek site ekleme

```bash
sudo ./emydpi.sh sites add ornek.com     # ornek.com ve www.ornek.com yönlendirilir
sudo ./emydpi.sh sites remove ornek.com
sudo ./emydpi.sh sites disable ornek.com # listede kalır, yönlendirilmez (geri açmak için: enable)
./emydpi.sh sites                        # listeyi gösterir
```

Liste `/opt/emydpi/emydpi-sites.txt` dosyasında tutulur. Kuruluysa `/etc/hosts` bloğu yenilenir ve servis seçili servisler ile yöntem korunarak yeniden başlatılır. `hosts` joker desteklemediği için diğer alt alan adlarını ayrı ayrı ekle.
