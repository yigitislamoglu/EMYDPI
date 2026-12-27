// EMYDPI yerel SNI proxy
// https://github.com/yigitislamoglu/EMYDPI  (MIT)
//
// Seçilen servislerin alan adları 127.0.0.1'e yönlendirilir. Bu proxy 127.0.0.1:443'te dinler, gelen TLS
// ClientHello'dan alan adını (SNI) okur, gerçek IP'yi şifreli DNS (DoH, önce Cloudflare) ile bulur ve
// ClientHello'yu operatörün DPI cihazının alan adını okuyamayacağı şekilde gönderir.
// TLS çözülmez; şifreli trafik olduğu gibi aktarılır.
//
// Otomatik mod: operatörlerin DPI cihazları farklıdır. Proxy tüm yöntemleri aynı anda dener ("ayar"),
// gerçek ve sertifikası doğrulanmış bir bağlantı kurabilen en hızlısını seçip kaydeder.
//
// İnternet kesintisi engelle karıştırılmaz: sunucuya TCP bağlantısı hiç kurulamıyorsa sorun ağdadır,
// yöntem değiştirilmez.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Net;
using System.Net.NetworkInformation;
using System.Net.Security;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Security.Authentication;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;

public static class EmyProxy
{
    public const string Version = "2.7.3";
    public static int UpdateBridgePort = 44380;

    static readonly object LogLock = new object();
    static string LogPath, StatePath, DnsPath;
    static string Mode = "auto";

    // ================= yöntemler =================
    // Yöntemler (en hızlıdan en agresife):
    // oob2        : ByeDPI -o1 (1. bayt + 'a' tek MSG_OOB paketi). En hızlısı; Kaspersky ile uyumlu.
    // oob         : ByeDPI -o1+s (alan adının 1. harfi + 'a' tek MSG_OOB paketi).
    // oobmid      : ByeDPI -o(mid) (alan adının ortası + 'a' tek MSG_OOB paketi).
    // oobdis      : ByeDPI -o1+s -d3+s (Vodafone profili: SNI+1 OOB, ardından 2 bayt TTL=1 disorder).
    // disoob      : ByeDPI -q1 (TTL=1 + tek MSG_OOB paketi 1. baytta).
    // disoobsni   : ByeDPI -q1+s (TTL=1 + tek MSG_OOB paketi SNI+1'de).
    // splitdis    : ByeDPI -s1 -d2+s (1 bayt bölme + SNI+2'ye kadar TTL=1 disorder).
    // oobtls      : ByeDPI --tlsrec 1+s --oob 1+s (iki TLS kaydı + ilk kayıtta OOB).
    // split2      : Zapret multisplit pos=2 (ilk 2 bayt ayrı TCP parçası).
    // splitsni    : 2. bayt ve alan adının ortasından 3 TCP parçası.
    // disordersni : alan adının 1. harfine kadar TTL=1 ile düşürülür; devamı DPI'ya önce ulaşır.
    // disordertls : tlsrec + disordersni (iki TLS kaydı, ilk kayıt TTL=1 ile düşürülüp ters sırayla gider).
    // disorder    : ilk 2 bayt TTL=1 ile düşürülüp ters sırayla gider.
    // tlsrec      : ClientHello alan adının 1. harfinden iki TLS kaydına bölünür.
    // recfrag     : tlsrec + alan adı bitene kadar 1 baytlık TCP parçaları.
    // multi       : alan adı 3 baytlık çok sayıda TLS kaydına bölünür.
    // frag        : alan adı bitene kadar 1 baytlık TCP parçaları.
    static readonly string[] Strategies = {
        "splitsni", "split2", "tlsrec", "tlsrecmid", "tlsrec2",
        "oob2", "oob", "oobmid", "oobdis", "disoob", "disoobsni", "splitdis", "oobtls",
        "disordersni", "disordertls", "disorder",
        "recfrag", "multi", "frag"
    };
    const string StateVersion = "v9:";
    const int ConnectTimeoutMs = 3000;
    const int ReplyTimeoutMs = 3000;

    static volatile int Learned = 0;
    static readonly Dictionary<string, int> HostLearned = new Dictionary<string, int>();
    static readonly Dictionary<string, HashSet<int>> HostDead = new Dictionary<string, HashSet<int>>();
    static readonly Dictionary<string, DateTime> HostDeadUntil = new Dictionary<string, DateTime>();
    static readonly int[] FailStreak = new int[Strategies.Length];

    // Sadece bu servislerin alan adlarına aracılık edilir (proxy başka bir amaçla kullanılamaz)
    const string DiscordUploadsHost = "discord-attachments-uploads-prd.storage.googleapis.com";
    static readonly string[] DiscordSuffixes = {
        "discord.com", "discord.gg", "discord.media", "discord.co", "discord.new", "discord.gift",
        "discord.dev", "discordapp.com", "discordapp.net", "discordcdn.com"
    };
    static readonly string[] RobloxSuffixes = { "roblox.com", "ro.blox.com", "rbxcdn.com" };
    static readonly string[] SteamSuffixes = {
        "steampowered.com", "steamcommunity.com", "steamstatic.com", "steamcontent.com", "steamgames.com",
        "steam-chat.com", "steamdeck.com", "steamcdn-a.akamaihd.net", "steamcommunity-a.akamaihd.net",
        "steamuserimages-a.akamaihd.net", "steamstore-a.akamaihd.net"
    };
    static readonly string[] EpicSuffixes = {
        "epicgames.com", "epicgames.dev", "epicgamescdn.com", "epicgames-download1.akamaized.net",
        "download.epicgames.com", "cdn1.epicgames.com", "cdn2.unrealengine.com"
    };
    static readonly string[] AllowedSuffixes = BuildAllowedSuffixes();

    static string[] BuildAllowedSuffixes()
    {
        List<string> all = new List<string>();
        all.AddRange(DiscordSuffixes);
        all.AddRange(RobloxSuffixes);
        all.AddRange(SteamSuffixes);
        all.AddRange(EpicSuffixes);
        all.Add("wattpad.com");
        all.Add(DiscordUploadsHost);   // Discord ek dosya yükleme kovası (tek googleapis.com istisnası)
        return all.ToArray();
    }

    // ================= log =================
    // [+] başarılı   [i] bilgi   [!] sorun
    public static bool OnlyProblems;

    public static void Log(string msg)
    {
        if (OnlyProblems && !msg.StartsWith("[!]") && !msg.StartsWith("[+] EMYDPI ")) return;
        string line = DateTime.Now.ToString("HH:mm:ss") + " " + msg;
        if (LogPath == null) return;
        lock (LogLock)
        {
            try
            {
                FileInfo fi = new FileInfo(LogPath);
                if (fi.Exists && fi.Length > 512 * 1024)
                {
                    // son yarısını sakla, tamamen silme
                    string old = File.ReadAllText(LogPath, Encoding.UTF8);
                    int cut = old.IndexOf('\n', old.Length / 2);
                    File.WriteAllText(LogPath, cut > 0 ? old.Substring(cut + 1) : "", new UTF8Encoding(false));
                }
                File.AppendAllText(LogPath, line + Environment.NewLine, new UTF8Encoding(false));
            }
            catch { }
        }
    }

    // Aynı sorun art arda yüzlerce kez yazılmasın
    static readonly Dictionary<string, DateTime> LastLog = new Dictionary<string, DateTime>();
    static void LogOnce(string key, int seconds, string msg)
    {
        lock (LastLog)
        {
            DateTime t;
            if (LastLog.TryGetValue(key, out t) && (DateTime.Now - t).TotalSeconds < seconds) return;
            if (LastLog.Count >= 512) LastLog.Clear();
            LastLog[key] = DateTime.Now;
        }
        Log(msg);
    }

    static bool MatchesSuffix(string host, string suffix)
    {
        return host == suffix || host.EndsWith("." + suffix, StringComparison.Ordinal);
    }

    // Bilinen servis alan adlarının sahibi; alt alan adları dahil. Bilinmeyen host -> null.
    static string ServiceOf(string host)
    {
        if (string.IsNullOrEmpty(host)) return null;
        host = host.ToLowerInvariant();
        foreach (string s in DiscordSuffixes) if (MatchesSuffix(host, s)) return "Discord";
        foreach (string s in RobloxSuffixes) if (MatchesSuffix(host, s)) return "Roblox";
        foreach (string s in SteamSuffixes) if (MatchesSuffix(host, s)) return "Steam";
        foreach (string s in EpicSuffixes) if (MatchesSuffix(host, s)) return "Epic";
        if (MatchesSuffix(host, "wattpad.com")) return "Wattpad";
        return null;
    }

    static string[] SelectedServices;
    static string[] CustomDomains = new string[0];

    // Alt alan adları dahil eşleşme için küçük harf + sondaki nokta atılmış ad
    static string NormalizeHost(string host)
    {
        if (host == null) return "";
        return host.Trim().TrimEnd('.').ToLowerInvariant();
    }

    // Kaynakları yalnızca bağlı oldukları site listede kaldığı sürece kullan.
    // Paylaşılan CDN'lerde üst alanı değil tam sunucu adını eşleştir.
    static HashSet<string> CdnHosts = new HashSet<string>(StringComparer.Ordinal);

    public static string[] ParseCdnLinks(string custom, string links)
    {
        var roots = new HashSet<string>(ParseCustomDomains(custom), StringComparer.Ordinal);
        var hosts = new HashSet<string>(StringComparer.Ordinal);
        foreach (string pair in (links ?? "").Split(new char[] { ',' }, StringSplitOptions.RemoveEmptyEntries))
        {
            string[] parts = pair.Split('|');
            if (parts.Length != 2 || !roots.Contains(parts[0]) || !IsResourceName(parts[1]))
                throw new FormatException("Geçersiz CDN kaydı.");
            hosts.Add(parts[1]);
        }
        return new List<string>(hosts).ToArray();
    }

    static bool IsResourceName(string name)
    {
        if (string.IsNullOrEmpty(name) || !IsValidCustomDomain(name) || ServiceOf(name) != null ||
            name == DiscordUploadsHost || name == "home.arpa") return false;
        foreach (string zone in new string[] { "local", "localhost", "internal", "lan", "home.arpa",
            "trafficjunky.com", "trafficjunky.net", "doubleclick.net", "googlesyndication.com",
            "google-analytics.com", "googletagmanager.com" })
            if (MatchesSuffix(name, zone)) return false;
        return true;
    }

    static bool IsCustomDomain(string host)
    {
        host = NormalizeHost(host);
        if (host.Length == 0 || CustomDomains == null) return false;
        if (CdnHosts.Contains(host)) return true;
        for (int i = 0; i < CustomDomains.Length; i++)
            if (MatchesSuffix(host, CustomDomains[i])) return true;
        return false;
    }

    // Günlük ve test başlıklarında servis adı; özel alan adı -> "Özel"
    static string LabelOf(string host)
    {
        host = NormalizeHost(host);
        string s = ServiceOf(host);
        if (s != null) return s;
        if (host == DiscordUploadsHost) return "Discord";
        if (IsCustomDomain(host)) return "Özel";
        return "Bilinmeyen";
    }

