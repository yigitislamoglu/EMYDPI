// EMYDPI yerel SNI proxy
// https://github.com/yigitislamoglu/EMYDPI  (MIT)
//
// Seçilen servislerin alan adları 127.53.53.55'e yönlendirilir. Bu proxy 127.53.53.55:443'te dinler, gelen TLS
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
using System.Threading;
using System.Threading.Tasks;

public static class EmyProxy
{
    public const string Version = "3.0.1";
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
    static readonly string[] AllowedSuffixes = {
        "discord.com", "discord.gg", "discord.media", "discord.co", "discord.new", "discord.gift",
        "discord.dev", "discordapp.com", "discordapp.net", "discordcdn.com", "roblox.com", "blox.com", "wattpad.com",
        "discord-attachments-uploads-prd.storage.googleapis.com"   // eski sürüm kurulumlarının hosts kaydı
    };

    // ================= kullanıcının eklediği siteler =================
    // emydpi-sites.txt: satır başına bir alan adı, "#" ile başlayan satır kapalı sitedir. Dosyayı yalnızca yönetici
    // yazabilir. Adlar burada yeniden doğrulanır ve hazır servislerin adları kabul edilmez.
    public const string SitesFileName = "emydpi-sites.txt";
    public const int MaxCustomSites = 50;
    static volatile string[] CustomSites = new string[0];
    static DateTime sitesTime = DateTime.MinValue;
    static string SitesPath;

    // Kayıt altına alınamayan genel ekler. emydpi.ps1 ($PublicSuffixes) ve linux/emydpi.py (PUBLIC_SUFFIXES) ile aynı olmalı.
    static readonly HashSet<string> PublicSuffixes = new HashSet<string> {
        "com.tr", "net.tr", "org.tr", "gov.tr", "edu.tr", "k12.tr", "av.tr", "bel.tr", "gen.tr", "web.tr", "name.tr",
        "info.tr", "tv.tr", "biz.tr", "pol.tr", "tsk.tr", "dr.tr", "bbs.tr", "tel.tr", "co.uk", "org.uk", "ac.uk",
        "gov.uk", "com.au", "co.jp", "com.br", "co.in", "com.cn", "co.kr", "com.mx", "co.za", "com.ru"
    };

