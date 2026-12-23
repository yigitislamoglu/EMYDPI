#!/usr/bin/env python3
# EMYDPI (Linux / Fedora) - Discord, Roblox ve Wattpad için yerel DPI/DNS atlatma
# https://github.com/yigitislamoglu/EMYDPI  (MIT)
# Harici bağımlılık yok: yalnızca Python 3 standart kütüphanesi.

import argparse
import base64
import concurrent.futures
import datetime
import ipaddress
import os
import random
import re
import signal
import socket
import ssl
import struct
import subprocess
import sys
import threading
import time
import urllib.request

VERSION = "2.4.3"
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
            "pulsar", "silver", "contentstore", "chatmoderation", "groupsmoderation", "textfilter",
            "gameinternationalization", "engagementpayouts", "economycreatorstats", "midas", "edge", "events",
        ]
    ],
    "Wattpad": ["wattpad.com", "www.wattpad.com", "api.wattpad.com", "img.wattpad.com",
                "a.wattpad.com", "assets.wattpad.com", "static.wattpad.com", "covers.wattpad.com"],
}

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


def sites_path():
    # The installed list belongs to root; an unprivileged "sites" must still be able to read it
    installed = os.path.join(INSTALL_DIR, "emydpi-sites.txt")
    return installed if os.path.exists(installed) else os.path.join(data_dir(), "emydpi-sites.txt")


# User-defined sites: one domain per line. Read when the proxy starts.
SITE_RE = re.compile(r"^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,24}$")
PUBLIC_SUFFIX_RE = re.compile(r"^(com|net|org|gov|edu|co|gen|web|k12|bel|av|dr|tv|info|biz)\.[a-z]{2}$")
CUSTOM_SITES = []


def load_custom_sites(path=None, disabled=False):
    sites = []
    try:
        with open(path or sites_path(), "r", encoding="utf-8") as f:
            for line in f:
                d = line.strip().lower()
                # A commented-out domain ("# example.com") is a disabled site
                off = d.startswith("#")
                if off:
                    d = d.lstrip("#").strip()
                if d and off == disabled and SITE_RE.match(d) and d not in sites:
                    sites.append(d)
    except OSError:
        pass
    return sites


def normalize_site(text):
    """'https://www.Example.com/page' -> 'example.com'. Returns '' when invalid."""
    d = re.sub(r"^[a-z][a-z0-9+.-]*://", "", text.strip().lower())
    d = re.split(r"[/?#:\s]", d)[0]
    d = re.sub(r"^www\.", "", re.sub(r"^\*\.", "", d)).strip(".")
    if not SITE_RE.match(d) or PUBLIC_SUFFIX_RE.match(d):
        return ""
    return d


def custom_host_names(sites):
    # hosts has no wildcards: write the domain and its www name
    names = []
    for d in sites:
        for n in (d, "www." + d):
            if n not in names:
                names.append(n)
    return names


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


def resolve_host(host):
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