    static bool IsValidCustomDomain(string d)
    {
        if (d.Length == 0 || d.Length > 253) return false;
        string[] labels = d.Split('.');
        if (labels.Length < 2) return false;
        foreach (string label in labels)
        {
            if (label.Length == 0 || label.Length > 63) return false;
            if (label[0] == '-' || label[label.Length - 1] == '-') return false;
            foreach (char c in label)
                if (!((c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '-')) return false;
        }
        bool tldHasLetter = false;
        foreach (char c in labels[labels.Length - 1]) if (c >= 'a' && c <= 'z') { tldHasLetter = true; break; }
        if (!tldHasLetter) return false;
        IPAddress ip;
        if (IPAddress.TryParse(d, out ip)) return false;
        return true;
    }

    // Tek parçayı normalize eder (trim, küçük harf, sondaki nokta, punycode); geçersizse null.
    static string NormalizeCustomToken(string token)
    {
        if (token == null) return null;
        string d = token.Trim();
        if (d.Length == 0) return null;
        if (d.IndexOf(':') >= 0 || d.IndexOf('/') >= 0 || d.IndexOf('\\') >= 0 || d.IndexOf('?') >= 0 ||
            d.IndexOf('#') >= 0 || d.IndexOf('@') >= 0 || d.IndexOf('*') >= 0) return null;
        d = d.TrimEnd('.').ToLowerInvariant();
        if (d.Length == 0) return null;
        try
        {
            d = new IdnMapping().GetAscii(d).ToLowerInvariant();
        }
        catch { return null; }
        return IsValidCustomDomain(d) ? d : null;
    }

    static string[] SplitCustomTokens(string raw)
    {
        if (string.IsNullOrEmpty(raw)) return new string[0];
        string[] parts = raw.Split(new char[] { ',', ';', ' ', '\t', '\r', '\n' }, StringSplitOptions.RemoveEmptyEntries);
        List<string> tokens = new List<string>();
        foreach (string p in parts)
        {
            string t = p.Trim();
            if (t.Length > 0) tokens.Add(t);
        }
        return tokens.ToArray();
    }

    // Geçersiz girdi FormatException ile reddedilir (service.conf doğrulamasıyla aynı kurallar).
    public static string[] ParseCustomDomains(string raw)
    {
        List<string> result = new List<string>();
        foreach (string token in SplitCustomTokens(raw))
        {
            string d = NormalizeCustomToken(token);
            if (d == null) throw new FormatException("Geçersiz özel alan adı: '" + token + "'");
            if (!result.Contains(d)) result.Add(d);
        }
        return result.ToArray();
    }

    // Çalışma yolunda geçersiz parçalar atlanır (asıl doğrulama kurulum/konfigürasyonda yapılır).
    static string[] SafeCustomDomains(string raw)
    {
        List<string> result = new List<string>();
        foreach (string token in SplitCustomTokens(raw))
        {
            string d = NormalizeCustomToken(token);
            if (d != null && !result.Contains(d)) result.Add(d);
        }
        return result.ToArray();
    }

    public static bool IsSupportedMode(string mode)
    {
        return mode == "auto" || Array.IndexOf(Strategies, mode) >= 0;
    }

    public static void SelectServices(string services, string customDomains = "", string cdnLinks = "")
    {
        List<string> picked = new List<string>();
        if (services != null)
            foreach (string part in services.Split(','))
            {
                string name = part.Trim();
                if (name.Length > 0 && !picked.Contains(name)) picked.Add(name);
            }
        SelectedServices = picked.ToArray();
        CustomDomains = SafeCustomDomains(customDomains);
        string roots = string.Join(",", CustomDomains);
        CdnHosts = new HashSet<string>(ParseCdnLinks(roots, cdnLinks), StringComparer.Ordinal);
        TestHost = Array.IndexOf(SelectedServices, "Discord") >= 0 ? "discord.com" :
                   Array.IndexOf(SelectedServices, "Roblox") >= 0 ? "www.roblox.com" :
                   Array.IndexOf(SelectedServices, "Steam") >= 0 ? "store.steampowered.com" :
                   Array.IndexOf(SelectedServices, "Epic") >= 0 ? "www.epicgames.com" :
                   Array.IndexOf(SelectedServices, "Wattpad") >= 0 ? "www.wattpad.com" :
                   CustomDomains.Length > 0 ? CustomDomains[0] : "discord.com";
    }

    static void Init(string mode, string logPath)
    {
        Mode = mode;
        LogPath = logPath;
        string dir = Path.GetDirectoryName(logPath);
        StatePath = Path.Combine(dir, "emydpi-strategy.txt");
        DnsPath = Path.Combine(dir, "emydpi-dns.txt");
        // .NET Framework 4.7+ SystemDefault. DNS ve tanı istekleri için işletim sistemi seçer.
        ServicePointManager.SecurityProtocol = (SecurityProtocolType)0;
        ServicePointManager.DefaultConnectionLimit = 32;
        ThreadPool.SetMinThreads(32, 32);
        LoadLearned();
        // Önceki ağdan kalmış disk kayıtlarını kullanma.
    }

    // ================= çalıştırma =================
    static volatile bool Stopping;
    static volatile TcpListener RunningListener;
    static volatile TcpListener RunningUpdateBridge;
    static volatile Socket RunningDns;

    public static void Stop()
    {
        Stopping = true;
        try { if (RunningListener != null) RunningListener.Stop(); } catch { }
        try { if (RunningUpdateBridge != null) RunningUpdateBridge.Stop(); } catch { }
        try { if (RunningDns != null) RunningDns.Close(); } catch { }
    }

    public static void Run(int port, string mode, string logPath, string dnsIp)
    {
        RunWithReady(port, mode, logPath, dnsIp, null);
    }

    public static void RunWithReady(int port, string mode, string logPath, string dnsIp, Action ready)
    {
        Stopping = false;
        Init(mode, logPath);
        TcpListener listener = new TcpListener(IPAddress.Loopback, port);
        try { listener.Start(256); }
        catch (Exception e)
        {
            LogOnce("listen", 60, "[!] 127.0.0.1:" + port + " açılamadı, başka bir program kullanıyor olabilir: " + e.Message);
            throw;
        }
        RunningListener = listener;
        NetworkAddressChangedEventHandler addressChanged = delegate { OnNetworkChanged(); };
        NetworkAvailabilityChangedEventHandler availabilityChanged = delegate { OnNetworkChanged(); };
        NetworkChange.NetworkAddressChanged += addressChanged;
        NetworkChange.NetworkAvailabilityChanged += availabilityChanged;

        Log("[+] EMYDPI " + Version + " başladı · yöntem: " + (mode == "auto" ? "otomatik (son: " + Strategies[Learned] + ")" : mode + " (elle)"));
        try
        {
            if (!string.IsNullOrEmpty(dnsIp) && !StartDns(dnsIp) && ready != null)
                throw new InvalidOperationException("Yerel DNS dinleyicisi başlatılamadı.");
            if (UpdateBridgePort > 0 && (SelectedServices == null || Array.IndexOf(SelectedServices, "Discord") >= 0))
                StartUpdateBridge(UpdateBridgePort);
            if (mode == "auto") ThreadPool.QueueUserWorkItem(delegate { Tune(false); });
            if (ready != null) ready();
            while (!Stopping)
            {
                TcpClient c;
                try { c = listener.AcceptTcpClient(); }
                catch (Exception e)
                {
                    if (Stopping) break;
                    LogOnce("accept", 60, "[!] Bağlantı kabul hatası: " + e.Message); Thread.Sleep(200); continue;
                }
                Thread t = new Thread(Handle, 256 * 1024);
                t.IsBackground = true;
                t.Start(c);
            }
        }
        finally
        {
            Stop();
            RunningListener = null;
            RunningUpdateBridge = null;
            RunningDns = null;
            NetworkChange.NetworkAddressChanged -= addressChanged;
            NetworkChange.NetworkAvailabilityChanged -= availabilityChanged;
        }
    }

    static int netVersion = 0;
    static void OnNetworkChanged()
    {
        // aynı değişiklik için art arda birçok olay gelir: sonuncusundan 2 sn sonra bir kez işle
        int my;
        lock (Cache)
        {
            my = Interlocked.Increment(ref netVersion);
            Cache.Clear();
            GoodResolver = PreferredResolver;
        }
        ThreadPool.QueueUserWorkItem(delegate
        {
            Thread.Sleep(2000);
            if (my != netVersion) return;
            lock (HostLearned)
            {
                HostLearned.Clear();
                HostDead.Clear();
                HostDeadUntil.Clear();
                HostAddress.Clear();
                for (int i = 0; i < FailStreak.Length; i++) FailStreak[i] = 0;
            }
            GoodResolver = PreferredResolver;
            LogOnce("net", 10, "[i] Ağ değişti (Wi-Fi, modem veya VPN). Bağlantı yeniden kontrol ediliyor.");
            if (Mode == "auto") Tune(false);
        });
    }

    static DateTime stateTime = DateTime.MinValue, stateChecked = DateTime.MinValue;
    static void LoadLearned()
    {
        try
        {
            stateChecked = DateTime.Now;
            if (!File.Exists(StatePath)) return;
            DateTime w = File.GetLastWriteTimeUtc(StatePath);
            if (w == stateTime) return;
            stateTime = w;
            string s = File.ReadAllText(StatePath).Trim();
            if (!s.StartsWith(StateVersion)) return;      // eski sürümün kaydı geçersiz
            int i = Array.IndexOf(Strategies, s.Substring(StateVersion.Length));
            if (i >= 0) Learned = i;
        }
        catch { }
    }

    static void SaveLearned(int i)
    {
        bool changed = Learned != i;
        Learned = i;
        try
        {
            File.WriteAllText(StatePath, StateVersion + Strategies[i]);
            stateTime = File.GetLastWriteTimeUtc(StatePath);
        }
        catch { }
        if (changed) Log("[i] Bu hatta işe yarayan yöntem kaydedildi: " + Strategies[i]);
    }

    static bool ReadExact(Stream s, byte[] buf, int off, int len)
    {
        while (len > 0)
        {
            int n = s.Read(buf, off, len);
            if (n <= 0) return false;
            off += n; len -= n;
        }
        return true;
    }

    static bool IsAllowed(string host)
    {
        host = NormalizeHost(host);
        if (host.Length == 0) return false;
        if (IsCustomDomain(host)) return true;
        foreach (string s in AllowedSuffixes)
            if (MatchesSuffix(host, s))
            {
                string svc = host == DiscordUploadsHost ? "Discord" : ServiceOf(host);
                return svc != null && (SelectedServices == null || Array.IndexOf(SelectedServices, svc) >= 0);
            }
        return false;
    }

    // ClientHello içinde SNI adının konumunu (kayıt gövdesine göre), uzunluğunu ve adı döndürür
    static string ParseSni(byte[] body, out int nameOffset, out int nameLen)
    {
        nameOffset = -1; nameLen = 0;
        try
        {
            int p = 0;
            if (body[p] != 0x01) return null;        // ClientHello
            p += 4;                                  // handshake başlığı
            p += 2 + 32;                             // sürüm + random
            p += 1 + body[p];                        // session id
            p += 2 + ((body[p] << 8) | body[p + 1]); // cipher suites
            p += 1 + body[p];                        // compression
            int extEnd = Math.Min(body.Length, p + 2 + ((body[p] << 8) | body[p + 1]));
            p += 2;
            while (p + 4 <= extEnd)
            {
                int type = (body[p] << 8) | body[p + 1];
                int len = (body[p + 2] << 8) | body[p + 3];
                p += 4;
                if (type == 0)
                {
                    int q = p + 2;                   // server_name_list uzunluğu
                    if (body[q] == 0)                // host_name
                    {
                        nameLen = (body[q + 1] << 8) | body[q + 2];
                        nameOffset = q + 3;
                        if (nameLen <= 0 || nameLen > 253 || nameOffset + nameLen > body.Length) return null;
                        string name = Encoding.ASCII.GetString(body, nameOffset, nameLen).ToLowerInvariant();
                        foreach (char ch in name)
                            if (!((ch >= 'a' && ch <= 'z') || (ch >= '0' && ch <= '9') || ch == '-' || ch == '.')) return null;
                        return name;
                    }
                }
                p += len;
            }
        }
        catch { }
        return null;
    }

    // ================= şifreli DNS =================
    // Önce Cloudflare. 0,4 sn içinde cevap gelmezse beklemeden yedekler de sorulur, ilk doğru cevap kullanılır.
    // (Bazı operatörler 1.1.1.1'i engelliyor; bu yüzden Cloudflare'in birden fazla adresi var.)
    // https: RFC 8484 DoH. udp: 53 dışındaki porttan Quad9, DoH'un tamamen kapalı olduğu hatlar için.
    static readonly string[] Resolvers = {
        "https://1.1.1.1/dns-query", "https://1.0.0.1/dns-query", "https://162.159.36.1/dns-query", "https://162.159.46.1/dns-query",
        "https://8.8.8.8/dns-query", "https://8.8.4.4/dns-query", "https://94.140.14.140/dns-query",
        "udp://9.9.9.10:9953", "udp://149.112.112.10:9953"
    };
    static readonly string[] ResolverNames = {
        "Cloudflare 1.1.1.1", "Cloudflare 1.0.0.1", "Cloudflare 162.159.36.1", "Cloudflare 162.159.46.1",
        "Google 8.8.8.8", "Google 8.8.4.4", "AdGuard 94.140.14.140", "Quad9 9.9.9.10 (port 9953)", "Quad9 149.112.112.10 (port 9953)"
    };
    const int CloudflareCount = 4;
    static volatile int GoodResolver = 0;
    static volatile int PreferredResolver = 0;

    // Kullanıcının DNS tercihi. Yalnızca sıralamayı değiştirir, cevap gelmezse diğer sunucular yine sorulur.
    public static void PreferDns(string name)
    {
        int i = name == "google" ? 4 : name == "adguard" ? 6 : name == "quad9" ? 7 : 0;
        PreferredResolver = i;
        GoodResolver = i;
    }

    // Hiçbir DNS sunucusuna ulaşılamazsa: Discord'un Cloudflare üzerindeki sabit (anycast) adresleri
    static readonly string[] DiscordFallback = { "162.159.128.233", "162.159.135.232", "162.159.136.232", "162.159.137.232", "162.159.138.232" };

    class CacheEntry { public string[] Ips; public DateTime Expires; public bool Refreshing; }
    static readonly Dictionary<string, CacheEntry> Cache = new Dictionary<string, CacheEntry>();

    static byte[] BuildQuery(string host, int type, int id)
    {
        List<byte> q = new List<byte>(new byte[] { (byte)(id >> 8), (byte)id, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0 });
        foreach (string label in host.TrimEnd('.').Split('.'))
        {
            byte[] b = Encoding.ASCII.GetBytes(label);
            q.Add((byte)b.Length); q.AddRange(b);
        }
        q.AddRange(new byte[] { 0, (byte)(type >> 8), (byte)type, 0, 1 });
        return q.ToArray();
    }

    static int SkipName(byte[] m, int p)
    {
        while (p < m.Length)
        {
            int l = m[p];
            if (l == 0) return p + 1;
            if ((l & 0xC0) == 0xC0) return p + 2;
            p += 1 + l;
        }
        return p;
    }

    // Yerel ağ adresleri ve operatör engel sayfası gerçek sunucu olamaz (sahte DNS cevabı)
    static bool IsPublic(byte a, byte b, byte c)
    {
        if (a == 0 || a == 10 || a == 127 || a >= 224) return false;
        if (a == 169 && b == 254) return false;
        if (a == 172 && b >= 16 && b <= 31) return false;
        if (a == 192 && b == 168) return false;
        if (a == 100 && b >= 64 && b <= 127) return false;
        if (a == 195 && b == 175 && c == 254) return false;
        return true;
    }

    // want 1: IP listesi, want 16: TXT metinleri
    static string[] ParseAnswer(byte[] m, int want, out int ttl)
    {
        ttl = 300;
        List<string> res = new List<string>();
        int rcode = m.Length < 12 || (m[2] & 0x80) == 0 ? 2 : m[3] & 0x0F;
        if (rcode == 3) return res.ToArray();                              // böyle bir ad yok
        if (rcode != 0) throw new IOException("DNS hatası " + rcode);
        int qd = (m[4] << 8) | m[5], an = (m[6] << 8) | m[7];
        int p = 12;
        for (int i = 0; i < qd; i++) p = SkipName(m, p) + 4;
        bool first = true;
        for (int i = 0; i < an; i++)
        {
            p = SkipName(m, p);
            if (p + 10 > m.Length) break;
            int type = (m[p] << 8) | m[p + 1];
            int t = (m[p + 4] << 24) | (m[p + 5] << 16) | (m[p + 6] << 8) | m[p + 7];
            int rdlen = (m[p + 8] << 8) | m[p + 9];
            p += 10;
            if (p + rdlen > m.Length) break;
            if (type == want)
            {
                if (type == 1 && rdlen == 4 && IsPublic(m[p], m[p + 1], m[p + 2]))
                    res.Add(m[p] + "." + m[p + 1] + "." + m[p + 2] + "." + m[p + 3]);
                if (type == 16 && rdlen > 1) res.Add(Encoding.ASCII.GetString(m, p + 1, Math.Min(m[p], rdlen - 1)));
                if (first) { ttl = t; first = false; }
            }
            p += rdlen;
        }
        return res.ToArray();
    }

    static int dnsId = new Random().Next(1, 60000);
    static string[] QueryOne(int r, string host, int type, out int ttl)
    {
        string url = Resolvers[r];
        if (url.StartsWith("udp://"))
        {
            string[] hp = url.Substring(6).Split(':');
            int id = Interlocked.Increment(ref dnsId) & 0xFFFF;
            byte[] q = BuildQuery(host, type, id);
            using (UdpClient u = new UdpClient(AddressFamily.InterNetwork))
            {
                u.Client.ReceiveTimeout = 2500;
                u.Connect(hp[0], int.Parse(hp[1]));
                u.Send(q, q.Length);
                IPEndPoint ep = null;
                byte[] a = u.Receive(ref ep);
                if (a.Length < 12 || a[0] != q[0] || a[1] != q[1]) throw new IOException("dns id");
                return ParseAnswer(a, type, out ttl);
            }
        }
        string dns = Convert.ToBase64String(BuildQuery(host, type, 0)).TrimEnd('=').Replace('+', '-').Replace('/', '_');
        HttpWebRequest req = (HttpWebRequest)WebRequest.Create(url + "?dns=" + dns);
        req.Accept = "application/dns-message";
        req.Timeout = 2500;
        req.ReadWriteTimeout = 2500;
        req.Proxy = null;
        using (HttpWebResponse resp = (HttpWebResponse)req.GetResponse())
        using (Stream s = resp.GetResponseStream())
        using (MemoryStream ms = new MemoryStream())
        {
            s.CopyTo(ms);
            return ParseAnswer(ms.ToArray(), type, out ttl);
        }
    }

    class Race { public string[] Ips; public int Ttl; public volatile int Winner = -1; public int Left; }

    // Çözümleyicileri kademeli olarak yarıştırır; ilk geçerli cevap kazanır
    static string[] Lookup(string host, int type)
    {
        int generation = Volatile.Read(ref netVersion);
        List<int> order = new List<int>();
        order.Add(GoodResolver);
        string family = ResolverNames[PreferredResolver].Split(' ')[0];
        for (int i = 0; i < Resolvers.Length; i++) if (ResolverNames[i].StartsWith(family) && !order.Contains(i)) order.Add(i);
        for (int i = 0; i < Resolvers.Length; i++) if (!order.Contains(i)) order.Add(i);
        Race race = new Race();
        race.Left = order.Count;
        int next = 0;
        int[] waves = { 1, 2, 2, 4 };
        for (int w = 0; w < waves.Length && race.Winner < 0; w++)
        {
            for (int k = 0; k < waves[w] && next < order.Count; k++)
            {
                int r = order[next++];
                ThreadPool.QueueUserWorkItem(delegate
                {
                    try
                    {
                        int ttl;
                        string[] ips = QueryOne(r, host, type, out ttl);
                        // şifreli DNS "böyle bir ad yok" derse buna güvenilir, diğerleri beklenmez
                        if (ips.Length > 0 || Resolvers[r].StartsWith("https"))
                            lock (race) { if (race.Winner < 0) { race.Ips = ips; race.Ttl = ttl; race.Winner = r; Monitor.PulseAll(race); } }
                    }
                    catch { }
                    lock (race) { if (--race.Left == 0) Monitor.PulseAll(race); }
                });
            }
            lock (race)
            {
                if (race.Winner < 0 && race.Left > 0)
                    Monitor.Wait(race, w == waves.Length - 1 ? 3000 : 400);
            }
        }
        if (race.Winner < 0) return null;
        if (GoodResolver != race.Winner)
        {
            GoodResolver = race.Winner;
            LogOnce("dns" + race.Winner, 600, "[i] DNS sunucusu: " + ResolverNames[race.Winner] +
                (PreferredResolver < CloudflareCount && race.Winner >= CloudflareCount ? " (Cloudflare bu hatta cevap vermedi)" : ""));
        }
        if (type == 1 && race.Ips.Length > 0)
        {
            int ttl = Math.Max(60, Math.Min(race.Ttl, 1800));
            lock (Cache)
            {
                if (generation != netVersion) return null;
                Cache[host] = new CacheEntry { Ips = race.Ips, Expires = DateTime.Now.AddSeconds(ttl) };
            }
            SaveDns();
        }
        return race.Ips;
    }

    static string[] Resolve(string host)
    {
        CacheEntry e;
        lock (Cache)
        {
            if (Cache.TryGetValue(host, out e) && (!IsUpdateHost(host) || e.Expires > DateTime.Now))
            {
                if (e.Expires > DateTime.Now) return e.Ips;
                // süresi dolmuş kayıt: beklemeden eski IP ile devam et, arka planda yenile
                if (!e.Refreshing)
                {
                    e.Refreshing = true;
                    CacheEntry ce = e;
                    ThreadPool.QueueUserWorkItem(delegate { if (Lookup(host, 1) == null) ce.Refreshing = false; });
                }
                return e.Ips;
            }
        }
        string[] ips = Lookup(host, 1);
        if (ips == null && ServiceOf(host) == "Discord" && !host.EndsWith(".discord.media"))
        {
            LogOnce("dnsfallback", 120, "[!] Hiçbir DNS sunucusu cevap vermedi. Discord'un bilinen adresleri kullanılıyor.");
            return DiscordFallback;
        }
        return ips;
    }

    static DateTime lastDnsSave = DateTime.MinValue;
    static void SaveDns()
    {
        if (string.IsNullOrEmpty(DnsPath)) return;
        try
        {
            StringBuilder sb = new StringBuilder();
            lock (Cache)
            {
                if ((DateTime.Now - lastDnsSave).TotalSeconds < 20) return;
                lastDnsSave = DateTime.Now;
                foreach (KeyValuePair<string, CacheEntry> kv in Cache)
                    if (IsAllowed(kv.Key)) sb.Append(kv.Key).Append(' ').Append(string.Join(",", kv.Value.Ips)).Append("\r\n");
            }
            File.WriteAllText(DnsPath, sb.ToString());
        }
        catch { }
    }

    static void LoadDns()
    {
        try
        {
            if (!File.Exists(DnsPath)) return;
            foreach (string line in File.ReadAllLines(DnsPath))
            {
                string[] p = line.Split(' ');
                if (p.Length != 2 || !IsAllowed(p[0])) continue;
                List<string> ips = new List<string>();
                foreach (string ip in p[1].Split(','))
                {
                    IPAddress a;
                    if (!IPAddress.TryParse(ip, out a) || a.AddressFamily != AddressFamily.InterNetwork) continue;
                    byte[] b = a.GetAddressBytes();
                    if (IsPublic(b[0], b[1], b[2])) ips.Add(ip);
                }
                // süresi dolmuş kabul edilir: ilk kullanımda arka planda yenilenir
                if (ips.Count > 0) Cache[p[0]] = new CacheEntry { Ips = ips.ToArray(), Expires = DateTime.MinValue };
            }
        }
        catch { }
    }

    // ================= yerel DNS (sadece Discord / Roblox / Steam / Epic / Wattpad / özel alan adları) =================
    // Windows'un NRPT kuralı yalnızca bu alan adlarının sorgularını buraya yollar. Cevaplar şifreli DNS'ten
    // (önce Cloudflare) gelir. hosts dosyasında olmayan alt alan adları da böylece çalışır.
    static bool StartDns(string ip)
    {
        Socket s = null;
        try
        {
            s = new Socket(AddressFamily.InterNetwork, SocketType.Dgram, ProtocolType.Udp);
            s.IOControl(unchecked((int)0x9800000C), new byte[] { 0, 0, 0, 0 }, null);   // SIO_UDP_CONNRESET kapalı
            s.Bind(new IPEndPoint(IPAddress.Parse(ip), 53));
            RunningDns = s;
            Thread t = new Thread(delegate ()
            {
                while (!Stopping)
                {
                    try
                    {
                        byte[] buf = new byte[1500];
                        EndPoint from = new IPEndPoint(IPAddress.Any, 0);
                        int n = s.ReceiveFrom(buf, ref from);
                        EndPoint to = from;
                        ThreadPool.QueueUserWorkItem(delegate
                        {
                            try { byte[] a = AnswerDns(buf, n); if (a != null) s.SendTo(a, to); } catch { }
                        });
                    }
                    catch { if (Stopping) break; Thread.Sleep(50); }
                }
            });
            t.IsBackground = true;
            t.Start();
            return true;
        }
        catch (Exception e)
        {
            try { if (s != null) s.Close(); } catch { }
            Log("[!] Yerel DNS açılamadı (" + e.Message + ").");
            return false;
        }
    }

    static byte[] AnswerDns(byte[] q, int n)
    {
        if (n < 17 || (q[2] & 0x80) != 0) return null;
        StringBuilder name = new StringBuilder();
        int p = 12;
        while (p < n && q[p] != 0)
        {
            int l = q[p];
            if (l > 63 || p + 1 + l >= n) return null;
            if (name.Length > 0) name.Append('.');
            name.Append(Encoding.ASCII.GetString(q, p + 1, l));
            p += 1 + l;
        }
        int qEnd = p + 5;
        if (qEnd > n) return null;
        int type = (q[p + 1] << 8) | q[p + 2];
        string host = name.ToString().ToLowerInvariant();

        byte rcode = 0;
        string[] ips = new string[0];
        if (!IsAllowed(host)) rcode = 5;                          // REFUSED
        else if (type == 1)
        {
            // Ses sunucuları (*.discord.media) farklı portlar kullanabildiği için gerçek adresleri verilir
            if (host.EndsWith(".discord.media") && host != "latency.discord.media")
            {
                ips = Resolve(host);
                if (ips == null) { ips = new string[0]; rcode = 2; }
                else if (ips.Length == 0) rcode = 3;
            }
            else ips = new string[] { "127.0.0.1" };
        }
        List<byte> a = new List<byte>(qEnd + 16 * ips.Length);
        for (int i = 0; i < qEnd; i++) a.Add(q[i]);
        a[2] = (byte)(0x80 | (q[2] & 0x01)); a[3] = (byte)(0x80 | rcode);
        a[4] = 0; a[5] = 1; a[6] = 0; a[7] = (byte)ips.Length; a[8] = a[9] = a[10] = a[11] = 0;
        foreach (string ip in ips)
        {
            a.AddRange(new byte[] { 0xC0, 0x0C, 0, 1, 0, 1, 0, 0, 0, 60, 0, 4 });
            a.AddRange(IPAddress.Parse(ip).GetAddressBytes());
        }
        return a.ToArray();
    }

    // ================= gönderim =================
    static byte[] Record(byte[] hdr, byte[] body, int off, int len)
    {
        byte[] r = new byte[5 + len];
        r[0] = hdr[0]; r[1] = hdr[1]; r[2] = hdr[2];
        r[3] = (byte)(len >> 8); r[4] = (byte)len;
        Array.Copy(body, off, r, 5, len);
        return r;
    }

    static byte[] Join(byte[] a, byte[] b)
    {
        byte[] r = new byte[a.Length + b.Length];
        Array.Copy(a, r, a.Length); Array.Copy(b, 0, r, a.Length, b.Length);
        return r;
    }

    static void Send(Socket s, byte[] b, int off, int len)
    {
        while (len > 0) { int n = s.Send(b, off, len, SocketFlags.None); off += n; len -= n; }
    }

    static void SendChunked(Socket s, byte[] b, int until, int chunk, int delayMs)
    {
        until = Math.Min(until, b.Length);
        int i = 0;
        for (; i < until; i += chunk) { Send(s, b, i, Math.Min(chunk, until - i)); Thread.Sleep(delayMs); }
        if (i < b.Length) Send(s, b, i, b.Length - i);
    }

    // Parça TTL=1 ile gider, ilk yönlendiricide ölür. TTL geri alınınca Windows onu normal şekilde tekrar yollar.
    static void SendLost(Socket s, byte[] b, int off, int len)
    {
        short ttl = s.Ttl;
        s.Ttl = 1;
        Send(s, b, off, len);
        Thread.Sleep(5);
        s.Ttl = ttl;
    }

    // Gerçek ByeDPI send_oob: verinin sonuna 1 bayt ('a') ekleyip TEK bir MSG_OOB TCP segmentiyle gönderir.
    // Sunucu URG işaretçisindeki 'a' baytını akıştan atar; DPI ise URG'yi yoksayıp bozuk alan adı okur.
    static void SendByeOob(Socket s, byte[] b, int off, int len)
    {
        byte[] tmp = new byte[len + 1];
        Array.Copy(b, off, tmp, 0, len);
        tmp[len] = (byte)'a';
        s.Send(tmp, 0, len + 1, SocketFlags.OutOfBand);
    }

    // ByeDPI disoob (-q): TTL=1 + tek parça MSG_OOB bir arada.
    static void SendDisOob(Socket s, byte[] b, int off, int len)
    {
        short ttl = s.Ttl;
        s.Ttl = 1;
        SendByeOob(s, b, off, len);
        Thread.Sleep(5);
        s.Ttl = ttl;
    }

    // Sunucuya özel seçenekler. Genel yöntem dizinine veya diske yazılmaz.
    const int NativeHello = -2, PackedUpdate = -3;
    static string MethodName(int id)
    {
        return id == NativeHello ? "plain" : id == PackedUpdate ? "packed" : Strategies[id];
    }

    // RFC 5246 §6.2.1 ve RFC 8446 §5.1. ClientHello içeriğine dokunma.
    // İki TLS kaydını zamanlayıcı beklemeden aynı yazma işleminde ilet.
    static byte[] PackedHello(byte[] hdr, byte[] body, int nameOff, int nameLen)
    {
        int cut = nameOff + Math.Max(1, nameLen / 2);
        if (cut >= body.Length) return Record(hdr, body, 0, body.Length);
        return Join(Record(hdr, body, 0, cut), Record(hdr, body, cut, body.Length - cut));
    }

    static void SendHello(Socket ss, string strategy, byte[] hdr, byte[] body, int nameOff, int nameLen)
    {
        int recLen = body.Length;
        int a = nameOff + 1;
        int mid = nameOff + Math.Max(1, nameLen / 2);
        byte[] all = new byte[5 + recLen];
        Array.Copy(hdr, all, 5); Array.Copy(body, 0, all, 5, recLen);

        switch (strategy)
        {
            case "packed":
                byte[] packed = PackedHello(hdr, body, nameOff, nameLen);
                Send(ss, packed, 0, packed.Length);
                break;
            case "plain":
                Send(ss, all, 0, all.Length);
                break;
            case "oob2":
                SendByeOob(ss, all, 0, 1);
                Thread.Sleep(5);
                Send(ss, all, 1, all.Length - 1);
                break;
            case "oob":
                SendByeOob(ss, all, 0, 5 + a);
                Thread.Sleep(5);
                Send(ss, all, 5 + a, all.Length - (5 + a));
                break;
            case "oobmid":
                SendByeOob(ss, all, 0, 5 + mid);
                Thread.Sleep(5);
                Send(ss, all, 5 + mid, all.Length - (5 + mid));
                break;
            case "oobdis": // ByeDPI Vodafone profili: -o1+s -d3+s
                {
                    int cut1 = 5 + a;
                    int dlen = Math.Min(2, all.Length - cut1 - 1);
                    SendByeOob(ss, all, 0, cut1);
                    Thread.Sleep(4);
                    if (dlen > 0) SendLost(ss, all, cut1, dlen);
                    Send(ss, all, cut1 + dlen, all.Length - (cut1 + dlen));
                    break;
                }
            case "disoob": // ByeDPI -q1
                SendDisOob(ss, all, 0, 1);
                Send(ss, all, 1, all.Length - 1);
                break;
            case "disoobsni": // ByeDPI -q1+s
                SendDisOob(ss, all, 0, 5 + a);
                Send(ss, all, 5 + a, all.Length - (5 + a));
                break;
            case "splitdis": // ByeDPI -s1 -d2+s
                {
                    int cut2 = Math.Min(all.Length - 1, 5 + nameOff + 2);
                    Send(ss, all, 0, 1);
                    Thread.Sleep(4);
                    SendLost(ss, all, 1, cut2 - 1);
                    Send(ss, all, cut2, all.Length - cut2);
                    break;
                }
            case "oobtls": // ByeDPI --tlsrec 1+s --oob 1+s
                {
                    byte[] r1 = Record(hdr, body, 0, a);
                    byte[] r2 = Record(hdr, body, a, recLen - a);
                    SendByeOob(ss, r1, 0, r1.Length);
                    Thread.Sleep(5);
                    Send(ss, r2, 0, r2.Length);
                    break;
                }
            case "disorder":
                SendLost(ss, all, 0, 2);
                Send(ss, all, 2, all.Length - 2);
                break;
            case "disordersni":
                SendLost(ss, all, 0, 5 + a);
                Send(ss, all, 5 + a, all.Length - (5 + a));
                break;
            case "disordertls":
                {
                    byte[] r1 = Record(hdr, body, 0, a);
                    byte[] r2 = Record(hdr, body, a, recLen - a);
                    SendLost(ss, r1, 0, r1.Length);
                    Send(ss, r2, 0, r2.Length);
                    break;
                }
            case "split2":
                Send(ss, all, 0, 2);
                Thread.Sleep(5);
                Send(ss, all, 2, all.Length - 2);
                break;
            case "splitsni":
                Send(ss, all, 0, 2);
                Thread.Sleep(4);
                Send(ss, all, 2, 5 + mid - 2);
                Thread.Sleep(4);
                Send(ss, all, 5 + mid, all.Length - (5 + mid));
                break;
            case "tlsrec":
                Send(ss, Record(hdr, body, 0, a), 0, 5 + a);
                Thread.Sleep(5);
                Send(ss, Record(hdr, body, a, recLen - a), 0, 5 + recLen - a);
                break;
            case "tlsrecmid":
                Send(ss, Record(hdr, body, 0, mid), 0, 5 + mid);
                Thread.Sleep(5);
                Send(ss, Record(hdr, body, mid, recLen - mid), 0, 5 + recLen - mid);
                break;
            case "tlsrec2":
                {
                    int c2 = Math.Min(5, recLen - 1);
                    Send(ss, Record(hdr, body, 0, c2), 0, 5 + c2);
                    Thread.Sleep(5);
                    Send(ss, Record(hdr, body, c2, recLen - c2), 0, 5 + recLen - c2);
                    break;
                }
            case "recfrag":
                {
                    byte[] two = Join(Record(hdr, body, 0, a), Record(hdr, body, a, recLen - a));
                    int from = Math.Max(0, 5 + a - 8);
                    Send(ss, two, 0, from);
                    Thread.Sleep(2);
                    byte[] rest = new byte[two.Length - from];
                    Array.Copy(two, from, rest, 0, rest.Length);
                    SendChunked(ss, rest, (5 + nameOff + nameLen + 5) - from + 4, 1, 1);
                    break;
                }
            case "multi":
                {
                    List<int> cuts = new List<int>();
                    for (int c = a; c < nameOff + nameLen; c += 3) cuts.Add(c);
                    cuts.Add(nameOff + nameLen);
                    cuts.Add(recLen);
                    int prev = 0;
                    foreach (int c in cuts)
                    {
                        if (c <= prev) continue;
                        Send(ss, Record(hdr, body, prev, c - prev), 0, 5 + c - prev);
                        Thread.Sleep(2);
                        prev = c;
                    }
                    break;
                }
            default: // frag
                SendChunked(ss, all, 5 + nameOff + nameLen + 4, 1, 2);
                break;
        }
    }

    static Socket ConnectWithTimeout(string ip, int ms)
    {
        Socket s = new Socket(AddressFamily.InterNetwork, SocketType.Stream, ProtocolType.Tcp);
        s.NoDelay = true;
        try
        {
            // APM'nin AsyncWaitHandle'ını işlem tamamlanmadan kapatmak,
            // bazı çalışma zamanlarında bağlantıyı ObjectDisposedException ile düşürür.
            Task connect = Task.Factory.FromAsync<IPAddress, int>(s.BeginConnect, s.EndConnect,
                IPAddress.Parse(ip), TargetPort, null);
            if (!connect.Wait(ms))
            {
                connect.ContinueWith(delegate(Task t) { t.Exception.Handle(delegate(Exception e) { return true; }); },
                    TaskContinuationOptions.OnlyOnFaulted | TaskContinuationOptions.ExecuteSynchronously);
                s.Close();
                return null;
            }
            return s;
        }
        catch { try { s.Close(); } catch { } return null; }
    }
    public static int TargetPort = 443;      // sadece otomatik testler değiştirir

    enum TryResult { Ok, NoConnect, Blocked }

    // Güncelleme bağlantılarında yalnızca ilk TLS kaydını görmek yeterli değil.
    // İstemciye veri göndermeden önce sunucunun ilk el sıkışma yanıtını bekle.
    static void ReadSocketExact(Socket s, byte[] b, int count, Stopwatch elapsed, int timeoutMs)
    {
        int off = 0;
        while (off < count)
        {
            int left = timeoutMs - (int)elapsed.ElapsedMilliseconds;
            if (left <= 0) throw new IOException("TLS yanıtı zaman aşımı");
            s.ReceiveTimeout = left;
            int n = s.Receive(b, off, count - off, SocketFlags.None);
            if (n <= 0) throw new IOException("TLS yanıtı yarıda kesildi");
            off += n;
        }
    }

    // 12: TLS 1.2, 13: TLS 1.3, 14: TLS 1.3 HelloRetryRequest.
    static int ServerHelloKind(byte[] b, int start, int len)
    {
        if (len < 38) throw new IOException("eksik ServerHello");
        int end = start + len;
        int p = start + 34;
        int sessionLen = b[p++];
        if (p + sessionLen + 3 > end) throw new IOException("geçersiz ServerHello");
        p += sessionLen + 3;
        if (p == end) return 12;
        if (p + 2 > end) throw new IOException("geçersiz TLS uzantıları");
        int extEnd = p + 2 + ((b[p] << 8) | b[p + 1]); p += 2;
        if (extEnd != end) throw new IOException("geçersiz TLS uzantı uzunluğu");
        bool tls13 = false;
        while (p + 4 <= extEnd)
        {
            int type = (b[p] << 8) | b[p + 1];
            int size = (b[p + 2] << 8) | b[p + 3]; p += 4;
            if (p + size > extEnd) throw new IOException("geçersiz TLS uzantısı");
            if (type == 43 && size == 2 && b[p] == 3 && b[p + 1] == 4) tls13 = true;
            p += size;
        }
        if (p != extEnd) throw new IOException("eksik TLS uzantısı");
        if (!tls13) return 12;
        byte[] retry = { 0xcf,0x21,0xad,0x74,0xe5,0x9a,0x61,0x11,0xbe,0x1d,0x8c,0x02,0x1e,0x65,0xb8,0x91,
                         0xc2,0xa2,0x11,0x16,0x7a,0xbb,0x8c,0x5e,0x07,0x9e,0x09,0xe2,0xc8,0xa8,0x33,0x9c };
        for (int i = 0; i < retry.Length; i++) if (b[start + 2 + i] != retry[i]) return 13;
        return 14;
    }

    static byte[] ReadServerFlight(Socket s)
    {
        return ReadFlightWithin(s, 6000);
    }

    static byte[] ReadFlightWithin(Socket s, int timeoutMs)
    {
        const int maxBytes = 256 * 1024;
        Stopwatch elapsed = Stopwatch.StartNew();
        int hello = 0, parsed = 0;
        bool changeCipher = false;
        using (MemoryStream flight = new MemoryStream())
        using (MemoryStream handshake = new MemoryStream())
        {
            for (int records = 0; records < 64; records++)
            {
                byte[] hdr = new byte[5]; ReadSocketExact(s, hdr, 5, elapsed, timeoutMs);
                int size = (hdr[3] << 8) | hdr[4];
                if (hdr[1] != 3 || size == 0 || size > 18432 || flight.Length + size + 5 > maxBytes)
                    throw new IOException("geçersiz TLS kaydı");
                byte[] data = new byte[size]; ReadSocketExact(s, data, size, elapsed, timeoutMs);
                flight.Write(hdr, 0, 5); flight.Write(data, 0, size);
                if (hdr[0] == 0x15) throw new IOException("TLS uyarısı");
                if (hdr[0] == 0x14)
                {
                    if (hello == 0) throw new IOException("erken ChangeCipherSpec");
                    changeCipher = true; continue;
                }
                if (hdr[0] == 0x17 && hello == 13) return flight.ToArray();
                if (hdr[0] != 0x16) throw new IOException("beklenmeyen TLS kaydı");
                if (changeCipher && hello == 12) return flight.ToArray(); // kısaltılmış TLS 1.2
                handshake.Write(data, 0, size);
                byte[] pending = handshake.GetBuffer();
                while (parsed + 4 <= handshake.Length)
                {
                    int length = (pending[parsed + 1] << 16) | (pending[parsed + 2] << 8) | pending[parsed + 3];
                    if (length > maxBytes) throw new IOException("TLS mesajı çok büyük");
                    if (parsed + 4 + length > handshake.Length) break;
                    int kind = pending[parsed];
                    if (hello == 0)
                    {
                        if (kind != 2) throw new IOException("ServerHello bekleniyordu");
                        hello = ServerHelloKind(pending, parsed + 4, length);
                        if (hello == 14) return flight.ToArray(); // istemci yeni ClientHello göndermeli
                    }
                    else if (hello == 12 && kind == 14) return flight.ToArray();
                    parsed += 4 + length;
                }
            }
        }
        throw new IOException("TLS kayıt sınırı aşıldı");
    }

    // NoConnect: sunucuya hiç ulaşılamadı (internet / IP sorunu). Blocked: bağlantı kuruldu ama geçerli cevap yok (DPI).
    static TryResult TryStrategy(string ip, string strategy, byte[] hdr, byte[] body, int nameOff, int nameLen, bool verifyFlight,
                                 out Socket server, out byte[] first, out int firstLen, string host)
    {
        first = null; firstLen = 0;
        bool automatic = verifyFlight && Mode == "auto" && IsUpdateHost(host);
        server = ConnectWithTimeout(ip, automatic ? 1500 : ConnectTimeoutMs);
        if (server == null) return TryResult.NoConnect;
        string phase = "gönderim";
        try
        {
            SendHello(server, strategy, hdr, body, nameOff, nameLen);
            if (verifyFlight)
            {
                phase = "sunucu yanıtı";
                first = ReadFlightWithin(server, automatic ? 2200 : 6000); firstLen = first.Length;
                server.ReceiveTimeout = 0;
                return TryResult.Ok;
            }
            server.ReceiveTimeout = ReplyTimeoutMs;
            byte[] buf = new byte[4096];
            int n = server.Receive(buf);
            // 0x16: TLS el sıkışması. 0x15 (hata) gelirse yöntem bu hatta veriyi bozuyor demektir, sıradakine geç.
            if (n <= 0 || buf[0] != 0x16) throw new IOException("geçerli TLS cevabı yok");
            server.ReceiveTimeout = 0;
            first = buf; firstLen = n;
            return TryResult.Ok;
        }
        catch (Exception e)
        {
            if (verifyFlight)
            {
                SocketException socketError = e as SocketException;
                string reason = socketError == null ? e.Message
                    : socketError.SocketErrorCode + " (" + socketError.NativeErrorCode + ")";
                LogOnce("flight" + host + strategy, 30, "[!] " + host + " TLS denemesi başarısız (" + strategy + ") · " + phase + " · " + reason);
            }
            try { server.Close(); } catch { }
            server = null;
            return TryResult.Blocked;
        }
    }

    // ================= otomatik ayar =================
    // SslStream'in gönderdiği ilk veriyi (ClientHello) seçilen yöntemle yollayan ara akış
    class HelloStream : Stream
    {
        readonly Socket s; readonly NetworkStream ns; readonly string strategy; bool sent;
        public HelloStream(Socket s, string strategy) { this.s = s; this.strategy = strategy; ns = new NetworkStream(s, true); }
        public override void Write(byte[] b, int off, int n)
        {
            if (!sent && n > 5 && b[off] == 0x16)
            {
                sent = true;
                byte[] hdr = new byte[5]; Array.Copy(b, off, hdr, 0, 5);
                byte[] body = new byte[n - 5]; Array.Copy(b, off + 5, body, 0, n - 5);
                int no, nl;
                if (((hdr[3] << 8) | hdr[4]) == body.Length && ParseSni(body, out no, out nl) != null) { SendHello(s, strategy, hdr, body, no, nl); return; }
            }
            ns.Write(b, off, n);
        }
        public override int Read(byte[] b, int off, int n) { return ns.Read(b, off, n); }
        public override void Flush() { ns.Flush(); }
        public override bool CanRead { get { return true; } }
        public override bool CanWrite { get { return true; } }
        public override bool CanSeek { get { return false; } }
        public override bool CanTimeout { get { return true; } }
        public override int ReadTimeout { get { return ns.ReadTimeout; } set { ns.ReadTimeout = value; } }
        public override int WriteTimeout { get { return ns.WriteTimeout; } set { ns.WriteTimeout = value; } }
        public override long Length { get { throw new NotSupportedException(); } }
        public override long Position { get { throw new NotSupportedException(); } set { throw new NotSupportedException(); } }
        public override long Seek(long o, SeekOrigin w) { throw new NotSupportedException(); }
        public override void SetLength(long v) { throw new NotSupportedException(); }
        protected override void Dispose(bool d) { if (d) ns.Dispose(); base.Dispose(d); }
    }

    // Gerçek bir TLS bağlantısı kurar, sertifikayı doğrular ve küçük bir istek gönderip cevap bekler.
    // Döner: geçen süre (ms), -1: engellendi / hata, -2: sunucuya ulaşılamadı
    static int Probe(string host, string ip, string strategy)
    {
        return ProbeWithProtocol(host, ip, strategy, ProbeProtocols);
    }

    static int ProbeWithProtocol(string host, string ip, string strategy, SslProtocols protocols)
    {
        Stopwatch sw = Stopwatch.StartNew();
        Socket s = ConnectWithTimeout(ip, ConnectTimeoutMs);
        if (s == null) return -2;
        try
        {
            s.ReceiveTimeout = s.SendTimeout = ReplyTimeoutMs + 500;
            using (HelloStream hs = new HelloStream(s, strategy))
            using (SslStream ssl = new SslStream(hs))
            {
                ssl.AuthenticateAsClient(host, null, protocols, false);
                byte[] req = Encoding.ASCII.GetBytes("HEAD / HTTP/1.1\r\nHost: " + host + "\r\nUser-Agent: EMYDPI\r\nConnection: close\r\n\r\n");
                ssl.Write(req);
                byte[] b = new byte[64];
                int n = ssl.Read(b, 0, b.Length);
                return n > 0 && b[0] == 'H' ? (int)sw.ElapsedMilliseconds : -1;
            }
        }
        catch { return -1; }
        finally { try { s.Close(); } catch { } }
    }

    // Schannel TLS 1.3 desteği Windows Server 2022 ve Windows 11 ile başlar.
    static readonly bool SupportsTls13 = Environment.OSVersion.Version.Build >= 20348;
    static readonly SslProtocols ProbeProtocols = SupportsTls13
        ? SslProtocols.Tls12 | (SslProtocols)12288 : SslProtocols.Tls12;

    // Windows 10'da .NET yalnızca TLS 1.2 konuşur. Tarayıcı ve Discord'un kullandığı TLS 1.3'ü sertifikası
    // doğrulanmış gerçek bir istekle dener. Döner: süre (ms), -1: engellendi / hata, -2: sunucuya ulaşılamadı
    public static int ProbeTls13(string host, string ip, string strategy)
    {
        Stopwatch sw = Stopwatch.StartNew();
        Socket s = ConnectWithTimeout(ip, ConnectTimeoutMs);
        if (s == null) return -2;
        try
        {
            s.ReceiveTimeout = s.SendTimeout = ReplyTimeoutMs + 500;
            using (Stream tls = OpenTls13(new HelloStream(s, strategy), host))
            {
                byte[] req = Encoding.ASCII.GetBytes("HEAD / HTTP/1.1\r\nHost: " + host + "\r\nUser-Agent: EMYDPI\r\nConnection: close\r\n\r\n");
                tls.Write(req, 0, req.Length);
                byte[] b = new byte[64];
                return tls.Read(b, 0, b.Length) > 0 && b[0] == 'H' ? (int)sw.ElapsedMilliseconds : -1;
            }
        }
        catch { return -1; }
        finally { try { s.Close(); } catch { } }
    }

    static int[] ProbeAllTls13(string host, string ip, string[] strategies)
    {
        int[] res = new int[strategies.Length];
        Thread[] ts = new Thread[strategies.Length];
        for (int i = 0; i < strategies.Length; i++)
        {
            int k = i;
            ts[i] = new Thread(delegate () { res[k] = ProbeTls13(host, ip, strategies[k]); }, 256 * 1024);
            ts[i].IsBackground = true;
            ts[i].Start();
        }
        foreach (Thread t in ts) t.Join();
        return res;
    }

    static int PickBestTls13(int[] ms, string host, string ip)
    {
        List<int> ok = new List<int>();
        for (int i = 0; i < ms.Length; i++) if (ms[i] >= 0) ok.Add(i);
        ok.Sort(delegate (int x, int y) {
            int comparison = StrategyScore(x, ms[x]).CompareTo(StrategyScore(y, ms[y]));
            return comparison != 0 ? comparison : x.CompareTo(y);
        });
        foreach (int i in ok) if (ProbeTls13(host, ip, Strategies[i]) >= 0) return i;
        return -1;
    }

    // ================= yerel TLS 1.3 Discord güncelleme köprüsü =================
    // Discord masaüstü güncelleyicisi (updater.node / schannel-0.1.19) Windows 11'de bile
    // TLS 1.2 gönderir; sunucu sertifikasını okuyan DPI'lar bunu keser. Bu köprü yalnızca
    // 127.0.0.1 üzerinden gelen Discord güncelleme isteklerini gerçek sertifika doğrulamalı
    // TLS 1.3 + çalışan DPI yöntemi ile iletir (MITM / kök sertifika gerekmez).
    static readonly string[] AllowedDlHosts = {
        "dl2.discordapp.net", "stable.dl2.discordapp.net",
        "canary.dl2.discordapp.net", "ptb.dl2.discordapp.net", "dl.discordapp.net"
    };

    public static bool ParseUpdateBridgeRoute(string rawTarget, out string upstreamHost, out string upstreamPath, out bool rewriteManifest)
    {
        upstreamHost = null; upstreamPath = null; rewriteManifest = false;
        if (string.IsNullOrEmpty(rawTarget) || !rawTarget.StartsWith("/") || rawTarget.Length > 2048) return false;
        for (int i = 0; i < rawTarget.Length; i++)
        {
            char c = rawTarget[i];
            if (c <= 0x20 || c >= 0x7F || c == '\\') return false;
        }
        if (rawTarget.Contains("..")) return false;
        if (rawTarget.StartsWith("/distributions/"))
        {
            upstreamHost = "updates.discord.com";
            upstreamPath = rawTarget;
            rewriteManifest = true;
            return true;
        }
        if (rawTarget.StartsWith("/_dl/"))
        {
            int slash = rawTarget.IndexOf('/', 5);
            if (slash <= 5) return false;
            string host = rawTarget.Substring(5, slash - 5).ToLowerInvariant();
            if (Array.IndexOf(AllowedDlHosts, host) < 0) return false;
            upstreamHost = host;
            upstreamPath = rawTarget.Substring(slash);
            return true;
        }
        return false;
    }

    public static string RewriteManifestUrls(string body, int listenPort)
    {
        if (string.IsNullOrEmpty(body) || listenPort <= 0) return body;
        string result = body;
        foreach (string dlHost in AllowedDlHosts)
        {
            string from = "https://" + dlHost + "/";
            string to = "http://127.0.0.1:" + listenPort + "/_dl/" + dlHost + "/";
            result = result.Replace(from, to);
        }
        return result;
    }

    static bool StartUpdateBridge(int port)
    {
        TcpListener bridge = null;
        try
        {
            bridge = new TcpListener(IPAddress.Loopback, port);
            bridge.Start(64);
            RunningUpdateBridge = bridge;
            int actualPort = ((IPEndPoint)bridge.LocalEndpoint).Port;
            Thread t = new Thread(delegate ()
            {
                while (!Stopping)
                {
                    TcpClient c;
                    try { c = bridge.AcceptTcpClient(); }
                    catch
                    {
                        if (Stopping) break;
                        Thread.Sleep(100);
                        continue;
                    }
                    ThreadPool.QueueUserWorkItem(delegate { HandleUpdateBridgeClient(c, actualPort); });
                }
            });
            t.IsBackground = true;
            t.Start();
            Log("[+] Discord TLS 1.3 güncelleme köprüsü hazır (127.0.0.1:" + actualPort + ").");
            return true;
        }
        catch (Exception e)
        {
            try { if (bridge != null) bridge.Stop(); } catch { }
            LogOnce("bridge-listen", 60, "[!] Discord TLS 1.3 güncelleme köprüsü (127.0.0.1:" + port + ") açılamadı: " + e.Message);
            return false;
        }
    }

    static string ReadHttpLine(Stream s, int maxLen)
    {
        List<byte> buf = new List<byte>(128);
        while (buf.Count < maxLen)
        {
            int b = s.ReadByte();
            if (b < 0) return buf.Count == 0 ? null : Encoding.ASCII.GetString(buf.ToArray());
            if (b == '\n')
            {
                int len = buf.Count;
                if (len > 0 && buf[len - 1] == '\r') len--;
                return Encoding.ASCII.GetString(buf.ToArray(), 0, len);
            }
            buf.Add((byte)b);
        }
        throw new IOException("HTTP başlık satırı çok uzun");
    }

    static void WriteSimpleHttpError(Stream cs, string status, string message)
    {
        try
        {
            byte[] body = Encoding.UTF8.GetBytes(message);
            byte[] resp = Encoding.ASCII.GetBytes(
                "HTTP/1.1 " + status + "\r\nContent-Type: text/plain; charset=utf-8\r\nContent-Length: " +
                body.Length + "\r\nConnection: close\r\n\r\n");
            cs.Write(resp, 0, resp.Length);
            cs.Write(body, 0, body.Length);
        }
        catch { }
    }

    // Test için true yapılırsa Windows 11'de de Windows 10 yolu kullanılır.
    static bool ForceOwnTls13 = false;

    // Sertifikası doğrulanmış TLS 1.3 bağlantısı. Windows 11 kendi altyapısını, Windows 10 EmyTls13Stream'i kullanır.
    static Stream OpenTls13(HelloStream inner, string host)
    {
        if (!SupportsTls13 || ForceOwnTls13) return new EmyTls13Stream(inner, host);
        SslStream ssl = new SslStream(inner);
        try { ssl.AuthenticateAsClient(host, null, (SslProtocols)12288, false); return ssl; }
        catch { ssl.Dispose(); throw; }
    }

    static Stream ConnectUpdateBridgeTls13(string host, out Socket sock, out string usedMethod)
    {
        sock = null; usedMethod = null;
        string[] ips = Resolve(host);
        if (ips == null || ips.Length == 0) return null;
        List<int> order = BuildOrder(host);
        for (int i = 0; i < Strategies.Length; i++)
            if (!order.Contains(i) && !IsDeadForHost(host, i)) order.Add(i);
        if (!order.Contains(NativeHello)) order.Add(NativeHello);
        int startIdx = HostStartIndex(host, ips);
        List<int[]> plan = UpdateAttempts(order, ips.Length, startIdx);
        Stopwatch sw = Stopwatch.StartNew();
        for (int p = 0; p < plan.Count && sw.ElapsedMilliseconds < 15000; p++)
        {
            int method = plan[p][0];
            string ip = ips[plan[p][1]];
            string name = MethodName(method);
            Socket candidate = ConnectWithTimeout(ip, 2500);
            if (candidate == null) continue;
            try
            {
                candidate.ReceiveTimeout = 10000;
                candidate.SendTimeout = 10000;
                HelloStream hs = new HelloStream(candidate, name);
                Stream ssl = OpenTls13(hs, host);
                candidate.ReceiveTimeout = 30000;
                candidate.SendTimeout = 30000;
                sock = candidate;
                usedMethod = name;
                if (Mode == "auto" && method >= 0)
                {
                    lock (HostLearned)
                    {
                        HostLearned[host] = method;
                        HostAddress[host] = ip;
                    }
                }
                return ssl;
            }
            catch
            {
                try { candidate.Close(); } catch { }
            }
        }
        return null;
    }

    static byte[] ReadChunkedBody(Stream s, int maxBytes)
    {
        using (MemoryStream ms = new MemoryStream())
        {
            while (true)
            {
                string line = ReadHttpLine(s, 256);
                if (line == null) break;
                int semi = line.IndexOf(';');
                if (semi >= 0) line = line.Substring(0, semi);
                int chunkLen = Convert.ToInt32(line.Trim(), 16);
                if (chunkLen == 0)
                {
                    while (true)
                    {
                        string trailer = ReadHttpLine(s, 2048);
                        if (string.IsNullOrEmpty(trailer)) break;
                    }
                    break;
                }
                if (chunkLen < 0 || ms.Length + chunkLen > maxBytes) throw new IOException("Güncelleme yanıtı çok büyük");
                byte[] chunk = new byte[chunkLen];
                if (!ReadExact(s, chunk, 0, chunkLen)) throw new IOException("Eksik güncelleme parçası");
                ms.Write(chunk, 0, chunkLen);
                ReadHttpLine(s, 16); // chunk sonu CRLF
            }
            return ms.ToArray();
        }
    }

    static byte[] ReadBoundedBody(Stream s, long contentLength, int maxBytes)
    {
        using (MemoryStream ms = new MemoryStream())
        {
            byte[] buf = new byte[16384];
            long remaining = contentLength;
            while (true)
            {
                int want = remaining >= 0 ? (int)Math.Min(buf.Length, remaining) : buf.Length;
                if (want == 0) break;
                int n = s.Read(buf, 0, want);
                if (n <= 0) break;
                if (ms.Length + n > maxBytes) throw new IOException("Güncelleme yanıtı çok büyük");
                ms.Write(buf, 0, n);
                if (remaining >= 0) remaining -= n;
            }
            return ms.ToArray();
        }
    }

    // Toplu taramada her site için yalnızca ana sayfa, oturum bilgisi olmadan okunur.
    public static Task<string[]> FindResourcesAsync(string domain)
    {
        string root = NormalizeCustomToken(domain);
        if (root == null) throw new ArgumentException("Geçersiz alan adı.");
        return Task.Run(delegate {
            Uri page = new Uri("https://" + root + "/");
            Stopwatch elapsed = Stopwatch.StartNew();
            for (int hop = 0; hop < 4; hop++)
            {
                Uri next;
                string html = ReadSitePage(page, elapsed, out next);
                if (next == null) return ResourceHosts(html, page.Host);
                if (!next.IsDefaultPort || next.Scheme != "https" || next.UserInfo.Length != 0 ||
                    (next.Host != root && next.Host != "www." + root && "www." + next.Host != root))
                    throw new IOException("Site başka bir adrese yönlendirdi. Son adresi ayrı bir satırda dene.");
                page = next;
            }
            throw new IOException("Çok fazla yönlendirme var.");
        });
    }

    static string ReadSitePage(Uri page, Stopwatch elapsed, out Uri next)
    {
        next = null;
        string[] ips = Resolve(page.Host);
        if (ips == null || ips.Length == 0) throw new IOException("Site adresi çözülemedi.");
        // Yalnızca doğrulanmış HTTPS ile HTML al. Çerez, kimlik bilgisi ve Referer gönderme.
        int i = 0;
        foreach (string method in new string[] { "multi", "plain", "tlsrecmid", "splitsni" })
        {
            if (elapsed.ElapsedMilliseconds >= 15000) break;
            using (Socket socket = ConnectWithTimeout(ips[i++ % ips.Length], 1800))
            {
                if (socket == null) continue;
                socket.ReceiveTimeout = socket.SendTimeout = 3500;
                using (Timer deadline = new Timer(delegate { socket.Close(); }, null,
                    Math.Max(1, 15000 - (int)elapsed.ElapsedMilliseconds), Timeout.Infinite))
                using (SslStream tls = new SslStream(new HelloStream(socket, method)))
                {
                    try { tls.AuthenticateAsClient(page.Host, null, ProbeProtocols, false); }
                    catch (AuthenticationException) { continue; }
                    catch (IOException) { continue; }
                    byte[] request = Encoding.ASCII.GetBytes("GET " + page.PathAndQuery + " HTTP/1.1\r\nHost: " +
                        page.Host + "\r\nUser-Agent: EMYDPI/" + Version +
                        "\r\nAccept: text/html\r\nAccept-Encoding: identity\r\nConnection: close\r\n\r\n");
                    tls.Write(request, 0, request.Length);
                    string[] status = (ReadHttpLine(tls, 4096) ?? "").Split(' ');
                    int code;
                    if (status.Length < 2 || !int.TryParse(status[1], out code)) throw new IOException("Geçersiz site yanıtı.");
                    var headers = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
                    for (int h = 0; ; h++)
                    {
                        if (h >= 128) throw new IOException("Çok fazla HTTP başlığı.");
                        string line = ReadHttpLine(tls, 8192);
                        if (string.IsNullOrEmpty(line)) break;
                        int colon = line.IndexOf(':');
                        if (colon > 0) headers[line.Substring(0, colon).Trim()] = line.Substring(colon + 1).Trim();
                    }
                    string value;
                    if (code >= 300 && code < 400 && headers.TryGetValue("Location", out value) &&
                        Uri.TryCreate(page, value, out next)) return null;
                    if (code != 200 || !headers.TryGetValue("Content-Type", out value) ||
                        !value.StartsWith("text/html", StringComparison.OrdinalIgnoreCase))
                        throw new IOException("Site HTML döndürmedi (HTTP " + code + ").");
                    const int max = 2 * 1024 * 1024;
                    long size = -1;
                    if (headers.TryGetValue("Content-Length", out value) &&
                        (!long.TryParse(value, out size) || size < 0 || size > max))
                        throw new IOException("Sayfa boyutu geçersiz veya 2 MB üzerinde.");
                    bool chunks = headers.TryGetValue("Transfer-Encoding", out value) &&
                        value.Equals("chunked", StringComparison.OrdinalIgnoreCase);
                    return Encoding.UTF8.GetString(chunks ? ReadChunkedBody(tls, max) : ReadBoundedBody(tls, size, max));
                }
            }
        }
        throw new IOException("Siteyle güvenli bağlantı kurulamadı.");
    }

    static void AddResource(List<string> hosts, string origin, string url)
    {
        if (url.StartsWith("//", StringComparison.Ordinal)) url = "https:" + url;
        Uri uri;
        if (!Uri.TryCreate(url, UriKind.Absolute, out uri) || uri.Scheme != "https" ||
            !uri.IsDefaultPort || uri.UserInfo.Length > 0 || uri.HostNameType != UriHostNameType.Dns) return;
        string name = NormalizeCustomToken(uri.Host);
        if (name != origin && IsResourceName(name) && !hosts.Contains(name)) hosts.Add(name);
    }

    static string[] ResourceHosts(string html, string origin)
    {
        var hosts = new List<string>();
        const RegexOptions options = RegexOptions.IgnoreCase | RegexOptions.CultureInvariant;
        TimeSpan limit = TimeSpan.FromMilliseconds(500);
        // Oynatıcı ayarları JSON veya data-* içinde olabilir. Kod çalıştırma,
        // imzalı yolları saklama ve medya listelerini indirme.
        string decoded = WebUtility.HtmlDecode(html).Replace(@"\/", "/").Replace(@"\u002F", "/")
            .Replace(@"\u002f", "/").Replace(@"\u003a", ":").Replace(@"\u003A", ":");
        var streams = new Regex(@"(?:[""'\s=(]|^)((?:https:)?//[a-z0-9.-]+(?::443)?/[^\s""'<>?]{0,2048}\.(?:m3u8|mpd|mp4|webm|m4s|m4v|ts))(?=[?#\s""'<>)]|$)", options, limit);
        var fields = new Regex(@"(?:\bdata-(?:mediabook|video(?:-url|-src)?|hls|stream|mp4)\s*=|[""'](?:videoUrl|mediaUrl|playlistUrl|manifestUrl|hls|dash|file|streamUrl)[""']\s*:)\s*[""']((?:https:)?//[a-z0-9.-]+(?::443)?)(?=[/""'?#])", options, limit);
        foreach (Regex pattern in new Regex[] { streams, fields })
            foreach (Match match in pattern.Matches(decoded))
            {
                AddResource(hosts, origin, match.Groups[1].Value);
                if (hosts.Count == 40) return hosts.ToArray();
            }
        var tags = new Regex(@"<(?:link|script|img|source|video|audio)\b[^>]{1,8192}>", options, limit);
        var attrs = new Regex(@"\s(src|href|poster|srcset|data-src|data-srcset|rel)\s*=\s*(?:[""']([^""']*)[""']|([^\s>]+))", options, limit);
        foreach (Match tag in tags.Matches(html))
        {
            bool link = tag.Value.StartsWith("<link", StringComparison.OrdinalIgnoreCase);
            bool resource = !link;
            var urls = new List<string>();
            foreach (Match attr in attrs.Matches(tag.Value))
            {
                string key = attr.Groups[1].Value.ToLowerInvariant();
                string val = WebUtility.HtmlDecode(attr.Groups[2].Success ? attr.Groups[2].Value : attr.Groups[3].Value);
                if (key == "rel")
                {
                    if (Regex.IsMatch(val, @"\b(stylesheet|preload|modulepreload|preconnect|dns-prefetch|icon)\b", options)) resource = true;
                }
                else if ((key == "href") == link)
                {
                    if (key.EndsWith("srcset")) urls.AddRange(val.Split(','));
                    else urls.Add(val);
                }
            }
            if (!resource) continue;
            foreach (string item in urls)
            {
                string url = item.Trim().Split(' ', '\t', '\n', '\r')[0];
                AddResource(hosts, origin, url);
                if (hosts.Count == 40) return hosts.ToArray();
            }
        }
        return hosts.ToArray();
    }

    static void HandleUpdateBridgeClient(TcpClient client, int listenPort)
    {
        Socket upSock = null;
        Stream ssl = null;
        try
        {
            client.NoDelay = true;
            client.ReceiveTimeout = 15000;
            client.SendTimeout = 30000;
            NetworkStream cs = client.GetStream();
            string reqLine = ReadHttpLine(cs, 4096);
            if (string.IsNullOrEmpty(reqLine)) return;
            string[] parts = reqLine.Split(' ');
            if (parts.Length < 3) { WriteSimpleHttpError(cs, "400 Bad Request", "Invalid request"); return; }
            string method = parts[0].ToUpperInvariant();
            string rawTarget = parts[1];
            Dictionary<string, string> fwdHeaders = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            for (int h = 0; h < 64; h++)
            {
                string line = ReadHttpLine(cs, 4096);
                if (string.IsNullOrEmpty(line)) break;
                int colon = line.IndexOf(':');
                if (colon <= 0) continue;
                string k = line.Substring(0, colon).Trim();
                string v = line.Substring(colon + 1).Trim();
                if (k.Equals("User-Agent", StringComparison.OrdinalIgnoreCase) ||
                    k.Equals("Accept", StringComparison.OrdinalIgnoreCase) ||
                    k.Equals("Range", StringComparison.OrdinalIgnoreCase) ||
                    k.Equals("If-None-Match", StringComparison.OrdinalIgnoreCase) ||
                    k.Equals("If-Modified-Since", StringComparison.OrdinalIgnoreCase))
                {
                    fwdHeaders[k] = v;
                }
            }
            if (method != "GET" && method != "HEAD")
            {
                WriteSimpleHttpError(cs, "405 Method Not Allowed", "Method not allowed");
                return;
            }
            string upstreamHost, upstreamPath;
            bool rewriteManifest;
            if (!ParseUpdateBridgeRoute(rawTarget, out upstreamHost, out upstreamPath, out rewriteManifest))
            {
                WriteSimpleHttpError(cs, "403 Forbidden", "Forbidden path");
                return;
            }

            Stopwatch sw = Stopwatch.StartNew();
            string usedMethod;
            ssl = ConnectUpdateBridgeTls13(upstreamHost, out upSock, out usedMethod);
            if (ssl == null)
            {
                LogOnce("bridge-fail" + upstreamHost, 30, "[!] Discord TLS 1.3 güncelleme köprüsü bağlanamadı: " + upstreamHost);
                WriteSimpleHttpError(cs, "502 Bad Gateway", "Upstream TLS 1.3 connection failed");
                return;
            }

            StringBuilder req = new StringBuilder();
            req.Append(method).Append(' ').Append(upstreamPath).Append(" HTTP/1.1\r\n");
            req.Append("Host: ").Append(upstreamHost).Append("\r\n");
            if (!fwdHeaders.ContainsKey("User-Agent")) req.Append("User-Agent: Discord-Updater/1\r\n");
            foreach (KeyValuePair<string, string> kv in fwdHeaders)
                req.Append(kv.Key).Append(": ").Append(kv.Value).Append("\r\n");
            req.Append("Accept-Encoding: identity\r\n");
            req.Append("Connection: close\r\n\r\n");
            byte[] reqBytes = Encoding.ASCII.GetBytes(req.ToString());
            ssl.Write(reqBytes, 0, reqBytes.Length);
            ssl.Flush();

            string statusLine = ReadHttpLine(ssl, 4096);
            if (string.IsNullOrEmpty(statusLine))
            {
                WriteSimpleHttpError(cs, "502 Bad Gateway", "Empty upstream response");
                return;
            }
            string[] stParts = statusLine.Split(' ');
            int statusCode = 0;
            if (stParts.Length >= 2) int.TryParse(stParts[1], out statusCode);

            List<KeyValuePair<string, string>> respHeaders = new List<KeyValuePair<string, string>>();
            long contentLength = -1;
            bool isChunked = false;
            string contentType = "application/octet-stream";
            for (int h = 0; h < 128; h++)
            {
                string line = ReadHttpLine(ssl, 8192);
                if (string.IsNullOrEmpty(line)) break;
                int colon = line.IndexOf(':');
                if (colon <= 0) continue;
                string k = line.Substring(0, colon).Trim();
                string v = line.Substring(colon + 1).Trim();
                if (k.Equals("Content-Length", StringComparison.OrdinalIgnoreCase)) long.TryParse(v, out contentLength);
                else if (k.Equals("Transfer-Encoding", StringComparison.OrdinalIgnoreCase) && v.IndexOf("chunked", StringComparison.OrdinalIgnoreCase) >= 0) isChunked = true;
                else if (k.Equals("Content-Type", StringComparison.OrdinalIgnoreCase)) contentType = v;
                else if (k.Equals("Location", StringComparison.OrdinalIgnoreCase)) v = RewriteManifestUrls(v, listenPort);

                if (k.Equals("Content-Type", StringComparison.OrdinalIgnoreCase) ||
                    k.Equals("Content-Range", StringComparison.OrdinalIgnoreCase) ||
                    k.Equals("Accept-Ranges", StringComparison.OrdinalIgnoreCase) ||
                    k.Equals("ETag", StringComparison.OrdinalIgnoreCase) ||
                    k.Equals("Last-Modified", StringComparison.OrdinalIgnoreCase) ||
                    k.Equals("Cache-Control", StringComparison.OrdinalIgnoreCase) ||
                    k.Equals("Location", StringComparison.OrdinalIgnoreCase))
                {
                    respHeaders.Add(new KeyValuePair<string, string>(k, v));
                }
            }

            LogOnce("bridge-ok" + upstreamHost + usedMethod, 15,
                "[+] Discord güncelleme köprüsü (TLS 1.3): " + upstreamHost + " · " + usedMethod + " · " + sw.ElapsedMilliseconds + " ms");

            bool noBody = method == "HEAD" || statusCode == 204 || statusCode == 304 || (statusCode >= 100 && statusCode < 200);
            if (!noBody && rewriteManifest && statusCode == 200)
            {
                byte[] rawBody = isChunked ? ReadChunkedBody(ssl, 4 * 1024 * 1024) : ReadBoundedBody(ssl, contentLength, 4 * 1024 * 1024);
                string text = Encoding.UTF8.GetString(rawBody);
                string rewritten = RewriteManifestUrls(text, listenPort);
                byte[] outBody = Encoding.UTF8.GetBytes(rewritten);
                StringBuilder outHdr = new StringBuilder();
                outHdr.Append(statusLine).Append("\r\n");
                foreach (KeyValuePair<string, string> kv in respHeaders)
                    outHdr.Append(kv.Key).Append(": ").Append(kv.Value).Append("\r\n");
                outHdr.Append("Content-Length: ").Append(outBody.Length).Append("\r\n");
                outHdr.Append("Connection: close\r\n\r\n");
                byte[] hdrBytes = Encoding.ASCII.GetBytes(outHdr.ToString());
                cs.Write(hdrBytes, 0, hdrBytes.Length);
                cs.Write(outBody, 0, outBody.Length);
                cs.Flush();
                return;
            }

            StringBuilder passHdr = new StringBuilder();
            passHdr.Append(statusLine).Append("\r\n");
            foreach (KeyValuePair<string, string> kv in respHeaders)
                passHdr.Append(kv.Key).Append(": ").Append(kv.Value).Append("\r\n");
            if (isChunked && !noBody) passHdr.Append("Transfer-Encoding: chunked\r\n");
            else if (contentLength >= 0) passHdr.Append("Content-Length: ").Append(contentLength).Append("\r\n");
            passHdr.Append("Connection: close\r\n\r\n");
            byte[] passHdrBytes = Encoding.ASCII.GetBytes(passHdr.ToString());
            cs.Write(passHdrBytes, 0, passHdrBytes.Length);
            if (!noBody)
            {
                byte[] buf = new byte[32 * 1024];
                long left = isChunked ? -1 : contentLength;
                while (true)
                {
                    int want = left >= 0 ? (int)Math.Min(buf.Length, left) : buf.Length;
                    if (want == 0) break;
                    int n = ssl.Read(buf, 0, want);
                    if (n <= 0) break;
                    cs.Write(buf, 0, n);
                    if (left >= 0) left -= n;
                }
            }
            cs.Flush();
        }
        catch (Exception e)
        {
            LogOnce("bridge-err", 30, "[!] Discord TLS 1.3 güncelleme köprüsü hatası: " + e.Message);
        }
        finally
        {
            try { if (ssl != null) ssl.Dispose(); } catch { }
            try { if (upSock != null) upSock.Close(); } catch { }
            try { client.Close(); } catch { }
        }
    }

    static int[] ProbeAll(string host, string ip, string[] strategies)
    {
        int[] res = new int[strategies.Length];
        Thread[] ts = new Thread[strategies.Length];
        for (int i = 0; i < strategies.Length; i++)
        {
            int k = i;
            ts[i] = new Thread(delegate () { res[k] = Probe(host, ip, strategies[k]); }, 256 * 1024);
            ts[i].IsBackground = true;
            ts[i].Start();
        }
        foreach (Thread t in ts) t.Join();
        return res;
    }

    static int StrategyScore(int idx, int ms)
    {
        // Ölçülen HTTPS süresini önceliklendir. OOB ve çok parçalı yöntemlere
        // küçük bir ek maliyet uygula; büyük gecikmeleri sıra numarasıyla gizleme.
        string strategy = Strategies[idx];
        int penalty = strategy.Contains("oob") ? 25 : 0;
        if (strategy == "recfrag" || strategy == "multi") penalty += 10;
        if (strategy == "frag") penalty += 30;
        return ms + penalty;
    }

    static bool ShouldRecheck(int idx)
    {
        string strategy = Strategies[idx];
        return strategy == "frag" || strategy == "recfrag" || strategy == "multi";
    }

    static bool PreferMeasured(int candidate, int candidateMs, int current, int currentMs)
    {
        // Küçük ölçüm dalgalanmalarında yöntem değiştirme.
        if (candidateMs < 0 || currentMs < 0) return false;
        return StrategyScore(candidate, candidateMs) + 40 < StrategyScore(current, currentMs);
    }

    static bool IsDeadForHost(string host, int idx)
    {
        lock (HostLearned)
        {
            ExpireHostFailures(host);
            HashSet<int> dead;
            return HostDead.TryGetValue(host, out dead) && dead.Contains(idx);
        }
    }

    // HostLearned kilidi altında çağrılır. Geçici hatalar yeniden denenebilsin.
    static void ExpireHostFailures(string host)
    {
        DateTime until;
        if (HostDeadUntil.TryGetValue(host, out until) && until <= DateTime.UtcNow)
        {
            HostDead.Remove(host);
            HostDeadUntil.Remove(host);
        }
    }

    // Çalışan en iyi yöntemi seçer; seçileni ikinci bir bağlantıyla doğrular. Yoksa -1.
    static int PickBest(int[] ms, string host, string ip)
    {
        List<int> ok = new List<int>();
        for (int i = 0; i < ms.Length; i++) if (ms[i] >= 0) ok.Add(i);
        // OOB'siz ve hızlı yöntemleri tercih et (hem Cloudflare hem Google Cloud uyumu)
        ok.Sort(delegate (int x, int y) {
            int comparison = StrategyScore(x, ms[x]).CompareTo(StrategyScore(y, ms[y]));
            return comparison != 0 ? comparison : x.CompareTo(y);
        });
        foreach (int i in ok) if (Probe(host, ip, Strategies[i]) >= 0) return i;
        return -1;
    }

    static string TestHost = "discord.com";
    static readonly object TuneLock = new object();
    static DateTime lastTune = DateTime.MinValue;

    // Son çalışan adresi yalnızca güncel DNS yanıtında hâlâ varsa kullan.
    static readonly Dictionary<string, string> HostAddress = new Dictionary<string, string>();

    static bool IsUpdateHost(string host)
    {
        return host == "updates.discord.com" || host.EndsWith(".dl2.discordapp.net");
    }

    static int HostStartIndex(string host, string[] ips)
    {
        lock (HostLearned)
        {
            string preferred;
            if (!HostAddress.TryGetValue(host, out preferred)) return 0;
            return Math.Max(0, Array.IndexOf(ips, preferred));
        }
    }

    // force=false: kayıtlı yöntem hâlâ çalışıyorsa dokunmaz
    static void Tune(bool force)
    {
        DateTime asked = DateTime.Now;
        lock (TuneLock)
        {
            if (lastTune > asked) return;                                           // beklerken başkası yaptı
            if (force && (DateTime.Now - lastTune).TotalSeconds < 20) return;       // çok sık deneme
            string host = TestHost;
            string[] ips = Resolve(host);
            if (ips == null || ips.Length == 0) { LogOnce("tunedns", 60, "[!] " + host + " adresi bulunamadı. İnternet bağlantısı var mı?"); return; }
            string ip = ips[0];
            int previousMs = -1;
            int previousMethod = Learned;
            if (!force)
            {
                for (int t = 0; t < 2; t++)
                {
                    int r = Probe(host, ips[t % ips.Length], Strategies[previousMethod]);
                    if (r >= 0)
                    {
                        if (ShouldRecheck(previousMethod)) { previousMs = r; break; }
                        SaveLearned(previousMethod);
                        Log("[+] Bağlantı hazır · yöntem: " + Strategies[Learned] + " · " + r + " ms");
                        lastTune = DateTime.Now;
                        return;
                    }
                    if (r == -1) break;        // engellendi: aşağıda hepsi aynı anda denenir
                    if (t == 1) { LogOnce("tunenet", 60, "[!] İnternete ulaşılamıyor. Bağlantı gelince kendiliğinden devam edecek."); return; }
                }
            }
            Log(previousMs >= 0
                ? "[i] Yavaş yöntem için daha kısa bağlantı seçenekleri kontrol ediliyor."
                : "[i] " + Strategies[Learned] + " yöntemi bu hatta geçemedi. Tüm yöntemler deneniyor...");
            int[] ms = ProbeAll(host, ip, Strategies);
            int best = PickBest(ms, host, ip);
            if (best < 0 && previousMs < 0 && ips.Length > 1)
            {
                ms = ProbeAll(host, ips[1], Strategies);
                best = PickBest(ms, host, ips[1]);
            }
            bool viaTls13 = false;
            if (best < 0 && previousMs < 0 && !SupportsTls13)
            {
                Log("[i] Windows 10 test istemcisi TLS 1.2 ile geçemedi; tarayıcı/Discord TLS 1.3 testi yapılıyor...");
                ms = ProbeAllTls13(host, ip, Strategies);
                best = PickBestTls13(ms, host, ip);
                if (best < 0 && ips.Length > 1)
                {
                    ms = ProbeAllTls13(host, ips[1], Strategies);
                    best = PickBestTls13(ms, host, ips[1]);
                }
                viaTls13 = best >= 0;
            }
            lastTune = DateTime.Now;
            if (previousMs >= 0 && (best < 0 || !PreferMeasured(best, ms[best], previousMethod, previousMs)))
            {
                Log("[+] Bağlantı hazır · yöntem: " + Strategies[previousMethod] + " · " + previousMs + " ms");
                return;
            }
            if (best >= 0) { SaveLearned(best); Log("[+] Bağlantı hazır" + (viaTls13 ? " (TLS 1.3)" : "") + " · yöntem: " + Strategies[best] + " · " + ms[best] + " ms"); }
            else LogOnce("tunefail", 60, "[!] Hiçbir yöntem bu hatta geçemedi. Arayüzden \"Bağlantıyı test et\" ile rapor alıp bize gönder.");
        }
    }

    // Oyun servisleri ve özel siteler için standart TLS de geçerli bir seçenektir.
    // Bu sunucuların sonucu Discord'da öğrenilen genel yöntemi değiştirmemeli.
    static bool UseHostPreference(string host)
    {
        string service = ServiceOf(host);
        return service == "Epic" || service == "Roblox" || (service == null && IsCustomDomain(host));
    }

    static List<int> BuildOrder(string host)
    {
        List<int> order = new List<int>();
        if (Mode != "auto")
        {
            int i = Array.IndexOf(Strategies, Mode);
            order.Add(i < 0 ? 0 : i);
            return order;
        }
        if ((DateTime.Now - stateChecked).TotalSeconds > 10) LoadLearned();   // bağlantı testi yeni yöntem yazmış olabilir
        lock (HostLearned)
        {
            ExpireHostFailures(host);
            HashSet<int> dead;
            HostDead.TryGetValue(host, out dead);
            int h;
            if (HostLearned.TryGetValue(host, out h) && (dead == null || !dead.Contains(h))) order.Add(h);
            if (UseHostPreference(host))
            {
                // Bazı sunucularda ilk yöntemlerin zaman aşımı, multi sırasına
                // gelmeden uygulamanın bağlantıyı kapatmasına neden oluyor.
                foreach (int id in new int[] { Array.IndexOf(Strategies, "multi"), Learned, NativeHello, Array.IndexOf(Strategies, "recfrag") })
                    if ((dead == null || !dead.Contains(id)) && !order.Contains(id)) order.Add(id);
            }
            // Google Cloud (*.dl2.discordapp.net) TCP URG/OOB baytını reddettiği için önce OOB'siz yöntemler denenir
            if (host.EndsWith(".dl2.discordapp.net") && Strategies[Learned].Contains("oob"))
            {
                foreach (string fb in new string[] { "splitsni", "split2", "tlsrec", "tlsrecmid", "tlsrec2", "splitdis", "disordertls", "recfrag", "multi" })
                {
                    int fi = Array.IndexOf(Strategies, fb);
                    if (fi >= 0 && (dead == null || !dead.Contains(fi)) && !order.Contains(fi)) order.Add(fi);
                }
            }
            if (dead == null || !dead.Contains(Learned)) { if (!order.Contains(Learned)) order.Add(Learned); }
            // RedBox için bildirilen iki baytlık bölmeyi güncelleme uçlarında
            // çalışan ilk tercihin hemen ardından dene.
            if (IsUpdateHost(host))
            {
                int split = Array.IndexOf(Strategies, "split2");
                if (split >= 0 && (dead == null || !dead.Contains(split)) && order.IndexOf(split) != 0)
                {
                    order.Remove(split);
                    order.Insert(Math.Min(1, order.Count), split);
                }
            }
            if (order.Count == 0)
            {
                if (dead != null)
                {
                    for (int idx = 0; idx < Strategies.Length; idx++)
                        if (!dead.Contains(idx)) { order.Add(idx); break; }
                    if (order.Count == 0) { dead.Clear(); order.Add(Learned); }
                }
                else order.Add(Learned);
            }
            if (IsUpdateHost(host))
            {
                int insertAt = Math.Min(2, order.Count);
                foreach (int id in new int[] { NativeHello, PackedUpdate })
                    if (!order.Contains(id) && (dead == null || !dead.Contains(id)))
                        order.Insert(insertAt++, id);
            }
        }
        return order;
    }

    // TCP okuma sınırı, TLS kayıt sınırı ve el sıkışma mesajı sınırı farklıdır.
    // İlk denemede tercih edilen yöntem ve adresi kullan; başarısız olursa aynı
    // engelli yöntemi 5 adreste tekrar edip 11 sn bütçesini yakmak yerine yöntem
    // ve adresleri dönüşümlü tara.
    static List<int[]> UpdateAttempts(List<int> methods, int addressCount, int start)
    {
        List<int[]> result = new List<int[]>();
        if (methods.Count == 0 || addressCount <= 0) return result;
        int count = Math.Min(5, addressCount);
        for (int turn = 0; turn < count; turn++)
            for (int m = 0; m < methods.Count; m++)
                result.Add(new int[] { methods[m], (start + (m + turn) % count) % addressCount });
        return result;
    }

    // Yalnızca tam bir ClientHello kabul et; eksik/taşan iletileri aktarma.
    static byte[] ReadClientHello(Stream input, byte[] hdr)
    {
        const int limit = 16384;
        using (MemoryStream hello = new MemoryStream())
        {
            for (int record = 0; record < 32; record++)
            {
                byte[] h = record == 0 ? hdr : new byte[5];
                if (!ReadExact(input, h, 0, 5) || h[0] != 22 || h[1] != 3) return null;
                int n = (h[3] << 8) | h[4];
                if (n == 0 || n + hello.Length > limit) return null;
                byte[] part = new byte[n];
                if (!ReadExact(input, part, 0, n)) return null;
                hello.Write(part, 0, n);
                if (hello.Length < 4) continue;
                byte[] data = hello.GetBuffer();
                int expected = 4 + (data[1] << 16) + (data[2] << 8) + data[3];
                if (data[0] != 1 || expected < 40 || expected > limit || hello.Length > expected) return null;
                if (hello.Length == expected)
                {
                    hdr[3] = (byte)(expected >> 8); hdr[4] = (byte)expected;
                    return hello.ToArray();
                }
            }
        }
        return null;
    }

    // ================= bağlantı =================
    static async void Handle(object o)
    {
        TcpClient client = (TcpClient)o;
        Socket server = null;
        string host = "?";
        try
        {
            client.NoDelay = true;
            client.ReceiveTimeout = 10000;
            NetworkStream cs = client.GetStream();
            byte[] hdr = new byte[5];
            byte[] body = ReadClientHello(cs, hdr);
            if (body == null) { client.Close(); return; }
            int recLen = body.Length;
            client.ReceiveTimeout = 0;

            int nameOff, nameLen;
            host = ParseSni(body, out nameOff, out nameLen);
            if (host == null) { client.Close(); return; }
            if (!IsAllowed(host)) { LogOnce("deny" + host, 600, "[i] " + host + " izinli değil, geri çevrildi."); client.Close(); return; }
            string svc = LabelOf(host);
            Stopwatch sw = Stopwatch.StartNew();

            string[] ips = Resolve(host);
            if (ips == null || ips.Length == 0)
            {
                LogOnce("res" + host, 60, "[!] " + svc + ": " + host + " adresi bulunamadı (DNS). İnternet bağlantını kontrol et.");
                client.Close(); return;
            }

            if (IsUpdateHost(host))
                LogOnce("hello" + host + recLen, 15, "[i] " + host + " · TLS ClientHello " + recLen + " bayt · DNS adres sayısı " + ips.Length);
            List<int> order = BuildOrder(host);
            bool updateHost = Mode == "auto" && IsUpdateHost(host);
            bool hostPreference = Mode == "auto" && UseHostPreference(host);
            byte[] first = null; int firstLen = 0;
            int used = -1, ipIdx = (updateHost || hostPreference) ? HostStartIndex(host, ips) : 0, noConnect = 0;
            int attempts = 0;
            bool relooked = false, tuned = false;
            List<int> blocked = new List<int>();
            if (updateHost)
            {
                // Her yöntemi yalnızca bir DNS adresine bağlamak çalışan eşleşmeleri
                // atlayabilir. Süre ve deneme sınırları istemcinin beklemesini sınırlar.
                for (int i = 0; i < Strategies.Length; i++)
                    if (!order.Contains(i) && !IsDeadForHost(host, i)) order.Add(i);
                List<int[]> plan = UpdateAttempts(order, ips.Length, ipIdx);
                int pos = 0;
                while (server == null && pos < plan.Count && attempts < 64 && sw.ElapsedMilliseconds < 11000)
                {
                    if (attempts > 0 && client.Client.Poll(0, SelectMode.SelectRead) && client.Client.Available == 0)
                    {
                        LogOnce("gone" + host, 10, "[i] " + host + " · istemci beklemeyi bıraktı · " + sw.ElapsedMilliseconds + " ms");
                        client.Close(); return;
                    }
                    int[] candidate = plan[pos++];
                    int method = candidate[0]; ipIdx = candidate[1];
                    attempts++;
                    TryResult r = TryStrategy(ips[ipIdx], MethodName(method), hdr, body, nameOff, nameLen, true,
                                              out server, out first, out firstLen, host);
                    if (r == TryResult.Ok)
                    {
                        used = method;
                        LogOnce("winner" + host, 10, "[i] " + host + " · adres " + (ipIdx + 1) + "/" + ips.Length + " · deneme " + attempts);
                        break;
                    }
                    if (r == TryResult.NoConnect) noConnect++;
                    else { noConnect = 0; blocked.Add(method); }
                    if (noConnect >= Math.Min(ips.Length, 5))
                    {
                        if (relooked) break;
                        relooked = true;
                        string[] fresh = Lookup(host, 1);
                        if (fresh == null || fresh.Length == 0 || string.Join(",", fresh) == string.Join(",", ips)) break;
                        ips = fresh; ipIdx = 0; noConnect = 0;
                        plan = UpdateAttempts(order, ips.Length, 0); pos = 0;
                    }
                }
            }
            else for (int k = 0; server == null; )
            {
                if (hostPreference && attempts > 0 && (sw.ElapsedMilliseconds > 12000 ||
                    (client.Client.Poll(0, SelectMode.SelectRead) && client.Client.Available == 0))) break;
                if (k >= order.Count)
                {
                    if (Mode != "auto") break;
                    if (!hostPreference && !tuned)
                    {
                        tuned = true; Tune(true);
                        if (!order.Contains(Learned) && !IsDeadForHost(host, Learned)) { order.Add(Learned); continue; }
                    }
                    int nextIdx = -1;
                    for (int i = 0; i < Strategies.Length && nextIdx < 0; i++)
                        if (!order.Contains(i) && !IsDeadForHost(host, i)) nextIdx = i;
                    if (nextIdx < 0 || sw.ElapsedMilliseconds > 20000) break;
                    order.Add(nextIdx);
                }
                if (noConnect >= Math.Min(ips.Length, 3))
                {
                    if (relooked) break;
                    relooked = true;
                    string[] fresh = Lookup(host, 1);
                    if (fresh == null || fresh.Length == 0 || string.Join(",", fresh) == string.Join(",", ips)) break;
                    ips = fresh; ipIdx = 0; noConnect = 0;
                }
                attempts++;
                TryResult r = TryStrategy(ips[ipIdx % ips.Length], MethodName(order[k]), hdr, body, nameOff, nameLen,
                                          IsUpdateHost(host), out server, out first, out firstLen, host);
                if (r == TryResult.Ok) { used = order[k]; break; }
                ipIdx++;
                if (r == TryResult.NoConnect) { noConnect++; continue; }
                noConnect = 0; blocked.Add(order[k]); k++;
            }
            if (server == null)
            {
                // Sonraki istekte güncel DNS yanıtı al ve engellenen yöntemleri geçici olarak atla.
                if (updateHost || hostPreference)
                {
                    lock (Cache)
                    {
                        CacheEntry entry;
                        if (Cache.TryGetValue(host, out entry) && Object.ReferenceEquals(entry.Ips, ips))
                            Cache.Remove(host);
                    }
                    if (updateHost && blocked.Count > 0)
                    {
                        lock (HostLearned)
                        {
                            int hl;
                            if (HostLearned.TryGetValue(host, out hl) && blocked.Contains(hl)) HostLearned.Remove(host);
                            HashSet<int> dead;
                            if (!HostDead.TryGetValue(host, out dead)) { dead = new HashSet<int>(); HostDead[host] = dead; }
                            foreach (int b in blocked) dead.Add(b);
                            HostDeadUntil[host] = DateTime.UtcNow.AddSeconds(60);
                        }
                    }
                }
                if (blocked.Count == 0) LogOnce("down" + host, 30, "[!] " + svc + ": " + host + " sunucusuna ulaşılamıyor. İnternet kesik olabilir.");
                else LogOnce("blk" + host, 30, "[!] " + svc + ": " + host + " istemci bağlantısı kurulamadı (" + attempts + " deneme).");
                client.Close();
                return;
            }
            if (Mode == "auto")
            {
                bool switchGlobal;
                lock (HostLearned)
                {
                    HostLearned[host] = used;
                    switchGlobal = false;
                    if (updateHost || hostPreference) HostAddress[host] = ips[ipIdx % ips.Length];
                    else
                    {
                        FailStreak[used] = 0;
                        foreach (int b in blocked) FailStreak[b]++;
                        switchGlobal = blocked.Contains(Learned) && FailStreak[Learned] >= 2;
                    }
                }
                if (switchGlobal) SaveLearned(used);
            }

            // Çok sayıda kısa bağlantıda her başarı için dosyayı yeniden açma.
            LogOnce("connected" + host + used, 10, "[+] " + svc + ": " + host + " bağlandı · " + MethodName(used) + " · kurulum " + sw.ElapsedMilliseconds + " ms");
            server.SetSocketOption(SocketOptionLevel.Socket, SocketOptionName.KeepAlive, true);
            client.Client.SetSocketOption(SocketOptionLevel.Socket, SocketOptionName.KeepAlive, true);
            NetworkStream ss = new NetworkStream(server, true);
            cs.Write(first, 0, firstLen);
            Socket cliSock = client.Client;
            Socket srvSock = server;
            // Ağ yanıtı beklerken bağlantı başına iki iş parçacığı tutma.
            // El sıkışmasına ait verileri uzun bağlantı boyunca saklama.
            first = null;
            body = null;
            Task<long> up = PumpAsync(cs, ss, srvSock, cliSock);
            long downBytes = await PumpAsync(ss, cs, cliSock, srvSock).ConfigureAwait(false);
            if (!up.IsCompleted)
                await Task.WhenAny(up, Task.Delay(2000)).ConfigureAwait(false);
            if (Mode == "auto" && downBytes <= 0 && (updateHost || sw.ElapsedMilliseconds < 2000))
            {
                lock (HostLearned)
                {
                    if (HostLearned.ContainsKey(host) && HostLearned[host] == used) HostLearned.Remove(host);
                    HashSet<int> dead;
                    if (!HostDead.TryGetValue(host, out dead)) { dead = new HashSet<int>(); HostDead[host] = dead; }
                    dead.Add(used);
                    if (!HostDeadUntil.ContainsKey(host)) HostDeadUntil[host] = DateTime.UtcNow.AddSeconds(60);
                    if (updateHost || hostPreference)
                    {
                        string current;
                        if (HostAddress.TryGetValue(host, out current) && current == ips[ipIdx % ips.Length])
                            HostAddress[host] = ips[(ipIdx + 1) % ips.Length];
                    }
                    else FailStreak[used]++;
                }
                LogOnce("rst" + host + used, 30, "[!] " + svc + ": " + host + " bağlantı sonrası kesildi (" + MethodName(used) + "), sıradaki yöntem denenecek.");
            }
        }
        catch (Exception ex)
        {
            if (host != null && IsUpdateHost(host))
                LogOnce("handle" + host, 15, "[!] " + host + " · aktarım kesildi · " + ex.GetType().Name);
        }
        try { client.Close(); } catch { }
        try { if (server != null) server.Close(); } catch { }
    }

    static async Task<long> PumpAsync(Stream from, Stream to, Socket toSock, Socket fromSock)
    {
        byte[] buf = new byte[16 * 1024];
        long total = 0;
        bool clean = false;
        try
        {
            int n;
            while ((n = await from.ReadAsync(buf, 0, buf.Length).ConfigureAwait(false)) > 0)
            {
                await to.WriteAsync(buf, 0, n).ConfigureAwait(false);
                total += n;
            }
            clean = true;
        }
        catch { }
        if (clean)
        {
            try { toSock.Shutdown(SocketShutdown.Send); } catch { }
        }
        else
        {
            try { toSock.Close(); } catch { }
            try { fromSock.Close(); } catch { }
        }
        return total;
    }

    // ================= bağlantı testi (rapor) =================
    static void Out(string s) { Console.WriteLine(s); Console.Out.Flush(); }

    static string ResultText(int ms) { return ms >= 0 ? "çalışıyor · " + ms + " ms" : ms == -2 ? "sunucuya ulaşılamadı" : "geçemedi"; }

    // Operatör adı: Cloudflare'in trace sayfası + DNS üzerinden AS adı. IP adresi rapora yazılmaz.
    static string FindIsp()
    {
        try
        {
            string trace = null;
            foreach (string ip in new string[] { "1.1.1.1", "1.0.0.1" })
            {
                try
                {
                    HttpWebRequest req = (HttpWebRequest)WebRequest.Create("https://" + ip + "/cdn-cgi/trace");
                    req.Timeout = 2500; req.Proxy = null;
                    using (WebResponse resp = req.GetResponse())
                    using (StreamReader sr = new StreamReader(resp.GetResponseStream())) trace = sr.ReadToEnd();
                    break;
                }
                catch { }
            }
            if (trace == null) return null;
            string my = null;
            foreach (string l in trace.Split('\n')) if (l.StartsWith("ip=")) my = l.Substring(3).Trim();
            IPAddress a;
            if (my == null || !IPAddress.TryParse(my, out a) || a.AddressFamily != AddressFamily.InterNetwork) return null;
            byte[] b = a.GetAddressBytes();
            string[] t = Lookup(b[3] + "." + b[2] + "." + b[1] + "." + b[0] + ".origin.asn.cymru.com", 16);
            if (t == null || t.Length == 0) return null;
            string asn = t[0].Split('|')[0].Trim().Split(' ')[0];
            string[] d = Lookup("AS" + asn + ".asn.cymru.com", 16);
            if (d == null || d.Length == 0) return "AS" + asn;
            string[] f = d[0].Split('|');
            return f[f.Length - 1].Trim() + " (AS" + asn + ")";
        }
        catch { return null; }
    }

    // Dönüş: 0 sorun yok, 5 internet yok, 6 engel aşılamadı / eksik
    public static string[] CompareUpdateTls()
    {
        const string host = "updates.discord.com";
        string[] ips = Resolve(host);
        List<string> rows = new List<string>();
        if (ips == null || ips.Length == 0) return new string[] { "DNS yanıtı alınamadı." };
        foreach (SslProtocols protocol in new SslProtocols[] { SslProtocols.Tls12, (SslProtocols)12288 })
        {
            if ((ProbeProtocols & protocol) == 0) continue;
            string label = protocol == SslProtocols.Tls12 ? "TLS 1.2" : "TLS 1.3";
            int direct = ProbeWithProtocol(host, ips[0], Strategies[Learned], protocol);
            int local = ProbeWithProtocol(host, "127.0.0.1", "plain", protocol);
            rows.Add(label + " HEAD · doğrudan test (" + Strategies[Learned] + ", adres 1): " + ResultText(direct)
                + " · yerel proxy: " + ResultText(local));
        }
        if (!SupportsTls13)
        {
            int direct13 = ProbeTls13(host, ips[0], Strategies[Learned]);
            int local13 = ProbeTls13(host, "127.0.0.1", "plain");
            rows.Add("TLS 1.3 HEAD · doğrudan test (" + Strategies[Learned] + ", adres 1): "
                + ResultText(direct13) + " · yerel proxy: " + ResultText(local13));
        }
        return rows.ToArray();
    }

    static int DiagnoseService(string host, List<string> hosts, ref int preferred)
    {
        Out("# " + LabelOf(host) + " bağlantı kontrolü");
        string[] ips = Resolve(host);
        if (ips == null || ips.Length == 0) { Out("[!] " + host + " adresi bulunamadı. İnternet bağlantını kontrol et."); return 5; }

        Out("# Engel kontrolü");
        Out("[i] Windows test protokolleri: " + (ProbeProtocols == SslProtocols.Tls12 ? "TLS 1.2" : "TLS 1.2 / 1.3"));
        int plain = Probe(host, ips[0], "plain");
        if (plain == -2 && ips.Length == 1) { Out("[!] " + host + " sunucusuna ulaşılamıyor."); return 5; }
        Out(plain >= 0 ? "[i] Bu hatta " + host + " şu an engelli görünmüyor (" + plain + " ms)."
                       : "[i] " + host + " doğrudan HTTPS denemesi başarısız. Yöntemler deneniyor.");

        Out("# Yöntemler");
        int[] ms = null;
        int best = -1;
        bool useTls13 = false;
        for (int a = 0; a < Math.Min(5, ips.Length); a++)
        {
            if (a > 0) Out("[i] Sonraki DNS adresinde yöntemler deneniyor (" + (a + 1) + "/" + ips.Length + ").");
            ms = ProbeAll(host, ips[a], Strategies);
            best = PickBest(ms, host, ips[a]);
            if (best >= 0) break;
        }
        if (best < 0 && !SupportsTls13)
        {
            Out("[i] Windows 10 test istemcisi yalnızca TLS 1.2 destekliyor ve TLS 1.2 bu hatta geçemedi. Tarayıcı/Discord'un kullandığı TLS 1.3 ile yöntemler deneniyor.");
            for (int a = 0; a < Math.Min(3, ips.Length); a++)
            {
                ms = ProbeAllTls13(host, ips[a], Strategies);
                best = PickBestTls13(ms, host, ips[a]);
                if (best >= 0) { useTls13 = true; break; }
            }
        }
        for (int i = 0; i < Strategies.Length; i++) Out((ms[i] >= 0 ? "[+] " : "[i] ") + Strategies[i] + ": " + ResultText(ms[i]));
        bool plainOnly = best < 0 && plain >= 0 && UseHostPreference(host);
        if (best < 0 && !plainOnly)
        {
            Out("# Sonuç");
            Out("[!] Hiçbir yöntem bu hatta geçemedi. Raporu kopyalayıp GitHub'da bize gönder, hattın için yöntem ekleyelim.");
            return 6;
        }

        string testMethod = plainOnly ? "plain" : Strategies[best];
        Out((useTls13 ? "# TLS 1.3" : "# HTTPS") + " erişim testleri (" + testMethod + " ile)");
        int bad = 0;
        foreach (string h in hosts)
        {
            string[] hi = Resolve(h);
            if (hi != null && hi.Length == 0) hi = null;
            string used = testMethod;
            int r = hi == null ? -2 : (useTls13 ? ProbeTls13(h, hi[0], used) : Probe(h, hi[0], used));
            if (r < 0 && hi != null && hi.Length > 1)
                r = useTls13 ? ProbeTls13(h, hi[hi.Length - 1], used) : Probe(h, hi[hi.Length - 1], used);
            string note = "";
            if (r < 0 && hi != null && UseHostPreference(h))
            {
                foreach (string fallback in new string[] { "multi", "plain", "recfrag" })
                {
                    if (fallback == used) continue;
                    r = useTls13 ? ProbeTls13(h, hi[0], fallback) : Probe(h, hi[0], fallback);
                    if (r >= 0) { note = " (" + fallback + ")"; break; }
                }
            }
            if (r < 0 && hi != null && !UseHostPreference(h) && used.Contains("oob"))
            {
                foreach (string fb in new string[] { "splitsni", "split2", "tlsrec", "tlsrecmid", "tlsrec2", "splitdis", "disordertls", "disordersni", "disorder", "recfrag", "multi", "frag", "plain" })
                {
                    int rf = useTls13 ? ProbeTls13(h, hi[0], fb) : Probe(h, hi[0], fb);
                    if (rf >= 0) { r = rf; note = " (" + fb + ")"; break; }
                }
            }
            if (r < 0) bad++;
            Out((r >= 0 ? "[+] " : "[!] ") + LabelOf(h) + " · " + h + ": " + ResultText(r) + note);
        }
        if (bad == 0)
        {
            if (preferred < 0 && best >= 0) preferred = best;
            Out("[+] " + LabelOf(host) + (useTls13 ? " TLS 1.3" : " HTTPS") + " testleri geçti. Yöntem: " + testMethod);
        }
        else Out("[!] " + LabelOf(host) + " · " + bad + " adrese bağlanılamadı.");
        return bad == 0 ? 0 : 6;
    }

    public static int Diagnose(string logPath, string services, string customDomains = "")
    {
        Init("auto", logPath);
        SelectServices(services, customDomains);
        LogPath = null;      // test satırları bağlantı geçmişine karışmasın
        bool discord = SelectedServices != null && Array.IndexOf(SelectedServices, "Discord") >= 0;
        bool roblox = SelectedServices != null && Array.IndexOf(SelectedServices, "Roblox") >= 0;
        bool steam = SelectedServices != null && Array.IndexOf(SelectedServices, "Steam") >= 0;
        bool epic = SelectedServices != null && Array.IndexOf(SelectedServices, "Epic") >= 0;
        bool wattpad = SelectedServices != null && Array.IndexOf(SelectedServices, "Wattpad") >= 0;
        if (!discord && !roblox && !steam && !epic && !wattpad && CustomDomains.Length == 0) discord = roblox = true;
        string host = discord ? "discord.com" :
                      roblox ? "www.roblox.com" :
                      steam ? "store.steampowered.com" :
                      epic ? "www.epicgames.com" :
                      wattpad ? "www.wattpad.com" :
                      CustomDomains.Length > 0 ? CustomDomains[0] : "discord.com";

        Out("# İnternet ve DNS");
        int n = Resolvers.Length;
        int[] dns = new int[n];
        Thread[] ts = new Thread[n];
        for (int i = 0; i < n; i++)
        {
            int k = i;
            ts[i] = new Thread(delegate ()
            {
                Stopwatch sw = Stopwatch.StartNew();
                try { int ttl; dns[k] = QueryOne(k, host, 1, out ttl).Length > 0 ? (int)sw.ElapsedMilliseconds : -1; }
                catch { dns[k] = -1; }
            });
            ts[i].IsBackground = true; ts[i].Start();
        }
        foreach (Thread t in ts) t.Join();
        int dnsOk = 0, cfOk = 0;
        for (int i = 0; i < n; i++)
        {
            if (dns[i] >= 0) { dnsOk++; if (i < CloudflareCount) cfOk++; }
            Out((dns[i] >= 0 ? "[+] " : "[i] ") + ResolverNames[i] + ": " + (dns[i] >= 0 ? dns[i] + " ms" : "cevap yok"));
        }
        for (int i = 0; i < n; i++) if (dns[i] >= 0) { GoodResolver = i; break; }
        string isp = dnsOk > 0 ? FindIsp() : null;
        Out("[i] Operatör: " + (isp ?? "öğrenilemedi"));
        if (dnsOk > 0 && cfOk == 0) Out("[i] Cloudflare DNS bu hatta kapalı. Sorun değil, yedek DNS kullanılıyor.");

        int preferred = -1, failed = 0;
        if (discord && DiagnoseService("discord.com", new List<string> {
            "discord.com", "updates.discord.com", "stable.dl2.discordapp.net",
            "gateway.discord.gg", "cdn.discordapp.com", "media.discordapp.net" }, ref preferred) != 0) failed++;
        if (roblox && DiagnoseService("www.roblox.com", new List<string> {
            "www.roblox.com", "auth.roblox.com", "gamejoin.roblox.com", "clientsettingscdn.roblox.com",
            "cdn.foundation.roblox.com", "setup.rbxcdn.com" }, ref preferred) != 0) failed++;
        if (steam && DiagnoseService("store.steampowered.com", new List<string> {
            "store.steampowered.com", "steamcommunity.com", "api.steampowered.com", "cdn.akamai.steamstatic.com" }, ref preferred) != 0) failed++;
        if (epic && DiagnoseService("www.epicgames.com", new List<string> {
            "www.epicgames.com", "store.epicgames.com", "account-public-service-prod03.ol.epicgames.com",
            "distro-gateway-prod.ol.epicgames.com", "content-download-egs.distro.on.epicgames.com" }, ref preferred) != 0) failed++;
        if (wattpad && DiagnoseService("www.wattpad.com", new List<string> {
            "www.wattpad.com", "api.wattpad.com", "img.wattpad.com" }, ref preferred) != 0) failed++;
        for (int i = 0; i < Math.Min(3, CustomDomains.Length); i++)
        {
            string d = CustomDomains[i];
            if (DiagnoseService(d, new List<string> { d }, ref preferred) != 0) failed++;
        }
        Out("# Sonuç");
        Out("[i] Yöntemlerdeki ms, TCP/TLS ve HTTPS yanıt süresidir. Oyun veya sesli sohbet pingi ayrıca ölçülür.");
        if (preferred >= 0) SaveLearned(preferred);
        if (failed == 0) Out("[+] Seçili servislerin HTTPS testleri geçti.");
        else Out("[!] " + failed + " serviste kontrol başarısız. Raporu paylaşarak tanıya yardımcı olabilirsin.");
        if (discord) Out("[i] Test, Discord masaüstü istemcisinin açılışını ve güncellemesini doğrulamaz. Canlı bağlantı hataları günlükte yer alır.");
        return failed == 0 ? 0 : 6;
    }
}

// Windows 10'un kendi TLS altyapısı TLS 1.3 konuşamaz. Bu küçük istemci yalnızca Discord güncelleme köprüsü
// ve bağlantı testi içindir. Şifreleme Windows CNG ile yapılır. Sertifika zinciri, sunucu adı ve sunucu
// imzası Windows sertifika deposuna göre doğrulanır; biri geçmezse bağlantı kurulmaz.
// Kapsam (RFC 8446): TLS_AES_128_GCM_SHA256 + secp256r1. Oturum sürdürme, 0-RTT ve istemci sertifikası yok.
public sealed class EmyTls13Stream : Stream
{
    readonly Stream net;
    readonly string host;
    readonly MemoryStream transcript = new MemoryStream();
    RecordKey readKey, writeKey;
    byte[] clientSecret, serverSecret;
    byte[] plain = new byte[0]; int plainPos;
    readonly List<byte> pending = new List<byte>();
    bool closed;

