// EMYDPI Windows service and per-user notification icon.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.ServiceProcess;
using System.Threading;
using System.Windows.Forms;
using System.Reflection;

[assembly: AssemblyTitle("EMYDPI")]
[assembly: AssemblyProduct("EMYDPI")]
[assembly: AssemblyDescription("Discord, Roblox, Steam, Epic, Wattpad ve özel alan adları için yerel bağlantı hizmeti")]
[assembly: AssemblyCompany("github.com/yigitislamoglu/EMYDPI")]
[assembly: AssemblyCopyright("MIT License")]
[assembly: AssemblyVersion(EmyProxy.Version)]
[assembly: AssemblyFileVersion(EmyProxy.Version)]

public sealed class EmyServiceConfig
{
    public string Mode;
    public string Services;
    public string CustomDomains = "";
    public string CdnLinks = "";
    public string Dns = "auto";
    public bool Bridge = true;
    public bool OnlyProblems;

    static string Choice(Dictionary<string, string> values, string key, string fallback, params string[] allowed)
    {
        string value;
        if (!values.TryGetValue(key, out value)) return fallback;
        if (Array.IndexOf(allowed, value) < 0) throw new InvalidDataException("Geçersiz ayar: " + key);
        return value;
    }

    public static EmyServiceConfig Load(string path)
    {
        var values = new Dictionary<string, string>(StringComparer.Ordinal);
        foreach (string line in File.ReadAllLines(path))
        {
            int split = line.IndexOf('=');
            if (split <= 0) throw new InvalidDataException("Geçersiz hizmet ayarı.");
            string key = line.Substring(0, split), value = line.Substring(split + 1);
            if (Array.IndexOf(new string[] { "mode", "services", "dns", "bridge", "tray", "log", "custom", "cdn" }, key) < 0 || values.ContainsKey(key))
                throw new InvalidDataException("Geçersiz hizmet ayarı.");
            values.Add(key, value);
        }
        if (!values.ContainsKey("mode") || !EmyProxy.IsSupportedMode(values["mode"]) || !values.ContainsKey("services"))
            throw new InvalidDataException("Geçersiz yöntem veya servis.");
        var seen = new HashSet<string>(StringComparer.Ordinal);
        foreach (string service in values["services"].Split(','))
            if ((service != "Discord" && service != "Roblox" && service != "Steam" && service != "Epic" && service != "Wattpad") || !seen.Add(service))
                throw new InvalidDataException("Geçersiz servis seçimi.");
        string custom = "";
        if (values.TryGetValue("custom", out custom))
        {
            try { EmyProxy.ParseCustomDomains(custom); }
            catch (FormatException) { throw new InvalidDataException("Geçersiz özel alan adı."); }
        }
        string links;
        values.TryGetValue("cdn", out links);
        try { EmyProxy.ParseCdnLinks(custom, links); }
        catch (FormatException) { throw new InvalidDataException("Geçersiz CDN kaydı."); }
        Choice(values, "tray", "on", "on", "off");
        return new EmyServiceConfig {
            Mode = values["mode"], Services = values["services"], CustomDomains = custom ?? "", CdnLinks = links ?? "",
            Dns = Choice(values, "dns", "auto", "auto", "cloudflare", "google", "adguard", "quad9"),
            Bridge = Choice(values, "bridge", "on", "on", "off") == "on",
            OnlyProblems = Choice(values, "log", "normal", "normal", "problems") == "problems"
        };
    }
}

public sealed class EmyWindowsService : ServiceBase
{
    public const string NameOfService = "EMYDPIProxy";
    readonly ManualResetEvent ready = new ManualResetEvent(false);
    Thread worker;
    volatile bool stopping, started;
    Exception startupError;
    readonly string root = AppDomain.CurrentDomain.BaseDirectory;

    public EmyWindowsService()
    {
        ServiceName = NameOfService;
        CanStop = true;
        CanShutdown = true;
        AutoLog = false;
    }

    void Record(string message)
    {
        try { EmyProxy.Log("[!] Hizmet · " + message); } catch { }
    }

    protected override void OnStart(string[] args)
    {
        EmyServiceConfig config = EmyServiceConfig.Load(Path.Combine(root, "service.conf"));
        string log = Path.Combine(root, "Data", "emydpi.log");
        EmyProxy.SelectServices(config.Services, config.CustomDomains, config.CdnLinks);
        EmyProxy.PreferDns(config.Dns);
        EmyProxy.OnlyProblems = config.OnlyProblems;
        if (!config.Bridge) EmyProxy.UpdateBridgePort = 0;
        worker = new Thread(delegate()
        {
            try
            {
                EmyProxy.RunWithReady(443, config.Mode, log, "127.53.53.53", delegate { started = true; ready.Set(); });
                if (!stopping) throw new IOException("Proxy beklenmedik şekilde durdu.");
            }
            catch (Exception e)
            {
                startupError = e;
                Record(e.Message);
                ready.Set();
                // Çalışan hizmet beklenmedik şekilde kesilirse SCM kurtarma ayarını uygular.
                if (started && !stopping) Environment.Exit(1);
            }
        });
        worker.IsBackground = true;
        worker.Start();
        if (!ready.WaitOne(20000) || startupError != null || !started)
        {
            stopping = true;
            EmyProxy.Stop();
            throw new InvalidOperationException("Proxy başlatılamadı.", startupError);
        }
    }

    protected override void OnStop()
    {
        stopping = true;
        EmyProxy.Stop();
        if (worker != null) worker.Join(5000);
    }

    protected override void OnShutdown() { OnStop(); }

