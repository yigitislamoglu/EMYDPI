#!/usr/bin/env python3
# EMYDPI (Linux / Fedora) - Discord, Roblox ve Wattpad için yerel DPI/DNS atlatma
# https://github.com/yigitislamoglu/EMYDPI  (MIT)
# Harici bağımlılık yok: yalnızca Python 3 standart kütüphanesi.

import argparse
import base64
import concurrent.futures
import datetime
import http.client
import ipaddress
import os
import random
import re
import select
import shutil
import signal
import socket
import ssl
import struct
import subprocess
import sys
import threading
import time
import urllib.request

VERSION = "3.0.1"
STATE_VERSION = "v9:"

BEGIN_MARK = "# >>> EMYDPI BASLANGIC (otomatik - elle duzenlemeyin)"
END_MARK = "# <<< EMYDPI BITIS"
HOSTS_PATH = "/etc/hosts"
SERVICE_PATH = "/etc/systemd/system/emydpi.service"
INSTALL_DIR = "/opt/emydpi"

SERVICE_DOMAINS = {
    "Discord": [
        "discord.com", "www.discord.com", "canary.discord.com", "ptb.discord.com",
        "status.discord.com", "support.discord.com", "updates.discord.com", "click.discord.com",
        "discord.gg", "gateway.discord.gg", "remote-auth-gateway.discord.gg",
        "discord.media", "latency.discord.media",
        "discord.co", "discord.new", "discord.gift", "discord.dev",
        "discordapp.com", "www.discordapp.com", "cdn.discordapp.com",
        "dl.discordapp.net", "dl2.discordapp.net", "stable.dl2.discordapp.net",
        "canary.dl2.discordapp.net", "ptb.dl2.discordapp.net",
        "media.discordapp.net", "router.discordapp.net",
        "images-ext-1.discordapp.net", "images-ext-2.discordapp.net",
        "discordcdn.com",
    ],
    "Roblox": ["roblox.com", "ro.blox.com"] + [
        f"{sub}.roblox.com" for sub in [
            "www", "web", "apis", "apis.rcs", "auth", "users", "accountsettings", "accountinformation",
            "avatar", "badges", "catalog", "chat", "clientsettings", "clientsettingscdn", "contacts",
            "develop", "economy", "ecsv2", "ephemeralcounters.api", "friends", "gamejoin", "games",
            "groups", "inventory", "itemconfiguration", "locale", "notifications", "premiumfeatures",
            "presence", "privatemessages", "realtime", "realtime-signalr", "thumbnails", "trades",
            "translations", "twostepverification", "assetdelivery", "assetgame", "data", "search",
            "followings", "publish", "metrics", "lms", "client-telemetry",
            "abtesting", "adconfiguration", "billing", "setup", "create", "devforum", "en.help",
            "voice", "captcha", "usermoderation", "gamepersistence", "share", "talent", "corp", "blog",
            "about", "careers", "pulsar", "silver", "contentstore", "chatmoderation", "groupsmoderation", "textfilter",
            "gameinternationalization", "engagementpayouts", "economycreatorstats", "midas", "edge", "events",
            "assets.create", "cdn.foundation", "prod.docsiteassets", "translations-cdn", "advertise", "contentdelivery", "localizationtables", "ncs", "tracing", "csm", "translationroles",
        ]
    ],
    "Wattpad": ["wattpad.com", "www.wattpad.com", "api.wattpad.com", "img.wattpad.com",
                "a.wattpad.com", "assets.wattpad.com", "static.wattpad.com", "covers.wattpad.com"],
}

# Ayrı sunucuda duran siteler ikinci yerel adresi kullanır. Aynı adreste olurlarsa tarayıcı www ile tek bağlantıyı
# paylaşıp yanlış sunucuya gider ve 404 gösterir.
SITE_IP = "127.53.53.54"
# Her ad kendi adresini alır: ilki SITE_IP, sonrakiler 127.53.53.80 ve üstü. Sıra Windows ile aynıdır, yeni ad sona eklenir.
SITE_DOMAINS = [f"{s}.roblox.com" for s in
                ("create", "devforum", "events", "blog", "corp", "talent", "about", "careers", "en.help")] + [
    "support.wattpad.com"] + [f"{s}.roblox.com" for s in ("clientsettingscdn", "translations-cdn", "advertise", "setup")]
SITE_IPS = [SITE_IP] + [f"127.53.53.{80 + i}" for i in range(len(SITE_DOMAINS) - 1)]


def local_address(domain):
    return SITE_IPS[SITE_DOMAINS.index(domain)] if domain in SITE_DOMAINS else "127.0.0.1"


# Kullanıcının eklediği siteler: /opt/emydpi/emydpi-sites.txt, satır başına bir alan adı, "#" ile başlayan satır kapalıdır.
# /etc/hosts joker desteklemediği için yalnızca sitenin kendisi ve www yönlendirilir. Alt adlar ayrı satır olarak eklenir.
CUSTOM_IP = "127.53.53.56"
MAX_SITES = 50
# Kayıt altına alınamayan genel ekler. Windows'taki emydpi.ps1 ($PublicSuffixes) ve emydpi-proxy.cs ile aynı olmalı.
PUBLIC_SUFFIXES = {
    "com.tr", "net.tr", "org.tr", "gov.tr", "edu.tr", "k12.tr", "av.tr", "bel.tr", "gen.tr", "web.tr", "name.tr",
    "info.tr", "tv.tr", "biz.tr", "pol.tr", "tsk.tr", "dr.tr", "bbs.tr", "tel.tr", "co.uk", "org.uk", "ac.uk",
    "gov.uk", "com.au", "co.jp", "com.br", "co.in", "com.cn", "co.kr", "com.mx", "co.za", "com.ru"
}
SITE_NAME_RE = re.compile(r"^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+([a-z]{2,63}|xn--[a-z0-9-]{1,59})$")


def site_name(text):
    """'https://www.Ornek.com/sayfa' -> 'ornek.com'. Geçersizse ya da hazır servislerden birine aitse boş döner."""
    s = re.sub(r"^[a-z]+://", "", str(text).strip().lower())
    s = re.sub(r"[/?#:].*$", "", s)
    s = re.sub(r"^www\.", "", s).rstrip(".")
    if not s or len(s) > 253 or s in PUBLIC_SUFFIXES or not SITE_NAME_RE.match(s):
        return ""
    for zones in SERVICE_ZONES.values():
        for zone in zones:
            if s == zone or s.endswith("." + zone) or zone.endswith("." + s):
                return ""
    return s


def sites_path():
    return os.path.join(INSTALL_DIR if os.path.isdir(INSTALL_DIR) else os.path.dirname(os.path.abspath(__file__)), "emydpi-sites.txt")


def load_custom_sites(include_disabled=False):
    """include_disabled: [(ad, açık mı)] listesi. Değilse yalnızca açık sitelerin adları."""
    sites = []
    try:
        with open(sites_path(), "r", encoding="utf-8", errors="ignore") as f:
            for line in f:
                t = line.strip()
                name = site_name(t.lstrip("#").strip())
                if name and all(name != n for n, _ in sites) and len(sites) < MAX_SITES:
                    sites.append((name, not t.startswith("#")))
    except OSError:
        pass
    return sites if include_disabled else [n for n, on in sites if on]


def save_custom_sites(sites):
    with open(sites_path(), "w", encoding="utf-8") as f:
        f.write("".join((n if on else "# " + n) + "\n" for n, on in sites))


def hosts_block(services):
    domains = [d for s in services for d in SERVICE_DOMAINS[s]]
    lines = [f"{local_address(d)}\t{d}" for d in domains]
    for name in load_custom_sites():
        lines += [f"{CUSTOM_IP}\t{name}", f"{CUSTOM_IP}\twww.{name}"]
    return "\n".join([BEGIN_MARK] + lines + [END_MARK])


SERVICE_ZONES = {
    "Discord": [
        "discord.com", "discord.gg", "discord.media", "discord.co", "discord.new",
        "discord.gift", "discord.dev", "discordapp.com", "discordapp.net", "discordcdn.com",
    ],
    "Roblox": ["roblox.com", "ro.blox.com"],
    "Wattpad": ["wattpad.com"],
}

RESOLVERS = [
    ("Cloudflare 1.1.1.1", "https://1.1.1.1/dns-query"),
    ("Cloudflare 1.0.0.1", "https://1.0.0.1/dns-query"),
    ("Cloudflare 162.159.36.1", "https://162.159.36.1/dns-query"),
    ("Cloudflare 162.159.46.1", "https://162.159.46.1/dns-query"),
    ("Google 8.8.8.8", "https://8.8.8.8/dns-query"),
    ("Google 8.8.4.4", "https://8.8.4.4/dns-query"),
    ("AdGuard 94.140.14.140", "https://94.140.14.140/dns-query"),
    ("Quad9 9.9.9.10 (port 9953)", "udp://9.9.9.10:9953"),
    ("Quad9 149.112.112.10 (port 9953)", "udp://149.112.112.10:9953"),
]

DISCORD_FALLBACK = ["162.159.135.232", "162.159.136.232", "162.159.137.232", "162.159.138.232"]