    public EmyTls13Stream(Stream inner, string hostName)
    {
        net = inner; host = hostName;
        try { Handshake(); }
        catch { Dispose(); throw; }
    }

    // ---------- anahtar türetme ----------
    static byte[] Sha(byte[] data) { using (SHA256 h = SHA256.Create()) return h.ComputeHash(data); }
    static byte[] Hmac(byte[] key, byte[] data) { using (HMACSHA256 h = new HMACSHA256(key)) return h.ComputeHash(data); }

    public static byte[] ExpandLabel(byte[] secret, string label, byte[] context, int length)
    {
        if (length < 1 || length > 32) throw new ArgumentOutOfRangeException("length");
        byte[] name = Encoding.ASCII.GetBytes("tls13 " + label);
        byte[] info = new byte[2 + 1 + name.Length + 1 + context.Length + 1];
        info[0] = (byte)(length >> 8); info[1] = (byte)length; info[2] = (byte)name.Length;
        Buffer.BlockCopy(name, 0, info, 3, name.Length);
        info[3 + name.Length] = (byte)context.Length;
        Buffer.BlockCopy(context, 0, info, 4 + name.Length, context.Length);
        info[info.Length - 1] = 1;
        byte[] full = Hmac(secret, info), result = new byte[length];
        Buffer.BlockCopy(full, 0, result, 0, length);
        return result;
    }

