// EMYDPI Windows service and per-user notification icon.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.ServiceProcess;
using System.Threading;
using System.Windows.Forms;

public sealed class EmyServiceConfig
{
    public string Mode;
    public string Services;

    public static EmyServiceConfig Load(string path)
    {
        var values = new Dictionary<string, string>(StringComparer.Ordinal);
        foreach (string line in File.ReadAllLines(path))
        {
            int split = line.IndexOf('=');
            if (split <= 0) throw new InvalidDataException("Geçersiz hizmet ayarı.");
            string key = line.Substring(0, split), value = line.Substring(split + 1);
            if ((key != "mode" && key != "services") || values.ContainsKey(key))
                throw new InvalidDataException("Geçersiz hizmet ayarı.");
            values.Add(key, value);
        }
        if (!values.ContainsKey("mode") || !EmyProxy.IsSupportedMode(values["mode"]) || !values.ContainsKey("services"))
            throw new InvalidDataException("Geçersiz yöntem veya servis.");
        var seen = new HashSet<string>(StringComparer.Ordinal);
        foreach (string service in values["services"].Split(','))
            if ((service != "Discord" && service != "Roblox" && service != "Wattpad") || !seen.Add(service))
                throw new InvalidDataException("Geçersiz servis seçimi.");
        return new EmyServiceConfig { Mode = values["mode"], Services = values["services"] };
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
        if (args.Length != 0) return 2;
        ServiceBase.Run(new EmyWindowsService());
        return 0;
    }

    static void RunTray()
    {
        bool created;
        using (var mutex = new Mutex(false, @"Local\EMYDPI.Tray", out created))
        {
            if (!created) return;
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
                icon.Icon = SystemIcons.Application;
                icon.Text = "EMYDPI";
                icon.ContextMenuStrip = menu;
                Action refresh = delegate
                {
                    try
                    {
                        using (var service = new ServiceController(NameOfService))
                            status.Text = service.Status == ServiceControllerStatus.Running ? "Hizmet çalışıyor" : "Hizmet durdu";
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