    [STAThread]
    public static int Main(string[] args)
    {
        if (args.Length == 2 && args[0] == "--check-config")
        {
            try { EmyServiceConfig.Load(args[1]); return 0; } catch { return 2; }
        }
        if (args.Length == 1 && args[0] == "--tray") { RunTray(); return 0; }
        // Bağlantı testi: emydpi.ps1 çıktıyı okur.
        if (args.Length == 3 && args[0] == "--diagnose")
        {
            UseUtf8Output();
            EmyServiceConfig config = EmyServiceConfig.Load(Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "service.conf"));
            return EmyProxy.Diagnose(args[2], args[1], config.CustomDomains);
        }
        if (args.Length == 1 && args[0] == "--update-tls")
        {
            UseUtf8Output();
            foreach (string line in EmyProxy.CompareUpdateTls()) Console.WriteLine(line);
            return 0;
        }
        if (args.Length != 0) return 2;
        ServiceBase.Run(new EmyWindowsService());
        return 0;
    }

    static void UseUtf8Output()
    {
        Console.SetOut(new StreamWriter(Console.OpenStandardOutput(), new System.Text.UTF8Encoding(false)) { AutoFlush = true });
    }

    [System.Runtime.InteropServices.DllImport("user32.dll")]
    static extern bool SetProcessDPIAware();

    static Icon LoadTrayIcon()
    {
        try { return new Icon(Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "emydpi.ico"), SystemInformation.SmallIconSize); }
        catch { return SystemIcons.Application; }
    }

    static void RunTray()
    {
        bool created;
        using (var mutex = new Mutex(false, @"Local\EMYDPI.Tray", out created))
        {
            if (!created) return;
            SetProcessDPIAware();   // simge ölçekli ekranda bulanık olmasın
            Application.EnableVisualStyles();
            using (var menu = new ContextMenuStrip())
            using (var icon = new NotifyIcon())
            using (var timer = new System.Windows.Forms.Timer())
            {
                var status = new ToolStripMenuItem("EMYDPI") { Enabled = false };
                var open = new ToolStripMenuItem("EMYDPI'yi aç");
                EventHandler show = delegate
                {
                    try
                    {
                        var info = new ProcessStartInfo(Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "emydpi-gui.ps1"));
                        info.FileName = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");
                        info.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File \"" +
                                         Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "emydpi-gui.ps1") + "\"";
                        info.UseShellExecute = true;
                        info.Verb = "runas";
                        Process.Start(info);
                    }
                    catch (System.ComponentModel.Win32Exception e)
                    {
                        if (e.NativeErrorCode != 1223) MessageBox.Show(e.Message, "EMYDPI");
                    }
                };
                open.Click += show;
                icon.DoubleClick += show;
                var exit = new ToolStripMenuItem("Tepsi simgesini kapat");
                exit.Click += delegate { Application.ExitThread(); };
                menu.Items.Add(status); menu.Items.Add(open); menu.Items.Add(exit);
                icon.Icon = LoadTrayIcon();
                icon.Text = "EMYDPI";
                icon.ContextMenuStrip = menu;
                Action refresh = delegate
                {
                    try
                    {
                        using (var service = new ServiceController(NameOfService))
                        {
                            bool running = service.Status == ServiceControllerStatus.Running;
                            status.Text = running ? "Hizmet çalışıyor" : "Hizmet durdu";
                            if (running) EmyDiscordSettings.Ensure();
                        }
                    }
                    catch { status.Text = "Hizmet durumu okunamadı"; }
                };
                menu.Opening += delegate { refresh(); };
                timer.Interval = 10000;
                timer.Tick += delegate { refresh(); };
                refresh(); timer.Start(); icon.Visible = true;
                Application.Run();
                timer.Stop(); icon.Visible = false;
            }
        }
    }
}

// Discord EMYDPI'den sonra kurulursa veya kendi ayar dosyasını yenilerse güncelleme adresi kaybolur.
// Tepsi uygulaması kullanıcı hesabıyla çalıştığı için eksik satırı yönetici izni istemeden tamamlar.
// Kaldırma ve durdurma sırasında temizliği emydpi.ps1 yapar.
public static class EmyDiscordSettings
{
    public static string AddEndpoint(string text, string url)
    {
        if (System.Text.RegularExpressions.Regex.IsMatch(text, @"(?m)^[ \t]*new_update_endpoint\b")) return null;
        return "new_update_endpoint = \"" + url + "\"\n" + text;
    }

    // Köprü dinlemiyorsa Discord'u ona yönlendirme.
    static bool BridgeListening()
    {
        using (var client = new System.Net.Sockets.TcpClient())
        {
            IAsyncResult pending = client.BeginConnect("127.0.0.1", EmyProxy.UpdateBridgePort, null, null);
            return pending.AsyncWaitHandle.WaitOne(500) && client.Connected;
        }
    }

    public static void Ensure()
    {
        try
        {
            string conf = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "service.conf");
            EmyServiceConfig config = EmyServiceConfig.Load(conf);
            if (!config.Bridge || Array.IndexOf(config.Services.Split(','), "Discord") < 0) return;
            string local = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            foreach (string name in new string[] { "Discord", "DiscordPTB", "DiscordCanary" })
            {
                string dir = Path.Combine(local, name), path = Path.Combine(dir, "launcher_settings.toml");
                if (!Directory.Exists(dir)) continue;
                string next = AddEndpoint(File.Exists(path) ? File.ReadAllText(path) : "", "http://127.0.0.1:" + EmyProxy.UpdateBridgePort + "/");
                if (next != null && BridgeListening()) File.WriteAllText(path, next, new System.Text.UTF8Encoding(false));
            }
        }
        catch { }   // Discord dosyayı o an kullanıyorsa sonraki turda denenir
    }
}