    static RecordKey MakeKey(byte[] secret)
    {
        return new RecordKey(ExpandLabel(secret, "key", new byte[0], 16), ExpandLabel(secret, "iv", new byte[0], 12));
    }

    // ---------- el sıkışma ----------
    static void Put16(MemoryStream m, int v) { m.WriteByte((byte)(v >> 8)); m.WriteByte((byte)v); }
    static void PutExt(MemoryStream m, int type, byte[] data) { Put16(m, type); Put16(m, data.Length); m.Write(data, 0, data.Length); }

    byte[] BuildHello(ECParameters pub, byte[] session)
    {
        byte[] name = Encoding.ASCII.GetBytes(host), random = new byte[32];
        using (RNGCryptoServiceProvider rng = new RNGCryptoServiceProvider()) { rng.GetBytes(random); rng.GetBytes(session); }
        MemoryStream ext = new MemoryStream(), part = new MemoryStream();
        Put16(part, name.Length + 3); part.WriteByte(0); Put16(part, name.Length); part.Write(name, 0, name.Length);
        PutExt(ext, 0, part.ToArray());                                                       // server_name
        PutExt(ext, 10, new byte[] { 0, 2, 0, 0x17 });                                        // secp256r1
        PutExt(ext, 13, new byte[] { 0, 14, 4, 3, 5, 3, 8, 4, 8, 5, 8, 6, 4, 1, 5, 1 });      // imza türleri
        PutExt(ext, 16, new byte[] { 0, 9, 8, 0x68, 0x74, 0x74, 0x70, 0x2f, 0x31, 0x2e, 0x31 }); // ALPN http/1.1
        PutExt(ext, 43, new byte[] { 2, 3, 4 });                                              // yalnızca TLS 1.3
        PutExt(ext, 45, new byte[] { 1, 1 });
        part = new MemoryStream();
        Put16(part, 69); Put16(part, 0x17); Put16(part, 65); part.WriteByte(4);
        part.Write(pub.Q.X, 0, 32); part.Write(pub.Q.Y, 0, 32);
        PutExt(ext, 51, part.ToArray());                                                      // key_share

        MemoryStream m = new MemoryStream();
        Put16(m, 0x0303); m.Write(random, 0, 32); m.WriteByte(32); m.Write(session, 0, 32);
        Put16(m, 2); Put16(m, 0x1301); m.WriteByte(1); m.WriteByte(0);
        Put16(m, (int)ext.Length); ext.WriteTo(m);
        return Message(1, m.ToArray());
    }