# Linux'ta root/CAP_NET_RAW olmadan da tüm kullanıcı alanı stratejileri çalışır
STRATEGIES = [
    "splitsni", "split2", "tlsrec", "tlsrecmid", "tlsrec2",
    "oob2", "oob", "oobmid", "oobdis", "disoob", "disoobsni", "splitdis", "oobtls",
    "disordersni", "disordertls", "disorder",
    "recfrag", "multi", "frag",
]

TEST_ENDPOINTS = {
    "Wattpad": ["www.wattpad.com", "api.wattpad.com", "img.wattpad.com"],
    "Discord": ["discord.com", "gateway.discord.gg", "cdn.discordapp.com", "media.discordapp.net"],
    "Roblox": ["www.roblox.com", "auth.roblox.com", "gamejoin.roblox.com"],
}

LOG_LOCK = threading.Lock()
CACHE_LOCK = threading.Lock()
HOST_LOCK = threading.Lock()
DNS_CACHE = {}  # host -> (ips, expires_ts)
HOST_LEARNED = {}
FAIL_STREAK = {}
GOOD_RESOLVER = 0
LEARNED_IDX = 0
LAST_TUNE_TS = 0.0
LAST_TUNE_FAIL_TS = 0.0


def data_dir():
    return INSTALL_DIR if os.path.isdir(INSTALL_DIR) and os.access(INSTALL_DIR, os.W_OK) else os.path.dirname(os.path.abspath(__file__))


def log_path():
    return os.path.join(data_dir(), "emydpi.log")


def state_path():
    return os.path.join(data_dir(), "emydpi-strategy.txt")


def dns_cache_path():
    return os.path.join(data_dir(), "emydpi-dns.txt")


def log(msg):
    ts = datetime.datetime.now().strftime("%H:%M:%S")
    line = f"{ts} {msg}"
    with LOG_LOCK:
        try:
            lp = log_path()
            if os.path.exists(lp) and os.path.getsize(lp) > 512 * 1024:
                with open(lp, "r", encoding="utf-8", errors="ignore") as f:
                    tail = f.readlines()[-200:]
                with open(lp, "w", encoding="utf-8") as f:
                    f.writelines(tail)
            with open(lp, "a", encoding="utf-8") as f:
                f.write(line + "\n")
        except OSError:
            pass


def is_public_ipv4(ip_str):
    try:
        ip = ipaddress.IPv4Address(ip_str)
    except ValueError:
        return False
    b = ip.packed
    if ip.is_private or ip.is_loopback or ip.is_link_local or ip.is_multicast or ip.is_reserved or ip.is_unspecified:
        return False
    if b[0] == 100 and 64 <= b[1] <= 127:
        return False
    if b[0] == 195 and b[1] == 175 and b[2] == 254:
        return False
    return True


def is_allowed_host(host, allowed_suffixes):
    h = host.lower().rstrip(".")
    return any(h == s or h.endswith("." + s) for s in allowed_suffixes)


def build_dns_query(host, qtype=1, qid=None):
    if qid is None:
        qid = random.randint(1, 65000)
    hdr = struct.pack("!HHHHHH", qid, 0x0100, 1, 0, 0, 0)
    qname = b"".join(bytes([len(p)]) + p.encode("ascii") for p in host.strip(".").split(".") if p) + b"\x00"
    return hdr + qname + struct.pack("!HH", qtype, 1)


def skip_dns_name(buf, pos):
    while pos < len(buf):
        ln = buf[pos]
        if ln == 0:
            return pos + 1
        if (ln & 0xC0) == 0xC0:
            return pos + 2
        pos += 1 + ln
    return len(buf)


def parse_dns_answer(msg, want_type=1):
    if len(msg) < 12 or (msg[2] & 0x80) == 0:
        raise ValueError("Geçersiz DNS cevabı")
    rcode = msg[3] & 0x0F
    if rcode == 3:
        return [], 60
    if rcode != 0:
        raise OSError(f"DNS hatası: {rcode}")
    qd = struct.unpack("!H", msg[4:6])[0]
    an = struct.unpack("!H", msg[6:8])[0]
    pos = 12
    for _ in range(qd):
        pos = skip_dns_name(msg, pos) + 4
    ips = []
    ttl = 300
    first = True
    for _ in range(an):
        pos = skip_dns_name(msg, pos)
        if pos + 10 > len(msg):
            break
        rtype, _, rttl, rdlen = struct.unpack("!HHIH", msg[pos:pos + 10])
        pos += 10
        if pos + rdlen > len(msg):
            break
        if rtype == want_type:
            if want_type == 1 and rdlen == 4:
                ip_str = ".".join(str(b) for b in msg[pos:pos + 4])
                if is_public_ipv4(ip_str):
                    ips.append(ip_str)
            elif want_type == 16 and rdlen > 1:
                slen = min(msg[pos], rdlen - 1)
                ips.append(msg[pos + 1:pos + 1 + slen].decode("ascii", errors="ignore"))
            if first:
                ttl = rttl
                first = False
        pos += rdlen
    return ips, ttl


def query_one_resolver(idx, host, qtype=1, timeout=3.0):
    _, url = RESOLVERS[idx]
    q = build_dns_query(host, qtype)
    if url.startswith("udp://"):
        hp = url[6:].split(":")
        sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        sock.settimeout(timeout)
        try:
            sock.sendto(q, (hp[0], int(hp[1])))
            resp, _ = sock.recvfrom(2048)
            return parse_dns_answer(resp, qtype)
        finally:
            sock.close()
    ctx = ssl.create_default_context()
    req = urllib.request.Request(
        url,
        data=q,
        headers={
            "Content-Type": "application/dns-message",
            "Accept": "application/dns-message",
        },
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=timeout, context=ctx) as resp:
        raw = resp.read()
    return parse_dns_answer(raw, qtype)


def lookup_doh(host, qtype=1):
    global GOOD_RESOLVER
    order = [GOOD_RESOLVER] + [i for i in range(len(RESOLVERS)) if i != GOOD_RESOLVER]
    for idx in order:
        try:
            ips, ttl = query_one_resolver(idx, host, qtype, timeout=2.5)
            if ips or RESOLVERS[idx][1].startswith("https"):
                GOOD_RESOLVER = idx
                if qtype == 1 and ips:
                    ttl = max(60, min(ttl, 1800))
                    with CACHE_LOCK:
                        DNS_CACHE[host] = (ips, time.time() + ttl)
                    save_dns_cache()
                return ips
        except Exception:
            continue
    return None


def save_dns_cache():
    try:
        with CACHE_LOCK:
            lines = [f"{h} {','.join(ips)}" for h, (ips, _) in DNS_CACHE.items() if ips]
        with open(dns_cache_path(), "w", encoding="utf-8") as f:
            f.write("\n".join(lines) + "\n")
    except OSError:
        pass


def load_dns_cache(allowed_suffixes):
    try:
        p = dns_cache_path()
        if not os.path.exists(p):
            return
        with open(p, "r", encoding="utf-8") as f:
            for line in f:
                parts = line.strip().split(" ", 1)
                if len(parts) != 2 or not is_allowed_host(parts[0], allowed_suffixes):
                    continue
                ips = [ip for ip in parts[1].split(",") if is_public_ipv4(ip)]
                if ips:
                    DNS_CACHE[parts[0]] = (ips, 0.0)
    except OSError:
        pass


def embedded_address(host):
    # Roblox veri merkezi adları adresi içinde taşır: sin2-128-116-97-3.roblox.com -> 128.116.97.3
    # Bu adlar için DNS beklenmez. Yerel ve özel ağ adresleri kabul edilmez.
    zone = ".roblox.com"
    if not host.endswith(zone):
        return None
    parts = host[:-len(zone)].split("-")
    if len(parts) != 5 or not parts[0] or "." in parts[0]:
        return None
    octets = []
    for part in parts[1:]:
        if not (1 <= len(part) <= 3 and part.isascii() and part.isdigit() and int(part) <= 255):
            return None
        octets.append(int(part))
    a, b = octets[0], octets[1]
    if a in (0, 10, 127) or a >= 224 or (a, b) in ((169, 254), (192, 168)):
        return None
    if (a == 172 and 16 <= b <= 31) or (a == 100 and 64 <= b <= 127):
        return None
    return ".".join(str(o) for o in octets)


# Roblox en yakın oyun sunucusunu bu adlara bağlanma süresinden bulur. Ev modunda bu bilgisayara yönlenirlerse
# bütün sunucular yakın görünür. Hat bu adları kesmiyorsa cihaza gerçek adresleri verilir.
DATA_CENTERS = ("fra2-128-116-5-3", "ams2-128-116-21-3", "lhr4-128-116-31-3", "lga2-128-116-32-3")
DATA_CENTER_STATE = {"direct": False, "next": 0.0}
DATA_CENTER_LOCK = threading.Lock()


def check_data_centers():
    hosts = [name + ".roblox.com" for name in DATA_CENTERS]
    with concurrent.futures.ThreadPoolExecutor(len(hosts)) as pool:
        opened = sum(ms >= 0 for ms in pool.map(lambda h: probe_strategy(h, embedded_address(h), "plain"), hosts))
    DATA_CENTER_STATE["direct"] = opened >= 2
    DATA_CENTER_STATE["next"] = time.monotonic() + (3600 if opened >= 2 else 600)