    public static bool IsValidSiteName(string s)
    {
        if (string.IsNullOrEmpty(s) || s.Length > 253 || PublicSuffixes.Contains(s)) return false;
        string[] labels = s.Split('.');
        if (labels.Length < 2) return false;
        foreach (string l in labels)
        {
            if (l.Length == 0 || l.Length > 63 || l[0] == '-' || l[l.Length - 1] == '-') return false;
            foreach (char c in l) if (!((c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '-')) return false;
        }
        string tld = labels[labels.Length - 1];
        if (tld.Length < 2) return false;
        bool letters = true;
        foreach (char c in tld) if (c < 'a' || c > 'z') letters = false;
        if (!letters && !tld.StartsWith("xn--")) return false;           // IP adresi veya sayısal ek
        foreach (string a in AllowedSuffixes)
            if (s == a || s.EndsWith("." + a) || a.EndsWith("." + s)) return false;   // hazır servis
        return true;
    }

    static void LoadCustomSites()
    {
        try
        {
            if (SitesPath == null) return;
            DateTime w = File.Exists(SitesPath) ? File.GetLastWriteTimeUtc(SitesPath) : DateTime.MinValue;
            if (w == sitesTime) return;
            sitesTime = w;
            List<string> list = new List<string>();
            if (w != DateTime.MinValue)
                foreach (string line in File.ReadAllLines(SitesPath))
                {
                    string s = line.Trim().ToLowerInvariant();
                    if (s.Length == 0 || s[0] == '#' || !IsValidSiteName(s) || list.Contains(s)) continue;
                    list.Add(s);
                    if (list.Count >= MaxCustomSites) break;
                }
            string before = string.Join(",", CustomSites), after = string.Join(",", list.ToArray());
            CustomSites = list.ToArray();
            if (before != after && LogPath != null)
                Log(list.Count > 0 ? "[i] Eklediğin siteler: " + string.Join(", ", list.ToArray()) : "[i] Eklediğin site kalmadı.");
        }
        catch { }
    }

    public static void SetCustomSitesForTest(string[] sites) { CustomSites = sites ?? new string[0]; }

    static string CustomSiteOf(string host)
    {
        foreach (string s in CustomSites)
            if (host == s || host.EndsWith("." + s)) return s;
        return null;
    }

    // Eklenen sitelerin yerel adresleri: 127.53.53.56 - 127.53.53.79. Sitenin kendisi ve www ilk adresi kullanır,
    // diğer alt adlar sırayla kalan adresleri alır. Aynı sertifikayı paylaşan alt adlar aynı adreste olursa tarayıcı
    // tek bağlantıyı paylaşıp yanlış sunucuya gider (create.roblox.com hatası). emydpi.ps1 içindeki $PoolIp ile aynı olmalı.
    public const int PoolFirst = 56, PoolCount = 24;
    public static string PoolIp(int slot) { return "127.53.53." + (PoolFirst + slot % PoolCount); }
    static readonly Dictionary<string, int> PoolSlot = new Dictionary<string, int>();
    static int poolNext;
    static readonly List<TcpListener> RunningPool = new List<TcpListener>();

    static void EnsurePool(int port)
    {
        bool need = CustomSites.Length > 0;
        lock (RunningPool)
        {
            if (need && RunningPool.Count == 0 && !Stopping)
            {
                int failed = 0;
                for (int i = 0; i < PoolCount; i++)
                {
                    TcpListener l = new TcpListener(IPAddress.Parse(PoolIp(i)), port);
                    try { l.Start(64); RunningPool.Add(l); }
                    catch { failed++; }
                }
                if (failed > 0) LogOnce("pool", 3600, "[!] Eklediğin siteler için " + failed + " yerel adres açılamadı. 443 portunu başka bir program tutuyor olabilir.");
                foreach (TcpListener l in RunningPool) AcceptOn(l);
            }
            else if (!need && RunningPool.Count > 0)
            {
                foreach (TcpListener l in RunningPool) try { l.Stop(); } catch { }
                RunningPool.Clear();
            }
        }
    }

    static bool IsLive(TcpListener l)
    {
        if (RunningLegacy == l) return true;
        lock (RunningSites) if (RunningSites.Contains(l)) return true;
        lock (RunningPool) return RunningPool.Contains(l);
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

    static string ServiceOf(string host)
    {
        if (CustomSiteOf(host) != null) return "Site";
        if (host == "wattpad.com" || host.EndsWith(".wattpad.com")) return "Wattpad";
        return host.EndsWith("blox.com") ? "Roblox" : "Discord";
    }

    static string[] SelectedServices;

    public static bool IsSupportedMode(string mode)
    {
        return mode == "auto" || Array.IndexOf(Strategies, mode) >= 0;
    }

    public static void SelectServices(string services)
    {
        SelectedServices = services.Split(',');
        TestHost = Array.IndexOf(SelectedServices, "Discord") >= 0 ? "discord.com" :
                   Array.IndexOf(SelectedServices, "Roblox") >= 0 ? "www.roblox.com" : "www.wattpad.com";
    }

    static void Init(string mode, string logPath)
    {
        Mode = mode;
        LogPath = logPath;
        string dir = Path.GetDirectoryName(logPath);
        StatePath = Path.Combine(dir, "emydpi-strategy.txt");
        DnsPath = Path.Combine(dir, "emydpi-dns.txt");
        NetsPath = Path.Combine(dir, "emydpi-aglar.txt");
        EventPath = Path.Combine(dir, "emydpi-olay.txt");
        StatsPath = Path.Combine(dir, "emydpi-ozet.txt");
        LanAddressPath = Path.Combine(dir, "emydpi-evadres.txt");
        RecipePath = Path.Combine(dir, "emydpi-tarif.txt");
        // Kurulu hizmette liste, hizmet hesabının yazamadığı program klasöründe durur.
        string parent = Path.GetDirectoryName(dir);
        SitesPath = parent != null && File.Exists(Path.Combine(parent, "service.conf"))
            ? Path.Combine(parent, SitesFileName) : Path.Combine(dir, SitesFileName);
        RecipeSeed = Path.Combine(Path.GetDirectoryName(SitesPath), "tarifler.txt");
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
    static readonly List<TcpListener> RunningSites = new List<TcpListener>();
    static volatile TcpListener RunningLegacy;

    // EMYDPI'nin kendi yerel adresi. 127.0.0.1 kullanılmadığı için 443'te çalışan yerel web sunucularıyla
    // (Apache gibi) yan yana durabilir. emydpi.ps1 içindeki $MainIp ile aynı olmalı.
    public const string MainIp = "127.53.53.55";

    // Bu siteler Roblox'un ana sunucusunda değil, ayrı sunucularda durur. www ile aynı yerel adreste olurlarsa tarayıcı,
    // *.roblox.com sertifikasına bakıp tek bağlantıyı paylaşır ve sayfayı yanlış sunucudan ister (404). Bu yüzden
    // ikinci bir yerel adres kullanırlar. Liste emydpi.ps1 içindeki $SiteDomains ile aynı olmalı.
    public const string SiteIp = "127.53.53.54";
    // Her ad kendi adresini alır: ilki SiteIp, sonrakiler sırayla 127.53.53.80 ve üstü. Sıra değişmemeli, sona eklenir.
    static readonly string[] SiteHosts = {
        "create.roblox.com", "devforum.roblox.com", "events.roblox.com", "blog.roblox.com", "corp.roblox.com",
        "talent.roblox.com", "about.roblox.com", "careers.roblox.com", "en.help.roblox.com", "support.wattpad.com",
        "clientsettingscdn.roblox.com", "translations-cdn.roblox.com", "advertise.roblox.com", "setup.roblox.com"
    };
    public const int SiteFirst = 80, OtherFirst = 100, OtherCount = 20;
    static string SiteAddress(int index) { return index == 0 ? SiteIp : "127.53.53." + (SiteFirst + index - 1); }

    // Listede olmayan Roblox adları: sunucusu Roblox'un kendi ağında (128.116.x.x) değilse ayrı yerel adres alır.
    static int otherNext;
    static readonly Dictionary<string, int> OtherSlot = new Dictionary<string, int>();
    static string OtherAddress(string host, string[] real)
    {
        if (!host.EndsWith(".roblox.com") || real == null || real.Length == 0) return MainIp;
        foreach (string ip in real) if (ip.StartsWith("128.116.")) return MainIp;
        lock (OtherSlot)
        {
            int slot;
            if (!OtherSlot.TryGetValue(host, out slot))
            {
                if (OtherSlot.Count > 4000) OtherSlot.Clear();
                slot = otherNext++ % OtherCount;
                OtherSlot[host] = slot;
            }
            return "127.53.53." + (OtherFirst + slot);
        }
    }

    static string LocalAddressOf(string host)
    {
        string site = CustomSiteOf(host);
        if (site == null)
        {
            int index = Array.IndexOf(SiteHosts, host);
            return index < 0 ? MainIp : SiteAddress(index);
        }
        if (host == site || host == "www." + site) return PoolIp(0);
        lock (PoolSlot)
        {
            int slot;
            if (!PoolSlot.TryGetValue(host, out slot))
            {
                if (PoolSlot.Count > 4000) PoolSlot.Clear();
                slot = 1 + poolNext++ % (PoolCount - 1);
                PoolSlot[host] = slot;
            }
            return PoolIp(slot);
        }
    }

    // Son başarılı bağlantı. Tek bir sunucu cevap vermediğinde bunu internet kesintisinden ayırır.
    static long lastSuccess;
    static bool RecentSuccess(int seconds)
    {
        return DateTime.UtcNow.Ticks - Interlocked.Read(ref lastSuccess) < seconds * TimeSpan.TicksPerSecond;
    }

    public static void Stop()
    {
        Stopping = true;
        try { if (RunningListener != null) RunningListener.Stop(); } catch { }
        try { if (RunningUpdateBridge != null) RunningUpdateBridge.Stop(); } catch { }
        try { if (RunningDns != null) RunningDns.Close(); } catch { }
        lock (RunningSites)
        {
            foreach (TcpListener l in RunningSites) try { l.Stop(); } catch { }
            RunningSites.Clear();
        }
        try { if (RunningLegacy != null) RunningLegacy.Stop(); } catch { }
        lock (RunningPool)
        {
            foreach (TcpListener l in RunningPool) try { l.Stop(); } catch { }
            RunningPool.Clear();
        }
        TcpListener any = RunningAny;
        RunningAny = null;
        try { if (any != null) any.Stop(); } catch { }
        SyncLan();
        FlushStats();
    }

    public static void Run(int port, string mode, string logPath, string dnsIp)
    {
        RunWithReady(port, mode, logPath, dnsIp, null);
    }

    public static void RunWithReady(int port, string mode, string logPath, string dnsIp, Action ready)
    {
        Stopping = false;
        Init(mode, logPath);
        TcpListener listener = new TcpListener(IPAddress.Parse(MainIp), port);
        try { listener.Start(256); }
        catch (Exception e)
        {
            LogOnce("listen", 60, "[!] " + MainIp + ":" + port + " açılamadı, başka bir program kullanıyor olabilir: " + e.Message);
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
            // 53 portunu başka bir program tutuyorsa (internet paylaşımı gibi) bağlantı hosts kayıtlarıyla sürer.
            // Port boşalınca yerel DNS kendiliğinden açılır.
            if (!string.IsNullOrEmpty(dnsIp) && !StartDns(dnsIp)) RetryDns(dnsIp, listener);
            if (port > 0) { StartSites(port); LoadCustomSites(); EnsurePool(port); WatchLegacy(port, listener); }
            if (UpdateBridgePort > 0 && (SelectedServices == null || Array.IndexOf(SelectedServices, "Discord") >= 0))
                StartUpdateBridge(UpdateBridgePort);
            if (AllSites) StartAny();
            SyncLan();
            StartCare(listener);
            if (mode == "auto") ThreadPool.QueueUserWorkItem(delegate { Tune(false); });
            DataCentersDirect();        // ilk oyun açılmadan sonuç hazır olsun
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
            lock (RunningSites) RunningSites.Clear();
            RunningLegacy = null;
            RunningUpdateBridge = null;
            RunningDns = null;
            NetworkChange.NetworkAddressChanged -= addressChanged;
            NetworkChange.NetworkAvailabilityChanged -= availabilityChanged;
        }
    }

    static void StartSites(int port)
    {
        List<string> wanted = new List<string>();
        for (int i = 0; i < SiteHosts.Length; i++) wanted.Add(SiteAddress(i));
        for (int i = 0; i < OtherCount; i++) wanted.Add("127.53.53." + (OtherFirst + i));
        string error = null;
        foreach (string ip in wanted)
        {
            TcpListener l = new TcpListener(IPAddress.Parse(ip), port);
            try { l.Start(64); }
            catch (Exception e) { if (error == null) error = ip + ":" + port + " açılamadı, create.roblox.com gibi siteler açılmayabilir: " + e.Message; continue; }
            lock (RunningSites) RunningSites.Add(l);
            AcceptOn(l);
        }
        if (error != null) Log("[!] " + error);
    }

    // Dinleyici durdurulana kadar bağlantıları alır.
    static void AcceptOn(TcpListener extra)
    {
        Thread accept = new Thread(delegate ()
        {
            while (!Stopping && IsLive(extra))
            {
                try
                {
                    TcpClient c = extra.AcceptTcpClient();
                    Thread t = new Thread(Handle, 256 * 1024);
                    t.IsBackground = true;
                    t.Start(c);
                }
                catch { if (Stopping) return; Thread.Sleep(200); }
            }
        });
        accept.IsBackground = true;
        accept.Start();
    }

    // 2.7.1 ve öncesi hosts'a 127.0.0.1 yazıyordu. Antivirüs yüzünden bu kayıtlar değiştirilemediyse orada da dinle.
    // Kayıtlar yoksa 127.0.0.1 diğer programlara bırakılır.
    static string HostsFile = Path.Combine(Environment.SystemDirectory, "drivers\\etc\\hosts");
    static bool HasLegacyHosts()
    {
        bool inside = false;
        foreach (string line in File.ReadAllLines(HostsFile))
        {
            string l = line.Trim();
            if (l.StartsWith("# >>> EMYDPI")) inside = true;
            else if (l.StartsWith("# <<< EMYDPI")) inside = false;
            else if (inside && (l.StartsWith("127.0.0.1\t") || l.StartsWith("127.0.0.1 "))) return true;
        }
        return false;
    }
    static void CheckLegacy(int port)
    {
        bool need;
        try { need = HasLegacyHosts(); } catch { return; }
        TcpListener current = RunningLegacy;
        if (need && current == null)
        {
            TcpListener legacy = new TcpListener(IPAddress.Loopback, port);
            try { legacy.Start(256); }
            catch (Exception e)
            {
                LogOnce("legacy", 3600, "[!] hosts dosyasında eski kayıtlar var ama 127.0.0.1:" + port + " kullanılamıyor: " + e.Message);
                return;
            }
            RunningLegacy = legacy;
            if (Stopping) { legacy.Stop(); return; }
            AcceptOn(legacy);
        }
        else if (!need && current != null)
        {
            RunningLegacy = null;
            try { current.Stop(); } catch { }
        }
    }
    static void WatchLegacy(int port, TcpListener owner)
    {
        CheckLegacy(port);
        Thread t = new Thread(delegate ()
        {
            while (true)
            {
                for (int i = 0; i < 25; i++)
                {
                    Thread.Sleep(200);
                    if (Stopping || RunningListener != owner) return;
                }
                CheckLegacy(port);
                LoadCustomSites();
                EnsurePool(port);
            }
        });
        t.IsBackground = true;
        t.Start();
    }

    static void RetryDns(string dnsIp, TcpListener owner)
    {
        Thread t = new Thread(delegate ()
        {
            while (true)
            {
                for (int i = 0; i < DnsRetrySeconds * 5; i++)
                {
                    Thread.Sleep(200);
                    if (Stopping || RunningListener != owner) return;
                }
                if (StartDns(dnsIp)) { Log("[+] Yerel DNS açıldı."); return; }
            }
        });
        t.IsBackground = true;
        t.Start();
    }
    static int DnsRetrySeconds = 15;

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
            Interlocked.Exchange(ref dataCenterDirect, 0);
            CheckDataCenters();
            lock (HostLearned)
            {
                HostLearned.Clear();
                HostDead.Clear();
                HostDeadUntil.Clear();
                UpdateAddress.Clear();
                for (int i = 0; i < FailStreak.Length; i++) FailStreak[i] = 0;
            }
            GoodResolver = PreferredResolver;
            SyncLan();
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
        RememberNetwork(i);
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
        if (CustomSiteOf(host) != null) return true;
        foreach (string s in AllowedSuffixes)
            if (host == s || host.EndsWith("." + s))
                return SelectedServices == null || Array.IndexOf(SelectedServices, ServiceOf(host)) >= 0;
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
        int id = Resolvers[r].StartsWith("udp://") ? Interlocked.Increment(ref dnsId) & 0xFFFF : 0;
        return ParseAnswer(Exchange(r, BuildQuery(host, type, id)), type, out ttl);
    }

    // Hazır bir DNS sorgusunu seçilen sunucuya yollar, cevabı olduğu gibi döndürür.
    static byte[] Exchange(int r, byte[] q)
    {
        string url = Resolvers[r];
        if (url.StartsWith("udp://"))
        {
            string[] hp = url.Substring(6).Split(':');
            using (UdpClient u = new UdpClient(AddressFamily.InterNetwork))
            {
                u.Client.ReceiveTimeout = 2500;
                u.Connect(hp[0], int.Parse(hp[1]));
                u.Send(q, q.Length);
                IPEndPoint ep = null;
                byte[] a = u.Receive(ref ep);
                if (a.Length < 12 || a[0] != q[0] || a[1] != q[1]) throw new IOException("dns id");
                return a;
            }
        }
        string dns = Convert.ToBase64String(q).TrimEnd('=').Replace('+', '-').Replace('/', '_');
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
            return ms.ToArray();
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

    // Roblox veri merkezi adları adresi içinde taşır: sin2-128-116-97-3.roblox.com -> 128.116.97.3.
    // Bu adlar için DNS beklenmez. Yerel ve özel ağ adresleri kabul edilmez.
    static string EmbeddedAddress(string host)
    {
        const string zone = ".roblox.com";
        if (host == null || !host.EndsWith(zone)) return null;
        string[] p = host.Substring(0, host.Length - zone.Length).Split('-');
        if (p.Length != 5 || p[0].Length == 0 || p[0].IndexOf('.') >= 0) return null;
        int[] o = new int[4];
        for (int i = 0; i < 4; i++)
        {
            string part = p[i + 1];
            if (part.Length == 0 || part.Length > 3) return null;
            foreach (char c in part) if (c < '0' || c > '9') return null;
            o[i] = int.Parse(part);
            if (o[i] > 255) return null;
        }
        if (o[0] == 0 || o[0] == 10 || o[0] == 127 || o[0] >= 224) return null;
        if ((o[0] == 169 && o[1] == 254) || (o[0] == 192 && o[1] == 168)) return null;
        if ((o[0] == 172 && o[1] >= 16 && o[1] <= 31) || (o[0] == 100 && o[1] >= 64 && o[1] <= 127)) return null;
        return o[0] + "." + o[1] + "." + o[2] + "." + o[3];
    }

    // Roblox en yakın oyun sunucusunu bu adlara bağlanma süresinden bulur. Yerel adrese yönlenirlerse dünyanın öbür
    // ucu da 15 ms görünür ve oyun uzak sunucuya düşebilir. Hat bu adları kesmiyorsa gerçek adresleri verilir.
    static readonly string[] DataCenters = { "fra2-128-116-5-3", "ams2-128-116-21-3", "lhr4-128-116-31-3", "lga2-128-116-32-3" };
    static int dataCenterDirect;            // 0 bilinmiyor, 1 doğrudan, -1 hat kesiyor
    static long dataCenterNext;
    static Func<string, int> DataCenterProbe = delegate (string host) { return Probe(host, EmbeddedAddress(host), "plain"); };
    static bool DataCentersDirect()
    {
        int known = Thread.VolatileRead(ref dataCenterDirect);
        long now = DateTime.UtcNow.Ticks, next = Interlocked.Read(ref dataCenterNext);
        if (now >= next && Interlocked.CompareExchange(ref dataCenterNext, now + TimeSpan.TicksPerMinute, next) == next)
            ThreadPool.QueueUserWorkItem(delegate { CheckDataCenters(); });
        return known == 1;
    }

    static void CheckDataCenters()
    {
        int version = netVersion, open = 0, cut = 0;
        Thread[] ts = new Thread[DataCenters.Length];
        for (int i = 0; i < ts.Length; i++)
        {
            string host = DataCenters[i] + ".roblox.com";
            ts[i] = new Thread(delegate ()
            {
                int ms = -2;
                try { ms = DataCenterProbe(host); } catch { }
                if (ms >= 0) Interlocked.Increment(ref open); else if (ms == -1) Interlocked.Increment(ref cut);
            });
            ts[i].IsBackground = true; ts[i].Start();
        }
        foreach (Thread t in ts) t.Join();
        if (version != netVersion || open + cut == 0) return;       // ağ yok ya da değişti: sonraki soruda yeniden dene
        int now = open >= 2 ? 1 : -1;
        if (Interlocked.Exchange(ref dataCenterDirect, now) != now)
            Log(now == 1 ? "[i] Roblox sunucu ölçümü doğrudan yapılıyor, en yakın sunucu doğru seçilir."
                         : "[i] Operatör Roblox'un sunucu ölçümünü kesiyor, ölçüm EMYDPI üzerinden yapılacak.");
        Interlocked.Exchange(ref dataCenterNext, DateTime.UtcNow.Ticks + (now == 1 ? 60 : 10) * TimeSpan.TicksPerMinute);
    }

    static string[] Resolve(string host)
    {
        string direct = EmbeddedAddress(host);
        if (direct != null) return new string[] { direct };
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

    // ================= yerel DNS (sadece Discord / Roblox / Wattpad adları) =================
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
            if (Stopping) { s.Close(); return true; }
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
            LogOnce("dnslisten", 1800, "[!] Yerel DNS açılamadı (" + e.Message + "). Bağlantı hosts kayıtlarıyla sürüyor.");
            return false;
        }
    }

    static byte[] AnswerDns(byte[] q, int n) { return AnswerDns(q, n, null); }

    // lanIp doluysa soru ev ağındaki bir cihazdan gelmiştir: servis adları bu bilgisayara yönlenir,
    // diğer adlar değiştirilmeden şifreli DNS'e aktarılır.
    static byte[] AnswerDns(byte[] q, int n, string lanIp)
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
        bool allowed = IsAllowed(host);
        if (!allowed && lanIp != null) return ForwardDns(q, n, qEnd);
        if (!allowed) rcode = 5;                                  // REFUSED
        else if (type == 1)
        {
            // Ses sunucuları (*.discord.media) farklı portlar kullanabildiği için gerçek adresleri verilir
            if (host.EndsWith(".discord.media") && host != "latency.discord.media")
            {
                ips = Resolve(host);
                if (ips == null) { ips = new string[0]; rcode = 2; }
                else if (ips.Length == 0) rcode = 3;
            }
            else if (EmbeddedAddress(host) != null && CustomSiteOf(host) == null && DataCentersDirect()) ips = Resolve(host);
            else
            {
                string local = lanIp ?? LocalAddressOf(host);
                if (local == MainIp && host.EndsWith(".roblox.com"))
                {
                    string[] real = null;
                    Task<string[]> find = Task.Factory.StartNew(delegate { return Resolve(host); });
                    try { if (find.Wait(900)) real = find.Result; } catch { }
                    if (real != null && real.Length == 0) rcode = 3;      // böyle bir ad yok: istemci boşuna beklemesin
                    else local = OtherAddress(host, real);
                }
                if (rcode == 0) ips = new string[] { local };
            }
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

    // ================= ev modu (telefon ve tablet) =================
    // Kullanıcı açarsa bilgisayarın ev ağı adresinde 443 ve 53 dinlenir. Telefon DNS olarak bu adresi kullanır.
    // Yalnızca aynı alt ağdaki cihazlar kabul edilir. Buradaki hatalar bilgisayarın kendi bağlantısını etkilemez.
    public static bool LanShare;
    static int LanHttpsPort = 443, LanDnsPort = 53;
    static Func<List<LanPoint>> LanSource = FindLanPoints;
    const int MaxLanConnections = 256, MaxLanQueries = 64;
    static int lanConnections, lanQueries;

    class LanPoint
    {
        public IPAddress Address, Mask;
        public TcpListener Https, DnsTcp, Any;
        public Socket DnsUdp;
        public volatile bool Closed;

        public bool Accepts(EndPoint remote)
        {
            IPEndPoint ep = remote as IPEndPoint;
            if (ep == null || ep.AddressFamily != AddressFamily.InterNetwork) return false;
            byte[] a = ep.Address.GetAddressBytes(), b = Address.GetAddressBytes(), m = Mask.GetAddressBytes();
            for (int i = 0; i < 4; i++) if ((a[i] & m[i]) != (b[i] & m[i])) return false;
            return true;
        }

        public void Close()
        {
            Closed = true;
            try { if (Https != null) Https.Stop(); } catch { }
            try { if (DnsTcp != null) DnsTcp.Stop(); } catch { }
            try { if (Any != null) Any.Stop(); } catch { }
            try { if (DnsUdp != null) DnsUdp.Close(); } catch { }
        }
    }
    static readonly List<LanPoint> LanPoints = new List<LanPoint>();

    static bool IsPrivateLan(byte[] a)
    {
        return a[0] == 10 || (a[0] == 172 && a[1] >= 16 && a[1] <= 31) || (a[0] == 192 && a[1] == 168);
    }

    // Modeme bağlı Ethernet ve Wi-Fi adresleri. Ağ geçidi olmayan sanal bağdaştırıcılar atlanır.
    static List<LanPoint> FindLanPoints()
    {
        List<LanPoint> found = new List<LanPoint>();
        foreach (NetworkInterface nic in NetworkInterface.GetAllNetworkInterfaces())
        {
            if (nic.OperationalStatus != OperationalStatus.Up) continue;
            if (nic.NetworkInterfaceType != NetworkInterfaceType.Ethernet && nic.NetworkInterfaceType != NetworkInterfaceType.Wireless80211 &&
                nic.NetworkInterfaceType != NetworkInterfaceType.GigabitEthernet) continue;
            IPInterfaceProperties props = nic.GetIPProperties();
            bool gateway = false;
            foreach (GatewayIPAddressInformation g in props.GatewayAddresses)
                if (g.Address.AddressFamily == AddressFamily.InterNetwork && !g.Address.Equals(IPAddress.Any)) gateway = true;
            if (!gateway) continue;
            foreach (UnicastIPAddressInformation u in props.UnicastAddresses)
                if (u.Address.AddressFamily == AddressFamily.InterNetwork && IsPrivateLan(u.Address.GetAddressBytes()) &&
                    u.IPv4Mask != null && u.IPv4Mask.GetAddressBytes()[0] == 255)
                    found.Add(new LanPoint { Address = u.Address, Mask = u.IPv4Mask });
        }
        return found;
    }

    // Dinlenen adresleri ağın güncel hâline getirir. Kapatırken ve ev modu kapalıyken hepsini bırakır.
    static void SyncLan()
    {
        lock (LanPoints)
        {
            if (!LanShare && LanPoints.Count == 0) return;
            List<LanPoint> wanted = new List<LanPoint>();
            if (LanShare && !Stopping)
            {
                ThreadPool.SetMinThreads(160, 64);      // DNS soruları cevap beklerken diğer işleri tutmasın
                try { wanted = LanSource(); }
                catch (Exception e) { LogOnce("lanfind", 60, "[!] Ev modu: ağ adresi okunamadı: " + e.Message); }
                if (wanted.Count == 0) LogOnce("lannone", 600, "[!] Ev modu: modeme bağlı bir ev ağı bulunamadı.");
            }
            for (int i = LanPoints.Count - 1; i >= 0; i--)
            {
                LanPoint old = LanPoints[i];
                int same = wanted.FindIndex(delegate (LanPoint w) { return w.Address.Equals(old.Address) && w.Mask.Equals(old.Mask); });
                if (same >= 0) { wanted.RemoveAt(same); continue; }
                old.Close();
                LanPoints.RemoveAt(i);
            }
            foreach (LanPoint p in wanted)
            {
                string step = "443";
                try
                {
                    p.Https = new TcpListener(p.Address, LanHttpsPort);
                    p.Https.Start(64);
                    step = "53";
                    p.DnsUdp = new Socket(AddressFamily.InterNetwork, SocketType.Dgram, ProtocolType.Udp);
                    p.DnsUdp.IOControl(unchecked((int)0x9800000C), new byte[] { 0, 0, 0, 0 }, null);
                    p.DnsUdp.Bind(new IPEndPoint(p.Address, LanDnsPort));
                    p.DnsTcp = new TcpListener(p.Address, LanDnsPort);
                    p.DnsTcp.Start(16);
                    step = AllSitesPort.ToString();
                    if (AllSites) { p.Any = new TcpListener(p.Address, AllSitesPort); p.Any.Start(64); }
                }
                catch (Exception e)
                {
                    p.Close();
                    LogOnce("lanport" + p.Address + step, 1800, "[!] Ev modu: " + p.Address + " adresinde " + step + " portu açılamadı: " + e.Message);
                    continue;
                }
                LanPoints.Add(p);
                LanPoint point = p;
                StartBackground(delegate { AcceptLan(point, point.Https, ServeLanClient); });
                StartBackground(delegate { AcceptLan(point, point.DnsTcp, ServeLanDnsTcp); });
                StartBackground(delegate { ServeLanDnsUdp(point); });
                if (point.Any != null) StartBackground(delegate { AcceptLan(point, point.Any, ServeLanAny); });
                Log("[+] Ev modu açık · cihazlarda DNS olarak " + p.Address + " yazılacak");
            }
            if (!Stopping) WatchLanAddress();
        }
    }

    static void StartBackground(ThreadStart work)
    {
        Thread t = new Thread(work, 256 * 1024);
        t.IsBackground = true;
        t.Start();
    }

    static void AcceptLan(LanPoint p, TcpListener listener, Action<LanPoint, TcpClient> serve)
    {
        while (!p.Closed)
        {
            TcpClient c = null;
            try
            {
                c = listener.AcceptTcpClient();
                if (!p.Accepts(c.Client.RemoteEndPoint)) { c.Close(); continue; }
                if (Interlocked.Increment(ref lanConnections) > MaxLanConnections)
                {
                    Interlocked.Decrement(ref lanConnections);
                    LogOnce("lanfull", 60, "[!] Ev modu: çok fazla bağlantı var, yenisi kabul edilmedi.");
                    c.Close(); continue;
                }
            }
            catch
            {
                if (p.Closed) return;
                try { if (c != null) c.Close(); } catch { }
                Thread.Sleep(200); continue;
            }
            TcpClient client = c;
            try { StartBackground(delegate { serve(p, client); }); }
            catch { Interlocked.Decrement(ref lanConnections); client.Close(); }
        }
    }

    static async void ServeLanClient(LanPoint p, TcpClient client)
    {
        try
        {
            // Telefon ağdan sessizce ayrılırsa bağlantı bir dakika sonra yoklanır ve bırakılır.
            byte[] keep = new byte[12];
            BitConverter.GetBytes(1u).CopyTo(keep, 0);
            BitConverter.GetBytes(60000u).CopyTo(keep, 4);
            BitConverter.GetBytes(5000u).CopyTo(keep, 8);
            client.Client.IOControl(IOControlCode.KeepAliveValues, keep, null);
            await HandleAsync(client, true).ConfigureAwait(false);
        }
        catch { try { client.Close(); } catch { } }
        finally { Interlocked.Decrement(ref lanConnections); }
    }

    static byte[] AnswerLan(LanPoint p, byte[] q, int n, EndPoint from)
    {
        // Panel "cihaz bağlandı" diyebilsin. Yalnızca ev içi adres yazılır, sorulan ad yazılmaz.
        string device = ((IPEndPoint)from).Address.ToString();
        Interlocked.Exchange(ref lastLanUse, DateTime.UtcNow.Ticks);
        LogOnce("landev" + device, 600, "[+] Ev modu: " + device + " cihazı bağlandı");
        if (Interlocked.Increment(ref lanQueries) > MaxLanQueries) { Interlocked.Decrement(ref lanQueries); return null; }
        try { return AnswerDns(q, n, p.Address.ToString()); }
        finally { Interlocked.Decrement(ref lanQueries); }
    }

    static void ServeLanDnsUdp(LanPoint p)
    {
        while (!p.Closed)
        {
            try
            {
                byte[] buf = new byte[1500];
                EndPoint from = new IPEndPoint(IPAddress.Any, 0);
                int n = p.DnsUdp.ReceiveFrom(buf, ref from);
                if (!p.Accepts(from)) continue;
                EndPoint to = from;
                ThreadPool.QueueUserWorkItem(delegate
                {
                    try
                    {
                        byte[] a = AnswerLan(p, buf, n, to);
                        if (a == null) return;
                        // Uzun cevabı kesip TC işaretle, cihaz aynı soruyu TCP ile sorar.
                        if (a.Length > 1232 || (a.Length > 512 && !HasEdns(buf, n)))
                        {
                            int end = Math.Min(SkipName(a, 12) + 4, a.Length);
                            Array.Resize(ref a, end);
                            a[2] |= 2; a[6] = a[7] = a[8] = a[9] = a[10] = a[11] = 0;
                        }
                        p.DnsUdp.SendTo(a, to);
                    }
                    catch { }
                });
            }
            catch { if (p.Closed) return; Thread.Sleep(50); }
        }
    }

    static bool HasEdns(byte[] q, int n) { return n >= 12 && (q[10] << 8 | q[11]) > 0; }

    static void ServeLanDnsTcp(LanPoint p, TcpClient client)
    {
        try
        {
            using (client)
            {
                client.ReceiveTimeout = client.SendTimeout = 5000;
                NetworkStream s = client.GetStream();
                byte[] len = new byte[2];
                for (int i = 0; i < 16 && ReadExact(s, len, 0, 2); i++)
                {
                    int n = len[0] << 8 | len[1];
                    if (n < 17 || n > 1500) return;
                    byte[] q = new byte[n];
                    if (!ReadExact(s, q, 0, n)) return;
                    byte[] a = AnswerLan(p, q, n, client.Client.RemoteEndPoint);
                    if (a == null) return;
                    s.Write(Join(new byte[] { (byte)(a.Length >> 8), (byte)a.Length }, a), 0, a.Length + 2);
                }
            }
        }
        catch { }
        finally { Interlocked.Decrement(ref lanConnections); }
    }

    // Servislere ait olmayan soru. Ad günlüğe yazılmaz. Cevap gelmezse sıradaki sunucular da denenir.
    static byte[] ForwardDns(byte[] query, int n, int qEnd)
    {
        byte[] q = new byte[n];
        Array.Copy(query, q, n);
        List<int> order = new List<int>();
        foreach (int r in new int[] { GoodResolver, PreferredResolver, 0, 1, 4, 6, 7 }) if (!order.Contains(r)) order.Add(r);
        object gate = new object();
        byte[] won = null;
        int left = order.Count;
        foreach (int resolver in order)
        {
            int r = resolver;
            ThreadPool.QueueUserWorkItem(delegate
            {
                byte[] a = null;
                try
                {
                    byte[] ask = (byte[])q.Clone();
                    int id = Resolvers[r].StartsWith("udp://") ? Interlocked.Increment(ref dnsId) & 0xFFFF : 0;
                    ask[0] = (byte)(id >> 8); ask[1] = (byte)id;
                    a = Exchange(r, ask);
                    int rcode = a.Length < 12 || (a[2] & 0x80) == 0 ? 2 : a[3] & 0x0F;
                    if (rcode != 0 && rcode != 3) a = null;
                }
                catch { a = null; }
                lock (gate) { left--; if (won == null) won = a; Monitor.PulseAll(gate); }
            });
            lock (gate)
            {
                if (won == null) Monitor.Wait(gate, 500);
                if (won != null) break;
            }
        }
        DateTime until = DateTime.UtcNow.AddMilliseconds(2500);
        lock (gate)
        {
            while (won == null && left > 0)
            {
                int wait = (int)(until - DateTime.UtcNow).TotalMilliseconds;
                if (wait <= 0) break;
                Monitor.Wait(gate, wait);
            }
            if (won != null)
            {
                byte[] a = (byte[])won.Clone();
                a[0] = q[0]; a[1] = q[1];
                return a;
            }
        }
        byte[] fail = new byte[qEnd];
        Array.Copy(q, fail, qEnd);
        fail[2] = (byte)(0x80 | (q[2] & 0x01)); fail[3] = 0x82;       // SERVFAIL
        for (int i = 6; i < 12; i++) fail[i] = 0;
        return fail;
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

    // Güncelleme için yerel seçenekler. Genel yöntem dizinine veya diske yazılmaz.
    const int NativeUpdate = -2, PackedUpdate = -3;
    static string MethodName(int id)
    {
        return id == NativeUpdate ? "plain" : id == PackedUpdate ? "packed" : Strategies[id];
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
        if (!order.Contains(NativeUpdate)) order.Add(NativeUpdate);
        int startIdx = UpdateStartIndex(host, ips);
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
                        UpdateAddress[host] = ip;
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
        return ms + penalty - RecipeBonus(strategy);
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
    static readonly Dictionary<string, string> UpdateAddress = new Dictionary<string, string>();

    static bool IsUpdateHost(string host)
    {
        return host == "updates.discord.com" || host.EndsWith(".dl2.discordapp.net");
    }

    static int UpdateStartIndex(string host, string[] ips)
    {
        lock (HostLearned)
        {
            string preferred;
            if (!UpdateAddress.TryGetValue(host, out preferred)) return 0;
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
            if (ips == null) { LogOnce("tunedns", 60, "[!] " + host + " adresi bulunamadı. İnternet bağlantısı var mı?"); return; }
            string ip = ips[0];
            int previousMs = -1;
            // Bu ağda daha önce çalışan yöntem varsa onunla başla.
            string asn;
            string key = FindNetKey();
            int known = KnownMethod(key, out asn);
            if (key != netKey || asn != null) { netAsn = asn; LoadRecipe(asn); }
            netKey = key;
            if (!force && known >= 0 && known != Learned)
            {
                Learned = known;
                Log("[i] Bu ağ tanındı. Daha önce çalışan yöntemle başlanıyor: " + Strategies[known]);
            }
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
                        if (broken) MarkRepaired(previousMethod, previousMethod);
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
            // Tarif için operatör numarası gerekir. Yöntemler denenirken öğrenilir ve bu ağ için bir kez sorulur.
            Thread askIsp = null;
            if (UseRecipes && previousMs < 0 && netAsn == null && key != null)
            {
                askIsp = new Thread(delegate () { string a = AsnOf(FindIsp()); if (a != null && netKey == key) netAsn = a; });
                askIsp.IsBackground = true; askIsp.Start();
            }
            int[] ms = ProbeAll(host, ip, Strategies);
            if (askIsp != null) { askIsp.Join(3000); if (netAsn != null) LoadRecipe(netAsn); }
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
            if (best >= 0 && previousMs < 0 && (broken || force || known == previousMethod) && (broken || best != previousMethod)) MarkRepaired(previousMethod, best);
            if (best < 0) MarkBroken();
            if (best < 0) LogOnce("tunefail", 60, "[!] Hiçbir yöntem bu hatta geçemedi. Panelde Test > Testi başlat ile rapor alıp bize gönder.");
        }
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
                foreach (int id in new int[] { NativeUpdate, PackedUpdate })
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
    static async void Handle(object o) { await HandleAsync((TcpClient)o, false).ConfigureAwait(false); }

    static async Task HandleAsync(TcpClient client, bool lan)
    {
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
            if (!IsAllowed(host)) { LogOnce("deny" + host, 600, "[i] " + host + " seçili servislere ait değil, geri çevrildi."); client.Close(); return; }
            string svc = ServiceOf(host);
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
            byte[] first = null; int firstLen = 0;
            int used = -1, ipIdx = updateHost ? UpdateStartIndex(host, ips) : 0, noConnect = 0;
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
                if (k >= order.Count)
                {
                    if (Mode != "auto") break;
                    // Az önce başka bir sunucuya bağlanıldıysa sorun hatta değil, bu sunucudadır: genel ölçüm yapma.
                    if (!tuned && !RecentSuccess(60) && svc != "Site")
                    {
                        tuned = true; Tune(true);
                        if (!order.Contains(Learned) && !IsDeadForHost(host, Learned)) { order.Add(Learned); continue; }
                    }
                    int nextIdx = -1;
                    foreach (int i in MethodOrder())
                        if (nextIdx < 0 && !order.Contains(i) && !IsDeadForHost(host, i)) nextIdx = i;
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
                if (updateHost)
                {
                    lock (Cache)
                    {
                        CacheEntry entry;
                        if (Cache.TryGetValue(host, out entry) && Object.ReferenceEquals(entry.Ips, ips))
                            Cache.Remove(host);
                    }
                    if (blocked.Count > 0)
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
                if (blocked.Count == 0 && RecentSuccess(120))
                    LogOnce("down" + host, 600, "[i] " + svc + ": " + host + " cevap vermiyor. Diğer bağlantılar çalışıyor, sorun bu sunucuda.");
                else if (blocked.Count == 0) LogOnce("down" + host, 30, "[!] " + svc + ": " + host + " sunucusuna ulaşılamıyor. İnternet kesik olabilir.");
                else LogOnce("blk" + host, 30, "[!] " + svc + ": " + host + " istemci bağlantısı kurulamadı (" + attempts + " deneme)." +
                    (Mode == "auto" ? "" : " Yöntem elle seçili (" + Mode + "). Ayarlar > Yöntem'den Otomatik'i seç."));
                client.Close();
                return;
            }
            Interlocked.Exchange(ref lastSuccess, DateTime.UtcNow.Ticks);
            if (Mode == "auto")
            {
                bool switchGlobal;
                lock (HostLearned)
                {
                    HostLearned[host] = used;
                    switchGlobal = false;
                    if (updateHost) UpdateAddress[host] = ips[ipIdx % ips.Length];
                    else if (svc != "Site")
                    {
                        FailStreak[used] = 0;
                        foreach (int b in blocked) FailStreak[b]++;
                        switchGlobal = blocked.Contains(Learned) && FailStreak[Learned] >= 2;
                    }
                }
                int old = Learned;
                if (switchGlobal) SaveLearned(used);
                if (svc != "Site" && used >= 0 && (switchGlobal || broken)) MarkRepaired(old, Learned);
            }
            CountConnection(svc, lan);

            // Çok sayıda kısa bağlantıda her başarı için dosyayı yeniden açma.
            LogOnce("connected" + host + used, 10, "[+] " + svc + ": " + host + " bağlandı · " + MethodName(used) + " · kurulum " + sw.ElapsedMilliseconds + " ms");
            server.SetSocketOption(SocketOptionLevel.Socket, SocketOptionName.KeepAlive, true);
            if (!lan) client.Client.SetSocketOption(SocketOptionLevel.Socket, SocketOptionName.KeepAlive, true);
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
                    if (updateHost)
                    {
                        string current;
                        if (UpdateAddress.TryGetValue(host, out current) && current == ips[ipIdx % ips.Length])
                            UpdateAddress[host] = ips[(ipIdx + 1) % ips.Length];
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

    // ================= ağ hafızası ve kendini onarma =================
    // Her ağ (modem) için çalışan yöntem ayrı saklanır. Ağın adı veya adresi yazılmaz: modem adresinin özeti tutulur.
    // emydpi-aglar.txt: <özet>=<yöntem>;<operatör numarası>
    const int MaxNetworks = 30;
    static string NetsPath, EventPath, StatsPath, RecipePath, RecipeSeed;
    static volatile string netKey, netAsn;
    static readonly object NetsLock = new object();
    public static bool UseRecipes = true;

    [DllImport("iphlpapi.dll")] static extern int SendARP(int dest, int source, byte[] mac, ref int length);

    static string Digest(string text)
    {
        using (SHA256 sha = SHA256.Create())
            return BitConverter.ToString(sha.ComputeHash(Encoding.UTF8.GetBytes(text)), 0, 8).Replace("-", "").ToLowerInvariant();
    }

    static string FindNetKey()
    {
        try
        {
            IPAddress mine;
            using (Socket s = new Socket(AddressFamily.InterNetwork, SocketType.Dgram, ProtocolType.Udp))
            {
                s.Connect(IPAddress.Parse("1.1.1.1"), 53);       // paket göndermez, yalnızca çıkış kartını seçer
                mine = ((IPEndPoint)s.LocalEndPoint).Address;
            }
            foreach (NetworkInterface nic in NetworkInterface.GetAllNetworkInterfaces())
            {
                IPInterfaceProperties props = nic.GetIPProperties();
                bool match = false;
                foreach (UnicastIPAddressInformation u in props.UnicastAddresses) if (u.Address.Equals(mine)) match = true;
                if (!match) continue;
                foreach (GatewayIPAddressInformation g in props.GatewayAddresses)
                {
                    if (g.Address.AddressFamily != AddressFamily.InterNetwork || g.Address.Equals(IPAddress.Any)) continue;
                    byte[] mac = new byte[6]; int len = 6;
                    if (SendARP(BitConverter.ToInt32(g.Address.GetAddressBytes(), 0), 0, mac, ref len) == 0 && len == 6)
                        return Digest("ag|" + g.Address + "|" + BitConverter.ToString(mac));
                    return Digest("ag|" + g.Address + "|" + nic.Id);
                }
                return Digest("ag|" + nic.Id);
            }
        }
        catch { }
        return null;
    }

    static List<string> ReadLines(string path)
    {
        try { if (path != null && File.Exists(path)) return new List<string>(File.ReadAllLines(path)); } catch { }
        return new List<string>();
    }

    // Bu ağda daha önce çalışan yöntem. Bilinmiyorsa -1.
    static int KnownMethod(string key, out string asn)
    {
        asn = null;
        if (key == null) return -1;
        lock (NetsLock)
            foreach (string line in ReadLines(NetsPath))
                if (line.StartsWith(key + "="))
                {
                    string[] f = line.Substring(key.Length + 1).Split(';');
                    if (f.Length > 1 && f[1].Length > 0) asn = f[1];
                    return Array.IndexOf(Strategies, f[0]);
                }
        return -1;
    }

    static void RememberNetwork(int method)
    {
        string key = netKey;
        if (key == null || NetsPath == null || method < 0) return;
        string row = key + "=" + Strategies[method] + ";" + (netAsn ?? "");
        lock (NetsLock)
        {
            List<string> lines = ReadLines(NetsPath);
            if (lines.Count > 0 && lines[lines.Count - 1] == row) return;
            lines.RemoveAll(delegate (string l) { return l.StartsWith(key + "=") || l.IndexOf('=') < 0; });
            lines.Add(row);
            if (lines.Count > MaxNetworks) lines.RemoveRange(0, lines.Count - MaxNetworks);
            try { File.WriteAllLines(NetsPath, lines.ToArray()); } catch { }
        }
    }

    // Tepsi simgesi bu dosyadaki son olayı bildirim olarak gösterir: <zaman>|<tür>|<metin>
    static long lastEvent;
    static void WriteEvent(string kind, string text)
    {
        long now = DateTime.UtcNow.Ticks;
        if (now - Interlocked.Read(ref lastEvent) < 10 * TimeSpan.TicksPerMinute) return;
        Interlocked.Exchange(ref lastEvent, now);
        try { if (EventPath != null) File.WriteAllText(EventPath, now + "|" + kind + "|" + text, new UTF8Encoding(false)); } catch { }
    }

    static volatile bool broken;
    static int brokenTries;
    static long nextHeal;

    static void MarkBroken()
    {
        int[] waits = { 1, 2, 5, 10, 30 };       // dakika
        Interlocked.Exchange(ref nextHeal, DateTime.UtcNow.AddMinutes(waits[Math.Min(brokenTries, waits.Length - 1)]).Ticks);
        brokenTries++;
        if (broken) return;
        broken = true;
        WriteEvent("sorun", "Bağlantı şu an açılamıyor. EMYDPI kendiliğinden yeniden deneyecek.");
    }

    static void MarkRepaired(int before, int now)
    {
        broken = false; brokenTries = 0;
        CountStat(4);
        string text = before != now ? "Bağlantı kendini onardı: " + Strategies[before] + " yerine " + Strategies[now] + " kullanılıyor."
                                    : "Bağlantı kendini onardı.";
        Log("[+] " + text);
        WriteEvent("onarildi", text);
    }

    // ================= operatör tarifleri =================
    // tarifler.txt: "<operatör numarası>=<yöntem>,<yöntem>". Yalnızca hangi yöntemin önce deneneceğini söyler.
    // Bu programda bulunmayan bir ad yok sayılır, dosya başka hiçbir şeyi değiştiremez.
    public const string RecipeUrl = "https://raw.githubusercontent.com/yigitislamoglu/EMYDPI/main/tarifler.txt";
    public const string RecipeHeader = "# EMYDPI tarif 1";
    static volatile string[] Recipe = new string[0];

    public static Dictionary<string, string[]> ParseRecipes(string text)
    {
        Dictionary<string, string[]> all = new Dictionary<string, string[]>();
        if (text == null || !text.StartsWith(RecipeHeader)) return all;
        foreach (string raw in text.Split('\n'))
        {
            string line = raw.Trim();
            int eq = line.IndexOf('=');
            if (line.StartsWith("#") || eq <= 0 || all.Count >= 200) continue;
            uint asn;
            if (!uint.TryParse(line.Substring(0, eq), out asn)) continue;
            List<string> ok = new List<string>();
            foreach (string m in line.Substring(eq + 1).Split(','))
            {
                string name = m.Trim();
                if (Array.IndexOf(Strategies, name) >= 0 && !ok.Contains(name)) ok.Add(name);
            }
            if (ok.Count > 0) all[asn.ToString()] = ok.ToArray();
        }
        return all;
    }

    static void LoadRecipe(string asn)
    {
        string[] found = null;
        if (UseRecipes && asn != null)
            foreach (string path in new string[] { RecipePath, RecipeSeed })
            {
                try
                {
                    if (path == null || !File.Exists(path)) continue;
                    if (ParseRecipes(File.ReadAllText(path)).TryGetValue(asn, out found)) break;
                }
                catch { }
            }
        Recipe = found ?? new string[0];
    }

    static int RecipeBonus(string strategy)
    {
        int rank = Array.IndexOf(Recipe, strategy);
        return rank < 0 ? 0 : Math.Max(0, 60 - 20 * rank);
    }

    // Tarifteki yöntemler önce, kalanlar her zamanki sırayla.
    static List<int> MethodOrder()
    {
        List<int> order = new List<int>();
        foreach (string s in Recipe) { int i = Array.IndexOf(Strategies, s); if (i >= 0) order.Add(i); }
        for (int i = 0; i < Strategies.Length; i++) if (!order.Contains(i)) order.Add(i);
        return order;
    }

    static string AsnOf(string isp)
    {
        if (isp == null) return null;
        System.Text.RegularExpressions.Match m = System.Text.RegularExpressions.Regex.Match(isp, @"AS(\d+)");
        return m.Success ? m.Groups[1].Value : null;
    }

    static void DownloadRecipes()
    {
        try
        {
            if (RecipePath == null) return;
            if (File.Exists(RecipePath) && (DateTime.UtcNow - File.GetLastWriteTimeUtc(RecipePath)).TotalHours < 24) return;
            HttpWebRequest req = (HttpWebRequest)WebRequest.Create(RecipeUrl);
            req.Timeout = 8000; req.ReadWriteTimeout = 8000; req.Proxy = null; req.UserAgent = "EMYDPI"; req.AllowAutoRedirect = false;
            using (WebResponse resp = req.GetResponse())
            {
                string text = Encoding.UTF8.GetString(ReadBoundedBody(resp.GetResponseStream(), -1, 32 * 1024));
                if (ParseRecipes(text).Count == 0) return;
                File.WriteAllText(RecipePath, text, new UTF8Encoding(false));
            }
            if (netAsn != null) LoadRecipe(netAsn);
        }
        catch { }        // tarif yoksa her zamanki sıra kullanılır
    }

    // ================= haftalık özet =================
    // emydpi-ozet.txt: gün;Discord;Roblox;Wattpad;site;onarım;ev cihazı. Yalnızca sayılar, yalnızca bu bilgisayarda.
    static readonly int[] stats = new int[6];
    static readonly object StatsLock = new object();
    static void CountStat(int index) { Interlocked.Increment(ref stats[index]); }
    static void CountConnection(string service, bool lan)
    {
        CountStat(service == "Discord" ? 0 : service == "Roblox" ? 1 : service == "Wattpad" ? 2 : 3);
        if (lan) CountStat(5);
    }
    static void FlushStats()
    {
        if (StatsPath == null) return;
        lock (StatsLock)
        {
            int[] add = new int[stats.Length];
            int total = 0;
            for (int i = 0; i < add.Length; i++) { add[i] = Interlocked.Exchange(ref stats[i], 0); total += add[i]; }
            if (total == 0) return;
            string day = DateTime.Now.ToString("yyyy-MM-dd", System.Globalization.CultureInfo.InvariantCulture);
            List<string> lines = ReadLines(StatsPath);
            string[] old = lines.Count > 0 ? lines[lines.Count - 1].Split(';') : new string[0];
            if (old.Length == add.Length + 1 && old[0] == day)
            {
                for (int i = 0; i < add.Length; i++) { int n; if (int.TryParse(old[i + 1], out n)) add[i] += n; }
                lines.RemoveAt(lines.Count - 1);
            }
            lines.Add(day + ";" + string.Join(";", add));
            if (lines.Count > 35) lines.RemoveRange(0, lines.Count - 35);
            try { File.WriteAllLines(StatsPath, lines.ToArray()); } catch { }
        }
    }

    // Arka plan işleri: özeti yaz, tarifi günde bir yenile, bozuk bağlantıyı yeniden dene.
    static void StartCare(TcpListener owner)
    {
        Thread t = new Thread(delegate ()
        {
            for (int tick = 1; ; tick++)
            {
                for (int i = 0; i < 5; i++) { Thread.Sleep(200); if (Stopping || RunningListener != owner) return; }
                if (tick % 60 == 0) FlushStats();
                if (tick % 30 == 0) SetThreadExecutionState(ShouldStayAwake(DateTime.UtcNow) ? 0x80000001u : 0x80000000u);
                if (LanShare && tick % 60 == 30) SyncLan();      // açılamayan port sonradan boşalmış olabilir
                if (Mode != "auto") continue;
                if (UseRecipes && tick % 3600 == 120) DownloadRecipes();
                if (broken && DateTime.UtcNow.Ticks > Interlocked.Read(ref nextHeal)) Tune(true);
            }
        });
        t.IsBackground = true;
        t.Start();
    }

    // ================= tüm siteler =================
    // Kullanıcı açarsa Windows'un "otomatik proxy" ayarı bu adresteki listeyi okur ve tarayıcılar HTTPS bağlantılarını buraya verir.
    // Her site önce olduğu gibi denenir. Engellenirse sıradaki yöntem kullanılır ve o site için hatırlanır.
    // Gezilen adlar günlüğe ve diske yazılmaz. Bağlantı doğrudan sitenin kendi sunucusuna gider.
    public static bool AllSites;
    public static int AllSitesPort = 44381;
    const int MaxAnyConnections = 512, Plain = -1;
    static volatile TcpListener RunningAny;
    static int anyConnections;
    static readonly Dictionary<string, int> AnyMethod = new Dictionary<string, int>();
    static readonly Dictionary<string, DateTime> AnyUntil = new Dictionary<string, DateTime>();

    // Hizmet kapalıysa liste okunamaz ve tarayıcı doğrudan bağlanır. "; DIRECT" de aynı işe yarar: internet hiçbir durumda kesilmez.
    public static string PacScript(string address)
    {
        StringBuilder sb = new StringBuilder();
        sb.Append("function FindProxyForURL(url, host) {\n");
        sb.Append("  host = host.toLowerCase();\n");
        sb.Append("  if (url.substring(0, 6) != \"https:\" && url.substring(0, 4) != \"wss:\") return \"DIRECT\";\n");
        sb.Append("  if (isPlainHostName(host) || /\\.(local|lan|home|internal|localhost|test|arpa)$/.test(host)) return \"DIRECT\";\n");
        sb.Append("  if (/^[0-9.]+$/.test(host) || host.indexOf(\":\") >= 0) return \"DIRECT\";\n");
        // Yurt ve okul ağının giriş sayfası yalnızca o ağın DNS'inde bulunur. Bu siteler engellenmez, EMYDPI'ye gerek yok.
        sb.Append("  if (/\\.(gov|edu)\\.tr$/.test(host)) return \"DIRECT\";\n");
        foreach (string s in AllowedSuffixes)
            if (IsAllowed(s)) sb.Append("  if (host == \"" + s + "\" || dnsDomainIs(host, \"." + s + "\")) return \"DIRECT\";\n");
        sb.Append("  return \"PROXY " + address + ":" + AllSitesPort + "; DIRECT\";\n}\n");
        return sb.ToString();
    }

    static void StartAny()
    {
        TcpListener l = new TcpListener(IPAddress.Loopback, AllSitesPort);
        try { l.Start(256); }
        catch (Exception e)
        {
            Log("[!] Tüm siteler: 127.0.0.1:" + AllSitesPort + " açılamadı, tarayıcılar doğrudan bağlanır: " + e.Message);
            return;
        }
        RunningAny = l;
        Log("[+] Tüm siteler açık · tarayıcıların HTTPS bağlantıları EMYDPI'den geçer");
        StartBackground(delegate
        {
            while (!Stopping && RunningAny == l)
            {
                TcpClient c;
                try { c = l.AcceptTcpClient(); }
                catch { if (Stopping || RunningAny != l) return; Thread.Sleep(200); continue; }
                if (Interlocked.Increment(ref anyConnections) > MaxAnyConnections)
                {
                    Interlocked.Decrement(ref anyConnections);
                    LogOnce("anyfull", 60, "[!] Tüm siteler: çok fazla bağlantı var, yenisi kabul edilmedi.");
                    c.Close(); continue;
                }
                TcpClient client = c;
                try { StartBackground(delegate { ServeLocalAny(client); }); }
                catch { Interlocked.Decrement(ref anyConnections); client.Close(); }
            }
        });
    }

    static async void ServeLocalAny(TcpClient c)
    {
        try { await ServeAnyAsync(c, null).ConfigureAwait(false); }
        catch { }
        finally { c.Close(); Interlocked.Decrement(ref anyConnections); }
    }

    static async void ServeLanAny(LanPoint p, TcpClient c)
    {
        try { await ServeAnyAsync(c, p).ConfigureAwait(false); }
        catch { }
        finally { c.Close(); Interlocked.Decrement(ref lanConnections); }
    }

    static string ReadProxyHead(Stream s)
    {
        StringBuilder sb = new StringBuilder(256);
        while (sb.Length < 16384)
        {
            int b = s.ReadByte();
            if (b < 0) return null;
            sb.Append((char)b);
            if (b == '\n' && sb.Length >= 4 && sb[sb.Length - 2] == '\r' && sb[sb.Length - 3] == '\n') return sb.ToString();
        }
        return null;
    }

    static void AnyReply(Stream s, string status, string type, string body)
    {
        byte[] b = Encoding.ASCII.GetBytes("HTTP/1.1 " + status + "\r\nContent-Type: " + type + "\r\nContent-Length: " + body.Length +
                                           "\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n" + body);
        s.Write(b, 0, b.Length);
    }

    static bool SplitTarget(string text, int fallback, out string host, out int port)
    {
        port = fallback; host = text.ToLowerInvariant();
        int colon = host.LastIndexOf(':');
        if (colon > host.LastIndexOf(']'))
        {
            if (!int.TryParse(host.Substring(colon + 1), out port)) return false;
            host = host.Substring(0, colon);
        }
        host = host.Trim('[', ']').TrimEnd('.');
        IPAddress ip;
        if (port < 1 || port > 65535 || host.Length == 0 || host.Length > 253) return false;
        if (IPAddress.TryParse(host, out ip)) return true;
        foreach (char c in host) if (!((c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '-' || c == '.' || c == '_')) return false;
        return true;
    }

    static bool IsOwnMachine(IPAddress ip)
    {
        return IPAddress.IsLoopback(ip) || ip.Equals(IPAddress.Any) || ip.Equals(IPAddress.IPv6Any) ||
               (ip.IsIPv4MappedToIPv6 && IPAddress.IsLoopback(ip.MapToIPv4()));
    }

    static bool IsHomeAddress(IPAddress ip)
    {
        if (ip.AddressFamily != AddressFamily.InterNetwork) return ip.IsIPv6LinkLocal || ip.IsIPv6SiteLocal || (ip.GetAddressBytes()[0] & 0xFE) == 0xFC || ip.IsIPv4MappedToIPv6;
        byte[] a = ip.GetAddressBytes();
        return IsPrivateLan(a) || a[0] == 0 || a[0] >= 224 || (a[0] == 169 && a[1] == 254) || (a[0] == 100 && a[1] >= 64 && a[1] <= 127);
    }

    // Kullanıcının hosts dosyasına kendi yazdığı kayıt (geliştiriciler, şirket adresleri). EMYDPI'nin kendi satırları atlanır.
    static IPAddress OwnHostsEntry(string host)
    {
        try
        {
            foreach (string raw in File.ReadAllLines(HostsFile))
            {
                int cut = raw.IndexOf('#');
                string[] p = (cut < 0 ? raw : raw.Substring(0, cut)).Split(new char[] { ' ', '\t' }, StringSplitOptions.RemoveEmptyEntries);
                IPAddress ip;
                if (p.Length < 2 || p[0].StartsWith("127.53.53.") || !IPAddress.TryParse(p[0], out ip)) continue;
                for (int i = 1; i < p.Length; i++) if (string.Equals(p[i], host, StringComparison.OrdinalIgnoreCase)) return ip;
            }
        }
        catch { }
        return null;
    }

    static List<IPAddress> AnyAddresses(string host, bool lan)
    {
        List<IPAddress> found = new List<IPAddress>();
        IPAddress ip;
        if (IPAddress.TryParse(host, out ip))
        {
            if (!IsOwnMachine(ip) && !(lan && IsHomeAddress(ip))) found.Add(ip);
            return found;
        }
        if (!lan && (ip = OwnHostsEntry(host)) != null) { found.Add(ip); return found; }
        lock (Cache)
            if (Cache.Count > 4000)
            {
                List<string> old = new List<string>();
                foreach (string k in Cache.Keys) if (!IsAllowed(k)) old.Add(k);
                foreach (string k in old) Cache.Remove(k);
            }
        string[] ips = Resolve(host);
        if (ips != null)
            foreach (string a in ips)
                if (IPAddress.TryParse(a, out ip) && !IsOwnMachine(ip) && !IsHomeAddress(ip)) found.Add(ip);
        // Şifreli DNS bu adı bilmiyorsa şirket veya VPN adı olabilir, ya da yalnızca IPv6'dır: Windows'un kendi DNS'ine sor.
        if (found.Count == 0 && !lan && (ips == null || ips.Length == 0))
            try
            {
                foreach (IPAddress a in Dns.GetHostAddresses(host))
                    if (!IsOwnMachine(a)) { if (a.AddressFamily == AddressFamily.InterNetwork) found.Insert(0, a); else found.Add(a); }
            }
            catch { }
        return found;
    }

    static Socket ConnectAny(IPAddress ip, int port, int ms)
    {
        Socket s = new Socket(ip.AddressFamily, SocketType.Stream, ProtocolType.Tcp);
        s.NoDelay = true;
        try
        {
            Task connect = Task.Factory.FromAsync<IPAddress, int>(s.BeginConnect, s.EndConnect, ip, port, null);
            if (connect.Wait(ms)) return s;
            connect.ContinueWith(delegate(Task t) { t.Exception.Handle(delegate(Exception e) { return true; }); },
                TaskContinuationOptions.OnlyOnFaulted | TaskContinuationOptions.ExecuteSynchronously);
        }
        catch { }
        try { s.Close(); } catch { }
        return null;
    }

    // "cdn.ornek.com" ve "www.ornek.com" aynı engele takılır: öğrenilen yöntem sitenin ana adına yazılır.
    static string SiteOf(string host)
    {
        string[] p = host.Split('.');
        if (p.Length <= 2) return host;
        string two = p[p.Length - 2] + "." + p[p.Length - 1];
        return PublicSuffixes.Contains(two) ? p[p.Length - 3] + "." + two : two;
    }

    static List<int> AnyPlan(string site)
    {
        List<int> plan = new List<int>();
        lock (AnyMethod)
        {
            int m;
            if (AnyMethod.TryGetValue(site, out m) && AnyUntil[site] > DateTime.UtcNow) plan.Add(m);
        }
        plan.Add(Plain);
        if (Mode != "auto") { int i = Array.IndexOf(Strategies, Mode); if (i >= 0 && !plan.Contains(i)) plan.Add(i); return plan; }
        if (!plan.Contains(Learned)) plan.Add(Learned);
        foreach (int i in MethodOrder()) if (plan.Count < 9 && !plan.Contains(i)) plan.Add(i);
        return plan;
    }

    static void RememberAny(string site, int method)
    {
        lock (AnyMethod)
        {
            if (AnyMethod.Count > 4000) { AnyMethod.Clear(); AnyUntil.Clear(); }
            if (method == Plain) { AnyMethod.Remove(site); AnyUntil.Remove(site); return; }
            AnyMethod[site] = method; AnyUntil[site] = DateTime.UtcNow.AddHours(24);
        }
    }

    // Engellenen bağlantı ya hemen kesilir ya da cevapsız kalır. İkisinde de sıradaki yöntem denenir.
    static Socket OpenAnyTls(string host, List<IPAddress> ips, int port, byte[] hdr, byte[] body, int nameOff, int nameLen,
                             out byte[] first, out int firstLen, out int used)
    {
        first = null; firstLen = 0; used = Plain;
        string site = SiteOf(host);
        List<int> plan = nameOff >= 0 ? AnyPlan(site) : new List<int> { Plain };
        Stopwatch sw = Stopwatch.StartNew();
        int turn = 0, unreachable = 0;
        for (int k = 0; k < plan.Count && sw.ElapsedMilliseconds < 20000; )
        {
            Socket s = ConnectAny(ips[turn % ips.Count], port, ConnectTimeoutMs);
            if (s == null)
            {
                turn++;
                if (++unreachable >= Math.Min(3, ips.Count)) return null;
                continue;
            }
            unreachable = 0;
            int m = plan[k++];
            try
            {
                SendHello(s, m == Plain ? "plain" : Strategies[m], hdr, body, nameOff, nameLen);
                s.ReceiveTimeout = m == Plain ? 4000 : ReplyTimeoutMs;
                byte[] buf = new byte[4096];
                int n = s.Receive(buf);
                // 0x15: site bağlantıyı kendisi reddetti. Olduğu gibi denendiyse bunu tarayıcı görsün, yöntemle denendiyse yöntem bozmuştur.
                if (n > 0 && (buf[0] == 0x16 || (m == Plain && buf[0] == 0x15)))
                {
                    s.ReceiveTimeout = 0;
                    first = buf; firstLen = n; used = m;
                    if (k > 1 || m != Plain) RememberAny(site, m);
                    return s;
                }
            }
            catch { }
            try { s.Close(); } catch { }
        }
        return null;
    }

    static async Task ServeAnyAsync(TcpClient client, LanPoint lan)
    {
        Socket server = null;
        try
        {
            client.NoDelay = true;
            client.ReceiveTimeout = client.SendTimeout = 10000;
            NetworkStream cs = client.GetStream();
            string head = ReadProxyHead(cs);
            if (head == null) return;
            string[] line = head.Substring(0, head.IndexOf('\r')).Split(' ');
            if (line.Length != 3 || !line[2].StartsWith("HTTP/1.")) { AnyReply(cs, "400 Bad Request", "text/plain", ""); return; }
            if (line[0] == "GET" && line[1] == "/emydpi.pac")
            {
                AnyReply(cs, "200 OK", "application/x-ns-proxy-autoconfig", PacScript(lan == null ? "127.0.0.1" : lan.Address.ToString()));
                return;
            }
            bool tunnel = line[0] == "CONNECT";
            string host, rest = null; int port;
            if (tunnel)
            {
                if (!SplitTarget(line[1], 443, out host, out port)) { AnyReply(cs, "400 Bad Request", "text/plain", ""); return; }
            }
            else
            {
                // Proxy'si elle yazılan konsol ve TV'ler şifresiz istekleri de buraya gönderir. İstek değiştirilmeden siteye iletilir.
                if (!line[1].StartsWith("http://", StringComparison.OrdinalIgnoreCase)) { AnyReply(cs, "405 Method Not Allowed", "text/plain", ""); return; }
                int slash = line[1].IndexOf('/', 7);
                if (!SplitTarget(slash < 0 ? line[1].Substring(7) : line[1].Substring(7, slash - 7), 80, out host, out port))
                { AnyReply(cs, "400 Bad Request", "text/plain", ""); return; }
                StringBuilder sb = new StringBuilder(line[0] + " " + (slash < 0 ? "/" : line[1].Substring(slash)) + " HTTP/1.1\r\n");
                string[] lines = head.Split(new string[] { "\r\n" }, StringSplitOptions.RemoveEmptyEntries);
                for (int i = 1; i < lines.Length; i++)
                    if (!lines[i].StartsWith("Proxy-", StringComparison.OrdinalIgnoreCase) && !lines[i].StartsWith("Connection:", StringComparison.OrdinalIgnoreCase))
                        sb.Append(lines[i]).Append("\r\n");
                rest = sb.Append("Connection: close\r\n\r\n").ToString();
            }

            List<IPAddress> ips = AnyAddresses(host, lan != null);
            if (ips.Count == 0) { AnyReply(cs, "502 Bad Gateway", "text/plain", ""); return; }
            byte[] first = null; int firstLen = 0, used = Plain;
            bool tls = false;
            if (tunnel)
            {
                byte[] ok = Encoding.ASCII.GetBytes("HTTP/1.1 200 Connection established\r\n\r\n");
                cs.Write(ok, 0, ok.Length);
                byte[] peek = new byte[1];
                try { tls = client.Client.Receive(peek, 0, 1, SocketFlags.Peek) == 1 && peek[0] == 0x16; }
                catch (SocketException e) { if (e.SocketErrorCode != SocketError.TimedOut) return; }   // önce sunucunun konuştuğu bağlantı
            }
            if (tls)
            {
                byte[] hdr = new byte[5];
                byte[] body = ReadClientHello(cs, hdr);
                if (body == null) return;
                int nameOff, nameLen;
                ParseSni(body, out nameOff, out nameLen);
                server = OpenAnyTls(host, ips, port, hdr, body, nameOff, nameLen, out first, out firstLen, out used);
            }
            else
                for (int i = 0; i < Math.Min(3, ips.Count) && server == null; i++) server = ConnectAny(ips[i], port, ConnectTimeoutMs);
            if (server == null)
            {
                if (!tunnel) AnyReply(cs, "502 Bad Gateway", "text/plain", "");
                return;
            }
            client.ReceiveTimeout = client.SendTimeout = 0;
            server.SetSocketOption(SocketOptionLevel.Socket, SocketOptionName.KeepAlive, true);
            client.Client.SetSocketOption(SocketOptionLevel.Socket, SocketOptionName.KeepAlive, true);
            NetworkStream ss = new NetworkStream(server, true);
            if (first != null) cs.Write(first, 0, firstLen);
            if (rest != null) { byte[] b = Encoding.GetEncoding(28591).GetBytes(rest); ss.Write(b, 0, b.Length); }
            CountConnection("Site", lan != null);
            first = null;
            Stopwatch life = Stopwatch.StartNew();
            Task<long> up = PumpAsync(cs, ss, server, client.Client);
            long down = await PumpAsync(ss, cs, client.Client, server).ConfigureAwait(false);
            if (!up.IsCompleted) await Task.WhenAny(up, Task.Delay(2000)).ConfigureAwait(false);
            // İlk cevaptan sonra sessizce kesilen bağlantı da engeldir (TLS 1.2 sertifikası). Sonraki denemede yöntem kullanılır.
            if (tls && used == Plain && down <= 0 && life.ElapsedMilliseconds < 3000 && up.IsCompleted && up.Result <= 0) RememberAny(SiteOf(host), Learned);
        }
        finally { try { if (server != null) server.Close(); } catch { } }
    }

    // ================= ping ölçümü =================
    // Gecikmenin nerede oluştuğunu bulur: modem, internet ya da hattın dolması. Hiçbir ayarı değiştirmez.
    static int[] PingMany(string ip, int count, int gapMs)
    {
        int[] ms = new int[count];
        using (Ping p = new Ping())
            for (int i = 0; i < count; i++)
            {
                try { PingReply r = p.Send(ip, 1000); ms[i] = r.Status == IPStatus.Success ? (int)r.RoundtripTime : -1; }
                catch { ms[i] = -1; }
                Thread.Sleep(gapMs);
            }
        return ms;
    }

    static int[] ConnectMany(string host, int count)
    {
        int[] ms = new int[count];
        string[] ips = Lookup(host, 1);
        for (int i = 0; i < count; i++)
        {
            ms[i] = -1;
            if (ips == null || ips.Length == 0) continue;
            Stopwatch sw = Stopwatch.StartNew();
            Socket s = ConnectWithTimeout(ips[0], 1500);
            if (s != null) { ms[i] = (int)sw.ElapsedMilliseconds; s.Close(); }
            Thread.Sleep(80);
        }
        return ms;
    }

    // ortanca, dalgalanma (en yavaş onda bir ile ortanca farkı), kayıp yüzdesi
    public static int[] PingSummary(int[] ms)
    {
        List<int> ok = new List<int>();
        foreach (int m in ms) if (m >= 0) ok.Add(m);
        if (ok.Count == 0) return new int[] { -1, 0, 100 };
        ok.Sort();
        int mid = ok[ok.Count / 2], slow = ok[Math.Min(ok.Count - 1, ok.Count * 9 / 10)];
        return new int[] { mid, slow - mid, (ms.Length - ok.Count) * 100 / ms.Length };
    }

    static string PingText(int[] s)
    {
        if (s[0] < 0) return "cevap yok";
        return s[0] + " ms" + (s[1] > 0 ? ", dalgalanma " + s[1] + " ms" : "") + (s[2] > 0 ? ", kayıp %" + s[2] : "");
    }

    static NetworkInterface GatewayCard(out string gateway)
    {
        gateway = null;
        try
        {
            IPAddress mine;
            using (Socket s = new Socket(AddressFamily.InterNetwork, SocketType.Dgram, ProtocolType.Udp))
            {
                s.Connect(IPAddress.Parse("1.1.1.1"), 53);
                mine = ((IPEndPoint)s.LocalEndPoint).Address;
            }
            foreach (NetworkInterface nic in NetworkInterface.GetAllNetworkInterfaces())
            {
                IPInterfaceProperties props = nic.GetIPProperties();
                bool match = false;
                foreach (UnicastIPAddressInformation u in props.UnicastAddresses) if (u.Address.Equals(mine)) match = true;
                if (!match) continue;
                foreach (GatewayIPAddressInformation g in props.GatewayAddresses)
                    if (g.Address.AddressFamily == AddressFamily.InterNetwork && !g.Address.Equals(IPAddress.Any)) gateway = g.Address.ToString();
                return nic;
            }
        }
        catch { }
        return null;
    }

    // Hat doluyken ping ne oluyor? En çok 5 saniye ve 40 MB indirir.
    static int[] PingUnderLoad(string ip)
    {
        bool stop = false; long total = 0;
        List<Thread> ts = new List<Thread>();
        for (int i = 0; i < 4; i++)
        {
            Thread t = new Thread(delegate ()
            {
                try
                {
                    HttpWebRequest q = (HttpWebRequest)WebRequest.Create("https://speed.cloudflare.com/__down?bytes=10000000");
                    q.Proxy = null; q.Timeout = 5000; q.ReadWriteTimeout = 3000; q.ConnectionGroupName = Guid.NewGuid().ToString();
                    using (WebResponse r = q.GetResponse())
                    using (Stream s = r.GetResponseStream())
                    {
                        byte[] b = new byte[65536]; int n;
                        while (!stop && (n = s.Read(b, 0, b.Length)) > 0) Interlocked.Add(ref total, n);
                        if (stop) q.Abort();
                    }
                }
                catch { }
            }, 256 * 1024);
            t.IsBackground = true; t.Start(); ts.Add(t);
        }
        Thread.Sleep(700);
        List<int> all = new List<int>();
        Stopwatch sw = Stopwatch.StartNew();
        while (sw.ElapsedMilliseconds < 4300)
        {
            bool live = false; foreach (Thread t in ts) live |= t.IsAlive;
            if (!live) break;
            all.Add(PingMany(ip, 1, 100)[0]);
        }
        stop = true;
        foreach (Thread t in ts) t.Join(1500);
        return total > 2000000 && all.Count >= 4 ? all.ToArray() : null;
    }

    // Roblox'un oyun bölgelerine gerçek ping. En yakın olanı döndürür.
    static readonly string[] RobloxRegions = { "Amsterdam|128.116.21.3", "Frankfurt|128.116.5.3", "Londra|128.116.31.3", "Paris|128.116.13.3" };
    static int NearestRegion(out string name)
    {
        int best = -1; string found = null;
        Thread[] ts = new Thread[RobloxRegions.Length];
        for (int i = 0; i < ts.Length; i++)
        {
            string[] r = RobloxRegions[i].Split('|');
            ts[i] = new Thread(delegate ()
            {
                int ms = PingSummary(PingMany(r[1], 10, 100))[0];
                lock (RobloxRegions) if (ms >= 0 && (best < 0 || ms < best)) { best = ms; found = r[0]; }
            });
            ts[i].IsBackground = true; ts[i].Start();
        }
        foreach (Thread t in ts) t.Join();
        name = found;
        return best;
    }

    // Windows'un seçili DNS'i bir adı kaç ms'de buluyor. Önbellekte olmayan adlarla, ortanca.
    static int SystemDnsTime()
    {
        List<int> all = new List<int>();
        foreach (string zone in new string[] { "google.com", "cloudflare.com", "microsoft.com", "wikipedia.org", "github.com" })
        {
            Stopwatch sw = Stopwatch.StartNew();
            try { Dns.GetHostAddresses("e" + Guid.NewGuid().ToString("N").Substring(0, 10) + "." + zone); } catch { }
            all.Add((int)sw.ElapsedMilliseconds);
        }
        all.Sort();
        return all[all.Count / 2];
    }

    public static int PingTest(string logPath)
    {
        Init("auto", logPath);
        LogPath = null;
        Out("# Ping ölçümü");
        string gateway;
        NetworkInterface nic = GatewayCard(out gateway);
        bool wifi = nic != null && nic.NetworkInterfaceType == NetworkInterfaceType.Wireless80211;
        int[] home = null, net = null, discord = null, roblox = null;
        int region = -1, dns = -1; string regionName = null;
        Thread[] ts = {
            new Thread(delegate () { if (gateway != null) home = PingMany(gateway, 30, 100); }),
            new Thread(delegate () { net = PingMany("1.1.1.1", 30, 100); }),
            new Thread(delegate () { discord = ConnectMany("gateway.discord.gg", 12); }),
            new Thread(delegate () { roblox = ConnectMany("www.roblox.com", 12); }),
            new Thread(delegate () { region = NearestRegion(out regionName); }),
            new Thread(delegate () { dns = SystemDnsTime(); })
        };
        foreach (Thread t in ts) { t.IsBackground = true; t.Start(); }
        foreach (Thread t in ts) t.Join();
        int[] h = PingSummary(home ?? new int[] { -1 }), n1 = PingSummary(net), d = PingSummary(discord), r = PingSummary(roblox);
        if (gateway != null && h[0] >= 0) Out((h[0] > 15 || h[1] > 20 || h[2] > 0 ? "[!] " : "[+] ") + "Modem (" + (wifi ? "Wi-Fi" : "kablo") + "): " + PingText(h));
        else Out("[i] Modem: cevap vermiyor, bazı modemler ping'e kapalıdır");
        Out((n1[0] < 0 || n1[0] > 60 || n1[1] > 25 || n1[2] > 2 ? "[!] " : "[+] ") + "İnternet (Cloudflare): " + PingText(n1));
        Out((d[0] < 0 ? "[!] " : "[+] ") + "Discord sunucusu: " + PingText(d));
        Out((r[0] < 0 ? "[!] " : "[+] ") + "Roblox sitesi: " + PingText(r));
        if (region >= 0) Out("[+] En yakın Roblox oyun bölgesi: " + regionName + " · " + region + " ms");
        Out((dns > 250 ? "[!] " : "[+] ") + "DNS (site adresi bulma): " + dns + " ms");
        int[] load = n1[0] < 0 ? null : PingUnderLoad("1.1.1.1");
        int[] l = load == null ? null : PingSummary(load);
        int rise = l == null || l[0] < 0 ? -1 : l[0] - n1[0];
        if (l == null) Out("[i] İndirme sırasında: ölçülemedi");
        else Out((rise > 30 || l[0] < 0 || l[2] > 5 ? "[!] " : "[+] ") + "İndirme sırasında: " + PingText(l));
        Out("# Ne yapmalısın?");
        bool any = false;
        if (wifi && h[0] >= 0 && (h[0] > 15 || h[1] > 20 || h[2] > 0))
        { any = true; Out("[!] Gecikme evde, Wi-Fi'da oluşuyor. En iyisi kablo. Olmuyorsa 5 GHz ağa geç, modeme yaklaş ve Ayarlar > Genel'deki Wi-Fi ayarını dene."); }
        else if (h[0] >= 0 && (h[0] > 10 || h[2] > 0)) { any = true; Out("[!] Modemle aranda gecikme var. Kabloyu ve modemin portunu değiştirip yeniden ölç."); }
        if (rise > 30) { any = true; Out("[!] Hat dolunca ping " + rise + " ms yükseliyor. Oyun oynarken indirmeleri ve yüklemeleri durdur. Modemde QoS ya da Akıllı Kuyruk (SQM) varsa aç."); }
        if (l != null && l[2] > 5 && !(n1[2] > 2)) { any = true; Out("[!] İndirme sırasında paket kaybı var (%" + l[2] + "). Hat dolunca zorlanıyor: oyun oynarken indirmeleri ve yüklemeleri durdur. Modemde QoS ya da Akıllı Kuyruk (SQM) varsa aç."); }
        if (n1[2] > 2 && !(h[2] > 0)) { any = true; Out("[!] Paketler modemden sonra kayboluyor. Modemi yeniden başlat, sürerse bu sonucu operatörüne göster."); }
        else if (n1[0] > 60 && !(h[0] > 15)) { any = true; Out("[!] Gecikme operatör hattında. Modemi yeniden başlatmak bazen daha iyi bir yol verir."); }
        if (dns > 250) { any = true; Out("[!] Siteler yavaş açılıyorsa nedeni DNS olabilir. Ayarlar > DNS'te Cloudflare açıksa Otomatik DNS'e dön ve yeniden ölç."); }
        if (!any) Out("[+] Hattın iyi görünüyor. Oyunda ping hâlâ yüksekse oyunun sunucusu uzaktadır.");
        Out("[i] EMYDPI oyun trafiğine dokunmaz, bu yüzden oyun sunucusuna olan uzaklığını da değiştiremez.");
        Out("SONUC:" + (any ? "sorun" : "iyi"));
        return 0;
    }

    // ================= ev modu: uyanık kalma ve adres takibi =================
    public static bool KeepAwake = true;
    static long lastLanUse;
    static string LanAddressPath;
    [DllImport("kernel32.dll")] static extern uint SetThreadExecutionState(uint flags);
    [StructLayout(LayoutKind.Sequential)] struct PowerInfo { public byte Ac, Flag, Percent, Saver; public int Life, FullLife; }
    [DllImport("kernel32.dll")] static extern bool GetSystemPowerStatus(out PowerInfo info);

    // Bir cihaz son 10 dakikada bu bilgisayarı kullandıysa uyku ertelenir. Pildeyken ertelenmez. Ekran yine kapanır.
    static bool ShouldStayAwake(DateTime now)
    {
        if (!LanShare || !KeepAwake || now.Ticks - Interlocked.Read(ref lastLanUse) > 10 * TimeSpan.TicksPerMinute) return false;
        PowerInfo p;
        return !GetSystemPowerStatus(out p) || p.Ac != 0;
    }

    static void WatchLanAddress()
    {
        if (LanAddressPath == null) return;
        List<string> now = new List<string>();
        foreach (LanPoint p in LanPoints) now.Add(p.Address.ToString());
        if (now.Count == 0) return;
        string[] old = ReadLines(LanAddressPath).ToArray();
        if (string.Join(",", old) == string.Join(",", now.ToArray())) return;
        bool kept = old.Length == 0;
        foreach (string a in old) if (now.Contains(a)) kept = true;
        try { File.WriteAllLines(LanAddressPath, now.ToArray()); } catch { }
        if (kept) return;
        Log("[!] Ev modu: bu bilgisayarın adresi değişti (" + old[0] + " yerine " + now[0] + "). Cihazlarda yeni adresi yaz.");
        Interlocked.Exchange(ref lastEvent, 0);
        WriteEvent("adres", "Bu bilgisayarın adresi " + now[0] + " oldu. Ev Modunu kullanan cihazlarda DNS'i buna çevir.");
    }

    // ================= sayfa okuma =================
    // Bir sayfayı seçilen yöntemle, sertifikasını doğrulayarak okur. Çerez göndermez.
    static byte[] Fetch(string host, string path, string strategy, int maxBytes, out int status, out string location)
    {
        status = 0; location = null;
        string[] ips = Lookup(host, 1);
        if (ips == null || ips.Length == 0) return null;
        for (int turn = 0; turn < 2; turn++)
        {
            Socket s = ConnectWithTimeout(ips[turn % ips.Length], ConnectTimeoutMs);
            if (s == null) continue;
            Stream tls = null;
            try
            {
                s.ReceiveTimeout = s.SendTimeout = 8000;
                HelloStream hello = new HelloStream(s, strategy);
                if (turn == 0) tls = OpenTls13(hello, host);
                else
                {
                    SslStream ssl = new SslStream(hello);
                    tls = ssl;
                    ssl.AuthenticateAsClient(host, null, ProbeProtocols, false);
                }
                byte[] req = Encoding.ASCII.GetBytes("GET " + path + " HTTP/1.1\r\nHost: " + host +
                    "\r\nUser-Agent: Mozilla/5.0 (Windows NT 10.0; Win64; x64)\r\nAccept: text/html,application/json,*/*\r\nAccept-Encoding: identity\r\nConnection: close\r\n\r\n");
                tls.Write(req, 0, req.Length); tls.Flush();
                string first = ReadHttpLine(tls, 4096);
                if (first == null || !first.StartsWith("HTTP/1.")) continue;
                string[] parts = first.Split(' ');
                if (parts.Length < 2 || !int.TryParse(parts[1], out status)) continue;
                long length = -1; bool chunked = false;
                for (int i = 0; i < 200; i++)
                {
                    string line = ReadHttpLine(tls, 16384);
                    if (string.IsNullOrEmpty(line)) break;
                    int colon = line.IndexOf(':');
                    if (colon <= 0) continue;
                    string k = line.Substring(0, colon).Trim().ToLowerInvariant(), v = line.Substring(colon + 1).Trim();
                    if (k == "content-length") long.TryParse(v, out length);
                    else if (k == "transfer-encoding" && v.ToLowerInvariant().Contains("chunked")) chunked = true;
                    else if (k == "location") location = v;
                }
                return chunked ? ReadChunkedBody(tls, maxBytes) : ReadBoundedBody(tls, length, maxBytes);
            }
            catch { }
            finally { try { if (tls != null) tls.Dispose(); } catch { } try { s.Close(); } catch { } }
        }
        return null;
    }

    // ================= sitenin yardımcı adresleri =================
    // Her sitede bulunan ve engelli olmayan genel servisler: denetlenmez, önerilmez.
    static readonly string[] CommonHosts = {
        "google.com", "gstatic.com", "googleapis.com", "googletagmanager.com", "google-analytics.com", "googlesyndication.com", "doubleclick.net",
        "youtube.com", "ytimg.com", "facebook.com", "facebook.net", "instagram.com", "twitter.com", "x.com", "linkedin.com", "tiktok.com",
        "w3.org", "schema.org", "ogp.me", "cloudflareinsights.com", "cloudflare.com", "jsdelivr.net", "unpkg.com", "jquery.com", "apple.com",
        "microsoft.com", "bing.com", "github.com", "gravatar.com", "sentry.io", "hotjar.com", "yandex.ru", "whatsapp.com"
    };

    public static List<string> FindHosts(string site, string html)
    {
        Dictionary<string, int> count = new Dictionary<string, int>();
        foreach (System.Text.RegularExpressions.Match m in System.Text.RegularExpressions.Regex.Matches(
            html ?? "", @"(?:https?:)?\\?/\\?/([A-Za-z0-9](?:[A-Za-z0-9.-]{1,251})[A-Za-z0-9])(?=[/""'\\?#:)\s<]|$)"))
        {
            string h = m.Groups[1].Value.ToLowerInvariant();
            if (!IsValidSiteName(h) || h == site || h.EndsWith("." + site)) continue;
            bool common = false;
            foreach (string c in CommonHosts) if (h == c || h.EndsWith("." + c)) common = true;
            if (common) continue;
            int n; count.TryGetValue(h, out n); count[h] = n + 1;
        }
        List<string> hosts = new List<string>(count.Keys);
        hosts.Sort(delegate (string a, string b) { int c = count[b].CompareTo(count[a]); return c != 0 ? c : string.CompareOrdinal(a, b); });
        if (hosts.Count > 24) hosts.RemoveRange(24, hosts.Count - 24);
        return hosts;
    }

    // Son satır "SONUC:<ad>,<ad>" olur: engelli olan ve EMYDPI'nin açabildiği yardımcı adresler.
    public static int RelatedSites(string logPath, string site)
    {
        Init("auto", logPath);
        LogPath = null;
        string host = (site ?? "").Trim().ToLowerInvariant();
        if (!IsValidSiteName(host)) { Out("[!] Geçerli bir site adı değil. Örnek: ornek.com"); Out("SONUC:"); return 2; }
        Out("# " + host + " yardımcı adresleri");
        string at = host, path = "/", method = null;
        byte[] page = null;
        for (int hop = 0; hop < 4; hop++)
        {
            string[] ips = Lookup(at, 1);
            if (ips == null || ips.Length == 0)
            {
                if (hop == 0 && !at.StartsWith("www.")) { at = "www." + at; continue; }
                Out("[!] Bu adın adresi bulunamadı."); Out("SONUC:"); return 5;
            }
            method = "plain";
            if (Probe(at, ips[0], "plain") < 0)
            {
                int best = PickBest(ProbeAll(at, ips[0], Strategies), at, ips[0]);
                if (best < 0) { Out("[!] Site şu an açılamıyor, yardımcı adresleri okunamadı."); Out("SONUC:"); return 6; }
                method = Strategies[best];
            }
            int status; string location;
            page = Fetch(at, path, method, 3 * 1024 * 1024, out status, out location);
            Uri to;
            if (status < 300 || status > 399 || location == null || !Uri.TryCreate(new Uri("https://" + at + path), location, out to)) break;
            // Yönlendirme yalnızca sitenin kendi adları içinde izlenir.
            if (to.Host != host && !to.Host.EndsWith("." + host)) break;
            at = to.Host; path = to.PathAndQuery;
        }
        if (page == null || page.Length == 0) { Out("[!] Sitenin ana sayfası okunamadı."); Out("SONUC:"); return 6; }
        List<string> hosts = FindHosts(host, Encoding.UTF8.GetString(page));
        if (hosts.Count == 0) { Out("[+] Bu sitenin ayrı adresi yok. Siteyi eklemen yeterli."); Out("SONUC:"); return 0; }
        Out("[i] " + hosts.Count + " yardımcı adres bulundu, deneniyor.");
        int[] state = new int[hosts.Count];      // 0 açık, 1 engelli ve açılabiliyor, 2 ulaşılamıyor
        Thread[] ts = new Thread[hosts.Count];
        for (int i = 0; i < hosts.Count; i++)
        {
            int k = i;
            ts[i] = new Thread(delegate ()
            {
                string[] ips = Lookup(hosts[k], 1);
                if (ips == null || ips.Length == 0) { state[k] = 2; return; }
                int plain = Probe(hosts[k], ips[0], "plain");
                if (plain >= 0) return;
                state[k] = 2;
                if (plain == -2) return;
                foreach (string m in new string[] { Strategies[Learned], "splitsni", "tlsrec", "split2", "disordersni" })
                    if (Probe(hosts[k], ips[0], m) >= 0) { state[k] = 1; return; }
            }, 256 * 1024);
            ts[i].IsBackground = true; ts[i].Start();
        }
        foreach (Thread t in ts) t.Join();
        List<string> need = new List<string>();
        int open = 0;
        for (int i = 0; i < hosts.Count; i++) { if (state[i] == 1) need.Add(hosts[i]); else if (state[i] == 0) open++; }
        foreach (string h in need) Out("[+] " + h + " engelli, EMYDPI açabiliyor.");
        if (open > 0) Out("[i] " + open + " adres zaten açık, eklenmesi gerekmiyor.");
        if (need.Count == 0) Out("[+] Eklenmesi gereken başka adres yok.");
        Out("SONUC:" + string.Join(",", need.ToArray()));
        return 0;
    }

    // ================= Discord ses kontrolü =================
    // Discord'un ses sunucuları listesini alır ve her bölgeye küçük bir UDP paketi gönderir. Hesap gerekmez.
    // Son satır: SONUC:ok | far | blocked | noudp | nolist
    static int UdpPing(string ip, int port, byte[] packet, Func<byte[], int, bool> valid)
    {
        try
        {
            using (Socket s = new Socket(AddressFamily.InterNetwork, SocketType.Dgram, ProtocolType.Udp))
            {
                s.ReceiveTimeout = 1200;
                s.Connect(IPAddress.Parse(ip), port);
                Stopwatch sw = Stopwatch.StartNew();
                s.Send(packet);
                byte[] b = new byte[512];
                int n = s.Receive(b);
                return valid(b, n) ? (int)sw.ElapsedMilliseconds : -1;
            }
        }
        catch { return -1; }
    }
    public static int VoicePing(string ip, int port, int id)
    {
        byte[] p = { 0x13, 0x37, 0xca, 0xfe, (byte)id, 0, 0, 0 };
        return UdpPing(ip, port, p, delegate (byte[] b, int n) { return n >= 8 && b[0] == 0x13 && b[1] == 0x37 && b[4] == (byte)id; });
    }
    static bool StunWorks()
    {
        foreach (string server in new string[] { "stun.cloudflare.com:3478", "stun.l.google.com:19302" })
        {
            string[] f = server.Split(':');
            string[] ips = Lookup(f[0], 1);
            if (ips == null || ips.Length == 0) continue;
            byte[] p = new byte[20];
            p[1] = 1; p[4] = 0x21; p[5] = 0x12; p[6] = 0xa4; p[7] = 0x42;
            for (int i = 8; i < 20; i++) p[i] = (byte)(i * 11);
            for (int t = 0; t < 2; t++)
                if (UdpPing(ips[0], int.Parse(f[1]), p, delegate (byte[] b, int n) { return n >= 20 && b[0] == 1 && b[1] == 1; }) >= 0) return true;
        }
        return false;
    }
    // [{"region":"bucharest","ips":["..."]}, ...]
    public static List<KeyValuePair<string, string[]>> ParseVoiceRegions(string json)
    {
        List<KeyValuePair<string, string[]>> list = new List<KeyValuePair<string, string[]>>();
        foreach (System.Text.RegularExpressions.Match m in System.Text.RegularExpressions.Regex.Matches(
            json ?? "", "\"region\"\\s*:\\s*\"([a-z0-9-]{2,40})\"\\s*,\\s*\"ips\"\\s*:\\s*\\[([^\\]]*)\\]"))
        {
            List<string> ips = new List<string>();
            foreach (string raw in m.Groups[2].Value.Split(','))
            {
                IPAddress a;
                if (IPAddress.TryParse(raw.Trim().Trim('"'), out a) && a.AddressFamily == AddressFamily.InterNetwork) ips.Add(a.ToString());
            }
            if (ips.Count > 0 && list.Count < 8) list.Add(new KeyValuePair<string, string[]>(m.Groups[1].Value, ips.ToArray()));
        }
        return list;
    }
    public static int VoiceCheck(string logPath)
    {
        Init("auto", logPath);
        LogPath = null;
        Out("# Discord ses kontrolü");
        List<string> tries = new List<string> { Strategies[Learned] };
        foreach (string s in new string[] { "splitsni", "tlsrec", "oob2", "disordersni", "plain" }) if (!tries.Contains(s)) tries.Add(s);
        List<KeyValuePair<string, string[]>> regions = new List<KeyValuePair<string, string[]>>();
        foreach (string s in tries)
        {
            int status; string location;
            byte[] body = Fetch("latency.discord.media", "/rtc", s, 256 * 1024, out status, out location);
            if (body == null || status != 200) continue;
            regions = ParseVoiceRegions(Encoding.UTF8.GetString(body));
            if (regions.Count > 0) break;
        }
        if (regions.Count == 0)
        {
            bool udp = StunWorks();
            Out("[!] Discord'un ses sunucusu listesi alınamadı.");
            Out(udp ? "[i] Ses için gereken UDP bağlantısı bu ağda çalışıyor." : "[!] Ses için gereken UDP bağlantısı bu ağda kapalı görünüyor.");
            Out("# Sonuç");
            Out("[i] Önce Discord'un kendisinin açıldığından emin ol, sonra yeniden dene.");
            Out("SONUC:nolist"); return 6;
        }
        // Listedeki her adres cevap vermeyebilir: önce cevap veren biri bulunur, kayıp yalnızca onda ölçülür.
        const int perRegion = 8;
        int[,] ms = new int[regions.Count, perRegion];
        List<Thread> ts = new List<Thread>();
        for (int r = 0; r < regions.Count; r++)
        {
            int rr = r;
            string[] ips = regions[r].Value;
            Thread t = new Thread(delegate ()
            {
                for (int i = 0; i < perRegion; i++) ms[rr, i] = -1;
                string live = null;
                for (int k = 0; k < Math.Min(10, ips.Length * 2) && live == null; k++)
                    if (VoicePing(ips[k % ips.Length], 50001, 1) >= 0) live = ips[k % ips.Length];
                if (live == null) return;
                for (int i = 0; i < perRegion; i++) { ms[rr, i] = VoicePing(live, 50001, i + 2); Thread.Sleep(60); }
            }, 128 * 1024);
            t.IsBackground = true; t.Start(); ts.Add(t);
        }
        foreach (Thread t in ts) t.Join();
        int reached = 0, bestMs = int.MaxValue, lost = 0, sent = 0;
        for (int r = 0; r < regions.Count; r++)
        {
            List<int> ok = new List<int>();
            for (int i = 0; i < perRegion; i++) if (ms[r, i] >= 0) ok.Add(ms[r, i]);
            ok.Sort();
            string name = regions[r].Key;
            if (ok.Count == 0) { Out("[!] " + name + ": cevap yok"); continue; }
            reached++; sent += perRegion; lost += perRegion - ok.Count;
            bestMs = Math.Min(bestMs, ok[ok.Count / 2]);
            Out("[+] " + name + ": " + ok[ok.Count / 2] + " ms" + (ok.Count < perRegion ? ", " + (perRegion - ok.Count) + " paket kayıp" : ""));
        }
        Out("# Sonuç");
        if (reached > 0)
        {
            Out("[+] Discord ses sunucularına ulaşılıyor.");
            if (lost * 5 > sent) Out("[!] Paketlerin bir kısmı kayboluyor. Ses kesik gelebilir. Kablolu bağlantı ya da modeme yakın olmak yardımcı olur.");
            else if (bestMs > 150) Out("[i] En yakın bölge bile " + bestMs + " ms. Ses gecikmeli gelebilir.");
            Out("[i] Yine de ses kanalında takılıyorsan Discord'da Ayarlar > Ses ve Görüntü bölümünden \"Hizmet Kalitesi Yüksek Paket Önceliği\"ni kapat, sonra sunucunun ses bölgesini değiştirmeyi dene.");
            Out("SONUC:" + (lost * 5 > sent || bestMs > 150 ? "far" : "ok")); return 0;
        }
        if (StunWorks())
        {
            Out("[!] UDP çalışıyor ama Discord'un ses sunucuları cevap vermiyor. Ses adresleri bu hatta engelli olabilir.");
            Out("[i] EMYDPI ses paketlerini değiştirmez, bu engeli açamaz. Mesajlar ve aramalar dışındaki her şey çalışmaya devam eder.");
            Out("SONUC:blocked"); return 6;
        }
        Out("[!] Bu ağ ses için gereken UDP bağlantısına izin vermiyor. Okul, iş yeri ağları, bazı VPN'ler ve güvenlik duvarları bunu kapatır.");
        Out("[i] VPN'in varsa kapatıp yeniden dene ya da telefonunun internetiyle karşılaştır.");
        Out("SONUC:noudp"); return 6;
    }

    // Testte çalışan ilk yöntem yerine en hızlısını seç: en iyi dördü iki kez daha ölçülür, ortancası karşılaştırılır.
    static int PickFastest(int[] ms, string host, string ip)
    {
        List<int> ok = new List<int>();
        for (int i = 0; i < ms.Length; i++) if (ms[i] >= 0) ok.Add(i);
        ok.Sort(delegate (int x, int y) { int c = StrategyScore(x, ms[x]).CompareTo(StrategyScore(y, ms[y])); return c != 0 ? c : x.CompareTo(y); });
        if (ok.Count < 2) return PickBest(ms, host, ip);
        if (ok.Count > 4) ok.RemoveRange(4, ok.Count - 4);
        string[] names = new string[ok.Count];
        for (int i = 0; i < names.Length; i++) names[i] = Strategies[ok[i]];
        int[] a = ProbeAll(host, ip, names), b = ProbeAll(host, ip, names);
        int best = -1, bestScore = int.MaxValue;
        for (int i = 0; i < names.Length; i++)
        {
            if (a[i] < 0 || b[i] < 0) continue;       // üç denemede de geçmeyen yöntem seçilmez
            int[] three = { ms[ok[i]], a[i], b[i] };
            Array.Sort(three);
            int score = StrategyScore(ok[i], three[1]);
            ms[ok[i]] = three[1];
            if (score < bestScore) { bestScore = score; best = ok[i]; }
        }
        return best >= 0 ? best : PickBest(ms, host, ip);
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

    // Kullanıcı bildirimlerinden bilinen durum. Yöntem seçimini etkilemez, yalnızca bilgi verir.
    public static string OperatorNote(string isp)
    {
        if (isp == null) return null;
        System.Text.RegularExpressions.Match m = System.Text.RegularExpressions.Regex.Match(isp, @"AS(\d+)");
        if (!m.Success) return null;
        switch (m.Groups[1].Value)
        {
            case "9121": return "Operatör notu: Türk Telekom hattında kullanıcılar çalıştığını bildirdi.";
            case "34984": return "Operatör notu: Superonline hattında denendi, çalışıyor.";
            case "15924":
            case "8386": return "Operatör notu: Vodafone Net'te kullanıcılar çalıştığını bildirdi. Discord güncellemede takılırsa güncelleme köprüsünü açık tut.";
            case "15897": return "Operatör notu: Vodafone mobil hattı için henüz yeterli sonuç yok. Raporunu paylaşırsan yardımcı olur.";
            case "16135": return "Operatör notu: Turkcell mobil hattında bilinen bir sorun var, henüz çözülemedi. Raporunu paylaşırsan yardımcı olur.";
        }
        return null;
    }

    // Bir sitenin neden açılmadığını ölçer. Son satır "SONUC:<kod>" olur:
    // open: engelli değil · fixable: adından engelli, açılabilir · dns: operatör DNS'i yanlış adres veriyor, açılabilir
    // ip: sunucuya ulaşılamıyor · hard: engel aşılamadı · nodns: adres bulunamadı · builtin: hazır servis · invalid
    public static int CheckSite(string logPath, string site)
    {
        Init("auto", logPath);
        LogPath = null;
        string host = (site ?? "").Trim().ToLowerInvariant();
        foreach (string a in AllowedSuffixes)
            if (host == a || host.EndsWith("." + a))
            {
                Out("[i] " + host + " hazır servislerden birine ait. Durum sayfasından o servisi açman yeterli.");
                Out("SONUC:builtin"); return 0;
            }
        if (!IsValidSiteName(host))
        {
            Out("[!] Geçerli bir site adı değil. Örnek: ornek.com");
            Out("SONUC:invalid"); return 2;
        }
        Out("# " + host + " denetimi");
        string[] ips = Lookup(host, 1);      // Resolve değil: o, cevap gelmezse Discord'un adreslerine düşer
        if ((ips == null || ips.Length == 0) && !host.StartsWith("www."))
        {
            string[] alt = Lookup("www." + host, 1);
            if (alt != null && alt.Length > 0) { ips = alt; host = "www." + host; }
        }
        if (ips == null || ips.Length == 0)
        {
            Out("[!] Bu adın adresi bulunamadı. Adı yanlış yazmış olabilirsin ya da internet bağlantın yok.");
            Out("SONUC:nodns"); return 5;
        }
        Out("[+] Sitenin adresi bulundu.");

        // Operatörün DNS'i ne diyor? EMYDPI'nin kendi yönlendirmesi (127.x) sayılmaz.
        bool dnsWrong = false;
        try
        {
            List<string> sys = new List<string>();
            foreach (IPAddress a in Dns.GetHostAddresses(host))
                if (a.AddressFamily == AddressFamily.InterNetwork && !IPAddress.IsLoopback(a)) sys.Add(a.ToString());
            if (sys.Count > 0 && Array.IndexOf(ips, sys[0]) < 0 && Probe(host, sys[0], "plain") < 0) dnsWrong = true;
        }
        catch { dnsWrong = true; }

        int plain = -2;
        string ip = ips[0];
        for (int i = 0; i < Math.Min(2, ips.Length) && plain == -2; i++) { ip = ips[i]; plain = Probe(host, ip, "plain"); }
        if (plain >= 0)
        {
            if (dnsWrong)
            {
                Out("[i] Operatörünün DNS'i bu site için yanlış adres veriyor ya da hiç cevap vermiyor.");
                Out("[+] Doğru adresle site açılıyor (" + plain + " ms).");
                Out("# Sonuç");
                Out("[+] EMYDPI bu siteyi açabilir. Ekle'ye bas.");
                Out("SONUC:dns"); return 0;
            }
            Out("[+] Site bu hatta engelli görünmüyor (" + plain + " ms).");
            Out("# Sonuç");
            Out("[i] Eklemen gerekmiyor. Açılmıyorsa sorun tarayıcıda ya da sitenin kendisinde olabilir.");
            Out("SONUC:open"); return 0;
        }
        if (plain == -2)
        {
            Out("[!] Sitenin sunucusuna hiç ulaşılamıyor.");
            Out("# Sonuç");
            Out("[!] Site kapalı olabilir ya da adresi (IP) engellenmiş olabilir. EMYDPI bu tür engeli açamaz, eklemek işe yaramaz.");
            Out("SONUC:ip"); return 6;
        }
        Out("[i] Doğrudan bağlantı kesiliyor. Yöntemler deneniyor.");
        int[] ms = ProbeAll(host, ip, Strategies);
        int best = PickBest(ms, host, ip);
        bool tls13 = false;
        if (best < 0 && !SupportsTls13)
        {
            ms = ProbeAllTls13(host, ip, Strategies);
            best = PickBestTls13(ms, host, ip);
            tls13 = best >= 0;
        }
        Out("# Sonuç");
        if (best >= 0)
        {
            Out("[+] Site adından engellenmiş ve EMYDPI açabiliyor (" + Strategies[best] + (tls13 ? ", TLS 1.3" : "") + " · " + ms[best] + " ms). Ekle'ye bas.");
            Out("SONUC:fixable"); return 0;
        }
        Out("[!] Bağlantı kesiliyor ama hiçbir yöntem geçemedi. Site düzgün cevap vermiyor olabilir ya da engel EMYDPI'nin aşamadığı türden.");
        Out("SONUC:hard"); return 6;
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
            int local = ProbeWithProtocol(host, MainIp, "plain", protocol);
            rows.Add(label + " HEAD · doğrudan test (" + Strategies[Learned] + ", adres 1): " + ResultText(direct)
                + " · yerel proxy: " + ResultText(local));
        }
        if (!SupportsTls13)
        {
            int direct13 = ProbeTls13(host, ips[0], Strategies[Learned]);
            int local13 = ProbeTls13(host, MainIp, "plain");
            rows.Add("TLS 1.3 HEAD · doğrudan test (" + Strategies[Learned] + ", adres 1): "
                + ResultText(direct13) + " · yerel proxy: " + ResultText(local13));
        }
        return rows.ToArray();
    }

    static int DiagnoseService(string host, List<string> hosts, ref int preferred)
    {
        Out("# " + ServiceOf(host) + " bağlantı kontrolü");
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
            best = PickFastest(ms, host, ips[a]);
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
        if (best < 0)
        {
            Out("# Sonuç");
            Out("[!] Hiçbir yöntem bu hatta geçemedi. Raporu kopyalayıp GitHub'da bize gönder, hattın için yöntem ekleyelim.");
            return 6;
        }

        Out(useTls13
            ? "# TLS 1.3 erişim testleri (" + Strategies[best] + " ile)"
            : "# HTTPS erişim testleri (" + Strategies[best] + " ile)");
        int bad = 0;
        foreach (string h in hosts)
        {
            string[] hi = Resolve(h);
            if (hi != null && hi.Length == 0) hi = null;
            string used = Strategies[best];
            int r = hi == null ? -2 : (useTls13 ? ProbeTls13(h, hi[0], used) : Probe(h, hi[0], used));
            if (r < 0 && hi != null && hi.Length > 1)
                r = useTls13 ? ProbeTls13(h, hi[hi.Length - 1], used) : Probe(h, hi[hi.Length - 1], used);
            string note = "";
            if (r < 0 && hi != null && used.Contains("oob"))
            {
                foreach (string fb in new string[] { "splitsni", "split2", "tlsrec", "tlsrecmid", "tlsrec2", "splitdis", "disordertls", "disordersni", "disorder", "recfrag", "multi", "frag", "plain" })
                {
                    int rf = useTls13 ? ProbeTls13(h, hi[0], fb) : Probe(h, hi[0], fb);
                    if (rf >= 0) { r = rf; note = " (" + fb + ")"; break; }
                }
            }
            if (r < 0) bad++;
            Out((r >= 0 ? "[+] " : "[!] ") + ServiceOf(h) + " · " + h + ": " + ResultText(r) + note);
        }
        if (bad == 0)
        {
            if (preferred < 0) preferred = best;
            Out("[+] " + ServiceOf(host) + (useTls13 ? " TLS 1.3" : " HTTPS") + " testleri geçti. Yöntem: " + Strategies[best]);
        }
        else Out("[!] " + ServiceOf(host) + " · " + bad + " adrese bağlanılamadı.");
        return bad == 0 ? 0 : 6;
    }

    public static int Diagnose(string logPath, string services)
    {
        Init("auto", logPath);
        LogPath = null;      // test satırları bağlantı geçmişine karışmasın
        bool discord = services.Contains("Discord"), roblox = services.Contains("Roblox");
        bool wattpad = services.Contains("Wattpad");
        if (!discord && !roblox && !wattpad) discord = roblox = true;
        string host = discord ? "discord.com" : roblox ? "www.roblox.com" : "www.wattpad.com";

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
        netKey = FindNetKey(); netAsn = AsnOf(isp); LoadRecipe(netAsn);
        string ispNote = OperatorNote(isp);
        if (ispNote != null) Out("[i] " + ispNote);
        if (dnsOk > 0 && cfOk == 0) Out("[i] Cloudflare DNS bu hatta kapalı. Sorun değil, yedek DNS kullanılıyor.");

        int preferred = -1, failed = 0;
        if (discord && DiagnoseService("discord.com", new List<string> {
            "discord.com", "updates.discord.com", "stable.dl2.discordapp.net",
            "gateway.discord.gg", "cdn.discordapp.com", "media.discordapp.net" }, ref preferred) != 0) failed++;
        if (roblox && DiagnoseService("www.roblox.com", new List<string> {
            "www.roblox.com", "auth.roblox.com", "gamejoin.roblox.com" }, ref preferred) != 0) failed++;
        if (wattpad && DiagnoseService("www.wattpad.com", new List<string> {
            "www.wattpad.com", "api.wattpad.com", "img.wattpad.com" }, ref preferred) != 0) failed++;
        Out("# Sonuç");
        Out("[i] Yöntemlerdeki ms, TCP/TLS ve HTTPS yanıt süresidir. Oyun veya sesli sohbet pingi ayrıca ölçülür.");
        if (preferred >= 0) SaveLearned(preferred);
        if (failed == 0) Out("[+] Seçili servislerin HTTPS testleri geçti.");
        else Out("[!] " + failed + " serviste kontrol başarısız. Raporu paylaşarak tanıya yardımcı olabilirsin.");
        if (wattpad) Out("[i] Wattpad testi HTTP yanıtını gösterir. Oturum açma ve içerik ayrıca kontrol edilmelidir.");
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