    static byte[] Message(int type, byte[] body)
    {
        byte[] r = new byte[4 + body.Length];
        r[0] = (byte)type; r[1] = (byte)(body.Length >> 16); r[2] = (byte)(body.Length >> 8); r[3] = (byte)body.Length;
        Buffer.BlockCopy(body, 0, r, 4, body.Length);
        return r;
    }

    void Handshake()
    {
        using (ECDiffieHellman ecdh = ECDiffieHellman.Create(ECCurve.NamedCurves.nistP256))
        {
            byte[] session = new byte[32];
            byte[] hello = BuildHello(ecdh.ExportParameters(false), session);
            byte[] rec = new byte[5 + hello.Length];
            rec[0] = 22; rec[1] = 3; rec[2] = 1; rec[3] = (byte)(hello.Length >> 8); rec[4] = (byte)hello.Length;
            Buffer.BlockCopy(hello, 0, rec, 5, hello.Length);
            transcript.Write(hello, 0, hello.Length);
            net.Write(rec, 0, rec.Length); net.Flush();

            byte[] serverPoint = ParseServerHello(NextMessage(2), session);
            if (pending.Count != 0) throw new IOException("TLS 1.3: ServerHello sonrası fazla veri");
            byte[] empty = Sha(new byte[0]), zero = new byte[32];
            byte[] derived = ExpandLabel(Hmac(zero, zero), "derived", empty, 32);
            byte[] hs;
            ECParameters sp = new ECParameters();
            sp.Curve = ECCurve.NamedCurves.nistP256;
            sp.Q.X = Slice(serverPoint, 1, 32); sp.Q.Y = Slice(serverPoint, 33, 32);
            using (ECDiffieHellman peer = ECDiffieHellman.Create(sp))
            using (ECDiffieHellmanPublicKey pk = peer.PublicKey)
                hs = ecdh.DeriveKeyFromHmac(pk, HashAlgorithmName.SHA256, derived);          // HKDF-Extract
            byte[] th = Sha(transcript.ToArray());
            byte[] chs = ExpandLabel(hs, "c hs traffic", th, 32), shs = ExpandLabel(hs, "s hs traffic", th, 32);
            readKey = MakeKey(shs); writeKey = MakeKey(chs);

            NextMessage(8);                                                                   // EncryptedExtensions
            X509Certificate2Collection certs = ParseCertificates(NextMessage(11));
            try
            {
                ValidateChain(certs, host);
                byte[] signedHash = Sha(transcript.ToArray());
                VerifySignature(certs[0], NextMessage(15), signedHash);
            }
            finally { foreach (X509Certificate2 c in certs) c.Reset(); }

            byte[] before = Sha(transcript.ToArray());
            byte[] finished = NextMessage(20);
            if (!SameBytes(finished, Hmac(ExpandLabel(shs, "finished", new byte[0], 32), before)))
                throw new CryptographicException("TLS 1.3: sunucu Finished doğrulanamadı");
            if (pending.Count != 0) throw new IOException("TLS 1.3: Finished sonrası fazla veri");

            byte[] after = Sha(transcript.ToArray());
            byte[] master = Hmac(ExpandLabel(hs, "derived", empty, 32), zero);
            clientSecret = ExpandLabel(master, "c ap traffic", after, 32);
            serverSecret = ExpandLabel(master, "s ap traffic", after, 32);
            net.Write(new byte[] { 20, 3, 3, 0, 1, 1 }, 0, 6);                                 // uyumluluk kaydı
            WriteRecord(22, Message(20, Hmac(ExpandLabel(chs, "finished", new byte[0], 32), after)), 0, 36);
            net.Flush();
            readKey.Dispose(); writeKey.Dispose();
            readKey = MakeKey(serverSecret); writeKey = MakeKey(clientSecret);
        }
    }