def data_centers_direct():
    with DATA_CENTER_LOCK:
        due = time.monotonic() >= DATA_CENTER_STATE["next"]
        if due:
            DATA_CENTER_STATE["next"] = time.monotonic() + 60
    if due:
        threading.Thread(target=check_data_centers, daemon=True).start()
    return DATA_CENTER_STATE["direct"]


def resolve_host(host):
    direct = embedded_address(host)
    if direct:
        return [direct]
    with CACHE_LOCK:
        entry = DNS_CACHE.get(host)
        if entry:
            ips, exp = entry
            if exp > time.time():
                return ips
            threading.Thread(target=lookup_doh, args=(host, 1), daemon=True).start()
            return ips
    ips = lookup_doh(host, 1)
    if ips is None and any(host == z or host.endswith("." + z) for z in SERVICE_ZONES["Discord"]) and not host.endswith(".discord.media"):
        return DISCORD_FALLBACK
    return ips


def parse_sni(body):
    try:
        if body[0] != 0x01:
            return None, -1, 0
        p = 4 + 2 + 32
        p += 1 + body[p]
        p += 2 + ((body[p] << 8) | body[p + 1])
        p += 1 + body[p]
        ext_end = min(len(body), p + 2 + ((body[p] << 8) | body[p + 1]))
        p += 2
        while p + 4 <= ext_end:
            etype = (body[p] << 8) | body[p + 1]
            elen = (body[p + 2] << 8) | body[p + 3]
            p += 4
            if etype == 0:
                q = p + 2
                if body[q] == 0:
                    nlen = (body[q + 1] << 8) | body[q + 2]
                    noff = q + 3
                    if 0 < nlen <= 253 and noff + nlen <= len(body):
                        name = body[noff:noff + nlen].decode("ascii", errors="ignore").lower()
                        if re.fullmatch(r"[a-z0-9.-]+", name):
                            return name, noff, nlen
                return None, -1, 0
            p += elen
    except IndexError:
        pass
    return None, -1, 0


def tls_record(hdr, data):
    return hdr[:3] + struct.pack("!H", len(data)) + data


def send_all(sock, data):
    view = memoryview(data)
    while len(view) > 0:
        n = sock.send(view)
        view = view[n:]


def send_lost(sock, data):
    old_ttl = sock.getsockopt(socket.IPPROTO_IP, socket.IP_TTL)
    sock.setsockopt(socket.IPPROTO_IP, socket.IP_TTL, 1)
    try:
        send_all(sock, data)
    finally:
        sock.setsockopt(socket.IPPROTO_IP, socket.IP_TTL, old_ttl)


def send_bye_oob(sock, data):
    sock.send(data + b"a", socket.MSG_OOB)


def send_dis_oob(sock, data):
    old_ttl = sock.getsockopt(socket.IPPROTO_IP, socket.IP_TTL)
    sock.setsockopt(socket.IPPROTO_IP, socket.IP_TTL, 1)
    try:
        send_bye_oob(sock, data)
        time.sleep(0.005)
    finally:
        sock.setsockopt(socket.IPPROTO_IP, socket.IP_TTL, old_ttl)


