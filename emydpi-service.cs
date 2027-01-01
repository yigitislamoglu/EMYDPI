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
[assembly: AssemblyDescription("Discord, Roblox ve Wattpad için yerel bağlantı hizmeti")]
[assembly: AssemblyCompany("github.com/yigitislamoglu/EMYDPI")]
[assembly: AssemblyCopyright("MIT License")]
// Bu satır olmazsa .NET programı eski kurallarla çalıştırır: Windows'un TLS ayarı kullanılamaz ve şifreli DNS'in hepsi başarısız olur.
[assembly: System.Runtime.Versioning.TargetFramework(".NETFramework,Version=v4.7.2")]
[assembly: AssemblyVersion(EmyProxy.Version)]
[assembly: AssemblyFileVersion(EmyProxy.Version)]

public sealed class EmyServiceConfig
{
    public string Mode;
    public string Services;
    public string Dns = "auto";
    public bool Bridge = true;
    public bool OnlyProblems;
    public bool Lan;
    public bool Recipes = true;
    public bool AllSites;
    public bool Awake = true;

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
            if (Array.IndexOf(new string[] { "mode", "services", "dns", "bridge", "tray", "log", "startup", "lan", "apprestart", "recipes", "allsites", "awake", "desktop" }, key) < 0 || values.ContainsKey(key))
                throw new InvalidDataException("Geçersiz hizmet ayarı.");
            values.Add(key, value);
        }
        if (!values.ContainsKey("mode") || !EmyProxy.IsSupportedMode(values["mode"]) || !values.ContainsKey("services"))
            throw new InvalidDataException("Geçersiz yöntem veya servis.");
        var seen = new HashSet<string>(StringComparer.Ordinal);
        foreach (string service in values["services"].Split(','))
            if ((service != "Discord" && service != "Roblox" && service != "Wattpad") || !seen.Add(service))
                throw new InvalidDataException("Geçersiz servis seçimi.");
        Choice(values, "tray", "on", "on", "off");
        Choice(values, "startup", "auto", "auto", "manual");
        Choice(values, "apprestart", "on", "on", "off");
        Choice(values, "desktop", "on", "on", "off");
        return new EmyServiceConfig {
            Mode = values["mode"], Services = values["services"],
            Dns = Choice(values, "dns", "auto", "auto", "cloudflare", "google", "adguard", "quad9"),
            Bridge = Choice(values, "bridge", "on", "on", "off") == "on",
            OnlyProblems = Choice(values, "log", "normal", "normal", "problems") == "problems",
            Lan = Choice(values, "lan", "off", "on", "off") == "on",
            Recipes = Choice(values, "recipes", "on", "on", "off") == "on",
            AllSites = Choice(values, "allsites", "off", "on", "off") == "on",
            Awake = Choice(values, "awake", "on", "on", "off") == "on"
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
        EmyProxy.SelectServices(config.Services);
        EmyProxy.PreferDns(config.Dns);
        EmyProxy.OnlyProblems = config.OnlyProblems;
        EmyProxy.LanShare = config.Lan;
        EmyProxy.UseRecipes = config.Recipes;
        EmyProxy.AllSites = config.AllSites;
        EmyProxy.KeepAwake = config.Awake;
        // Oyun işlemciyi doldurduğunda bağlantılar sırada beklemesin.
        try { Process.GetCurrentProcess().PriorityClass = ProcessPriorityClass.AboveNormal; } catch { }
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
        if (args.Length == 1 && args[0] == "--tray") { EmyTray.Run(); return 0; }
        // Bağlantı testi: emydpi.ps1 çıktıyı okur.
        if (args.Length == 3 && args[0] == "--diagnose")
        {
            UseUtf8Output();
            return EmyProxy.Diagnose(args[2], args[1]);
        }
        // Site denetimi: emydpi.ps1 çıktıyı okur.
        if (args.Length == 3 && args[0] == "--check-site")
        {
            UseUtf8Output();
            return EmyProxy.CheckSite(args[2], args[1]);
        }
        // Yardımcı adresler ve ses kontrolü: emydpi.ps1 çıktıyı okur.
        if (args.Length == 3 && args[0] == "--related") { UseUtf8Output(); return EmyProxy.RelatedSites(args[2], args[1]); }
        if (args.Length == 2 && args[0] == "--ping") { UseUtf8Output(); return EmyProxy.PingTest(args[1]); }
        // Masaüstü ve Başlat menüsü kısayolu. "--all-sites on|off": Windows'un otomatik proxy ayarı. Çıkış 3: başka bir proxy ayarlı.
        if (args.Length == 1 && args[0] == "--panel") { EmyTray.OpenPanel(""); return 0; }
        if (args.Length == 2 && args[0] == "--all-sites") return EmySystemProxy.Set(args[1] == "on");
        if (args.Length == 2 && args[0] == "--voice") { UseUtf8Output(); return EmyProxy.VoiceCheck(args[1]); }
        // Tarayıcı eklentisi: emydpi://add/ornek.com. Yalnızca geçerli bir site adı panele geçer, eklemeyi orada kullanıcı onaylar.
        if (args.Length == 2 && args[0] == "--link")
        {
            string site = EmyTray.SiteFromLink(args[1]);
            if (site == null) return 2;
            EmyTray.OpenPanel("-AddSite " + site);
            return 0;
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
}

// Bildirim alanı simgesi. Kullanıcının kendi hesabıyla çalışır, yönetici işi gerektiğinde Windows izin sorar.
public static class EmyTray
{
    [System.Runtime.InteropServices.DllImport("user32.dll")]
    static extern bool SetProcessDPIAware();
    [System.Runtime.InteropServices.DllImport("user32.dll")]
    static extern bool AllowSetForegroundWindow(int processId);

    // Panel açıksa yenisi açılmaz: açık olana "öne gel" denir, Windows izin penceresi de çıkmaz. Adı emydpi-gui.ps1 ile aynı olmalı.
    static bool ShowOpenPanel()
    {
        try
        {
            using (EventWaitHandle signal = EventWaitHandle.OpenExisting(@"Local\EMYDPI.Panel", System.Security.AccessControl.EventWaitHandleRights.Modify))
            {
                AllowSetForegroundWindow(-1);       // tıklamayı alan bu program, öne gelme hakkını panele verir
                signal.Set();
                return true;
            }
        }
        catch { return false; }
    }

    static readonly string Root = AppDomain.CurrentDomain.BaseDirectory;
    static bool english;

    static string L(string tr, string en) { return english ? en : tr; }

    static void ReadLanguage()
    {
        try
        {
            using (var key = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(@"Software\EMYDPI"))
                english = key != null && (key.GetValue("Dil") as string) == "en";
        }
        catch { }
    }

    static Icon LoadTrayIcon()
    {
        try { return new Icon(Path.Combine(Root, "emydpi.ico"), SystemInformation.SmallIconSize); }
        catch { return SystemIcons.Application; }
    }

    public static string SiteFromLink(string link)
    {
        const string prefix = "emydpi://add/";
        if (link == null || !link.StartsWith(prefix, StringComparison.OrdinalIgnoreCase)) return null;
        string site = link.Substring(prefix.Length).TrimEnd('/').ToLowerInvariant();
        if (site.StartsWith("www.")) site = site.Substring(4);
        return EmyProxy.IsValidSiteName(site) ? site : null;
    }

    // Yalnızca kurulum klasöründeki betikler açılır. O klasöre yalnızca yönetici yazabilir.
    static Process Launch(string script, string arguments) { bool refused; return Launch(script, arguments, IntPtr.Zero, out refused); }
    static Process Launch(string script, string arguments, IntPtr owner, out bool refused)
    {
        refused = false;
        try
        {
            var info = new ProcessStartInfo(Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe"));
            info.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File \"" + Path.Combine(Root, script) + "\" " + arguments;
            info.UseShellExecute = true;
            info.WindowStyle = ProcessWindowStyle.Hidden;
            info.Verb = "runas";
            if (owner != IntPtr.Zero) { info.ErrorDialog = true; info.ErrorDialogParentHandle = owner; }
            return Process.Start(info);
        }
        catch (System.ComponentModel.Win32Exception e)
        {
            refused = e.NativeErrorCode == 1223;            // kullanıcı izin vermedi ya da pencere zaman aşımına uğradı
            if (!refused && owner == IntPtr.Zero) MessageBox.Show(e.Message, "EMYDPI");
            return null;
        }
    }

    // Windows izin penceresi, isteyen programın öndeki bir penceresi yoksa görev çubuğunda küçük kalabilir ve "açılmıyor"
    // sanılır. Bu küçük pencere izni öne getirir ve ne beklendiğini yazar. İzin verilmezse sessizce vazgeçilmez.
    // Ekranın üst kısmında durur: izin penceresi ortada çıkar, örtülmemeli.
    static bool opening;

    public static void OpenPanel(string arguments)
    {
        if (opening) return;        // çift tık iki panel açmasın
        if (arguments.Length == 0 && ShowOpenPanel()) return;
        opening = true;
        try
        {
            ReadLanguage();
            SetProcessDPIAware();
            using (var wait = new Form())
            using (var label = new Label())
            {
                wait.Text = "EMYDPI";
                wait.FormBorderStyle = FormBorderStyle.None;
                wait.StartPosition = FormStartPosition.Manual;
                wait.BackColor = System.Drawing.Color.FromArgb(24, 24, 24);
                wait.ForeColor = System.Drawing.Color.White;
                wait.TopMost = true;
                label.Text = L("EMYDPI açılıyor\nWindows izin sorarsa Evet'e bas.", "Opening EMYDPI\nIf Windows asks for permission, press Yes.");
                label.Font = new System.Drawing.Font("Segoe UI", 11f);
                label.TextAlign = System.Drawing.ContentAlignment.MiddleCenter;
                label.Dock = DockStyle.Fill;
                wait.Controls.Add(label);
                System.Drawing.Size text = TextRenderer.MeasureText(label.Text, label.Font);
                wait.ClientSize = new System.Drawing.Size(text.Width + 2 * text.Height, text.Height * 2);
                System.Drawing.Rectangle screen = Screen.PrimaryScreen.WorkingArea;
                wait.Location = new System.Drawing.Point(screen.Left + (screen.Width - wait.Width) / 2, screen.Top + screen.Height / 16);
                wait.Show();
                while (true)
                {
                    wait.Activate();
                    wait.Refresh();
                    bool refused;
                    using (Process panel = Launch("emydpi-gui.ps1", arguments, wait.Handle, out refused))
                    {
                        // Panelin penceresi gelene kadar yazı kalsın.
                        for (int i = 0; panel != null && i < 20; i++) { Application.DoEvents(); Thread.Sleep(100); }
                    }
                    if (!refused) return;
                    if (MessageBox.Show(wait, L("Windows izni verilmediği için panel açılmadı.\n\nYeniden deneyip çıkan pencerede Evet'e bas.", "The panel did not open because Windows permission was not given.\n\nTry again and press Yes in the window that appears."),
                        "EMYDPI", MessageBoxButtons.RetryCancel, MessageBoxIcon.Information) != DialogResult.Retry) return;
                }
            }
        }
        finally { opening = false; }
    }

    // <zaman>|<tür>|<metin>
    static bool ReadEvent(out long when, out string kind, out string text)
    {
        when = 0; kind = text = null;
        try
        {
            string[] f = File.ReadAllText(Path.Combine(Root, "Data", "emydpi-olay.txt")).Split(new char[] { '|' }, 3);
            if (f.Length != 3 || !long.TryParse(f[0], out when)) return false;
            kind = f[1]; text = f[2].Trim();
            if (text.Length > 200) text = text.Substring(0, 200);
            return text.Length > 0;
        }
        catch { return false; }
    }

    public static void Run()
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
                var open = new ToolStripMenuItem();
                var power = new ToolStripMenuItem();
                var repair = new ToolStripMenuItem();
                var exit = new ToolStripMenuItem();
                Process job = null;
                bool running = false, known = false;
                long seen; string kind, text;
                ReadEvent(out seen, out kind, out text);        // eski olayı yeniden gösterme
                Action refresh = delegate
                {
                    ReadLanguage();
                    try
                    {
                        using (var service = new ServiceController(EmyWindowsService.NameOfService))
                        {
                            running = service.Status == ServiceControllerStatus.Running;
                            known = true;
                            if (running) { EmyDiscordSettings.Ensure(); EmySystemProxy.Ensure(); }
                            // Elle başlatmada ya da hizmet durmuşken kalan ayar tarayıcıları bekletmesin.
                            else if (service.Status == ServiceControllerStatus.Stopped) EmySystemProxy.Set(false);
                        }
                    }
                    catch { known = false; }
                    bool busy = job != null;
                    if (busy) { try { busy = !job.HasExited; } catch { busy = false; } if (!busy) { job.Dispose(); job = null; } }
                    status.Text = busy ? L("İşlem sürüyor", "Working") : !known ? L("Hizmet durumu okunamadı", "Service status unknown")
                                       : running ? L("EMYDPI çalışıyor", "EMYDPI is running") : L("EMYDPI kapalı", "EMYDPI is off");
                    open.Text = L("Paneli aç", "Open panel");
                    power.Text = running ? L("Durdur", "Stop") : L("Başlat", "Start");
                    power.Enabled = repair.Enabled = known && !busy;
                    repair.Text = L("Onar", "Repair");
                    exit.Text = L("Simgeyi kapat", "Hide this icon");
                    icon.Text = status.Text.StartsWith("EMYDPI") ? status.Text : "EMYDPI";
                    long when;
                    if (ReadEvent(out when, out kind, out text) && when > seen)
                    {
                        seen = when;
                        if (DateTime.UtcNow.Ticks - when < TimeSpan.TicksPerHour)
                            icon.ShowBalloonTip(6000, kind == "onarildi" ? L("Bağlantı onarıldı", "Connection repaired") : kind == "adres" ? L("Ev Modu adresi değişti", "Home Mode address changed") : L("Bağlantı sorunu", "Connection problem"),
                                english ? (kind == "onarildi" ? "EMYDPI switched to a method that works." : kind == "adres" ? "Enter the new address on your devices. It is on the Home Mode page." : "EMYDPI will keep trying on its own.") : text,
                                kind == "onarildi" ? ToolTipIcon.Info : ToolTipIcon.Warning);
                    }
                };
                EventHandler show = delegate { OpenPanel(""); };
                open.Click += show;
                icon.MouseClick += delegate (object sender, MouseEventArgs click) { if (click.Button == MouseButtons.Left) OpenPanel(""); };
                icon.BalloonTipClicked += show;
                power.Click += delegate { job = Launch("emydpi.ps1", "-Action " + (running ? "stop" : "start") + " -NoPrompt"); refresh(); };
                repair.Click += delegate { OpenPanel("-Repair"); };
                exit.Click += delegate { Application.ExitThread(); };
                menu.Items.AddRange(new ToolStripItem[] { status, new ToolStripSeparator(), open, power, repair, new ToolStripSeparator(), exit });
                icon.Icon = LoadTrayIcon();
                icon.ContextMenuStrip = menu;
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

// "Tüm siteler" ayarı: Windows'un otomatik proxy adresi. Kullanıcı hesabıyla yazılır, yalnızca EMYDPI'nin kendi adresi silinir.
public static class EmySystemProxy
{
    const int PerConnection = 75, Changed = 39, Refresh = 37;
    const int Flags = 1, AutoConfigUrl = 4, AutoConfigFlag = 4;

    [System.Runtime.InteropServices.StructLayout(System.Runtime.InteropServices.LayoutKind.Explicit)]
    struct OptionValue
    {
        [System.Runtime.InteropServices.FieldOffset(0)] public int Number;
        [System.Runtime.InteropServices.FieldOffset(0)] public IntPtr Text;
        [System.Runtime.InteropServices.FieldOffset(0)] public long Time;
    }
    [System.Runtime.InteropServices.StructLayout(System.Runtime.InteropServices.LayoutKind.Sequential)]
    struct Option { public int Id; public OptionValue Value; }
    [System.Runtime.InteropServices.StructLayout(System.Runtime.InteropServices.LayoutKind.Sequential)]
    struct OptionList { public int Size; public IntPtr Connection; public int Count, Error; public IntPtr Options; }

    [System.Runtime.InteropServices.DllImport("wininet.dll", SetLastError = true, CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
    static extern bool InternetSetOptionW(IntPtr handle, int option, IntPtr buffer, int length);

    static string Url { get { return "http://127.0.0.1:" + EmyProxy.AllSitesPort + "/emydpi.pac"; } }

    // null: okunamadı, "": ayar yok
    static string Current(out bool manualProxy)
    {
        manualProxy = false;
        using (var key = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Internet Settings"))
        {
            if (key == null) return "";
            object on = key.GetValue("ProxyEnable");
            manualProxy = on is int && (int)on != 0;
            return (key.GetValue("AutoConfigURL") as string) ?? "";
        }
    }

    public static int Set(bool on)
    {
        bool manual;
        string now = Current(out manual);
        bool mine = now.StartsWith("http://127.0.0.1:" + EmyProxy.AllSitesPort + "/", StringComparison.OrdinalIgnoreCase);
        if (!on && !mine) return 0;
        if (on && mine) return 0;
        if (on && (manual || now.Length > 0)) return 3;
        bool ok = Write(on ? Url : null);
        if (!on)
        {
            try
            {
                using (var key = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Internet Settings", true))
                    if (key != null) key.DeleteValue("AutoConfigURL", false);
            }
            catch { }
        }
        return ok ? 0 : 1;
    }

    static bool Write(string url)
    {
        int size = System.Runtime.InteropServices.Marshal.SizeOf(typeof(Option));
        IntPtr text = url == null ? IntPtr.Zero : System.Runtime.InteropServices.Marshal.StringToHGlobalUni(url);
        IntPtr options = System.Runtime.InteropServices.Marshal.AllocHGlobal(size * 2);
        IntPtr list = IntPtr.Zero;
        try
        {
            var flag = new Option { Id = Flags };
            flag.Value.Number = 1 | (url == null ? 0 : AutoConfigFlag);      // 1: doğrudan bağlantı her zaman açık kalır
            var address = new Option { Id = AutoConfigUrl };
            address.Value.Text = text;
            System.Runtime.InteropServices.Marshal.StructureToPtr(flag, options, false);
            System.Runtime.InteropServices.Marshal.StructureToPtr(address, new IntPtr(options.ToInt64() + size), false);
            var all = new OptionList { Count = 2, Options = options };
            all.Size = System.Runtime.InteropServices.Marshal.SizeOf(typeof(OptionList));
            list = System.Runtime.InteropServices.Marshal.AllocHGlobal(all.Size);
            System.Runtime.InteropServices.Marshal.StructureToPtr(all, list, false);
            bool ok = InternetSetOptionW(IntPtr.Zero, PerConnection, list, all.Size);
            InternetSetOptionW(IntPtr.Zero, Changed, IntPtr.Zero, 0);        // açık tarayıcılar yeni ayarı hemen okusun
            InternetSetOptionW(IntPtr.Zero, Refresh, IntPtr.Zero, 0);
            return ok;
        }
        finally
        {
            System.Runtime.InteropServices.Marshal.FreeHGlobal(options);
            if (list != IntPtr.Zero) System.Runtime.InteropServices.Marshal.FreeHGlobal(list);
            if (text != IntPtr.Zero) System.Runtime.InteropServices.Marshal.FreeHGlobal(text);
        }
    }

    // Kurulumu başka bir yönetici hesabı yaptıysa ayar asıl kullanıcıda eksik kalır: tepsi simgesi tamamlar.
    public static void Ensure()
    {
        try
        {
            bool on = EmyServiceConfig.Load(Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "service.conf")).AllSites;
            Set(on);
        }
        catch { }
    }
}