    static byte[] Slice(byte[] b, int off, int n)
    {
        if (off < 0 || n < 0 || off > b.Length - n) throw new IOException("TLS 1.3: eksik alan");
        byte[] r = new byte[n]; Buffer.BlockCopy(b, off, r, 0, n); return r;
    }
    static int U16(byte[] b, int p) { if (p < 0 || p > b.Length - 2) throw new IOException("TLS 1.3: eksik alan"); return (b[p] << 8) | b[p + 1]; }
    static int U24(byte[] b, int p) { if (p < 0 || p > b.Length - 3) throw new IOException("TLS 1.3: eksik alan"); return (b[p] << 16) | (b[p + 1] << 8) | b[p + 2]; }

    static bool SameBytes(byte[] a, byte[] b)
    {
        if (a.Length != b.Length) return false;
        int d = 0; for (int i = 0; i < a.Length; i++) d |= a[i] ^ b[i];
        return d == 0;
    }

    static byte[] ParseServerHello(byte[] b, byte[] session)
    {
        // Sabit alanlar: sürüm(2) rastgele(32) oturum(1+32) şifre(2) sıkıştırma(1) uzantı uzunluğu(2)
        if (b.Length < 72 || U16(b, 0) != 0x0303 || b[34] != 32 || !SameBytes(Slice(b, 35, 32), session) ||
            U16(b, 67) != 0x1301 || b[69] != 0) throw new IOException("TLS 1.3: sunucu yanıtı desteklenmiyor");
        int end = 72 + U16(b, 70), p = 72;
        if (end != b.Length) throw new IOException("TLS 1.3: ServerHello uzunluğu hatalı");
        byte[] point = null; bool v13 = false;
        while (p < end)
        {
            int type = U16(b, p), n = U16(b, p + 2); byte[] d = Slice(b, p + 4, n); p += 4 + n;
            if (type == 43) v13 = d.Length == 2 && U16(d, 0) == 0x0304;
            else if (type == 51)
            {
                if (d.Length != 69 || U16(d, 0) != 0x17 || U16(d, 2) != 65 || d[4] != 4) throw new IOException("TLS 1.3: anahtar paylaşımı desteklenmiyor");
                point = Slice(d, 4, 65);
            }
        }
        if (!v13 || point == null) throw new IOException("TLS 1.3 kabul edilmedi");
        return point;
    }