def send_client_hello(sock, hdr, body, name_off, name_len, strategy):
    sock.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
    a = name_off + 1
    split_at = max(1, min(len(body) - 1, name_off + max(1, name_len // 2)))
    all_pkt = hdr + body

    if strategy == "oob2":
        send_bye_oob(sock, all_pkt[:1])
        time.sleep(0.005)
        send_all(sock, all_pkt[1:])
    elif strategy == "oob":
        send_bye_oob(sock, all_pkt[:5 + a])
        time.sleep(0.005)
        send_all(sock, all_pkt[5 + a:])
    elif strategy == "oobmid":
        send_bye_oob(sock, all_pkt[:5 + split_at])
        time.sleep(0.005)
        send_all(sock, all_pkt[5 + split_at:])
    elif strategy == "oobdis":
        cut1 = 5 + a
        dlen = min(2, len(all_pkt) - cut1 - 1)
        send_bye_oob(sock, all_pkt[:cut1])
        time.sleep(0.004)
        if dlen > 0:
            send_lost(sock, all_pkt[cut1:cut1 + dlen])
        send_all(sock, all_pkt[cut1 + dlen:])
    elif strategy == "disoob":
        send_dis_oob(sock, all_pkt[:1])
        send_all(sock, all_pkt[1:])
    elif strategy == "disoobsni":
        send_dis_oob(sock, all_pkt[:5 + a])
        send_all(sock, all_pkt[5 + a:])
    elif strategy == "splitdis":
        cut2 = min(len(all_pkt) - 1, 5 + name_off + 2)
        send_all(sock, all_pkt[:1])
        time.sleep(0.004)
        send_lost(sock, all_pkt[1:cut2])
        send_all(sock, all_pkt[cut2:])
    elif strategy == "oobtls":
        send_bye_oob(sock, tls_record(hdr, body[:a]))
        time.sleep(0.005)
        send_all(sock, tls_record(hdr, body[a:]))
    elif strategy == "disorder":
        send_lost(sock, all_pkt[:2])
        send_all(sock, all_pkt[2:])
    elif strategy == "disordersni":
        send_lost(sock, all_pkt[:5 + a])
        send_all(sock, all_pkt[5 + a:])
    elif strategy == "disordertls":
        send_lost(sock, tls_record(hdr, body[:a]))
        send_all(sock, tls_record(hdr, body[a:]))
    elif strategy == "split2":
        send_all(sock, all_pkt[:2])
        time.sleep(0.005)
        send_all(sock, all_pkt[2:])
    elif strategy == "splitsni":
        send_all(sock, all_pkt[:2])
        time.sleep(0.004)
        send_all(sock, all_pkt[2:5 + split_at])
        time.sleep(0.004)
        send_all(sock, all_pkt[5 + split_at:])
    elif strategy == "tlsrec":
        send_all(sock, tls_record(hdr, body[:a]))
        time.sleep(0.005)
        send_all(sock, tls_record(hdr, body[a:]))
    elif strategy == "tlsrecmid":
        send_all(sock, tls_record(hdr, body[:split_at]))
        time.sleep(0.005)
        send_all(sock, tls_record(hdr, body[split_at:]))
    elif strategy == "tlsrec2":
        c2 = min(5, len(body) - 1)
        send_all(sock, tls_record(hdr, body[:c2]))
        time.sleep(0.005)
        send_all(sock, tls_record(hdr, body[c2:]))
    elif strategy == "recfrag":
        send_all(sock, tls_record(hdr, body[:split_at]))
        r2 = tls_record(hdr, body[split_at:])
        end = min(len(r2), 5 + name_len)
        for i in range(end):
            send_all(sock, r2[i:i + 1])
        if end < len(r2):
            send_all(sock, r2[end:])
    elif strategy == "multi":
        chunks = [tls_record(hdr, body[:name_off])]
        p = name_off
        end = name_off + name_len
        while p < end:
            step = min(3, end - p)
            chunks.append(tls_record(hdr, body[p:p + step]))
            p += step
        chunks.append(tls_record(hdr, body[end:]))
        for ch in chunks:
            send_all(sock, ch)
    elif strategy == "frag":
        end = min(len(all_pkt), 5 + name_off + name_len + 2)
        for i in range(end):
            send_all(sock, all_pkt[i:i + 1])
        if end < len(all_pkt):
            send_all(sock, all_pkt[end:])
    else:
        send_all(sock, all_pkt)


def probe_strategy(host, ip, strategy, timeout=3.0):
    # Tam TLS doğrulaması ve HTTP yanıtı ile bağlantı kurulum süresini ölç.
    t0 = time.monotonic()
    try:
        incoming, outgoing = ssl.MemoryBIO(), ssl.MemoryBIO()
        tls = ssl.create_default_context().wrap_bio(incoming, outgoing, server_hostname=host)
        try:
            tls.do_handshake()
        except ssl.SSLWantReadError:
            pass
        hello = outgoing.read()
        length = int.from_bytes(hello[3:5], "big")
        body = hello[5:5 + length]
        name, offset, size = parse_sni(body)
        if name != host:
            return -1
        with socket.create_connection((ip, 443), timeout=timeout) as sock:
            send_client_hello(sock, hello[:5], body, offset, size, strategy)
            sock.sendall(hello[5 + length:])
            sent = False
            response = bytearray()
            while time.monotonic() - t0 < timeout:
                try:
                    if not sent:
                        tls.do_handshake()
                        tls.write(f"HEAD / HTTP/1.1\r\nHost: {host}\r\nConnection: close\r\n\r\n".encode())
                        sent = True
                    data = tls.read(256)
                    if not data:
                        return -1
                    response.extend(data)
                    if b"\n" in response or len(response) >= 256:
                        return int((time.monotonic() - t0) * 1000) if re.match(rb"HTTP/1\.[01] [1-5]\d\d ", response) else -1
                except ssl.SSLWantReadError:
                    pending = outgoing.read()
                    if pending:
                        sock.sendall(pending)
                    remaining = timeout - (time.monotonic() - t0)
                    if remaining <= 0:
                        return -1
                    sock.settimeout(remaining)
                    data = sock.recv(32768)
                    if not data:
                        return -1
                    incoming.write(data)
        return -1
    except Exception:
        return -1


def build_minimal_client_hello(host):
    sni_bytes = host.encode("ascii")
    sni_entry = struct.pack("!BH", 0, len(sni_bytes)) + sni_bytes
    sni_list = struct.pack("!H", len(sni_entry)) + sni_entry
    ext_sni = struct.pack("!HH", 0x0000, len(sni_list)) + sni_list
    ext_groups = struct.pack("!HHHHH", 0x000A, 6, 4, 0x001D, 0x0017)      # x25519, secp256r1
    ext_ec_fmt = struct.pack("!HHBB", 0x000B, 2, 1, 0)                  # uncompressed
    ext_sig_alg = struct.pack("!HHHHHH", 0x000D, 8, 6, 0x0403, 0x0804, 0x0401)
    exts = ext_sni + ext_groups + ext_ec_fmt + ext_sig_alg
    ciphers = struct.pack("!HHHH", 0xC02B, 0xC02F, 0xC02C, 0xC030)
    ciphers_block = struct.pack("!H", len(ciphers)) + ciphers
    body = (
        b"\x03\x03"
        + os.urandom(32)
        + b"\x00"
        + ciphers_block
        + b"\x01\x00"
        + struct.pack("!H", len(exts))
        + exts
    )
    return b"\x01" + struct.pack("!I", len(body))[1:] + body


def probe_all(host, ip):
    results = [-1] * len(STRATEGIES)
    with concurrent.futures.ThreadPoolExecutor(max_workers=len(STRATEGIES)) as ex:
        futs = {ex.submit(probe_strategy, host, ip, s): i for i, s in enumerate(STRATEGIES)}
        for fut in concurrent.futures.as_completed(futs):
            results[futs[fut]] = fut.result()
    return results


def read_exact(sock, n):
    buf = bytearray()
    while len(buf) < n:
        chunk = sock.recv(n - len(buf))
        if not chunk:
            return None
        buf.extend(chunk)
    return bytes(buf)


def relay_pipe(src, dst):
    try:
        while True:
            data = src.recv(32768)
            if not data:
                break
            send_all(dst, data)
    except OSError:
        pass
    finally:
        try:
            dst.shutdown(socket.SHUT_WR)
        except OSError:
            pass


def relay_connection(client, remote):
    # İndirme mevcut iş parçacığında, yükleme tek yardımcı iş parçacığında ilerler.
    upload = threading.Thread(target=relay_pipe, args=(client, remote), daemon=True)
    upload.start()
    relay_pipe(remote, client)
    upload.join()


def handle_client(client_sock, allowed_suffixes, mode):
    global LEARNED_IDX
    remote = None
    try:
        client_sock.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
        client_sock.settimeout(5.0)
        hdr = read_exact(client_sock, 5)
        if not hdr or hdr[0] != 0x16:
            return
        rec_len = struct.unpack("!H", hdr[3:5])[0]
        if rec_len <= 0 or rec_len > 16384:
            return
        body = read_exact(client_sock, rec_len)
        if not body:
            return
        host, noff, nlen = parse_sni(body)
        if not host or not is_allowed_host(host, allowed_suffixes):
            return
        custom = is_allowed_host(host, CUSTOM_SITES)      # eklenen site genel yöntemi değiştirmez
        ips = resolve_host(host)
        if not ips:
            return

        if mode != "auto":
            chosen = [mode]
        else:
            with HOST_LOCK:
                hl = HOST_LEARNED.get(host, LEARNED_IDX)
            chosen = [STRATEGIES[hl]] + [s for i, s in enumerate(STRATEGIES) if i != hl]

        connected_sock = None
        for idx_try, strat in enumerate(chosen):
            ip = ips[idx_try % len(ips)]
            rsock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
            rsock.settimeout(3.0)
            try:
                rsock.connect((ip, 443))
                send_client_hello(rsock, hdr, body, noff, nlen, strat)
                first_reply = rsock.recv(16384)
                if not first_reply or first_reply[0] != 0x16:
                    rsock.close()
                    continue
                connected_sock = rsock
                if mode == "auto":
                    s_idx = STRATEGIES.index(strat)
                    with HOST_LOCK:
                        HOST_LEARNED[host] = s_idx
                    if custom:
                        pass
                    elif idx_try == 0:
                        FAIL_STREAK[s_idx] = 0
                    elif s_idx != LEARNED_IDX:
                        LEARNED_IDX = s_idx
                        save_learned(s_idx)
                break
            except Exception:
                rsock.close()
                if mode == "auto" and idx_try == 0 and not custom:
                    s_idx = STRATEGIES.index(strat)
                    FAIL_STREAK[s_idx] = FAIL_STREAK.get(s_idx, 0) + 1

        if not connected_sock:
            if sys.platform == "darwin" and (host == "updates.discord.com" or host.endswith(".dl2.discordapp.net")):
                log(f"[!] {host} başarısız")
            return
        remote = connected_sock
        send_all(client_sock, first_reply)
        if sys.platform == "darwin" and (host == "updates.discord.com" or host.endswith(".dl2.discordapp.net")):
            log(f"[+] {host} bağlandı · {strat}")
        client_sock.settimeout(None)
        remote.settimeout(None)
        relay_connection(client_sock, remote)
    except Exception:
        pass
    finally:
        try:
            client_sock.close()
        except OSError:
            pass
        if remote:
            try:
                remote.close()
            except OSError:
                pass


def load_learned():
    global LEARNED_IDX
    try:
        if os.path.exists(state_path()):
            s = open(state_path(), "r", encoding="utf-8").read().strip()
            if s.startswith(STATE_VERSION):
                name = s[len(STATE_VERSION):]
                if name in STRATEGIES:
                    LEARNED_IDX = STRATEGIES.index(name)
    except OSError:
        pass


def save_learned(idx):
    try:
        with open(state_path(), "w", encoding="utf-8") as f:
            f.write(STATE_VERSION + STRATEGIES[idx])
        log(f"[i] Bu hatta işe yarayan yöntem kaydedildi: {STRATEGIES[idx]}")
    except OSError:
        pass


# ================= ev modu (konsol, TV, iPhone) =================
# Kullanıcı açarsa bu bilgisayarın ev ağı adresinde 443 ve 53 dinlenir. Cihazlar DNS olarak bu adresi kullanır.
# Yalnızca aynı alt ağdaki cihazlar kabul edilir. Buradaki hatalar bilgisayarın kendi bağlantısını etkilemez.
# Davranış Windows'taki emydpi-proxy.cs "ev modu" bölümüyle aynı olmalı.
LAN_HTTPS_PORT = 443
LAN_DNS_PORT = 53
LAN_RECHECK = 15.0          # ağ adresi değişti mi diye bakma aralığı (saniye)
MAX_LAN_CONNECTIONS = 256
MAX_LAN_QUERIES = 64
LAN_GUIDE = "https://github.com/yigitislamoglu/EMYDPI/blob/main/docs/EV-MODU.md"
PRIVATE_LANS = [ipaddress.IPv4Network(n) for n in ("10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16")]


def lan_path():
    return os.path.join(os.path.dirname(sites_path()), "emydpi-lan.txt")


def lan_enabled():
    """Ayar dosyası yoksa ev modu kapalıdır."""
    try:
        with open(lan_path(), "r", encoding="utf-8", errors="ignore") as f:
            return f.read().strip() == "on"
    except OSError:
        return False


def save_lan(on):
    if on:
        with open(lan_path(), "w", encoding="utf-8") as f:
            f.write("on\n")
        os.chmod(lan_path(), 0o644)      # durum komutu root olmadan da okuyabilsin
    elif os.path.exists(lan_path()):
        os.remove(lan_path())


def interface_ipv4(name):
    """Arayüzün (adres, ağ maskesi) bilgisi. Yalnızca Linux."""
    import fcntl
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
        req = struct.pack("256s", name.encode()[:15])
        addr = fcntl.ioctl(s.fileno(), 0x8915, req)[20:24]      # SIOCGIFADDR
        mask = fcntl.ioctl(s.fileno(), 0x891B, req)[20:24]      # SIOCGIFNETMASK
    return socket.inet_ntoa(addr), socket.inet_ntoa(mask)


def find_lan_points(route_path="/proc/net/route", sys_net="/sys/class/net", address_of=interface_ipv4):
    """Modeme bağlı Ethernet ve Wi-Fi arayüzleri: [(arayüz, IPv4Interface)]. VPN, Docker ve sanal köprüler atlanır."""
    names = []
    try:
        with open(route_path, "r", encoding="ascii", errors="ignore") as f:
            for line in f.readlines()[1:]:
                c = line.split()
                # Yalnızca ağ geçidi olan varsayılan yol
                if len(c) > 7 and c[1] == "00000000" and c[7] == "00000000" and int(c[3], 16) & 3 == 3 and c[0] not in names:
                    names.append(c[0])
    except (OSError, ValueError):
        return []

    def physical(name):
        return os.path.exists(os.path.join(sys_net, name, "device"))

    found = []
    for name in names:
        try:
            # Köprü, bond ve VLAN arayüzü ancak altında gerçek bir ağ kartı varsa kabul edilir
            lower = [n[6:] for n in os.listdir(os.path.join(sys_net, name)) if n.startswith("lower_")]
            if not physical(name) and not any(physical(n) for n in lower):
                continue
            point = ipaddress.IPv4Interface("/".join(address_of(name)))
        except (OSError, ValueError):
            continue
        if any(point.ip in n for n in PRIVATE_LANS) and point.network.prefixlen >= 8:
            found.append((name, point))
    return found


DOH_LOCK = threading.Lock()
DOH_IDLE = {}               # sunucu -> [(bağlantı, bırakıldığı an)]
DOH_CONTEXT = None


def exchange_dns(idx, query, timeout=3.0):
    """Ham DNS sorusunu sunucuya iletir. Şifreli bağlantılar tekrar kullanılır, her soruda yeni TLS kurulmaz."""
    global DOH_CONTEXT
    url = RESOLVERS[idx][1]
    if url.startswith("udp://"):
        ip, port = url[6:].split(":")
        ask = os.urandom(2) + query[2:]
        end = time.monotonic() + timeout
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
            s.connect((ip, int(port)))
            s.send(ask)
            while True:
                s.settimeout(max(0.01, end - time.monotonic()))
                answer = s.recv(4096)
                if answer[:2] == ask[:2]:
                    return answer
    server, path = url[len("https://"):].split("/", 1)
    while True:
        conn = None
        with DOH_LOCK:
            if DOH_CONTEXT is None:
                DOH_CONTEXT = ssl.create_default_context()
            idle = DOH_IDLE.setdefault(server, [])
            while idle and conn is None:
                conn, since = idle.pop()
                if time.monotonic() - since > 30:
                    conn.close()
                    conn = None
        reused = conn is not None
        if not reused:
            conn = http.client.HTTPSConnection(server, timeout=timeout, context=DOH_CONTEXT)
        try:
            conn.request("POST", "/" + path, b"\0\0" + query[2:],
                         {"Content-Type": "application/dns-message", "Accept": "application/dns-message"})
            resp = conn.getresponse()
            answer = resp.read(65536)
            if resp.status != 200:
                raise OSError(f"HTTP {resp.status}")
        except (OSError, http.client.HTTPException) as e:
            conn.close()
            if reused and not isinstance(e, socket.timeout):
                continue                 # sunucu boşta duran bağlantıyı kapatmış, yenisiyle dene
            raise
        with DOH_LOCK:
            if not resp.will_close and len(idle) < 8:
                idle.append((conn, time.monotonic()))
                conn = None
        if conn:
            conn.close()
        return answer


def forward_dns(query):
    """Servislere ait olmayan soru. Ad günlüğe yazılmaz. Cevap gelmezse sıradaki sunucular da denenir. Bulunamazsa None."""
    order = []
    for r in (GOOD_RESOLVER, 0, 1, 4, 6, 7):
        if r not in order:
            order.append(r)
    gate = threading.Condition()
    won, done = [], []

    def ask(r):
        global GOOD_RESOLVER
        answer = None
        try:
            answer = exchange_dns(r, query)
            if len(answer) < 12 or not answer[2] & 0x80 or answer[3] & 0x0F not in (0, 3):
                answer = None
        except Exception:
            pass
        with gate:
            done.append(r)
            if answer and not won:
                won.append(answer)
                if RESOLVERS[r][1].startswith("https"):
                    GOOD_RESOLVER = r
            gate.notify_all()

    for i, r in enumerate(order):
        threading.Thread(target=ask, args=(r,), daemon=True).start()
        with gate:
            gate.wait_for(lambda: won or len(done) > i, 0.5)
            if won:
                break
    with gate:
        gate.wait_for(lambda: won or len(done) == len(order), 2.5)
        return won[0] if won else None


def answer_lan_dns(query, lan_ip, allowed_suffixes, forward=forward_dns):
    """Servis adları bu bilgisayara yönlenir, diğer adlar değiştirilmeden şifreli DNS'e aktarılır. Geçersiz soruda None."""
    n = len(query)
    if n < 17 or query[2] & 0x80 or query[4:6] != b"\0\1":
        return None
    labels = []
    p = 12
    while p < n and query[p]:
        ln = query[p]
        if ln > 63 or p + 1 + ln >= n:
            return None
        labels.append(query[p + 1:p + 1 + ln].decode("latin-1"))
        p += 1 + ln
    q_end = p + 5
    if q_end > n:
        return None
    qtype = (query[p + 1] << 8) | query[p + 2]
    host = ".".join(labels).lower()

    def reply(rcode, ips=()):
        head = query[:2] + bytes([0x80 | (query[2] & 1), 0x80 | rcode, 0, 1, 0, len(ips), 0, 0, 0, 0])
        records = b"".join(b"\xc0\x0c\0\1\0\1\0\0\0\x3c\0\4" + socket.inet_aton(ip) for ip in ips)
        return head + query[12:q_end] + records

    if not is_allowed_host(host, allowed_suffixes):
        answer = forward(query)
        return query[:2] + answer[2:] if answer else reply(2)      # SERVFAIL
    if qtype != 1:
        return reply(0)                  # AAAA ve HTTPS kaydı boş döner, cihaz IPv4 adresini kullanır
    # Ses sunucuları (*.discord.media) farklı portlar kullanabildiği için gerçek adresleri verilir
    if host.endswith(".discord.media") and host != "latency.discord.media":
        ips = resolve_host(host)
        return reply(2) if ips is None else reply(0 if ips else 3, ips[:16])
    center = embedded_address(host)
    if center and data_centers_direct():
        return reply(0, [center])
    return reply(0, [lan_ip])


class LanPoint:
    """Ev ağındaki bir adres: 443, 53/UDP ve 53/TCP dinleyicileri ve onları bekleyen tek iş parçacığı."""

    def __init__(self, home, point):
        self.home, self.point, self.ip = home, point, str(point.ip)
        self.closed = threading.Event()
        self.socks = []
        port = home.https_port
        try:
            for kind, port in ((socket.SOCK_STREAM, home.https_port), (socket.SOCK_DGRAM, home.dns_port), (socket.SOCK_STREAM, home.dns_port)):
                s = socket.socket(socket.AF_INET, kind)
                self.socks.append(s)
                if kind == socket.SOCK_STREAM:      # UDP'de kullanılmaz: başka DNS programının portuna ortak olunmasın
                    s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
                s.bind((self.ip, port))
                if kind == socket.SOCK_STREAM:
                    s.listen(64)
                s.setblocking(False)
        except OSError as e:
            for s in self.socks:
                s.close()
            e.lan_port = port
            raise
        self.https, self.udp, self.tcp = self.socks
        self.thread = threading.Thread(target=self.loop, daemon=True)
        self.thread.start()

    def accepts(self, ip):
        return ipaddress.IPv4Address(ip) in self.point.network

    def close(self):
        self.closed.set()
        self.thread.join(3)

    def loop(self):
        while not self.closed.is_set():
            try:
                ready, _, _ = select.select(self.socks, [], [], 0.5)
                for s in ready:
                    if s is self.udp:
                        data, peer = s.recvfrom(1500)
                        if self.accepts(peer[0]):
                            self.home.start(self.home.queries, self.serve_udp, data, peer)
                        continue
                    client, peer = s.accept()
                    client.setblocking(True)
                    serve = self.serve_https if s is self.https else self.serve_tcp
                    if not self.accepts(peer[0]):
                        client.close()
                    elif not self.home.start(self.home.connections, serve, client, peer):
                        client.close()
                        self.home.log_once("full", 60, "[!] Ev Modu: çok fazla bağlantı var, yenisi kabul edilmedi.")
            except BlockingIOError:
                pass
            except (OSError, ValueError):
                self.closed.wait(0.2)
        for s in self.socks:
            s.close()

    def answer(self, data, peer):
        # Yalnızca ev içi adres yazılır, sorulan ad yazılmaz.
        self.home.log_once("dev" + peer[0], 600, f"[+] Ev Modu: {peer[0]} cihazı bağlandı")
        return answer_lan_dns(data, self.ip, self.home.allowed, self.home.forward)

    def serve_udp(self, data, peer):
        a = self.answer(data, peer)
        if not a:
            return
        # Uzun cevabı kesip TC işaretle, cihaz aynı soruyu TCP ile sorar.
        if len(a) > 1232 or (len(a) > 512 and data[10:12] == b"\0\0"):
            a = a[:2] + bytes([a[2] | 2]) + a[3:6] + b"\0" * 6 + a[12:skip_dns_name(a, 12) + 4]
        self.udp.sendto(a, peer)

    def serve_tcp(self, client, peer):
        with client:
            client.settimeout(5.0)
            for _ in range(16):
                head = read_exact(client, 2)
                size = struct.unpack("!H", head)[0] if head else 0
                if not 17 <= size <= 1500:
                    return
                data = read_exact(client, size)
                if not data or not self.home.queries.acquire(blocking=False):
                    return
                try:
                    a = self.answer(data, peer)
                finally:
                    self.home.queries.release()
                if not a:
                    return
                client.sendall(struct.pack("!H", len(a)) + a)

    def serve_https(self, client, peer):
        # Cihaz ağdan sessizce ayrılırsa bağlantı bir dakika sonra yoklanır ve bırakılır.
        client.setsockopt(socket.SOL_SOCKET, socket.SO_KEEPALIVE, 1)
        for name, value in (("TCP_KEEPIDLE", 60), ("TCP_KEEPINTVL", 5), ("TCP_KEEPCNT", 5)):
            if hasattr(socket, name):
                client.setsockopt(socket.IPPROTO_TCP, getattr(socket, name), value)
        handle_client(client, self.home.allowed, self.home.mode)


class HomeMode:
    def __init__(self, allowed_suffixes, mode="auto", source=None, https_port=None, dns_port=None, forward=forward_dns,
                 max_connections=MAX_LAN_CONNECTIONS, max_queries=MAX_LAN_QUERIES):
        self.allowed, self.mode, self.forward = allowed_suffixes, mode, forward
        self.source = source or find_lan_points
        self.https_port = LAN_HTTPS_PORT if https_port is None else https_port
        self.dns_port = LAN_DNS_PORT if dns_port is None else dns_port
        self.connections = threading.BoundedSemaphore(max_connections)
        self.queries = threading.BoundedSemaphore(max_queries)
        self.points = []
        self.logged = {}
        self.log_lock = threading.Lock()

    def log_once(self, key, seconds, text):
        now = time.monotonic()
        with self.log_lock:
            if self.logged.get(key, 0) > now:
                return
            if len(self.logged) > 512:
                self.logged = {k: t for k, t in self.logged.items() if t > now}
            self.logged[key] = now + seconds
        log(text)

    def start(self, slots, work, *args):
        """Sınır dolmadıysa işi ayrı iş parçacığında başlatır."""
        if not slots.acquire(blocking=False):
            return False

        def run():
            try:
                work(*args)
            except Exception:
                pass
            finally:
                slots.release()

        try:
            threading.Thread(target=run, daemon=True).start()
            return True
        except RuntimeError:
            slots.release()
            return False

    def sync(self, enabled=True):
        """Dinlenen adresleri ağın güncel hâline getirir. Ev modu kapalıyken hepsini bırakır. Hata fırlatmaz."""
        if not enabled and not self.points:
            return
        wanted = []
        if enabled:
            try:
                wanted = [p for _, p in self.source()]
            except Exception as e:
                self.log_once("find", 600, f"[!] Ev Modu: ağ adresi okunamadı: {e}")
            if not wanted:
                self.log_once("none", 600, "[!] Ev Modu: modeme bağlı bir ev ağı bulunamadı.")
        for old in list(self.points):
            if old.point in wanted:
                wanted.remove(old.point)
            else:
                old.close()
                self.points.remove(old)
        for point in wanted:
            try:
                # Çok bağlantıda bellek yetsin diye (özellikle 32 bit Raspberry Pi) küçük yığın
                threading.stack_size(512 * 1024)
                self.points.append(LanPoint(self, point))
                self.logged.pop(f"port{point.ip}", None)
                log(f"[+] Ev Modu açık · cihazlarda DNS olarak {point.ip} yazılacak")
            except (OSError, RuntimeError) as e:
                self.log_once(f"port{point.ip}", 600, f"[!] Ev Modu: {point.ip} adresinde {getattr(e, 'lan_port', '?')} portu açılamadı: {e}")

    def stop(self):
        self.sync(False)


CUSTOM_SITES = []


def run_proxy(port=443, mode="auto", services=("Discord", "Roblox"), stop=None):
    allowed = [z for svc in services for z in SERVICE_ZONES.get(svc, [])]
    CUSTOM_SITES[:] = load_custom_sites()
    allowed += CUSTOM_SITES
    load_learned()
    load_dns_cache(allowed)
    srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    srv.bind(("127.0.0.1", port))
    srv.listen(128)
    listeners = [srv]
    if sys.platform != "darwin":
        for site_ip in SITE_IPS:
            sites = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
            try:
                sites.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
                sites.bind((site_ip, port))
                sites.listen(64)
                listeners.append(sites)
            except OSError as e:
                sites.close()
                log(f"[!] {site_ip}:{port} açılamadı, create.roblox.com gibi siteler açılmayabilir: {e}")
                break
        if CUSTOM_SITES:
            extra = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
            try:
                extra.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
                extra.bind((CUSTOM_IP, port))
                extra.listen(64)
                listeners.append(extra)
                log("[i] Eklediğin siteler: " + ", ".join(CUSTOM_SITES))
            except OSError as e:
                extra.close()
                log(f"[!] {CUSTOM_IP}:{port} açılamadı, eklediğin siteler açılmayabilir: {e}")
    log(f"[+] EMYDPI {VERSION} (Linux) başladı · yöntem: {mode} (son: {STRATEGIES[LEARNED_IDX]})")

    home = HomeMode(allowed, mode)
    next_sync = 0.0
    stop_ev = stop or threading.Event()
    if threading.current_thread() is threading.main_thread():
        signal.signal(signal.SIGTERM, lambda *_: stop_ev.set())
        signal.signal(signal.SIGINT, lambda *_: stop_ev.set())

    for item in listeners:
        item.setblocking(False)
    while not stop_ev.is_set():
        if time.monotonic() >= next_sync:
            home.sync(lan_enabled())
            next_sync = time.monotonic() + LAN_RECHECK
        try:
            ready, _, _ = select.select(listeners, [], [], 1.0)
        except (OSError, ValueError):
            break
        for item in ready:
            try:
                cli, _ = item.accept()
            except OSError:
                continue
            cli.setblocking(True)
            threading.Thread(target=handle_client, args=(cli, allowed, mode), daemon=True).start()
    home.stop()
    for item in listeners:
        item.close()
    log("[i] EMYDPI durduruldu.")


def diagnose(services=("Discord", "Roblox")):
    target = TEST_ENDPOINTS[services[0]][0]
    print("# İnternet ve DNS")
    dns_ok = 0
    best_ip = None
    for name, _ in RESOLVERS:
        idx = next(i for i, (n, _) in enumerate(RESOLVERS) if n == name)
        t0 = time.monotonic()
        try:
            ips, _ = query_one_resolver(idx, target, 1, timeout=3.0)
            ms = int((time.monotonic() - t0) * 1000)
            if ips:
                print(f"[+] {name}: {ms} ms")
                dns_ok += 1
                if not best_ip:
                    best_ip = ips[0]
            else:
                print(f"[-] {name}: boş cevap")
        except Exception as e:
            print(f"[-] {name}: {e}")

    if not best_ip:
        print("[!] Hiçbir DNS sunucusuna ulaşılamadı.")
        return 5

    print("# Yöntemler")
    times = probe_all(target, best_ip)
    best_idx = -1
    best_ms = 10**9
    for i, strat in enumerate(STRATEGIES):
        if times[i] >= 0:
            print(f"[+] {strat}: çalışıyor · {times[i]} ms")
            if times[i] < best_ms:
                best_ms = times[i]
                best_idx = i
        else:
            print(f"[i] {strat}: geçemedi")

    if best_idx < 0:
        print("[!] Hiçbir yöntem bu hatta geçemedi.")
        return 6

    print("# Servisler (ilk TLS yanıtı)")
    failed = []
    for service in services:
        for host in TEST_ENDPOINTS[service]:
            if host == target:
                ms = best_ms
            else:
                ips = resolve_host(host)
                ms = probe_strategy(host, ips[0], STRATEGIES[best_idx]) if ips else -1
            if ms < 0:
                failed.append(host)
                print(f"[!] {service} · {host}: yanıt yok")
            else:
                print(f"[+] {service} · {host}: {ms} ms")
    print("[i] Bu test oturum açmayı veya sayfa yüklemeyi doğrulamaz.")
    if failed:
        print(f"[!] {len(failed)} adresten ilk TLS yanıtı alınamadı.")
        return 6
    save_learned(best_idx)
    print(f"# Sonuç\n[+] Seçilen yöntem: {STRATEGIES[best_idx]} ({best_ms} ms)")
    return 0


def read_hosts():
    with open(HOSTS_PATH, "r", encoding="utf-8", errors="ignore") as f:
        return f.read()


def remove_hosts_block(text):
    pattern = re.compile(r"\n?" + re.escape(BEGIN_MARK) + r".*?" + re.escape(END_MARK) + r"\n?", re.S)
    return pattern.sub("\n", text).rstrip() + "\n"


def write_hosts_inplace(text):
    # Yerinde yazma: Fedora SELinux net_conf_t etiketini korur
    with open(HOSTS_PATH, "w", encoding="utf-8") as f:
        f.write(text)


def enable_and_restart_service():
    # --now çalışan servisi yeniden başlatmaz. Yeni motor ve seçenekler için restart gerekir.
    subprocess.run(["systemctl", "enable", "emydpi.service"], check=True)
    subprocess.run(["systemctl", "restart", "emydpi.service"], check=True)


def service_active():
    res = subprocess.run(["systemctl", "is-active", "--quiet", "emydpi.service"])
    return res.returncode == 0


def port_owner(port=443):
    """443 portunu tutan programın adı. Port boşsa None, program bulunamazsa boş metin döner."""
    probe = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    try:
        probe.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        probe.bind(("127.0.0.1", port))
        return None
    except OSError:
        pass
    finally:
        probe.close()
    try:
        out = subprocess.run(["ss", "-ltnpH", f"sport = :{port}"], capture_output=True, text=True).stdout
        found = re.search(r'users:\(\("([^"]+)",pid=(\d+)', out)
        if found:
            return f"{found.group(1)} (PID {found.group(2)})"
    except OSError:
        pass
    return ""


def wait_listening(port=443, seconds=6.0):
    end = time.time() + seconds
    while time.time() < end:
        try:
            with socket.create_connection(("127.0.0.1", port), timeout=0.5):
                return True
        except OSError:
            time.sleep(0.3)
    return False


def install(services=("Discord", "Roblox"), mode="auto"):
    if os.geteuid() != 0:
        print("[!] Kurulum için root/sudo yetkisi gerekir.")
        return 1
    if not shutil.which("systemctl") or not os.path.isdir("/run/systemd/system"):
        print("[!] Bu sistemde systemd çalışmıyor. EMYDPI arka plan servisini systemd ile kurar.")
        print("[i] Kurmadan denemek için: sudo python3 emydpi.py run   (terminal açık kaldığı sürece çalışır, /etc/hosts kayıtlarını kendin eklemen gerekir)")
        return 3
    if not service_active():
        owner = port_owner(443)
        if owner is not None:
            print("[!] 443 portunu başka bir program kullanıyor" + (f": {owner}" if owner else "."))
            print("[i] EMYDPI yalnızca 443 portunda çalışabilir. nginx, Apache ve Caddy gibi yerel web sunucuları bu portu kullanır.")
            print("[i] Hangi program olduğunu görmek için: sudo ss -ltnp 'sport = :443'")
            print("[i] O programı durdur (örnek: sudo systemctl disable --now nginx) veya portunu değiştir, sonra kurulumu yeniden çalıştır.")
            return 4
    os.makedirs(INSTALL_DIR, exist_ok=True)
    src_py = os.path.abspath(__file__)
    dst_py = os.path.join(INSTALL_DIR, "emydpi.py")
    if src_py != dst_py:
        with open(src_py, "r", encoding="utf-8") as sf, open(dst_py, "w", encoding="utf-8") as df:
            df.write(sf.read())
        os.chmod(dst_py, 0o755)

    cur = remove_hosts_block(read_hosts())
    write_hosts_inplace(cur + "\n" + hosts_block(services) + "\n")
    print(f"[+] /etc/hosts güncellendi ({', '.join(services)}).")

    svc_arg = ",".join(services)
    unit = f"""[Unit]
Description=EMYDPI ({svc_arg})
After=network-online.target
Wants=network-online.target
# Site ekleme ve Ev Modu servisi yeniden başlatır. systemd art arda 5 başlatmadan sonra servisi kapalı bırakmasın.
StartLimitIntervalSec=0

[Service]
Type=simple
ExecStart={sys.executable} {dst_py} run --mode {mode} --services {svc_arg}
Restart=always
RestartSec=2

[Install]
WantedBy=multi-user.target
"""
    with open(SERVICE_PATH, "w", encoding="utf-8") as f:
        f.write(unit)
    subprocess.run(["systemctl", "daemon-reload"], check=True)
    enable_and_restart_service()
    if not wait_listening(443):
        print("[!] Servis kuruldu ancak 443 portunu dinlemiyor.")
        print("[i] Nedeni görmek için: sudo journalctl -u emydpi.service -n 30 --no-pager")
        return 7
    print("[+] systemd servisi (emydpi.service) kuruldu ve çalışıyor. Bilgisayar açılışında kendiliğinden başlar.")
    print("[i] Discord'u, Roblox'u veya tarayıcını tamamen kapatıp yeniden aç.")
    return 0


def uninstall():
    if os.geteuid() != 0:
        print("[!] Kaldırma için root/sudo yetkisi gerekir.")
        return 1
    lan_was_on = lan_enabled()
    subprocess.run(["systemctl", "disable", "--now", "emydpi.service"], check=False)
    if os.path.exists(SERVICE_PATH):
        os.remove(SERVICE_PATH)
        subprocess.run(["systemctl", "daemon-reload"], check=False)
    write_hosts_inplace(remove_hosts_block(read_hosts()))
    for name in ("emydpi-sites.txt", "emydpi-lan.txt"):
        try:
            os.remove(os.path.join(INSTALL_DIR, name))
        except OSError:
            pass
    print("[+] EMYDPI kaldırıldı.")
    if lan_was_on:
        print(LAN_REVERT_NOTE)
        print_firewall_help(find_lan_points(), remove=True)
    return 0


def installed_services():
    """Kurulu servis seçimi: systemd biriminden okunur."""
    try:
        with open(SERVICE_PATH, "r", encoding="utf-8") as f:
            m = re.search(r"--services (\S+)", f.read())
        found = tuple(s for s in (m.group(1).split(",") if m else []) if s in SERVICE_DOMAINS)
        return found or ("Discord", "Roblox")
    except OSError:
        return ("Discord", "Roblox")


def sites(op="list", name=""):
    current = load_custom_sites(include_disabled=True)
    if op == "list":
        if not current:
            print("[i] Eklenmiş site yok. Eklemek için: sudo ./emydpi.sh sites add ornek.com")
        for n, on in current:
            print(f"  {n:<40} {'açık' if on else 'kapalı'}")
        return 0
    if os.geteuid() != 0:
        print("[!] Site listesini değiştirmek için root/sudo yetkisi gerekir.")
        return 1
    clean = site_name(name)
    if not clean:
        print(f"[!] Geçerli bir site adı değil: {name}")
        print("[i] Örnek: ornek.com. Discord, Roblox ve Wattpad için kurulumdaki --services seçeneğini kullan.")
        return 1
    names = [n for n, _ in current]
    if op == "add":
        if clean in names:
            current = [(n, True if n == clean else on) for n, on in current]
        elif len(current) >= MAX_SITES:
            print(f"[!] En fazla {MAX_SITES} site eklenebilir.")
            return 1
        else:
            current.append((clean, True))
    elif clean not in names:
        print(f"[!] {clean} listede yok.")
        return 1
    elif op == "remove":
        current = [(n, on) for n, on in current if n != clean]
    else:
        current = [(n, (op == "enable") if n == clean else on) for n, on in current]
    os.makedirs(INSTALL_DIR, exist_ok=True)
    save_custom_sites(current)
    print({"add": f"[+] {clean} eklendi.", "remove": f"[+] {clean} listeden çıkarıldı.",
           "enable": f"[+] {clean} açıldı.", "disable": f"[+] {clean} kapatıldı."}[op])
    if BEGIN_MARK not in read_hosts():
        print("[i] Değişiklik, EMYDPI'yi kurduğunda geçerli olur: sudo ./emydpi.sh install")
        return 0
    write_hosts_inplace(remove_hosts_block(read_hosts()) + "\n" + hosts_block(installed_services()) + "\n")
    if service_active():
        subprocess.run(["systemctl", "restart", "emydpi.service"], check=False)
        if not wait_listening(443):
            print("[!] Servis yeniden başlamadı. Nedeni: sudo journalctl -u emydpi.service -n 30 --no-pager")
            return 7
    print("[i] Yalnızca sitenin kendisi ve www adresi yönlendirilir. Alt adresleri (ör. cdn.ornek.com) ayrıca ekle.")
    print("[i] EMYDPI yalnızca adına göre engellenen siteleri açabilir.")
    return 0


LAN_REVERT_NOTE = "[!] Ev Modunu kullanan cihazlarda DNS ayarını yeniden otomatik yap, yoksa o cihazlarda internet çalışmaz."


def lan_answers(ip):
    """Ev modu bu adreste gerçekten cevap veriyor mu? Servis adı sorulur, cevap bu adres olmalı."""
    try:
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
            s.settimeout(1.0)
            s.connect((ip, LAN_DNS_PORT))
            s.send(build_dns_query(SERVICE_DOMAINS[installed_services()[0]][0]))
            return s.recv(1500)[-4:] == socket.inet_aton(ip)
    except OSError:
        return False


def lan_busy_port(ip):
    """Ev modunun gerektirdiği portlardan başkasının tuttuğu ilk port: (protokol, port). Hepsi boşsa None."""
    for proto, kind, port in (("tcp", socket.SOCK_STREAM, LAN_HTTPS_PORT), ("udp", socket.SOCK_DGRAM, LAN_DNS_PORT), ("tcp", socket.SOCK_STREAM, LAN_DNS_PORT)):
        with socket.socket(socket.AF_INET, kind) as s:
            try:
                if kind == socket.SOCK_STREAM:
                    s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
                s.bind((ip, port))
            except OSError:
                return proto, port
    return None


def lan_port_owner(ip, proto, port):
    """Portu bu adreste tutan program. 127.0.0.53'teki systemd-resolved gibi çakışmayanlar atlanır."""
    try:
        out = subprocess.run(["ss", "-lnpH", "-u" if proto == "udp" else "-t", f"sport = :{port}"], capture_output=True, text=True).stdout
    except OSError:
        return ""
    for line in out.splitlines():
        local = next((t for t in line.split() if t.endswith(f":{port}")), "")
        if local.rsplit(":", 1)[0].split("%")[0] in ("0.0.0.0", "*", "[::]", ip):
            found = re.search(r'users:\(\("([^"]+)",pid=(\d+)', line)
            if found:
                return f"{found.group(1)} (PID {found.group(2)})"
    return ""


def command_output(*cmd):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=10, env=dict(os.environ, LC_ALL="C")).stdout.strip()
    except (OSError, subprocess.SubprocessError):
        return ""


def firewall_commands(points, remove=False):
    """Açık güvenlik duvarı için kullanıcının çalıştıracağı komutlar. Yalnızca ev ağına izin verir. Hiçbir kural değiştirilmez."""
    lines = []
    if "Status: active" in command_output("ufw", "status"):
        for _, p in points:
            for proto, ports in (("udp", "53"), ("tcp", "53,443")):
                lines.append(f"sudo ufw {'delete ' if remove else ''}allow proto {proto} from {p.network} to any port {ports}")
    if command_output("firewall-cmd", "--state") == "running":
        for name, p in points:
            zone = command_output("firewall-cmd", f"--get-zone-of-interface={name}")
            where = f" --zone={zone}" if re.fullmatch(r"[\w-]+", zone) else ""
            for port, proto in ((53, "udp"), (53, "tcp"), (443, "tcp")):
                lines.append(f"sudo firewall-cmd --permanent{where} --{'remove' if remove else 'add'}-rich-rule="
                             f"'rule family=\"ipv4\" source address=\"{p.network}\" port port=\"{port}\" protocol=\"{proto}\" accept'")
        lines.append("sudo firewall-cmd --reload")
    return lines if points else []


def print_firewall_help(points, remove=False):
    lines = firewall_commands(points, remove)
    if not lines:
        return
    if remove:
        print("[i] Güvenlik duvarına Ev Modu için izin eklediysen şu komutlarla silebilirsin:")
    else:
        print("[!] Güvenlik duvarı açık. Cihazların bağlanabilmesi için şu komutları çalıştır (yalnızca ev ağına izin verir):")
    for line in lines:
        print("    " + line)


def print_lan_status():
    if not lan_enabled():
        print("  Ev Modu    : kapalı")
        return
    points = find_lan_points()
    ready = [str(p.ip) for _, p in points if lan_answers(str(p.ip))]
    if ready:
        print(f"  Ev Modu    : açık · cihazlarda DNS olarak {' veya '.join(ready)} yaz")
    elif not points:
        print("  Ev Modu    : açık ama modeme bağlı bir ev ağı bulunamadı")
    else:
        print("  Ev Modu    : açık ama cevap vermiyor. Nedeni için: ./emydpi.sh log")


def lan(op="list"):
    if op not in ("on", "off"):
        print_lan_status()
        if not lan_enabled():
            print("[i] Açmak için: sudo ./emydpi.sh lan on")
        return 0
    if os.geteuid() != 0:
        print("[!] Ev Modunu değiştirmek için root/sudo yetkisi gerekir.")
        return 1
    points = find_lan_points()
    if op == "off":
        was_on = lan_enabled()
        save_lan(False)
        if service_active():
            subprocess.run(["systemctl", "restart", "emydpi.service"], check=False)
            if not wait_listening(443):
                print("[!] Servis yeniden başlamadı. Nedeni: sudo journalctl -u emydpi.service -n 30 --no-pager")
                return 7
        print("[+] Ev Modu kapalı.")
        if was_on:
            print(LAN_REVERT_NOTE)
            print_firewall_help(points, remove=True)
        return 0

    if not points:
        print("[!] Modeme bağlı bir ev ağı bulunamadı, Ev Modu açılmadı.")
        print("[i] Bilgisayarı kabloyla veya Wi-Fi ile modeme bağla. VPN, Docker ve sanal ağlar kullanılmaz.")
        return 5
    ips = [str(p.ip) for _, p in points]
    usable = []
    for ip in ips:
        busy = None if lan_answers(ip) else lan_busy_port(ip)
        if not busy:
            usable.append(ip)
            continue
        owner = lan_port_owner(ip, *busy)
        print(f"[!] {ip} adresinde {busy[1]} portunu başka bir program kullanıyor" + (f": {owner}" if owner else "."))
        if busy[1] == LAN_DNS_PORT:
            print("[i] Pi-hole, dnsmasq ve AdGuard Home gibi DNS programları bu portu kullanır. Ev Modu onlarla aynı bilgisayarda çalışamaz.")
        print(f"[i] Hangi program olduğunu görmek için: sudo ss -lntup 'sport = :{busy[1]}'")
    if not usable:
        print("[!] Ev Modu açılmadı. EMYDPI bu bilgisayarda çalışmaya devam ediyor." if service_active() else "[!] Ev Modu açılmadı.")
        return 4

    os.makedirs(INSTALL_DIR, exist_ok=True)
    save_lan(True)
    if not os.path.exists(SERVICE_PATH):
        print("[+] Ev Modu ayarı kaydedildi.")
        print("[i] EMYDPI'yi kurduğunda çalışır: sudo ./emydpi.sh install")
        return 0
    if not service_active():
        print("[+] Ev Modu ayarı kaydedildi.")
        print("[i] EMYDPI şu an durdurulmuş. Başlattığında çalışır: sudo ./emydpi.sh start")
        return 0
    subprocess.run(["systemctl", "restart", "emydpi.service"], check=False)
    end = time.monotonic() + 8
    ready = []
    while not ready and time.monotonic() < end:
        ready = [ip for ip in usable if lan_answers(ip)]
        if not ready:
            time.sleep(0.3)
    if not ready:
        print("[!] Ev Modu ayarı açıldı ama cevap vermiyor. Nedeni için: ./emydpi.sh log")
        print("[i] EMYDPI'yi yeni güncellediysen önce kurulumu yenile: sudo ./emydpi.sh install")
        return 7
    print("[+] Ev Modu açık.")
    print(f"    Adres: {' veya '.join(ready)}")
    print("[i] PS5, Xbox, TV veya iPhone'un ağ ayarında cihazda DNS olarak bu adresi yaz. İkinci DNS'i boş bırak.")
    print(f"[i] Cihaz cihaz anlatım: {LAN_GUIDE}")
    print("[!] Bu bilgisayar kapanırsa ayarladığın cihazlarda internet durur. Hep açık kalsın ve uyumasın.")
    print("[i] Adres değişmesin diye modeminde bu bilgisayara sabit adres ver (statik DHCP).")
    print_firewall_help(points)
    return 0


def status():
    hosts_on = BEGIN_MARK in read_hosts()
    res = subprocess.run(["systemctl", "is-active", "emydpi.service"], capture_output=True, text=True)
    svc_state = res.stdout.strip() or "inactive"
    load_learned()
    print(f"EMYDPI {VERSION} (Linux)")
    print(f"  /etc/hosts : {'aktif' if hosts_on else 'yok'}")
    print(f"  Servis     : {svc_state}")
    print(f"  Son yöntem : {STRATEGIES[LEARNED_IDX]}")
    print_lan_status()
    if hosts_on and svc_state != "active":
        print("[!] Yönlendirme açık ama servis çalışmıyor: Discord/Roblox bağlanamaz. Başlatmak için: sudo ./emydpi.sh start")
        print("[i] Başlamıyorsa nedeni: sudo journalctl -u emydpi.service -n 30 --no-pager")
    return 0


def main():
    p = argparse.ArgumentParser(description=f"EMYDPI {VERSION} (Linux / Fedora)")
    p.add_argument("action", nargs="?", default="status", choices=["install", "uninstall", "start", "stop", "status", "test", "log", "run", "sites", "lan"])
    p.add_argument("site_op", nargs="?", default="list", choices=["list", "add", "remove", "enable", "disable", "on", "off", "status"])
    p.add_argument("site", nargs="?", default="")
    p.add_argument("--mode", default="auto", choices=["auto"] + STRATEGIES)
    p.add_argument("--services", default="Discord,Roblox")
    p.add_argument("--port", type=int, default=443)
    args = p.parse_args()
    if args.action == "sites" and args.site_op in ("on", "off", "status"):
        p.error("sites ile kullanılabilenler: list, add, remove, enable, disable")
    if args.action == "lan" and args.site_op not in ("list", "status", "on", "off"):
        p.error("lan ile kullanılabilenler: on, off, status")
    svcs = tuple(s.strip() for s in args.services.split(",") if s.strip() in SERVICE_DOMAINS) or ("Discord", "Roblox")

    if args.action == "install":
        sys.exit(install(svcs, args.mode))
    elif args.action == "uninstall":
        sys.exit(uninstall())
    elif args.action == "start":
        sys.exit(subprocess.run(["systemctl", "start", "emydpi.service"]).returncode)
    elif args.action == "stop":
        code = subprocess.run(["systemctl", "stop", "emydpi.service"]).returncode
        if code == 0 and lan_enabled():
            print("[!] Ev Modunu kullanan cihazlarda EMYDPI yeniden başlayana kadar internet çalışmaz.")
        sys.exit(code)
    elif args.action == "status":
        sys.exit(status())
    elif args.action == "test":
        sys.exit(diagnose(svcs))
    elif args.action == "log":
        if os.path.exists(log_path()):
            print("".join(open(log_path(), "r", encoding="utf-8", errors="ignore").readlines()[-40:]))
        else:
            print("[i] Henüz kayıt yok.")
    elif args.action == "sites":
        sys.exit(sites(args.site_op, args.site))
    elif args.action == "lan":
        sys.exit(lan(args.site_op))
    elif args.action == "run":
        run_proxy(args.port, args.mode, svcs)


if __name__ == "__main__":
    main()