def responsive_choice(current, current_ms, samples):
    if current_ms < 0:
        return current
    def score(name, ms):
        penalty = 25 if "oob" in name else 0
        penalty += 30 if name == "frag" else 10 if name in ("recfrag", "multi") else 0
        return ms + penalty
    current_score = score(current, current_ms)
    best, best_score = current, current_score
    for name, (first, second) in samples.items():
        if name not in STRATEGIES or min(first, second) < 0:
            continue
        candidate_score = score(name, max(first, second))
        if candidate_score < best_score:
            best, best_score = name, candidate_score
    return best if best_score + max(40, current_score // 5) < current_score else current


def recheck_responsive(services):
    global LEARNED_IDX
    with HOST_LOCK:
        current = STRATEGIES[LEARNED_IDX]
    host = TEST_ENDPOINTS[services[0]][0]
    ips = resolve_host(host)
    if not ips:
        return
    names = list(dict.fromkeys([current, "splitsni", "split2", "tlsrec", "tlsrecmid", "tlsrec2"]))
    def measure(name):
        first = probe_strategy(host, ips[0], name)
        return first, probe_strategy(host, ips[0], name) if first >= 0 else -1
    with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:
        samples = dict(zip(names, pool.map(measure, names)))
    first, second = samples.pop(current)
    current_ms = max(first, second) if min(first, second) >= 0 else -1
    selected = responsive_choice(current, current_ms, samples)
    with HOST_LOCK:
        if selected == current or STRATEGIES[LEARNED_IDX] != current:
            return
        LEARNED_IDX = STRATEGIES.index(selected)
        save_learned(LEARNED_IDX)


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
        ips = resolve_host(host)
        if not ips:
            return
        # User-defined sites never change the method learned for the selected services
        custom = is_allowed_host(host, CUSTOM_SITES)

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


def run_proxy(port=443, mode="auto", services=("Discord", "Roblox")):
    allowed = [z for svc in services for z in SERVICE_ZONES.get(svc, [])]
    CUSTOM_SITES[:] = load_custom_sites()
    allowed += CUSTOM_SITES
    load_learned()
    load_dns_cache(allowed)
    srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    srv.bind(("127.0.0.1", port))
    srv.listen(128)
    log(f"[+] EMYDPI {VERSION} (Linux) başladı · yöntem: {mode} (son: {STRATEGIES[LEARNED_IDX]})")
    if mode == "auto":
        threading.Thread(target=recheck_responsive, args=(services,), daemon=True).start()

    stop_ev = threading.Event()
    if threading.current_thread() is threading.main_thread():
        signal.signal(signal.SIGTERM, lambda *_: stop_ev.set())
        signal.signal(signal.SIGINT, lambda *_: stop_ev.set())

    srv.settimeout(1.0)
    while not stop_ev.is_set():
        try:
            cli, _ = srv.accept()
            threading.Thread(target=handle_client, args=(cli, allowed, mode), daemon=True).start()
        except socket.timeout:
            continue
        except OSError:
            break
    srv.close()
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


def install(services=("Discord", "Roblox"), mode="auto"):
    if os.geteuid() != 0:
        print("[!] Kurulum için root/sudo yetkisi gerekir.")
        return 1
    os.makedirs(INSTALL_DIR, exist_ok=True)
    src_py = os.path.abspath(__file__)
    dst_py = os.path.join(INSTALL_DIR, "emydpi.py")
    if src_py != dst_py:
        with open(src_py, "r", encoding="utf-8") as sf, open(dst_py, "w", encoding="utf-8") as df:
            df.write(sf.read())
        os.chmod(dst_py, 0o755)

    domains = [d for s in services for d in SERVICE_DOMAINS[s]]
    custom = load_custom_sites()
    domains += [n for n in custom_host_names(custom) if n not in domains]
    if custom:
        print(f"[i] Ek siteler: {', '.join(custom)}")
    block = "\n".join([BEGIN_MARK] + [f"127.0.0.1\t{d}" for d in domains] + [END_MARK])
    cur = remove_hosts_block(read_hosts())
    write_hosts_inplace(cur + "\n" + block + "\n")
    print(f"[+] /etc/hosts güncellendi ({', '.join(services)}).")

    svc_arg = ",".join(services)
    unit = f"""[Unit]
Description=EMYDPI ({svc_arg})
After=network-online.target
Wants=network-online.target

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
    print("[+] systemd servisi (emydpi.service) kuruldu ve başlatıldı.")
    return 0


def installed_config():
    """Installed services and method, read from the systemd unit. None when not installed."""
    try:
        with open(SERVICE_PATH, "r", encoding="utf-8") as f:
            m = re.search(r"--mode (\S+) --services (\S+)", f.read())
    except OSError:
        return None
    if not m:
        return None
    services = tuple(s for s in m.group(2).split(",") if s in SERVICE_DOMAINS)
    mode = m.group(1) if m.group(1) in ["auto"] + STRATEGIES else "auto"
    return (services, mode) if services else None


def manage_sites(op=None, name=""):
    """sites                    -> print the list
    sites add example.com    -> add; refresh hosts and the service when installed
    sites remove example.com -> remove
    sites disable example.com / sites enable example.com -> keep it in the list, redirected or not"""
    if not op:
        sites = load_custom_sites()
        off = [s for s in load_custom_sites(disabled=True) if s not in sites]
        lines = ["  " + s for s in sites] + ["  " + s + " (pasif)" for s in off]
        print("\n".join(lines) if lines else "[i] Ek site yok. Eklemek için: sites add ornek.com")
        return 0
    if op not in ("add", "remove", "enable", "disable"):
        print("[!] Kullanım: sites [add|remove|enable|disable] ornek.com")
        return 1
    if os.geteuid() != 0:
        print("[!] Site listesini değiştirmek için root/sudo yetkisi gerekir.")
        return 1
    site = normalize_site(name)
    if not site:
        print("[!] Geçerli bir alan adı değil. Örnek: ornek.com")
        return 1
    os.makedirs(INSTALL_DIR, exist_ok=True)
    sites = load_custom_sites()
    off = [s for s in load_custom_sites(disabled=True) if s not in sites]
    if op in ("add", "enable"):
        if is_allowed_host(site, [z for zones in SERVICE_ZONES.values() for z in zones]):
            print(f"[!] {site} zaten bir servisin parçası. --services ile seç.")
            return 1
        if site in sites:
            print(f"[i] {site} zaten etkin.")
            return 0
        if op == "enable" and site not in off:
            print(f"[i] {site} listede yok.")
            return 0
        sites.append(site)
        off = [s for s in off if s != site]
        print(f"[+] {site} etkinleştirildi." if op == "enable" else f"[+] {site} eklendi.")
    elif op == "disable":
        if site in off:
            print(f"[i] {site} zaten pasif.")
            return 0
        if site not in sites:
            print(f"[i] {site} listede yok.")
            return 0
        sites.remove(site)
        off.append(site)
        print(f"[+] {site} pasif yapıldı.")
    else:
        if site not in sites and site not in off:
            print(f"[i] {site} listede yok.")
            return 0
        sites = [s for s in sites if s != site]
        off = [s for s in off if s != site]
        print(f"[+] {site} silindi.")
    with open(sites_path(), "w", encoding="utf-8") as f:
        f.write("# EMYDPI user-defined sites: one domain per line\n" + "".join(s + "\n" for s in sites)
                + "".join("# " + s + "\n" for s in off))
    cfg = installed_config()
    if not cfg:
        print("[i] EMYDPI kurulu değil. Liste kurulum sırasında uygulanacak.")
        return 0
    rc = install(cfg[0], cfg[1])
    if rc == 0:
        # The running proxy reads the list only at start
        subprocess.run(["systemctl", "restart", "emydpi.service"], check=False)
    return rc


def uninstall():
    if os.geteuid() != 0:
        print("[!] Kaldırma için root/sudo yetkisi gerekir.")
        return 1
    subprocess.run(["systemctl", "disable", "--now", "emydpi.service"], check=False)
    if os.path.exists(SERVICE_PATH):
        os.remove(SERVICE_PATH)
        subprocess.run(["systemctl", "daemon-reload"], check=False)
    write_hosts_inplace(remove_hosts_block(read_hosts()))
    print("[+] EMYDPI kaldırıldı.")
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
    return 0


def main():
    p = argparse.ArgumentParser(description=f"EMYDPI {VERSION} (Linux / Fedora)")
    p.add_argument("action", nargs="?", default="status", choices=["install", "uninstall", "start", "stop", "status", "test", "log", "run", "sites"])
    p.add_argument("extra", nargs="*", help="sites için: add|remove|enable|disable ornek.com")
    p.add_argument("--mode", default="auto", choices=["auto"] + STRATEGIES)
    p.add_argument("--services", default="Discord,Roblox")
    p.add_argument("--port", type=int, default=443)
    args = p.parse_args()
    svcs = tuple(s.strip() for s in args.services.split(",") if s.strip() in SERVICE_DOMAINS) or ("Discord", "Roblox")

    if args.extra and args.action != "sites":
        p.error("beklenmeyen argüman: " + " ".join(args.extra))
    if args.action == "sites":
        if len(args.extra) not in (0, 2):
            p.error("kullanım: sites [add|remove|enable|disable] ornek.com")
        sys.exit(manage_sites(*args.extra))
    elif args.action == "install":
        sys.exit(install(svcs, args.mode))
    elif args.action == "uninstall":
        sys.exit(uninstall())
    elif args.action == "start":
        sys.exit(subprocess.run(["systemctl", "start", "emydpi.service"]).returncode)
    elif args.action == "stop":
        sys.exit(subprocess.run(["systemctl", "stop", "emydpi.service"]).returncode)
    elif args.action == "status":
        sys.exit(status())
    elif args.action == "test":
        sys.exit(diagnose(svcs))
    elif args.action == "log":
        if os.path.exists(log_path()):
            print("".join(open(log_path(), "r", encoding="utf-8", errors="ignore").readlines()[-40:]))
        else:
            print("[i] Henüz kayıt yok.")
    elif args.action == "run":
        run_proxy(args.port, args.mode, svcs)


if __name__ == "__main__":
    main()