    static X509Certificate2Collection ParseCertificates(byte[] b)
    {
        if (b.Length < 4 || b[0] != 0 || U24(b, 1) != b.Length - 4) throw new IOException("TLS 1.3: sertifika iletisi hatalı");
        X509Certificate2Collection list = new X509Certificate2Collection();
        int p = 4;
        while (p < b.Length)
        {
            int n = U24(b, p); byte[] der = Slice(b, p + 3, n); p += 3 + n;
            int e = U16(b, p); Slice(b, p + 2, e); p += 2 + e;
            if (list.Count >= 10) throw new IOException("TLS 1.3: sertifika zinciri çok uzun");
            list.Add(new X509Certificate2(der));
        }
        if (list.Count == 0) throw new AuthenticationException("Sunucu sertifika göndermedi");
        return list;
    }

    // Zincir güveni + kullanım amacı + sunucu adı. İptal denetimi, SslStream'in önceki ayarıyla aynı şekilde kapalı.
    static void ValidateChain(X509Certificate2Collection certs, string name)
    {
        using (X509Chain chain = new X509Chain())
        {
            chain.ChainPolicy.RevocationMode = X509RevocationMode.NoCheck;
            chain.ChainPolicy.ApplicationPolicy.Add(new Oid("1.3.6.1.5.5.7.3.1"));
            chain.ChainPolicy.ExtraStore.AddRange(certs);
            if (!chain.Build(certs[0]))
            {
                string why = chain.ChainStatus.Length > 0 ? chain.ChainStatus[0].Status.ToString() : "bilinmiyor";
                throw new AuthenticationException("Sertifika zinciri doğrulanamadı: " + why);
            }
            IntPtr host = Marshal.StringToHGlobalUni(name), extra = IntPtr.Zero;
            try
            {
                SslPolicyExtra e = new SslPolicyExtra();
                e.Size = Marshal.SizeOf(typeof(SslPolicyExtra)); e.AuthType = 2; e.ServerName = host;
                extra = Marshal.AllocHGlobal(e.Size); Marshal.StructureToPtr(e, extra, false);
                PolicyPara para = new PolicyPara(); para.Size = Marshal.SizeOf(typeof(PolicyPara)); para.Extra = extra;
                PolicyStatus status = new PolicyStatus(); status.Size = Marshal.SizeOf(typeof(PolicyStatus));
                if (!CertVerifyCertificateChainPolicy(new IntPtr(4), chain.ChainContext, ref para, ref status) || status.Error != 0)
                    throw new AuthenticationException("Sertifika bu sunucu adına ait değil veya geçersiz (0x" + status.Error.ToString("X8") + ")");
            }
            finally { if (extra != IntPtr.Zero) Marshal.FreeHGlobal(extra); Marshal.FreeHGlobal(host); }
        }
    }

    static void VerifySignature(X509Certificate2 cert, byte[] b, byte[] hash)
    {
        int scheme = U16(b, 0), n = U16(b, 2);
        if (b.Length != 4 + n) throw new IOException("TLS 1.3: imza iletisi hatalı");
        byte[] sig = Slice(b, 4, n), label = Encoding.ASCII.GetBytes("TLS 1.3, server CertificateVerify");
        byte[] data = new byte[64 + label.Length + 1 + hash.Length];
        for (int i = 0; i < 64; i++) data[i] = 0x20;
        Buffer.BlockCopy(label, 0, data, 64, label.Length);
        Buffer.BlockCopy(hash, 0, data, 65 + label.Length, hash.Length);
        bool ok = false;
        if (scheme == 0x0403 || scheme == 0x0503)
        {
            using (ECDsa key = cert.GetECDsaPublicKey())
            {
                int size = scheme == 0x0403 ? 32 : 48;
                ok = key != null && key.KeySize == size * 8 &&
                     key.VerifyData(data, DerToRaw(sig, size), scheme == 0x0403 ? HashAlgorithmName.SHA256 : HashAlgorithmName.SHA384);
            }
        }
        else if (scheme >= 0x0804 && scheme <= 0x0806)
        {
            HashAlgorithmName h = scheme == 0x0804 ? HashAlgorithmName.SHA256 : scheme == 0x0805 ? HashAlgorithmName.SHA384 : HashAlgorithmName.SHA512;
            using (RSA key = cert.GetRSAPublicKey()) ok = key != null && key.VerifyData(data, sig, h, RSASignaturePadding.Pss);
        }
        if (!ok) throw new AuthenticationException("TLS 1.3: sunucu imzası doğrulanamadı");
    }

    static byte[] DerToRaw(byte[] d, int size)
    {
        if (d.Length < 8 || d[0] != 0x30 || d[1] != d.Length - 2) throw new IOException("TLS 1.3: imza biçimi hatalı");
        byte[] raw = new byte[size * 2]; int p = 2;
        for (int k = 0; k < 2; k++)
        {
            if (p > d.Length - 2 || d[p] != 2) throw new IOException("TLS 1.3: imza biçimi hatalı");
            byte[] v = Slice(d, p + 2, d[p + 1]); p += 2 + v.Length;
            int skip = 0; while (skip < v.Length - 1 && v[skip] == 0) skip++;
            int len = v.Length - skip;
            if (len < 1 || len > size) throw new IOException("TLS 1.3: imza biçimi hatalı");
            Buffer.BlockCopy(v, skip, raw, size * (k + 1) - len, len);
        }
        if (p != d.Length) throw new IOException("TLS 1.3: imza biçimi hatalı");
        return raw;
    }

    // ---------- kayıt katmanı ----------
    byte[] NextMessage(int expected)
    {
        while (true)
        {
            if (pending.Count >= 4)
            {
                int n = (pending[1] << 16) | (pending[2] << 8) | pending[3];
                if (n > 256 * 1024) throw new IOException("TLS 1.3: el sıkışma iletisi çok büyük");
                if (pending.Count >= 4 + n)
                {
                    byte[] whole = pending.GetRange(0, 4 + n).ToArray();
                    pending.RemoveRange(0, 4 + n);
                    if (whole[0] != expected) throw new IOException("TLS 1.3: beklenmeyen ileti " + whole[0]);
                    transcript.Write(whole, 0, whole.Length);
                    return Slice(whole, 4, n);
                }
            }
            byte[] data; int type = ReadRecord(out data, true);
            if (type != 22 || data.Length == 0) throw new IOException("TLS 1.3: beklenmeyen kayıt " + type);
            pending.AddRange(data);
        }
    }

    bool ReadFully(byte[] b, bool eofOk)
    {
        int got = 0;
        while (got < b.Length)
        {
            int n = net.Read(b, got, b.Length - got);
            if (n <= 0) { if (eofOk && got == 0) return false; throw new EndOfStreamException("TLS 1.3: bağlantı kesildi"); }
            got += n;
        }
        return true;
    }

    int ReadRecord(out byte[] data, bool handshake)
    {
        for (int skipped = 0; ; skipped++)
        {
            byte[] h = new byte[5];
            ReadFully(h, false);
            int n = (h[3] << 8) | h[4];
            if (h[1] != 3 || n == 0 || n > 16640) throw new IOException("TLS 1.3: geçersiz kayıt");
            byte[] body = new byte[n]; ReadFully(body, false);
            if (h[0] == 20)
            {
                if (!handshake || skipped > 0 || n != 1 || body[0] != 1) throw new IOException("TLS 1.3: beklenmeyen ChangeCipherSpec");
                continue;
            }
            int type = h[0]; data = body;
            if (readKey != null)
            {
                if (type != 23) throw new IOException("TLS 1.3: şifresiz kayıt");
                byte[] open = readKey.Open(h, body);
                int end = open.Length - 1; while (end >= 0 && open[end] == 0) end--;
                if (end < 0 || end > 16384) throw new IOException("TLS 1.3: geçersiz iç kayıt");
                type = open[end]; data = Slice(open, 0, end);
            }
            if (type == 21)
            {
                if (data.Length == 2 && data[1] == 0 && !handshake) return 21;
                throw new IOException("TLS uyarısı " + (data.Length == 2 ? data[1].ToString() : "?"));
            }
            return type;
        }
    }

    void WriteRecord(int type, byte[] b, int off, int n)
    {
        byte[] inner = new byte[n + 1]; Buffer.BlockCopy(b, off, inner, 0, n); inner[n] = (byte)type;
        int len = inner.Length + 16;
        byte[] h = new byte[] { 23, 3, 3, (byte)(len >> 8), (byte)len };
        byte[] sealedBody = writeKey.Seal(h, inner), rec = new byte[5 + len];
        Buffer.BlockCopy(h, 0, rec, 0, 5); Buffer.BlockCopy(sealedBody, 0, rec, 5, len);
        net.Write(rec, 0, rec.Length);
    }

    void PostHandshake(byte[] data)
    {
        pending.AddRange(data);
        while (pending.Count >= 4)
        {
            int n = (pending[1] << 16) | (pending[2] << 8) | pending[3];
            if (n > 128 * 1024) throw new IOException("TLS 1.3: ileti çok büyük");
            if (pending.Count < 4 + n) return;
            byte type = pending[0]; byte first = n > 0 ? pending[4] : (byte)0;
            pending.RemoveRange(0, 4 + n);
            if (type == 4) continue;                                  // oturum bileti kullanılmaz
            if (type != 24 || n != 1 || first > 1 || pending.Count != 0) throw new IOException("TLS 1.3: beklenmeyen ileti " + type);
            serverSecret = ExpandLabel(serverSecret, "traffic upd", new byte[0], 32);
            readKey.Dispose(); readKey = MakeKey(serverSecret);
            if (first == 1)
            {
                WriteRecord(22, new byte[] { 24, 0, 0, 1, 0 }, 0, 5);
                clientSecret = ExpandLabel(clientSecret, "traffic upd", new byte[0], 32);
                writeKey.Dispose(); writeKey = MakeKey(clientSecret);
            }
        }
    }

    public override int Read(byte[] b, int off, int count)
    {
        if (count == 0) return 0;
        while (plainPos >= plain.Length)
        {
            if (closed) return 0;
            byte[] data; int type = ReadRecord(out data, false);
            if (type == 21) { closed = true; return 0; }
            if (type == 22) { PostHandshake(data); continue; }
            if (type != 23 || pending.Count != 0) throw new IOException("TLS 1.3: beklenmeyen kayıt " + type);
            plain = data; plainPos = 0;
        }
        int n = Math.Min(count, plain.Length - plainPos);
        Buffer.BlockCopy(plain, plainPos, b, off, n); plainPos += n;
        return n;
    }

    public override void Write(byte[] b, int off, int count)
    {
        while (count > 0) { int n = Math.Min(16000, count); WriteRecord(23, b, off, n); off += n; count -= n; }
    }

    public override void Flush() { net.Flush(); }
    public override bool CanRead { get { return true; } }
    public override bool CanWrite { get { return true; } }
    public override bool CanSeek { get { return false; } }
    public override long Length { get { throw new NotSupportedException(); } }
    public override long Position { get { throw new NotSupportedException(); } set { throw new NotSupportedException(); } }
    public override long Seek(long o, SeekOrigin w) { throw new NotSupportedException(); }
    public override void SetLength(long v) { throw new NotSupportedException(); }
    protected override void Dispose(bool d)
    {
        if (d)
        {
            if (readKey != null) readKey.Dispose();
            if (writeKey != null) writeKey.Dispose();
            net.Dispose();
        }
        base.Dispose(d);
    }

    // ---------- AES-128-GCM (Windows CNG) ----------
    public sealed class RecordKey : IDisposable
    {
        IntPtr alg, key; readonly byte[] iv; ulong seq;

        public RecordKey(byte[] secret, byte[] iv)
        {
            this.iv = iv;
            Check(BCryptOpenAlgorithmProvider(out alg, "AES", null, 0));
            try
            {
                byte[] mode = Encoding.Unicode.GetBytes("ChainingModeGCM\0");
                Check(BCryptSetProperty(alg, "ChainingMode", mode, mode.Length, 0));
                Check(BCryptGenerateSymmetricKey(alg, out key, IntPtr.Zero, 0, secret, secret.Length, 0));
            }
            catch { Dispose(); throw; }
        }

        static void Check(int status) { if (status != 0) throw new CryptographicException("CNG hatası 0x" + status.ToString("X8")); }

        public byte[] Seal(byte[] aad, byte[] data)
        {
            byte[] tag = new byte[16], output = new byte[data.Length + 16];
            Run(aad, data, 0, data.Length, tag, output, true);
            Buffer.BlockCopy(tag, 0, output, data.Length, 16);
            return output;
        }

        public byte[] Open(byte[] aad, byte[] data)
        {
            if (data.Length < 17) throw new IOException("TLS 1.3: kısa kayıt");
            byte[] tag = new byte[16], output = new byte[data.Length - 16];
            Buffer.BlockCopy(data, output.Length, tag, 0, 16);
            Run(aad, data, 0, output.Length, tag, output, false);
            return output;
        }

        void Run(byte[] aad, byte[] data, int off, int n, byte[] tag, byte[] output, bool encrypt)
        {
            if (key == IntPtr.Zero) throw new ObjectDisposedException("RecordKey");
            byte[] nonce = (byte[])iv.Clone();
            for (int i = 0; i < 8; i++) nonce[11 - i] ^= (byte)(seq >> (8 * i));
            seq++;
            GCHandle hn = GCHandle.Alloc(nonce, GCHandleType.Pinned), ha = GCHandle.Alloc(aad, GCHandleType.Pinned), ht = GCHandle.Alloc(tag, GCHandleType.Pinned);
            try
            {
                AuthInfo info = new AuthInfo();
                info.Size = Marshal.SizeOf(typeof(AuthInfo)); info.Version = 1;
                info.Nonce = hn.AddrOfPinnedObject(); info.NonceSize = nonce.Length;
                info.AuthData = ha.AddrOfPinnedObject(); info.AuthDataSize = aad.Length;
                info.Tag = ht.AddrOfPinnedObject(); info.TagSize = tag.Length;
                int done;
                Check(encrypt ? BCryptEncrypt(key, data, n, ref info, null, 0, output, n, out done, 0)
                              : BCryptDecrypt(key, data, n, ref info, null, 0, output, n, out done, 0));
                if (done != n) throw new CryptographicException("CNG çıktı uzunluğu hatalı");
            }
            finally { hn.Free(); ha.Free(); ht.Free(); }
        }

        public void Dispose()
        {
            if (key != IntPtr.Zero) { BCryptDestroyKey(key); key = IntPtr.Zero; }
            if (alg != IntPtr.Zero) { BCryptCloseAlgorithmProvider(alg, 0); alg = IntPtr.Zero; }
            GC.SuppressFinalize(this);
        }
        ~RecordKey() { Dispose(); }
    }

    [StructLayout(LayoutKind.Sequential)]
    struct AuthInfo
    {
        public int Size, Version; public IntPtr Nonce; public int NonceSize; public IntPtr AuthData; public int AuthDataSize;
        public IntPtr Tag; public int TagSize; public IntPtr MacContext; public int MacContextSize, AadSize; public long DataSize; public int Flags;
    }
    [StructLayout(LayoutKind.Sequential)] struct SslPolicyExtra { public int Size, AuthType, Checks; public IntPtr ServerName; }
    [StructLayout(LayoutKind.Sequential)] struct PolicyPara { public int Size, Flags; public IntPtr Extra; }
    [StructLayout(LayoutKind.Sequential)] struct PolicyStatus { public int Size, Error, ChainIndex, ElementIndex; public IntPtr Extra; }

    [DllImport("bcrypt.dll", CharSet = CharSet.Unicode)] static extern int BCryptOpenAlgorithmProvider(out IntPtr alg, string id, string impl, int flags);
    [DllImport("bcrypt.dll", CharSet = CharSet.Unicode)] static extern int BCryptSetProperty(IntPtr obj, string name, byte[] value, int size, int flags);
    [DllImport("bcrypt.dll")] static extern int BCryptGenerateSymmetricKey(IntPtr alg, out IntPtr key, IntPtr obj, int objSize, byte[] secret, int size, int flags);
    [DllImport("bcrypt.dll")] static extern int BCryptEncrypt(IntPtr key, byte[] input, int n, ref AuthInfo info, byte[] iv, int ivSize, byte[] output, int outSize, out int done, int flags);
    [DllImport("bcrypt.dll")] static extern int BCryptDecrypt(IntPtr key, byte[] input, int n, ref AuthInfo info, byte[] iv, int ivSize, byte[] output, int outSize, out int done, int flags);
    [DllImport("bcrypt.dll")] static extern int BCryptDestroyKey(IntPtr key);
    [DllImport("bcrypt.dll")] static extern int BCryptCloseAlgorithmProvider(IntPtr alg, int flags);
    [DllImport("crypt32.dll")] static extern bool CertVerifyCertificateChainPolicy(IntPtr policy, IntPtr chain, ref PolicyPara para, ref PolicyStatus status);
}
