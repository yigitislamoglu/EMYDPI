# EMYDPI arayüzü (WPF). Tüm işlemleri emydpi.ps1'e yaptırır; burada sadece görünüm var.
# https://github.com/yigitislamoglu/EMYDPI  (MIT)
param([switch]$NoElevate, [switch]$Updated, [switch]$Repair, [switch]$Fresh, [string]$AddSite = '', [string]$Open = '')

$ErrorActionPreference = 'Stop'
# Bu üç değer dışarıdan gelebilir (tepsi simgesi, tarayıcı eklentisi): yalnızca beklenen biçimdeyse kullanılır.
if ($AddSite -cnotmatch '^[a-z0-9]([a-z0-9.-]{0,251}[a-z0-9])?$') { $AddSite = '' }
if ($Open -cnotmatch '^(Nav|Tab)[A-Za-z]{2,12}$') { $Open = '' }
$Pass = $(if ($Updated) { ' -Updated' }) + $(if ($Repair) { ' -Repair' }) + $(if ($AddSite) { " -AddSite $AddSite" }) + $(if ($Open) { " -Open $Open" })
$Version = '3.0.1'
$Dir     = Split-Path -Parent $MyInvocation.MyCommand.Path
$Main    = Join-Path $Dir 'emydpi.ps1'
$ServiceDir = Join-Path $env:ProgramFiles 'EMYDPI'
$LogFile = if (Test-Path -LiteralPath (Join-Path $ServiceDir 'emy-service.exe')) {
    Join-Path $ServiceDir 'Data\emydpi.log'
} else { Join-Path $Dir 'emydpi.log' }
$Report  = Join-Path $Dir 'emydpi-rapor.txt'
$Repo    = 'https://github.com/yigitislamoglu/EMYDPI'

# Tek kopya: panel zaten açıksa yenisi açılmaz, açık olan öne gelir. İzin penceresi de çıkmaz.
# emy-service.cs içindeki ShowOpenPanel aynı adı kullanır. -NoElevate yalnızca denemeler içindir, adı ayrıdır.
$SignalName = 'Local\EMYDPI.Panel' + $(if ($NoElevate) { '.Test' })
if (-not $env:EMYDPI_SNAPSHOT -and -not $Fresh -and -not $Updated -and -not $Repair -and -not $AddSite) {
    try {
        $running = [Threading.EventWaitHandle]::OpenExisting($SignalName, [Security.AccessControl.EventWaitHandleRights]::Modify)
        $null = $running.Set(); $running.Close()
        exit
    } catch { }
}

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin -and -not $NoElevate) {
    # hosts, DNS kuralı ve Windows hizmeti için yönetici izni gerekli
    Start-Process powershell.exe -Verb RunAs -WindowStyle Hidden `
        -ArgumentList "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$($MyInvocation.MyCommand.Path)`"$Pass"
    exit
}

# Eski bir klasördeki EMYDPI.bat açıldıysa kurulu olan daha yeni paneli aç. DNS yedeği bu klasördeyse burada kal.
if (-not $env:EMYDPI_SNAPSHOT -and $Dir.TrimEnd('\') -ine $ServiceDir -and -not (Test-Path -LiteralPath (Join-Path $Dir 'emydpi-sysdns.json'))) {
    $newer = $false
    try { $newer = [version](Get-Item -LiteralPath (Join-Path $ServiceDir 'emy-service.exe') -ErrorAction Stop).VersionInfo.FileVersion -gt [version]"$Version.0" } catch { }
    $panel = Join-Path $ServiceDir 'emydpi-gui.ps1'
    if ($newer -and (Test-Path -LiteralPath $panel)) {
        Start-Process conhost.exe -ArgumentList "--headless powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$panel`"$Pass"
        exit
    }
}

# Bu panel açıkken gelen "öne gel" isteği buradan duyulur. Yönetici olmayan simge de haber verebilsin diye izin açıkça verilir.
$PanelSignal = $null
if (-not $env:EMYDPI_SNAPSHOT) {
    try {
        $sec = New-Object Security.AccessControl.EventWaitHandleSecurity
        $sec.AddAccessRule((New-Object Security.AccessControl.EventWaitHandleAccessRule ([Security.Principal.WindowsIdentity]::GetCurrent().User, 'FullControl', 'Allow')))
        $sec.AddAccessRule((New-Object Security.AccessControl.EventWaitHandleAccessRule ((New-Object Security.Principal.SecurityIdentifier ([Security.Principal.WellKnownSidType]::AuthenticatedUserSid, $null)), 'Modify, Synchronize', 'Allow')))
        $created = $false
        $PanelSignal = New-Object Threading.EventWaitHandle ($false, [Threading.EventResetMode]::AutoReset, $SignalName, [ref]$created, $sec)
    } catch { $PanelSignal = $null }
}

# Pencere her ekranda kendi çözünürlüğünde çizilsin (4K ve farklı ölçekli ikinci ekran dahil). WPF yüklenmeden önce ayarlanmalı.
try {
    Add-Type -Namespace Emy -Name Native -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(System.IntPtr value);
[System.Runtime.InteropServices.DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(System.IntPtr hwnd, int attribute, ref int value, int size);
'@
    [AppContext]::SetSwitch('Switch.System.Windows.DoNotScaleForDpiChanges', $false)
    $null = [Emy.Native]::SetProcessDpiAwarenessContext([IntPtr](-4))
} catch { }
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

# ---------------- görünüm tercihleri ----------------
# Dil ve vurgu rengi yalnızca bu panelin görünümünü değiştirir. HKCU\Software\EMYDPI altında durur, kaldırınca silinir.
$PrefKey = 'HKCU:\Software\EMYDPI'
function Get-Pref([string]$name) { try { [string](Get-ItemProperty -LiteralPath $PrefKey -Name $name -ErrorAction Stop).$name } catch { '' } }
function Set-Pref([string]$name, [string]$value) {
    try { if (-not (Test-Path -LiteralPath $PrefKey)) { $null = New-Item -Path $PrefKey -Force }; Set-ItemProperty -LiteralPath $PrefKey -Name $name -Value $value } catch { }
}
$Accents = [ordered]@{ beyaz = '#F7F7F7'; buz = '#BFE0FF'; nane = '#B9F2D0'; lila = '#DACBFF'; seftali = '#FFD5B0'; gul = '#FFC6D9' }
$AccentNames = @{ beyaz = 'Beyaz'; buz = 'Buz mavisi'; nane = 'Nane'; lila = 'Lila'; seftali = 'Şeftali'; gul = 'Gül' }
$AccentKey = $(if ($env:EMYDPI_SNAPSHOT) { [string]$env:EMYDPI_SNAPSHOT_COLOR } else { Get-Pref 'Renk' })
if (-not $Accents.Contains($AccentKey)) { $AccentKey = 'beyaz' }
$Accent = $Accents[$AccentKey]
function Get-Shade([string]$hex, [double]$k) { '#' + (-join (1, 3, 5 | ForEach-Object { '{0:X2}' -f [int]([Convert]::ToInt32($hex.Substring($_, 2), 16) * $k) })) }
$LangFile = Join-Path $Dir 'emydpi-dil.txt'
if (-not (Test-Path -LiteralPath $LangFile)) { $LangFile = Join-Path $ServiceDir 'emydpi-dil.txt' }
$English = $(if ($env:EMYDPI_SNAPSHOT) { $env:EMYDPI_SNAPSHOT_LANG -eq 'en' } else { (Get-Pref 'Dil') -eq 'en' }) -and (Test-Path -LiteralPath $LangFile)
if ($English) {
    # emydpi-dil.txt: "Türkçe<sekme>English". Panel metinleri kodda Türkçe durur, ekrana gelen her yazı bu listeyle çevrilir.
    Add-Type -ReferencedAssemblies PresentationFramework, PresentationCore, WindowsBase, System.Xaml, System.Core -TypeDefinition @'
using System; using System.Collections.Generic; using System.IO; using System.Text; using System.Text.RegularExpressions;
using System.Windows; using System.Windows.Controls; using System.Windows.Media; using System.Windows.Automation;
public static class EmyLang {
    class Pattern { public Regex R; public string To; public int Weight; }
    static readonly Dictionary<string, string> exact = new Dictionary<string, string>();
    static readonly List<Pattern> patterns = new List<Pattern>();
    static readonly Dictionary<string, string> cache = new Dictionary<string, string>();
    public static readonly HashSet<string> Missing = new HashSet<string>();
    public static void Load(string path) {
        foreach (string raw in File.ReadAllLines(path, Encoding.UTF8)) {
            int tab = raw.IndexOf('\t');
            if (tab <= 0 || raw[0] == '#') continue;
            string tr = raw.Substring(0, tab).Replace("\\n", "\n"), en = raw.Substring(tab + 1).Replace("\\n", "\n");
            if (tr.IndexOf("{0}") < 0) { exact[tr] = en; continue; }
            string rx = Regex.Replace(Regex.Escape(tr), @"\\\{(\d)\}", "(?<p$1>.+?)");
            patterns.Add(new Pattern { R = new Regex("^" + rx + "$", RegexOptions.Singleline | RegexOptions.CultureInvariant), To = en, Weight = Regex.Replace(tr, @"\{\d\}", "").Length });
        }
        patterns.Sort(delegate (Pattern a, Pattern b) { return b.Weight.CompareTo(a.Weight); });
    }
    public static string T(string s) { return T(s, 0); }
    static string T(string s, int depth) {
        if (string.IsNullOrEmpty(s) || s.Length < 2 || depth > 4) return s;
        string hit;
        if (cache.TryGetValue(s, out hit)) return hit;
        if (cache.Count > 3000) cache.Clear();
        string r = Find(s, depth);
        cache[s] = r;
        if (r != s) cache[r] = r;
        return r;
    }
    static string Lines(string s, int depth) {
        string[] lines = s.Replace("\r\n", "\n").Split('\n');
        for (int i = 0; i < lines.Length; i++) lines[i] = T(lines[i], depth + 1);
        return string.Join("\n", lines);
    }
    static string Find(string s, int depth) {
        string r;
        if (exact.TryGetValue(s, out r)) return r;
        Match m = Regex.Match(s, @"^(\d\d:\d\d  )(.+)$", RegexOptions.Singleline);
        if (m.Success) return m.Groups[1].Value + T(m.Groups[2].Value, depth + 1);
        if (s.IndexOf("\r\n") >= 0) return Lines(s, depth);
        foreach (Pattern p in patterns) {
            m = p.R.Match(s);
            if (!m.Success) continue;
            string o = p.To;
            for (int i = 0; i < 6; i++) { Group g = m.Groups["p" + i]; if (g.Success) o = o.Replace("{" + i + "}", T(g.Value, depth + 1)); }
            return o;
        }
        if (s.IndexOf('\n') >= 0) return Lines(s, depth);
        if (depth > 0 && s.IndexOf('.') < 0 && (s.Contains(", ") || s.Contains(" ve "))) {
            string[] items = s.Replace(" ve ", ", \u0001").Split(new string[] { ", " }, StringSplitOptions.None);
            StringBuilder b = new StringBuilder();
            for (int i = 0; i < items.Length; i++) {
                bool and = items[i].StartsWith("\u0001");
                if (i > 0) b.Append(and ? " and " : ", ");
                b.Append(T(and ? items[i].Substring(1) : items[i], depth + 1));
            }
            return b.ToString();
        }
        if (Regex.IsMatch(s, "[a-zA-ZçğıöşüÇĞİÖŞÜ]{3}")) Missing.Add(s);
        return s;
    }
    public static void Attach(Window w) { w.LayoutUpdated += delegate { FrameworkElement e = w.Content as FrameworkElement; if (e != null) Walk(e); }; }
    static void Walk(DependencyObject o) {
        UIElement u = o as UIElement;
        if (u != null && u.Visibility != Visibility.Visible) return;
        TextBlock t = o as TextBlock;
        if (t != null) {
            if (t.Inlines.Count <= 1 && !(t.Tag is bool)) { string a = t.Text, b = T(a); if (!ReferenceEquals(a, b) && a != b) t.SetCurrentValue(TextBlock.TextProperty, b); }
        }
        FrameworkElement f = o as FrameworkElement;
        if (f != null) {
            string tip = f.ToolTip as string;
            if (tip != null) { string b = T(tip); if (tip != b) f.SetCurrentValue(FrameworkElement.ToolTipProperty, b); }
            string name = AutomationProperties.GetName(f);
            if (!string.IsNullOrEmpty(name)) { string b = T(name); if (name != b) f.SetCurrentValue(AutomationProperties.NameProperty, b); }
        }
        for (int i = 0, n = VisualTreeHelper.GetChildrenCount(o); i < n; i++) Walk(VisualTreeHelper.GetChild(o, i));
    }
}
'@
    [EmyLang]::Load($LangFile)
}
function T([string]$text) { if ($English) { [EmyLang]::T($text) } else { $text } }

$xamlText = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="EMYDPI" Width="1080" Height="748" WindowStartupLocation="CenterScreen"
        WindowStyle="None" Background="#0A0A0A" ResizeMode="CanMinimize"
        FontFamily="Segoe UI Variable Text, Segoe UI" FontSize="14" UseLayoutRounding="True"
        TextOptions.TextFormattingMode="Ideal" TextOptions.TextRenderingMode="Grayscale" TextOptions.TextHintingMode="Fixed">
  <WindowChrome.WindowChrome><WindowChrome CaptionHeight="0" ResizeBorderThickness="0" GlassFrameThickness="-1" CornerRadius="0" UseAeroCaptionButtons="False"/></WindowChrome.WindowChrome>
  <Window.Resources>
    <!-- Siyah, beyaz ve gri. Renk yalnızca hata anlatır: Bad. -->
    <SolidColorBrush x:Key="Text"   Color="#F7F7F7"/>
    <SolidColorBrush x:Key="Muted"  Color="#ADADAD"/>
    <SolidColorBrush x:Key="Faint"  Color="#858585"/>
    <SolidColorBrush x:Key="Line"   Color="#17FFFFFF"/>
    <SolidColorBrush x:Key="Hover"  Color="#12FFFFFF"/>
    <SolidColorBrush x:Key="Bad"    Color="#FF9B9B"/>
    <FontFamily x:Key="Display">Segoe UI Variable Display, Segoe UI</FontFamily>
    <FontFamily x:Key="Icons">Segoe Fluent Icons, Segoe MDL2 Assets</FontFamily>
    <!-- Yüzeyler düz ve opaktır. Saydamlık, ışık lekesi ve kumlanma siyah zeminde çamurlu görünüyordu, geri ekleme. -->
    <SolidColorBrush x:Key="GlassFill" Color="#171717"/>
    <SolidColorBrush x:Key="GlassEdge" Color="#2C2C2C"/>

    <Style x:Key="Glass" TargetType="Border">
      <Setter Property="Background" Value="{StaticResource GlassFill}"/>
      <Setter Property="BorderBrush" Value="{StaticResource GlassEdge}"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="CornerRadius" Value="18"/>
    </Style>
    <Style x:Key="Ico" TargetType="TextBlock">
      <Setter Property="FontFamily" Value="{StaticResource Icons}"/>
      <Setter Property="VerticalAlignment" Value="Center"/>
    </Style>
    <Style x:Key="H1" TargetType="TextBlock">
      <Setter Property="Foreground" Value="{StaticResource Text}"/>
      <Setter Property="FontFamily" Value="{StaticResource Display}"/>
      <Setter Property="FontSize" Value="30"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
    </Style>
    <Style x:Key="H2" TargetType="TextBlock">
      <Setter Property="Foreground" Value="{StaticResource Text}"/>
      <Setter Property="FontSize" Value="14.5"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
    </Style>
    <Style x:Key="Sub" TargetType="TextBlock">
      <Setter Property="Foreground" Value="{StaticResource Muted}"/>
      <Setter Property="FontSize" Value="13.5"/>
      <Setter Property="TextWrapping" Value="Wrap"/>
      <Setter Property="LineHeight" Value="20"/>
    </Style>
    <Style x:Key="FactName" TargetType="TextBlock">
      <Setter Property="Foreground" Value="{StaticResource Muted}"/>
      <Setter Property="FontSize" Value="13"/>
    </Style>
    <Style x:Key="FactVal" TargetType="TextBlock">
      <Setter Property="Foreground" Value="{StaticResource Text}"/>
      <Setter Property="FontSize" Value="14"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Margin" Value="0,2,0,0"/>
      <Setter Property="TextTrimming" Value="CharacterEllipsis"/>
    </Style>

    <Style x:Key="Focus"><Setter Property="Control.Template"><Setter.Value><ControlTemplate>
      <Rectangle Stroke="#FFFFFF" StrokeThickness="2" RadiusX="13" RadiusY="13" Margin="-3"/>
    </ControlTemplate></Setter.Value></Setter></Style>

    <Style x:Key="Btn" TargetType="Button">
      <Setter Property="Foreground" Value="{StaticResource Text}"/>
      <Setter Property="Background" Value="#1AFFFFFF"/>
      <Setter Property="BorderBrush" Value="{StaticResource GlassEdge}"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="FontSize" Value="13.5"/>
      <Setter Property="Height" Value="38"/>
      <Setter Property="Padding" Value="17,0"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="Button">
          <Grid>
            <Border x:Name="b" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1" CornerRadius="11"/>
            <Border x:Name="h" Background="#FFFFFF" Opacity="0" CornerRadius="11"/>
            <ContentPresenter x:Name="c" HorizontalAlignment="Center" VerticalAlignment="Center" Margin="{TemplateBinding Padding}"/>
          </Grid>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="h" Property="Opacity" Value="0.09"/></Trigger>
            <Trigger Property="IsPressed" Value="True"><Setter TargetName="h" Property="Opacity" Value="0.18"/></Trigger>
            <Trigger Property="IsEnabled" Value="False"><Setter TargetName="b" Property="Opacity" Value="0.4"/><Setter TargetName="c" Property="Opacity" Value="0.45"/></Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>
    <Style x:Key="Primary" TargetType="Button">
      <Setter Property="Foreground" Value="#0A0A0A"/>
      <Setter Property="Background" Value="#ACC0"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="FontSize" Value="13.5"/>
      <Setter Property="Height" Value="38"/>
      <Setter Property="Padding" Value="17,0"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="Button">
          <Border x:Name="b" Background="{TemplateBinding Background}" CornerRadius="11"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center" Margin="{TemplateBinding Padding}"/></Border>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#ACC1"/></Trigger>
            <Trigger Property="IsPressed" Value="True"><Setter TargetName="b" Property="Background" Value="#ACC2"/></Trigger>
            <Trigger Property="IsEnabled" Value="False"><Setter TargetName="b" Property="Opacity" Value="0.35"/></Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>
    <Style x:Key="Danger" TargetType="Button" BasedOn="{StaticResource Btn}">
      <Setter Property="Background" Value="#1AFF7070"/>
      <Setter Property="BorderBrush" Value="#40FF8A8A"/>
      <Setter Property="Foreground" Value="{StaticResource Bad}"/>
    </Style>

    <Style x:Key="Nav" TargetType="RadioButton">
      <Setter Property="Foreground" Value="#ADADAD"/>
      <Setter Property="FontSize" Value="14"/>
      <Setter Property="Height" Value="44"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="GroupName" Value="nav"/>
      <Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="RadioButton">
          <Grid Background="Transparent">
            <StackPanel Orientation="Horizontal" VerticalAlignment="Center" Margin="16,0,0,0">
              <TextBlock Text="{Binding Tag, RelativeSource={RelativeSource TemplatedParent}}" FontFamily="{StaticResource Icons}" FontSize="17" Width="32" VerticalAlignment="Center"/>
              <ContentPresenter VerticalAlignment="Center"/>
            </StackPanel>
          </Grid>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True"><Setter Property="Foreground" Value="#FFFFFF"/></Trigger>
            <Trigger Property="IsChecked" Value="True"><Setter Property="Foreground" Value="#FFFFFF"/><Setter Property="FontWeight" Value="SemiBold"/></Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>

    <!-- büyük güç düğmesi: simge Tag'den, renk Background'dan gelir -->
    <Style x:Key="Orb" TargetType="Button">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Foreground" Value="#F7F7F7"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="Button">
          <Grid x:Name="g" RenderTransformOrigin="0.5,0.5">
            <Grid.RenderTransform><ScaleTransform x:Name="press" ScaleX="1" ScaleY="1"/></Grid.RenderTransform>
            <Ellipse Fill="{TemplateBinding Background}"/>
            <!-- camın üstten aldığı ışık -->
            <Ellipse><Ellipse.Fill><RadialGradientBrush Center="0.5,0" GradientOrigin="0.5,0" RadiusX="0.75" RadiusY="0.65"><GradientStop Color="#40FFFFFF" Offset="0"/><GradientStop Color="#00FFFFFF" Offset="1"/></RadialGradientBrush></Ellipse.Fill></Ellipse>
            <Ellipse StrokeThickness="1.2"><Ellipse.Stroke><LinearGradientBrush StartPoint="0.5,0" EndPoint="0.5,1"><GradientStop Color="#99FFFFFF" Offset="0"/><GradientStop Color="#1FFFFFFF" Offset="1"/></LinearGradientBrush></Ellipse.Stroke></Ellipse>
            <Ellipse x:Name="hover" Fill="#808080" Opacity="0"/>
            <Ellipse x:Name="focus" Stroke="#FFFFFF" StrokeThickness="2" Margin="-7" Visibility="Collapsed"/>
            <TextBlock Text="{Binding Tag, RelativeSource={RelativeSource TemplatedParent}}" FontFamily="{StaticResource Icons}" FontSize="38" Foreground="{TemplateBinding Foreground}" HorizontalAlignment="Center" VerticalAlignment="Center"/>
          </Grid>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="hover" Property="Opacity" Value="0.18"/></Trigger>
            <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="focus" Property="Visibility" Value="Visible"/></Trigger>
            <Trigger Property="IsPressed" Value="True">
              <Trigger.EnterActions><BeginStoryboard><Storyboard>
                <DoubleAnimation Storyboard.TargetName="press" Storyboard.TargetProperty="ScaleX" To="0.94" Duration="0:0:0.09"/>
                <DoubleAnimation Storyboard.TargetName="press" Storyboard.TargetProperty="ScaleY" To="0.94" Duration="0:0:0.09"/>
              </Storyboard></BeginStoryboard></Trigger.EnterActions>
              <Trigger.ExitActions><BeginStoryboard><Storyboard>
                <DoubleAnimation Storyboard.TargetName="press" Storyboard.TargetProperty="ScaleX" To="1" Duration="0:0:0.22"><DoubleAnimation.EasingFunction><CubicEase EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                <DoubleAnimation Storyboard.TargetName="press" Storyboard.TargetProperty="ScaleY" To="1" Duration="0:0:0.22"><DoubleAnimation.EasingFunction><CubicEase EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
              </Storyboard></BeginStoryboard></Trigger.ExitActions>
            </Trigger>
            <Trigger Property="IsEnabled" Value="False"><Setter TargetName="g" Property="Opacity" Value="0.6"/></Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>

    <!-- açma kapama anahtarlı satır: açıkken beyaz, kapalıyken cam -->
    <Style x:Key="SwitchRow" TargetType="ToggleButton">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Padding" Value="0,15"/>
      <Setter Property="BorderThickness" Value="0,0,0,1"/>
      <Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="ToggleButton">
          <Border x:Name="card" Background="Transparent" BorderBrush="{StaticResource Line}" BorderThickness="{TemplateBinding BorderThickness}" Padding="{TemplateBinding Padding}">
            <DockPanel>
              <Border x:Name="track" DockPanel.Dock="Right" Width="42" Height="24" CornerRadius="12" BorderThickness="1" BorderBrush="#33FFFFFF" VerticalAlignment="Center" Margin="16,0,0,0">
                <Border.Background><SolidColorBrush x:Name="trackBrush" Color="#14FFFFFF"/></Border.Background>
                <Ellipse Width="16" Height="16" HorizontalAlignment="Left" Margin="3,0,0,0">
                  <Ellipse.Fill><SolidColorBrush x:Name="knobBrush" Color="#ADADAD"/></Ellipse.Fill>
                  <Ellipse.RenderTransform><TranslateTransform x:Name="knobMove" X="0"/></Ellipse.RenderTransform>
                </Ellipse>
              </Border>
              <ContentPresenter VerticalAlignment="Center" HorizontalAlignment="Stretch"/>
            </DockPanel>
          </Border>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="track" Property="BorderBrush" Value="#80FFFFFF"/></Trigger>
            <Trigger Property="IsChecked" Value="True">
              <Trigger.EnterActions><BeginStoryboard><Storyboard>
                <DoubleAnimation Storyboard.TargetName="knobMove" Storyboard.TargetProperty="X" To="18" Duration="0:0:0.2"><DoubleAnimation.EasingFunction><CubicEase EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                <ColorAnimation Storyboard.TargetName="trackBrush" Storyboard.TargetProperty="Color" To="#ACC0" Duration="0:0:0.2"/>
                <ColorAnimation Storyboard.TargetName="knobBrush" Storyboard.TargetProperty="Color" To="#0A0A0A" Duration="0:0:0.2"/>
              </Storyboard></BeginStoryboard></Trigger.EnterActions>
              <Trigger.ExitActions><BeginStoryboard><Storyboard>
                <DoubleAnimation Storyboard.TargetName="knobMove" Storyboard.TargetProperty="X" To="0" Duration="0:0:0.2"><DoubleAnimation.EasingFunction><CubicEase EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                <ColorAnimation Storyboard.TargetName="trackBrush" Storyboard.TargetProperty="Color" To="#14FFFFFF" Duration="0:0:0.2"/>
                <ColorAnimation Storyboard.TargetName="knobBrush" Storyboard.TargetProperty="Color" To="#ADADAD" Duration="0:0:0.2"/>
              </Storyboard></BeginStoryboard></Trigger.ExitActions>
            </Trigger>
            <Trigger Property="IsEnabled" Value="False"><Setter TargetName="card" Property="Opacity" Value="0.5"/></Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>
    <Style x:Key="LinkRow" TargetType="Button">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="Button">
          <DockPanel Background="Transparent">
            <TextBlock x:Name="go" DockPanel.Dock="Right" Text="&#xE76C;" Style="{StaticResource Ico}" FontSize="13" Foreground="{StaticResource Faint}" Margin="16,0,14,0"/>
            <ContentPresenter VerticalAlignment="Center"/>
          </DockPanel>
          <ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="go" Property="Foreground" Value="#FFFFFF"/></Trigger></ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>

    <Style x:Key="Faq" TargetType="ToggleButton">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Foreground" Value="{StaticResource Text}"/>
      <Setter Property="FontSize" Value="14.5"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="ToggleButton">
          <DockPanel Background="Transparent">
            <TextBlock x:Name="i" DockPanel.Dock="Right" Text="&#xE70D;" Style="{StaticResource Ico}" FontSize="12" Foreground="#ADADAD" Margin="12,0,4,0"/>
            <ContentPresenter VerticalAlignment="Center" Margin="0,14"/>
          </DockPanel>
          <ControlTemplate.Triggers>
            <Trigger Property="IsChecked" Value="True"><Setter TargetName="i" Property="Text" Value="&#xE70E;"/></Trigger>
            <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="i" Property="Foreground" Value="#FFFFFF"/></Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>

    <Style x:Key="Opt" TargetType="RadioButton">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="GroupName" Value="mode"/>
      <Setter Property="Foreground" Value="{StaticResource Text}"/>
      <Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="RadioButton">
          <Border x:Name="b" Background="Transparent" CornerRadius="9" Padding="10,8">
            <StackPanel Orientation="Horizontal">
              <Grid Width="18" Height="18" Margin="0,0,12,0">
                <Ellipse x:Name="ring" Stroke="#66FFFFFF" StrokeThickness="1.5"/>
                <Ellipse x:Name="dot" Width="8" Height="8" Fill="#0A0A0A" Visibility="Collapsed"/>
              </Grid>
              <ContentPresenter VerticalAlignment="Center"/>
            </StackPanel>
          </Border>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="{StaticResource Hover}"/></Trigger>
            <Trigger Property="IsChecked" Value="True">
              <Setter TargetName="ring" Property="Stroke" Value="#ACC0"/><Setter TargetName="ring" Property="Fill" Value="#ACC0"/>
              <Setter TargetName="dot" Property="Visibility" Value="Visible"/>
            </Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>

    <Style x:Key="Tab" TargetType="RadioButton">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="GroupName" Value="settab"/>
      <Setter Property="Foreground" Value="#ADADAD"/>
      <Setter Property="FontSize" Value="14"/>
      <Setter Property="Margin" Value="0,0,0,4"/>
      <Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="RadioButton">
          <Border x:Name="b" Background="Transparent" BorderBrush="Transparent" BorderThickness="1" CornerRadius="11" Padding="14,9"><ContentPresenter VerticalAlignment="Center"/></Border>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True"><Setter Property="Foreground" Value="#FFFFFF"/></Trigger>
            <Trigger Property="IsChecked" Value="True">
              <Setter TargetName="b" Property="Background" Value="{StaticResource GlassFill}"/>
              <Setter TargetName="b" Property="BorderBrush" Value="{StaticResource GlassEdge}"/>
              <Setter Property="Foreground" Value="#FFFFFF"/><Setter Property="FontWeight" Value="SemiBold"/>
            </Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>

    <Style x:Key="Pill" TargetType="RadioButton">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Foreground" Value="#ADADAD"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="RadioButton">
          <Border x:Name="b" Background="Transparent" CornerRadius="8" Padding="13,7"><ContentPresenter HorizontalAlignment="Center"/></Border>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True"><Setter Property="Foreground" Value="#FFFFFF"/></Trigger>
            <Trigger Property="IsChecked" Value="True"><Setter TargetName="b" Property="Background" Value="#ACC0"/><Setter Property="Foreground" Value="#0A0A0A"/></Trigger>
            <Trigger Property="IsEnabled" Value="False"><Setter TargetName="b" Property="Opacity" Value="0.5"/></Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>

    <Style x:Key="Swatch" TargetType="RadioButton">
      <Setter Property="Cursor" Value="Hand"/><Setter Property="GroupName" Value="accent"/><Setter Property="Margin" Value="0,0,12,0"/>
      <Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="RadioButton">
          <Grid Width="40" Height="40"><Ellipse x:Name="r" Stroke="#33FFFFFF" StrokeThickness="1.5"/><Ellipse Margin="6" Fill="{TemplateBinding Background}"/></Grid>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="r" Property="Stroke" Value="#99FFFFFF"/></Trigger>
            <Trigger Property="IsChecked" Value="True"><Setter TargetName="r" Property="Stroke" Value="#FFFFFF"/><Setter TargetName="r" Property="StrokeThickness" Value="2"/></Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>

    <Style x:Key="Input" TargetType="TextBox">
      <Setter Property="Foreground" Value="{StaticResource Text}"/>
      <Setter Property="CaretBrush" Value="#FFFFFF"/>
      <Setter Property="SelectionBrush" Value="#808080"/>
      <Setter Property="FontSize" Value="14"/>
      <Setter Property="Height" Value="38"/>
      <Setter Property="VerticalContentAlignment" Value="Center"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="TextBox">
          <Border x:Name="b" Background="#66000000" BorderBrush="#2EFFFFFF" BorderThickness="1" CornerRadius="11" Padding="12,0">
            <ScrollViewer x:Name="PART_ContentHost" VerticalAlignment="Center"/>
          </Border>
          <ControlTemplate.Triggers>
            <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="#ACC0"/></Trigger>
            <Trigger Property="IsEnabled" Value="False"><Setter TargetName="b" Property="Opacity" Value="0.5"/></Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>

    <Style x:Key="Chrome" TargetType="Button">
      <Setter Property="Foreground" Value="#ADADAD"/>
      <Setter Property="Width" Value="44"/><Setter Property="Height" Value="34"/>
      <Setter Property="FontFamily" Value="{StaticResource Icons}"/><Setter Property="FontSize" Value="10"/>
      <Setter Property="Focusable" Value="False"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="Button">
          <Border x:Name="b" Background="Transparent" CornerRadius="9"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
          <ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#1FFFFFFF"/><Setter Property="Foreground" Value="#FFFFFF"/></Trigger></ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>

    <!-- ince kaydırma çubuğu -->
    <Style TargetType="ScrollBar">
      <Setter Property="Width" Value="9"/><Setter Property="MinWidth" Value="0"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="ScrollBar">
          <Track x:Name="PART_Track" IsDirectionReversed="True">
            <Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType="Thumb">
              <Border x:Name="t" Background="#33FFFFFF" CornerRadius="3" Margin="3,0,1,0"/>
              <ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="t" Property="Background" Value="#80FFFFFF"/></Trigger></ControlTemplate.Triggers>
            </ControlTemplate></Thumb.Template></Thumb></Track.Thumb>
          </Track>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>
  </Window.Resources>

  <Grid>
  <Rectangle Fill="#0D0D0D"/>
  <Grid x:Name="Root" ClipToBounds="True">
    <!-- kenar menü: seçili sayfanın işareti Show-Page ile kayar -->
    <Border x:Name="DragSide" Width="216" HorizontalAlignment="Left" Background="#141414" BorderBrush="#262626" BorderThickness="0,0,1,0">
      <Grid>
        <StackPanel Orientation="Horizontal" VerticalAlignment="Top" Margin="20,24,0,0">
          <Viewbox Width="34" Height="34"><Border Width="32" Height="32" CornerRadius="8.5" Background="#F7F7F7"><Canvas><Path Fill="#0A0A0A" Stroke="#0A0A0A" StrokeThickness="3" StrokeLineJoin="Round" Data="F1 M30.92,12 L92.92,12 L86.46,31 L45.46,31 L42.23,40.5 L57.23,40.5 L50.77,59.5 L35.77,59.5 L32.54,69 L73.54,69 L67.08,88 L5.08,88 Z M66.23,40.5 L81.23,40.5 L74.77,59.5 L59.77,59.5 Z"><Path.RenderTransform><MatrixTransform Matrix="0.21,0,0,0.21,5.71,5.5"/></Path.RenderTransform></Path></Canvas></Border></Viewbox>
          <TextBlock Text="EMYDPI" Style="{StaticResource H1}" FontSize="19" FontWeight="Bold" Margin="12,0,0,1" VerticalAlignment="Center"/>
        </StackPanel>
        <Grid VerticalAlignment="Top" Margin="12,88,12,0">
          <Border x:Name="NavMark" Height="44" VerticalAlignment="Top" IsHitTestVisible="False" Background="#262626" CornerRadius="13">
            <Border.RenderTransform><TranslateTransform x:Name="NavMarkMove" Y="0"/></Border.RenderTransform>
          </Border>
          <StackPanel>
            <RadioButton x:Name="NavHome" Style="{StaticResource Nav}" Tag="&#xE80F;" Content="Durum" IsChecked="True"/>
            <RadioButton x:Name="NavSites" Style="{StaticResource Nav}" Tag="&#xE774;" Content="Siteler"/>
            <RadioButton x:Name="NavLan" Style="{StaticResource Nav}" Tag="&#xE7FC;" Content="Ev Modu"/>
            <RadioButton x:Name="NavTest" Style="{StaticResource Nav}" Tag="&#xE9D9;" Content="Test"/>
            <RadioButton x:Name="NavLog"  Style="{StaticResource Nav}" Tag="&#xE8FD;" Content="Günlük"/>
            <RadioButton x:Name="NavSet"  Style="{StaticResource Nav}" Tag="&#xE713;" Content="Ayarlar"/>
            <RadioButton x:Name="NavHelp" Style="{StaticResource Nav}" Tag="&#xE897;" Content="Yardım"/>
          </StackPanel>
        </Grid>
        <TextBlock x:Name="RailVer" Foreground="{StaticResource Faint}" FontSize="12.5" VerticalAlignment="Bottom" Margin="28,0,0,22"/>
      </Grid>
    </Border>

    <!-- üst kenar: pencereyi tutup taşıma alanı ve pencere düğmeleri -->
    <Border x:Name="TitleBar" Panel.ZIndex="6" Height="48" VerticalAlignment="Top" Margin="216,0,0,0" Background="Transparent">
      <DockPanel LastChildFill="False">
        <Button x:Name="CloseBtn" DockPanel.Dock="Right" Style="{StaticResource Chrome}" Margin="0,0,8,0" Content="&#xE8BB;" ToolTip="Kapat"/>
        <Button x:Name="MinBtn" DockPanel.Dock="Right" Style="{StaticResource Chrome}" Content="&#xE921;" ToolTip="Küçült"/>
        <Button x:Name="MiniBtn" DockPanel.Dock="Right" Style="{StaticResource Chrome}" FontSize="13" Content="&#xE73F;" ToolTip="Küçük pencere"/>
        <Button x:Name="UpdateBtn" DockPanel.Dock="Right" Visibility="Collapsed" Style="{StaticResource Primary}" Height="30" FontSize="13" Padding="13,0" Margin="0,0,10,0" Content="Yeni sürüm var"/>
      </DockPanel>
    </Border>

    <!-- DURUM -->
    <Grid x:Name="PageHome" Margin="248,52,32,26">
      <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition/></Grid.RowDefinitions>
      <!-- durum alanı: rengi ve hareketi Set-State / Set-Orb ayarlar -->
      <Grid x:Name="Hero" Height="248">
        <Grid Width="232" Height="232" HorizontalAlignment="Right" VerticalAlignment="Top" Margin="0,0,8,0">
          <Grid Width="180" Height="180" VerticalAlignment="Top" Margin="0,8,0,0">
            <Ellipse x:Name="Ripple1" Width="136" Height="136" StrokeThickness="1.2" Opacity="0" IsHitTestVisible="False" RenderTransformOrigin="0.5,0.5"><Ellipse.RenderTransform><ScaleTransform x:Name="Ripple1Scale" ScaleX="1" ScaleY="1"/></Ellipse.RenderTransform></Ellipse>
            <Ellipse x:Name="Ripple2" Width="136" Height="136" StrokeThickness="1.2" Opacity="0" IsHitTestVisible="False" RenderTransformOrigin="0.5,0.5"><Ellipse.RenderTransform><ScaleTransform x:Name="Ripple2Scale" ScaleX="1" ScaleY="1"/></Ellipse.RenderTransform></Ellipse>
            <Ellipse Width="172" Height="172" Stroke="#1FFFFFFF" StrokeThickness="1.5" IsHitTestVisible="False"/>
            <Ellipse x:Name="OrbArc" Width="172" Height="172" StrokeThickness="2.5" StrokeDashArray="46 170" StrokeDashCap="Round" Opacity="0" IsHitTestVisible="False" RenderTransformOrigin="0.5,0.5"><Ellipse.RenderTransform><RotateTransform x:Name="OrbSpin" Angle="-90"/></Ellipse.RenderTransform></Ellipse>
            <Button x:Name="PowerBtn" Width="136" Height="136" Style="{StaticResource Orb}" Tag="&#xE7E8;" Content="Başlat"/>
          </Grid>
          <TextBlock x:Name="PowerLabel" Text="Başlat" HorizontalAlignment="Center" VerticalAlignment="Bottom" Margin="0,0,0,14" Foreground="{StaticResource Text}" FontWeight="SemiBold" IsHitTestVisible="False"/>
        </Grid>
        <StackPanel Margin="0,2,256,0" VerticalAlignment="Top">
          <TextBlock x:Name="StateText" Text="Durum okunuyor" Style="{StaticResource H1}" FontSize="50" Margin="-3,0,0,0"/>
          <TextBlock x:Name="StateSub" Text="Birkaç saniye sürer." Style="{StaticResource Sub}" FontSize="15" LineHeight="23" Margin="0,8,0,0" MaxWidth="470" HorizontalAlignment="Left"/>
          <Button x:Name="InstallBtn" Style="{StaticResource Primary}" MinWidth="112" HorizontalAlignment="Left" Margin="0,13,0,0" Content="Kur"/>
        </StackPanel>
        <StackPanel Orientation="Horizontal" VerticalAlignment="Bottom" Margin="0,0,256,14">
          <StackPanel Margin="0,0,34,0"><TextBlock Text="Yöntem" Style="{StaticResource FactName}"/><TextBlock x:Name="ModeVal" Text="-" Style="{StaticResource FactVal}"/></StackPanel>
          <StackPanel Margin="0,0,34,0"><TextBlock Text="DNS" Style="{StaticResource FactName}"/><TextBlock x:Name="DnsVal" Text="-" Style="{StaticResource FactVal}"/></StackPanel>
          <StackPanel><TextBlock Text="Discord köprüsü" Style="{StaticResource FactName}"/><TextBlock x:Name="BridgeVal" Text="-" Style="{StaticResource FactVal}"/></StackPanel>
        </StackPanel>
      </Grid>

      <Border x:Name="ProblemBox" Grid.Row="1" Visibility="Collapsed" Background="#1FFF6B6B" BorderBrush="#40FF8A8A" BorderThickness="1" CornerRadius="14" Padding="16,9" Margin="0,2,0,10">
        <DockPanel>
          <TextBlock Text="&#xE7BA;" Style="{StaticResource Ico}" FontSize="16" Foreground="{StaticResource Bad}" Margin="0,0,12,0"/>
          <Button x:Name="ProblemBtn" DockPanel.Dock="Right" Style="{StaticResource Primary}" Height="34" Padding="14,0" Margin="14,0,0,0" VerticalAlignment="Center" Content="Onar"/>
          <TextBlock x:Name="ProblemText" Foreground="#FFE3E3" FontSize="13" TextWrapping="Wrap" LineHeight="19" VerticalAlignment="Center"/>
        </DockPanel>
      </Border>

      <Grid Grid.Row="2">
        <Grid x:Name="Facts">
          <Grid.ColumnDefinitions><ColumnDefinition Width="1.18*"/><ColumnDefinition Width="16"/><ColumnDefinition/></Grid.ColumnDefinitions>
          <!-- servis satırları: isimden sonraki nokta durumu gösterir (Set-Route) -->
          <Border x:Name="ServiceCard" Style="{StaticResource Glass}" Padding="20,16,20,6">
            <Grid x:Name="Tiles">
              <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition/><RowDefinition/><RowDefinition/><RowDefinition/><RowDefinition/></Grid.RowDefinitions>
              <TextBlock Text="Neler açılsın?" Style="{StaticResource H2}" Margin="0,0,0,4"/>
              <ToggleButton x:Name="SwAll" Grid.Row="1" Style="{StaticResource SwitchRow}" Padding="0" IsChecked="False" AutomationProperties.Name="Tüm siteler" ToolTip="Oyunlar ve kendi bağlantısını kuran uygulamalar etkilenmez.">
                <StackPanel Orientation="Horizontal"><Grid Width="24" Margin="0,0,16,0"><TextBlock Text="&#xE774;" Style="{StaticResource Ico}" FontSize="19" Foreground="{StaticResource Text}" HorizontalAlignment="Center"/></Grid><StackPanel VerticalAlignment="Center"><StackPanel Orientation="Horizontal"><TextBlock Text="Tüm siteler" Style="{StaticResource H2}"/><Ellipse x:Name="RouteAll" Width="7" Height="7" Margin="9,3,0,0" VerticalAlignment="Center" StrokeThickness="1.2"/></StackPanel><TextBlock x:Name="SubAll" Text="Tarayıcıda açtığın her site" Style="{StaticResource FactName}" FontSize="12.5" Margin="0,1,0,0" MaxWidth="270" TextTrimming="CharacterEllipsis"/></StackPanel></StackPanel>
              </ToggleButton>
              <ToggleButton x:Name="CbDiscord" Grid.Row="2" Style="{StaticResource SwitchRow}" Padding="0" IsChecked="True" AutomationProperties.Name="Discord">
                <StackPanel Orientation="Horizontal"><Grid Width="24" Margin="0,0,16,0"><Viewbox Width="19" Height="19"><Canvas Width="24" Height="24"><Path Fill="#F7F7F7" Data="M20.317 4.3698a19.7913 19.7913 0 00-4.8851-1.5152.0741.0741 0 00-.0785.0371c-.211.3753-.4447.8648-.6083 1.2495-1.8447-.2762-3.68-.2762-5.4868 0-.1636-.3933-.4058-.8742-.6177-1.2495a.077.077 0 00-.0785-.037 19.7363 19.7363 0 00-4.8852 1.515.0699.0699 0 00-.0321.0277C.5334 9.0458-.319 13.5799.0992 18.0578a.0824.0824 0 00.0312.0561c2.0528 1.5076 4.0413 2.4228 5.9929 3.0294a.0777.0777 0 00.0842-.0276c.4616-.6304.8731-1.2952 1.226-1.9942a.076.076 0 00-.0416-.1057c-.6528-.2476-1.2743-.5495-1.8722-.8923a.077.077 0 01-.0076-.1277c.1258-.0943.2517-.1923.3718-.2914a.0743.0743 0 01.0776-.0105c3.9278 1.7933 8.18 1.7933 12.0614 0a.0739.0739 0 01.0785.0095c.1202.099.246.1981.3728.2924a.077.077 0 01-.0066.1276 12.2986 12.2986 0 01-1.873.8914.0766.0766 0 00-.0407.1067c.3604.698.7719 1.3628 1.225 1.9932a.076.076 0 00.0842.0286c1.961-.6067 3.9495-1.5219 6.0023-3.0294a.077.077 0 00.0313-.0552c.5004-5.177-.8382-9.6739-3.5485-13.6604a.061.061 0 00-.0312-.0286zM8.02 15.3312c-1.1825 0-2.1569-1.0857-2.1569-2.419 0-1.3332.9555-2.4189 2.157-2.4189 1.2108 0 2.1757 1.0952 2.1568 2.419 0 1.3332-.9555 2.4189-2.1569 2.4189zm7.9748 0c-1.1825 0-2.1569-1.0857-2.1569-2.419 0-1.3332.9554-2.4189 2.1569-2.4189 1.2108 0 2.1757 1.0952 2.1568 2.419 0 1.3332-.946 2.4189-2.1568 2.4189Z"/></Canvas></Viewbox></Grid><StackPanel VerticalAlignment="Center"><StackPanel Orientation="Horizontal"><TextBlock Text="Discord" Style="{StaticResource H2}"/><Ellipse x:Name="RouteDiscord" Width="7" Height="7" Margin="9,3,0,0" VerticalAlignment="Center" StrokeThickness="1.2"/></StackPanel><TextBlock x:Name="SubDiscord" Text="Mesaj ve ses" Style="{StaticResource FactName}" FontSize="12.5" Margin="0,1,0,0" MaxWidth="250" TextTrimming="CharacterEllipsis"/></StackPanel></StackPanel>
              </ToggleButton>
              <ToggleButton x:Name="CbRoblox" Grid.Row="3" Style="{StaticResource SwitchRow}" Padding="0" IsChecked="True" AutomationProperties.Name="Roblox">
                <StackPanel Orientation="Horizontal"><Grid Width="24" Margin="0,0,16,0"><Viewbox Width="19" Height="19"><Canvas Width="24" Height="24"><Path Fill="#F7F7F7" Data="M18.926 23.998 0 18.892 5.075.002 24 5.108ZM15.348 10.09l-5.282-1.453-1.414 5.273 5.282 1.453z"/></Canvas></Viewbox></Grid><StackPanel VerticalAlignment="Center"><StackPanel Orientation="Horizontal"><TextBlock Text="Roblox" Style="{StaticResource H2}"/><Ellipse x:Name="RouteRoblox" Width="7" Height="7" Margin="9,3,0,0" VerticalAlignment="Center" StrokeThickness="1.2"/></StackPanel><TextBlock x:Name="SubRoblox" Text="Giriş ve oyun" Style="{StaticResource FactName}" FontSize="12.5" Margin="0,1,0,0" MaxWidth="250" TextTrimming="CharacterEllipsis"/></StackPanel></StackPanel>
              </ToggleButton>
              <ToggleButton x:Name="CbWattpad" Grid.Row="4" Style="{StaticResource SwitchRow}" Padding="0" IsChecked="False" AutomationProperties.Name="Wattpad">
                <StackPanel Orientation="Horizontal"><Grid Width="24" Margin="0,0,16,0"><Viewbox Width="19" Height="19"><Canvas Width="24" Height="24"><Path Fill="#F7F7F7" Data="M13.034 3.09c-1.695.113-3.9 2.027-6.9 6.947.245-2.758.345-4.716-.857-5.743-.823-.702-2.764-.974-3.926.536C.18 6.349-.09 9.312.024 12.432c.238 6.518 2.544 8.487 4.59 8.487h.001c3.623 0 4.13-4.439 6.604-8.4-.09 1.416-.008 2.668.266 3.532 1.078 3.398 4.784 3.663 6.467.21 2.374-4.87 3.058-6.016 5.453-9.521 1.58-2.314-.252-3.812-2.374-2.735-1.09.554-2.86 1.935-5.065 4.867.387-2.23.28-5.996-2.932-5.782z"/></Canvas></Viewbox></Grid><StackPanel VerticalAlignment="Center"><StackPanel Orientation="Horizontal"><TextBlock Text="Wattpad" Style="{StaticResource H2}"/><Ellipse x:Name="RouteWattpad" Width="7" Height="7" Margin="9,3,0,0" VerticalAlignment="Center" StrokeThickness="1.2"/></StackPanel><TextBlock x:Name="SubWattpad" Text="Hikâye ve kapak" Style="{StaticResource FactName}" FontSize="12.5" Margin="0,1,0,0" MaxWidth="250" TextTrimming="CharacterEllipsis"/></StackPanel></StackPanel>
              </ToggleButton>
              <Button x:Name="SitesCard" Grid.Row="5" Style="{StaticResource LinkRow}" AutomationProperties.Name="Sitelerim">
                <StackPanel Orientation="Horizontal"><Grid Width="24" Margin="0,0,16,0"><TextBlock Text="&#xE71D;" Style="{StaticResource Ico}" FontSize="19" Foreground="{StaticResource Text}" HorizontalAlignment="Center"/></Grid><StackPanel VerticalAlignment="Center"><StackPanel Orientation="Horizontal"><TextBlock Text="Sitelerim" Style="{StaticResource H2}"/><Ellipse x:Name="RouteSites" Width="7" Height="7" Margin="9,3,0,0" VerticalAlignment="Center" StrokeThickness="1.2"/></StackPanel><TextBlock x:Name="SubSites" Text="Site ekle" Style="{StaticResource FactName}" FontSize="12.5" Margin="0,1,0,0" MaxWidth="250" TextTrimming="CharacterEllipsis"/></StackPanel></StackPanel>
              </Button>
            </Grid>
          </Border>
          <Border x:Name="FootBar" Grid.Column="2" Style="{StaticResource Glass}" Padding="20,16,20,18">
            <DockPanel>
              <TextBlock DockPanel.Dock="Top" Text="Son olaylar" Style="{StaticResource H2}" Margin="0,0,0,8"/>
              <StackPanel DockPanel.Dock="Bottom">
                <TextBlock Text="Bilgisayar açılınca" Style="{StaticResource FactName}" Margin="0,0,0,8"/>
                <Border Background="#66000000" BorderBrush="#1FFFFFFF" BorderThickness="1" CornerRadius="11" Padding="3" HorizontalAlignment="Left">
                  <StackPanel x:Name="StartupPanel" Orientation="Horizontal">
                    <RadioButton x:Name="StartAuto" Style="{StaticResource Pill}" GroupName="startup" IsChecked="True" Content="Kendisi başlasın"/>
                    <RadioButton x:Name="StartManual" Style="{StaticResource Pill}" GroupName="startup" Content="Ben başlatırım"/>
                  </StackPanel>
                </Border>
              </StackPanel>
              <StackPanel ClipToBounds="True">
                <DockPanel x:Name="LastRow" Height="27">
                  <Ellipse x:Name="LastDot" Width="7" Height="7" Fill="#4DFFFFFF" VerticalAlignment="Center" Margin="1,1,12,0"/>
                  <TextBlock x:Name="LastVal" Text="-" Foreground="{StaticResource Text}" FontSize="13" TextTrimming="CharacterEllipsis" VerticalAlignment="Center"/>
                </DockPanel>
                <StackPanel x:Name="LastOld"/>
              </StackPanel>
            </DockPanel>
          </Border>
        </Grid>
        <Border x:Name="WorkBox" Visibility="Collapsed" Style="{StaticResource Glass}" Padding="22,18,12,18">
          <DockPanel>
            <Button x:Name="BackBtn" DockPanel.Dock="Bottom" Style="{StaticResource Btn}" HorizontalAlignment="Left" Margin="0,12,0,0" Content="Geri dön"/>
            <ScrollViewer x:Name="WorkScroll" VerticalScrollBarVisibility="Auto" Focusable="False"><StackPanel x:Name="WorkList" Margin="0,0,8,0"/></ScrollViewer>
          </DockPanel>
        </Border>
      </Grid>
    </Grid>

    <!-- EV MODU: adımlar ve cihazlar $HomeDevices listesinden gelir -->
    <Grid x:Name="PageLan" Margin="248,52,32,26" Visibility="Collapsed">
      <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition/></Grid.RowDefinitions>
      <DockPanel Margin="0,0,0,18">
        <Button x:Name="LanSwitch" DockPanel.Dock="Right" Style="{StaticResource Primary}" MinWidth="132" VerticalAlignment="Center" Margin="24,0,0,0" Content="Ev Modunu aç"/>
        <StackPanel>
          <TextBlock Text="Ev Modu" Style="{StaticResource H1}"/>
          <TextBlock x:Name="LanIntro" Style="{StaticResource Sub}" Margin="0,4,0,0" Text="Evdeki konsol, telefon ve TV bu bilgisayar üzerinden bağlanır. Cihazını seç, adımları sırayla yap."/>
        </StackPanel>
      </DockPanel>
      <Grid Grid.Row="1">
        <Grid.ColumnDefinitions><ColumnDefinition Width="212"/><ColumnDefinition Width="16"/><ColumnDefinition/></Grid.ColumnDefinitions>
        <ScrollViewer VerticalScrollBarVisibility="Auto" Focusable="False"><StackPanel x:Name="LanDevices"/></ScrollViewer>
        <Border Grid.Column="2" Style="{StaticResource Glass}" Padding="24,20,14,18">
          <DockPanel>
            <DockPanel DockPanel.Dock="Top" Margin="0,0,10,14">
              <StackPanel x:Name="LanAddrBox" DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Center">
                <StackPanel Margin="0,0,14,0"><TextBlock x:Name="LanAddrName" Text="Yazacağın adres" Style="{StaticResource FactName}" HorizontalAlignment="Right"/><TextBlock x:Name="LanAddr" Text="-" Style="{StaticResource H1}" FontSize="22" HorizontalAlignment="Right"/></StackPanel>
                <Button x:Name="LanCopy" Style="{StaticResource Btn}" VerticalAlignment="Center" Padding="13,0" Content="Kopyala"/>
              </StackPanel>
              <TextBlock x:Name="LanName" Style="{StaticResource H1}" FontSize="22" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
            </DockPanel>
            <Border x:Name="LanTabs" DockPanel.Dock="Top" Background="#66000000" BorderBrush="#1FFFFFFF" BorderThickness="1" CornerRadius="11" Padding="3" HorizontalAlignment="Left" Margin="0,0,0,14">
              <StackPanel Orientation="Horizontal">
                <RadioButton x:Name="LanSetup" Style="{StaticResource Pill}" GroupName="lantab" Content="Kurulum" IsChecked="True"/>
                <RadioButton x:Name="LanRevert" Style="{StaticResource Pill}" GroupName="lantab" Content="Geri alma"/>
                <RadioButton x:Name="LanTips" Style="{StaticResource Pill}" GroupName="lantab" Content="Çalışmıyorsa"/>
              </StackPanel>
            </Border>
            <DockPanel x:Name="LanFoot" DockPanel.Dock="Bottom" Margin="0,14,10,0">
              <Button x:Name="LanMark" DockPanel.Dock="Right" Style="{StaticResource Btn}" Content="Bu cihazda kurdum"/>
              <TextBlock x:Name="LanMarkText" Style="{StaticResource Sub}" FontSize="13" VerticalAlignment="Center" Margin="0,0,16,0"/>
            </DockPanel>
            <ScrollViewer x:Name="LanScroll" VerticalScrollBarVisibility="Auto" Focusable="False"><StackPanel x:Name="LanSteps" Margin="0,6,10,0"/></ScrollViewer>
          </DockPanel>
        </Border>
      </Grid>
    </Grid>

    <Grid x:Name="PageSites" Margin="248,52,32,26" Visibility="Collapsed">
      <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
      <DockPanel Margin="0,0,0,16">
        <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Top" Margin="24,4,0,0">
          <Button x:Name="ShareBtn" Style="{StaticResource Btn}" Content="Listemi paylaş"/>
          <Button x:Name="CodeBtn" Style="{StaticResource Btn}" Margin="10,0,0,0" Content="Kodla ekle"/>
        </StackPanel>
        <StackPanel>
          <TextBlock Text="Sitelerim" Style="{StaticResource H1}"/>
          <TextBlock Style="{StaticResource Sub}" Margin="0,4,0,0" Text="Açılmayan sitenin adresini yazıp Denetle'ye bas: EMYDPI'nin açıp açamayacağını söyler."/>
        </StackPanel>
      </DockPanel>
      <Grid Grid.Row="1">
        <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
        <TextBox x:Name="SiteBox" Style="{StaticResource Input}" MaxLength="24000" AutomationProperties.Name="Site adresi"/>
        <TextBlock x:Name="SiteHint" Text="Örnek: ornek.com" Foreground="{StaticResource Faint}" FontSize="14" Margin="14,0,0,0" VerticalAlignment="Center" IsHitTestVisible="False"/>
        <Button x:Name="SiteCheckBtn" Grid.Column="1" Style="{StaticResource Btn}" Margin="10,0,0,0" Content="Denetle"/>
        <Button x:Name="SiteAddBtn" Grid.Column="2" Style="{StaticResource Primary}" Margin="10,0,0,0" Content="Ekle"/>
      </Grid>
      <DockPanel Grid.Row="2" Margin="0,12,0,0" x:Name="PackRow"><TextBlock Text="Hazır paketler" Style="{StaticResource FactName}" VerticalAlignment="Center" Margin="2,0,14,0"/><StackPanel x:Name="PackList" Orientation="Horizontal"/></DockPanel>
      <Border x:Name="SiteResult" Grid.Row="3" Visibility="Collapsed" Style="{StaticResource Glass}" Padding="18,14,10,14" Margin="0,14,0,0" MaxHeight="170">
        <ScrollViewer x:Name="SiteScroll" VerticalScrollBarVisibility="Auto" Focusable="False"><StackPanel x:Name="SiteOut" Margin="0,0,8,0"/></ScrollViewer>
      </Border>
      <Border Grid.Row="4" Style="{StaticResource Glass}" Padding="24,6,12,6" Margin="0,16,0,0"><ScrollViewer VerticalScrollBarVisibility="Auto" Focusable="False">
        <StackPanel>
          <StackPanel x:Name="SiteList" Margin="0,0,12,0"/>
          <TextBlock x:Name="SiteEmpty" Style="{StaticResource Sub}" Margin="0,18,0,0" Text="Henüz site eklemedin."/>
        </StackPanel>
      </ScrollViewer></Border>
      <TextBlock Grid.Row="5" Style="{StaticResource Sub}" Margin="0,12,0,0" Text="Yalnızca adına göre engellenen siteler açılır. Adresi (IP) engellenen sitelerde ve oyunların kendi bağlantılarında işe yaramaz. Resimleri gelmiyorsa satırındaki büyüteçle yardımcı adreslerini bul. Tek tek eklemek istemiyorsan Durum sayfasında Tüm siteler'i aç."/>
    </Grid>

    <Grid x:Name="PageTest" Margin="248,52,32,26" Visibility="Collapsed">
      <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
      <Grid Margin="0,0,0,18">
        <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
        <StackPanel Margin="0,0,24,0">
          <TextBlock Text="Hattında ne çalışıyor?" Style="{StaticResource H1}"/>
          <TextBlock Style="{StaticResource Sub}" Margin="0,4,0,0" Text="Tüm yöntemleri dener, çalışanların en hızlısını seçip kaydeder. 10-20 saniye sürer."/>
        </StackPanel>
        <Button x:Name="TestBtn" Grid.Column="1" Style="{StaticResource Primary}" VerticalAlignment="Top" Margin="0,4,0,0" Content="Testi başlat"/>
      </Grid>
      <Border Grid.Row="1" Style="{StaticResource Glass}" Padding="20,16,10,16">
        <ScrollViewer x:Name="TestScroll" VerticalScrollBarVisibility="Auto" Focusable="False">
          <StackPanel x:Name="TestList" Margin="0,0,10,0">
            <TextBlock Style="{StaticResource Sub}" Text="Seçtiğin servis açılmıyorsa, yavaşsa ya da operatör değiştirdiysen testi başlat. Sonuçlar burada görünür."/>
          </StackPanel>
        </ScrollViewer>
      </Border>
      <StackPanel Grid.Row="2" Margin="0,16,0,0">
       <StackPanel Orientation="Horizontal">
        <Button x:Name="CopyBtn"  Style="{StaticResource Btn}" IsEnabled="False" Content="Raporu kopyala"/>
        <Button x:Name="IssueBtn" Style="{StaticResource Btn}" IsEnabled="False" Margin="10,0,0,0" Content="Sorunu bize bildir"/>
        <Button x:Name="DiscordLogBtn" Style="{StaticResource Btn}" Margin="10,0,0,0" Content="Discord tanısı"/>
        <Button x:Name="VoiceBtn" Style="{StaticResource Btn}" Margin="10,0,0,0" Content="Ses testi"/>
        <Button x:Name="PingBtn" Style="{StaticResource Btn}" Margin="10,0,0,0" Content="Ping testi"/>
       </StackPanel>
       <TextBlock x:Name="TestHint" Style="{StaticResource Sub}" Margin="2,10,0,0" Text="Ping testi, gecikmenin modemden mi, hattan mı, yoksa indirmeden mi geldiğini bulur."/>
      </StackPanel>
    </Grid>

    <Grid x:Name="PageLog" Margin="248,52,32,26" Visibility="Collapsed">
      <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition/></Grid.RowDefinitions>
      <!-- son yedi gün: sayıları hizmet tutar, bilgisayardan çıkmaz -->
      <Border x:Name="WeekBox" Grid.Row="1" Style="{StaticResource Glass}" Padding="24,14,24,14" Margin="0,0,0,14" ToolTip="Bu sayılar yalnızca bu bilgisayarda durur.">
        <DockPanel>
          <StackPanel x:Name="WeekBars" DockPanel.Dock="Right" Orientation="Horizontal" Height="58" Margin="24,0,0,0"/>
          <UniformGrid Rows="1" VerticalAlignment="Center">
            <StackPanel><TextBlock Text="Bu hafta açılan bağlantı" Style="{StaticResource FactName}"/><TextBlock x:Name="WeekAll" Text="0" Style="{StaticResource H1}" FontSize="26"/></StackPanel>
            <StackPanel><TextBlock Text="Kendini onarma" Style="{StaticResource FactName}"/><TextBlock x:Name="WeekFix" Text="0" Style="{StaticResource H1}" FontSize="26"/></StackPanel>
            <StackPanel><TextBlock Text="En çok kullanılan" Style="{StaticResource FactName}"/><TextBlock x:Name="WeekTop" Text="-" Style="{StaticResource H1}" FontSize="26" TextTrimming="CharacterEllipsis"/></StackPanel>
          </UniformGrid>
        </DockPanel>
      </Border>
      <Grid Margin="0,0,0,18">
        <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
        <StackPanel Margin="0,0,24,0">
          <TextBlock Text="Günlük" Style="{StaticResource H1}"/>
          <TextBlock x:Name="LogSum" Style="{StaticResource Sub}" Margin="0,4,0,0" Text=" "/>
        </StackPanel>
        <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Top" Margin="0,4,0,0">
          <Button x:Name="LogFilterBtn" Style="{StaticResource Btn}" Content="Sadece sorunları göster"/>
          <Button x:Name="LogCopyBtn" Style="{StaticResource Btn}" Margin="10,0,0,0" Content="Kopyala"/>
        </StackPanel>
      </Grid>
      <Border Grid.Row="2" Style="{StaticResource Glass}" Padding="20,16,10,16">
        <ScrollViewer x:Name="LogScroll" VerticalScrollBarVisibility="Auto" Focusable="False"><StackPanel x:Name="LogList" Margin="0,0,10,0"/></ScrollViewer>
      </Border>
    </Grid>

    <Grid x:Name="PageSet" Margin="248,52,32,26" Visibility="Collapsed">
      <Grid.ColumnDefinitions><ColumnDefinition Width="176"/><ColumnDefinition Width="16"/><ColumnDefinition/></Grid.ColumnDefinitions>
      <Grid.RowDefinitions><RowDefinition/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
      <StackPanel>
        <RadioButton x:Name="TabGeneral" Style="{StaticResource Tab}" Content="Genel" IsChecked="True"/>
        <RadioButton x:Name="TabDns" Style="{StaticResource Tab}" Content="DNS"/>
        <RadioButton x:Name="TabMode" Style="{StaticResource Tab}" Content="Yöntem"/>
        <RadioButton x:Name="TabCare" Style="{StaticResource Tab}" Content="Bakım"/>
        <RadioButton x:Name="TabLook" Style="{StaticResource Tab}" Content="Görünüm"/>
        <RadioButton x:Name="TabTouch" Style="{StaticResource Tab}" Content="Değişiklikler"/>
      </StackPanel>

      <Border Grid.Column="2" Style="{StaticResource Glass}"/>
      <ScrollViewer x:Name="SetGeneral" Grid.Column="2" Margin="24,4,8,4" Padding="0,0,14,0" VerticalScrollBarVisibility="Auto" Focusable="False">
        <StackPanel>
            <ToggleButton x:Name="SwRestart" Style="{StaticResource SwitchRow}" IsChecked="True" AutomationProperties.Name="Discord'u yeniden aç">
              <StackPanel MaxWidth="500" HorizontalAlignment="Left"><TextBlock Text="Discord'u yeniden aç" Style="{StaticResource H2}"/><TextBlock Text="Kurduktan ve Başlat'a bastıktan sonra Discord kapanıp açılır, yeni bağlantıyı hemen kullanır." Style="{StaticResource Sub}" Margin="0,2,0,0"/></StackPanel>
            </ToggleButton>
            <ToggleButton x:Name="SwBridge" Style="{StaticResource SwitchRow}" IsChecked="True" AutomationProperties.Name="Discord güncelleme köprüsü">
              <StackPanel MaxWidth="500" HorizontalAlignment="Left"><TextBlock Text="Discord güncelleme köprüsü" Style="{StaticResource H2}"/><TextBlock Text="Güncelleyiciyi bu bilgisayar üzerinden TLS 1.3 ile bağlar. Discord güncellemede takılıyorsa açık kalsın." Style="{StaticResource Sub}" Margin="0,2,0,0"/></StackPanel>
            </ToggleButton>
            <ToggleButton x:Name="SwTray" Style="{StaticResource SwitchRow}" IsChecked="True" AutomationProperties.Name="Bildirim alanı simgesi">
              <StackPanel MaxWidth="500" HorizontalAlignment="Left"><TextBlock Text="Bildirim alanı simgesi" Style="{StaticResource H2}"/><TextBlock Text="Oturum açılınca simge başlar. Kapatsan da bağlantı arka planda çalışır." Style="{StaticResource Sub}" Margin="0,2,0,0"/></StackPanel>
            </ToggleButton>
            <ToggleButton x:Name="SwAwake" Style="{StaticResource SwitchRow}" IsChecked="True" AutomationProperties.Name="Cihazlar kullanırken uyuma">
              <StackPanel MaxWidth="500" HorizontalAlignment="Left"><TextBlock Text="Cihazlar kullanırken uyuma" Style="{StaticResource H2}"/><TextBlock Text="Ev Modunda konsol veya telefon bağlıyken bu bilgisayar uyku moduna geçmez." Style="{StaticResource Sub}" Margin="0,2,0,0"/></StackPanel>
            </ToggleButton>
            <ToggleButton x:Name="SwWifi" Style="{StaticResource SwitchRow}" IsChecked="False" Visibility="Collapsed" AutomationProperties.Name="Wi-Fi güç tasarrufunu kapat">
              <StackPanel MaxWidth="500" HorizontalAlignment="Left"><TextBlock Text="Wi-Fi güç tasarrufunu kapat" Style="{StaticResource H2}"/><TextBlock Text="Kablosuz kart tam güçte çalışır, ping daha az dalgalanabilir. Dizüstünde pil biraz daha hızlı biter." Style="{StaticResource Sub}" Margin="0,2,0,0"/></StackPanel>
            </ToggleButton>
            <ToggleButton x:Name="SwDesktop" Style="{StaticResource SwitchRow}" IsChecked="True" AutomationProperties.Name="Masaüstü kısayolu">
              <StackPanel MaxWidth="500" HorizontalAlignment="Left"><TextBlock Text="Masaüstü kısayolu" Style="{StaticResource H2}"/><TextBlock Text="EMYDPI simgesi masaüstünde durur. Kapatsan da Başlat menüsünde bulursun." Style="{StaticResource Sub}" Margin="0,2,0,0"/></StackPanel>
            </ToggleButton>
            <ToggleButton x:Name="SwRecipes" Style="{StaticResource SwitchRow}" IsChecked="True" AutomationProperties.Name="Operatör tarifleri">
              <StackPanel MaxWidth="500" HorizontalAlignment="Left"><TextBlock Text="Operatör tarifleri" Style="{StaticResource H2}"/><TextBlock Text="Operatörüne göre önce hangi yöntemin deneneceğini günde bir kez GitHub'dan okur. Senden veri gönderilmez." Style="{StaticResource Sub}" Margin="0,2,0,0"/></StackPanel>
            </ToggleButton>
            <ToggleButton x:Name="SwLog" Style="{StaticResource SwitchRow}" IsChecked="False" AutomationProperties.Name="Günlüğe yalnızca sorunları yaz">
              <StackPanel MaxWidth="500" HorizontalAlignment="Left"><TextBlock Text="Günlüğe yalnızca sorunları yaz" Style="{StaticResource H2}"/><TextBlock Text="Başarılı bağlantılar kaydedilmez. Sorun bildireceksen kapalı tut." Style="{StaticResource Sub}" Margin="0,2,0,0"/></StackPanel>
            </ToggleButton>
        </StackPanel>
      </ScrollViewer>

      <ScrollViewer x:Name="SetDns" Grid.Column="2" Margin="24,4,8,4" Padding="0,0,14,0" VerticalScrollBarVisibility="Auto" Focusable="False" Visibility="Collapsed">
        <StackPanel Margin="0,16,0,0">
          <TextBlock Text="EMYDPI'nin DNS tercihi" Style="{StaticResource H2}"/>
          <TextBlock Style="{StaticResource Sub}" Margin="0,2,0,10" Text="Yalnızca seçtiğin servisler için kullanılır. Tercih ettiğin sunucu cevap vermezse diğerleri denenir."/>
          <StackPanel x:Name="DnsPanel" Margin="-10,0,0,16"/>
            <Border BorderBrush="{StaticResource Line}" BorderThickness="0,1,0,0" Padding="0,14">
              <Grid>
                <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                <StackPanel VerticalAlignment="Center" Margin="0,0,16,0"><TextBlock Text="Sistem DNS (Cloudflare 1.1.1.1)" Style="{StaticResource H2}"/><TextBlock x:Name="CfDnsSub" Text="Durum kontrol ediliyor..." Style="{StaticResource Sub}" Margin="0,2,0,0"/></StackPanel>
                <Button x:Name="CfDnsBtn" Grid.Column="1" MinWidth="112" Style="{StaticResource Btn}" VerticalAlignment="Center" Content="Cloudflare'e geçir"/>
              </Grid>
            </Border>
        </StackPanel>
      </ScrollViewer>

      <DockPanel x:Name="SetMode" Grid.Column="2" Margin="24,20,8,8" Visibility="Collapsed">
        <TextBlock DockPanel.Dock="Top" Text="Bağlantı yöntemi" Style="{StaticResource H2}"/>
        <TextBlock DockPanel.Dock="Top" Style="{StaticResource Sub}" Margin="0,2,0,10" Text="Otomatik'te bırak. Elle seçim sadece sorun giderirken gerekir."/>
        <ScrollViewer VerticalScrollBarVisibility="Auto" Focusable="False"><StackPanel x:Name="ModePanel" Margin="-10,0,8,0"/></ScrollViewer>
      </DockPanel>

      <ScrollViewer x:Name="SetCare" Grid.Column="2" Margin="24,4,8,4" Padding="0,0,14,0" VerticalScrollBarVisibility="Auto" Focusable="False" Visibility="Collapsed">
        <StackPanel>
            <Border BorderBrush="{StaticResource Line}" BorderThickness="0,0,0,1" Padding="0,14">
              <Grid>
                <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                <StackPanel VerticalAlignment="Center" Margin="0,0,16,0"><TextBlock Text="Kurulumu onar" Style="{StaticResource H2}"/><TextBlock Text="Hizmeti ve yönlendirmeleri yeniden kurar. Bir şey çalışmıyorsa ilk bunu dene." Style="{StaticResource Sub}" Margin="0,2,0,0"/></StackPanel>
                <Button x:Name="RepairBtn" Grid.Column="1" MinWidth="112" Style="{StaticResource Btn}" VerticalAlignment="Center" Content="Onar"/>
              </Grid>
            </Border>
            <Border BorderBrush="{StaticResource Line}" BorderThickness="0,0,0,1" Padding="0,14">
              <Grid>
                <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                <StackPanel VerticalAlignment="Center" Margin="0,0,16,0"><TextBlock Text="Discord'u onar" Style="{StaticResource H2}"/><TextBlock Text="Güncelleme ayarını yeniden yazar ve Discord'u yeniden başlatır." Style="{StaticResource Sub}" Margin="0,2,0,0"/></StackPanel>
                <Button x:Name="FixDiscordBtn" Grid.Column="1" MinWidth="112" Style="{StaticResource Btn}" VerticalAlignment="Center" Content="Onar"/>
              </Grid>
            </Border>
            <Border BorderBrush="{StaticResource Line}" BorderThickness="0,0,0,1" Padding="0,14">
              <Grid>
                <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                <StackPanel VerticalAlignment="Center" Margin="0,0,16,0"><TextBlock Text="Discord'u kur" Style="{StaticResource H2}"/><TextBlock Text="Discord'u hiç indiremediysen resmî kurulum dosyasını indirir ve açar." Style="{StaticResource Sub}" Margin="0,2,0,0"/></StackPanel>
                <Button x:Name="GetDiscordBtn" Grid.Column="1" MinWidth="112" Style="{StaticResource Btn}" VerticalAlignment="Center" Content="İndir ve kur"/>
              </Grid>
            </Border>
            <Border BorderBrush="{StaticResource Line}" BorderThickness="0,0,0,1" Padding="0,14">
              <Grid>
                <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                <StackPanel VerticalAlignment="Center" Margin="0,0,16,0"><TextBlock Text="Günlüğü temizle" Style="{StaticResource H2}"/><TextBlock Text="Kayıtlı bağlantı geçmişini siler. Ayarların değişmez." Style="{StaticResource Sub}" Margin="0,2,0,0"/></StackPanel>
                <Button x:Name="ClearLogBtn" Grid.Column="1" MinWidth="112" Style="{StaticResource Btn}" VerticalAlignment="Center" Content="Temizle"/>
              </Grid>
            </Border>
            <Border BorderBrush="{StaticResource Line}" BorderThickness="0,0,0,1" Padding="0,14">
              <Grid>
                <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                <StackPanel VerticalAlignment="Center" Margin="0,0,16,0"><TextBlock Text="Varsayılan ayarlar" Style="{StaticResource H2}"/><TextBlock Text="Seçimleri önerilen hâline getirir. Uygula'ya basınca geçerli olur." Style="{StaticResource Sub}" Margin="0,2,0,0"/></StackPanel>
                <Button x:Name="ResetSetBtn" Grid.Column="1" MinWidth="112" Style="{StaticResource Btn}" VerticalAlignment="Center" Content="Geri yükle"/>
              </Grid>
            </Border>
            <Border BorderBrush="{StaticResource Line}" BorderThickness="0,0,0,1" Padding="0,14">
              <Grid>
                <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                <StackPanel VerticalAlignment="Center" Margin="0,0,16,0"><TextBlock Text="Program klasörü" Style="{StaticResource H2}"/><TextBlock Text="Günlük ve rapor dosyaları için." Style="{StaticResource Sub}" Margin="0,2,0,0"/></StackPanel>
                <Button x:Name="FolderBtn" Grid.Column="1" MinWidth="112" Style="{StaticResource Btn}" VerticalAlignment="Center" Content="Klasörü aç"/>
              </Grid>
            </Border>
            <Border BorderBrush="{StaticResource Line}" BorderThickness="0" Padding="0,14">
              <Grid>
                <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                <StackPanel VerticalAlignment="Center" Margin="0,0,16,0"><TextBlock Text="EMYDPI'yi kaldır" Style="{StaticResource H2}"/><TextBlock Text="Hizmeti, yönlendirmeleri ve Discord ayarını geri alır." Style="{StaticResource Sub}" Margin="0,2,0,0"/></StackPanel>
                <Button x:Name="UninstallBtn" Grid.Column="1" MinWidth="112" Style="{StaticResource Danger}" VerticalAlignment="Center" Content="Kaldır"/>
              </Grid>
            </Border>
        </StackPanel>
      </ScrollViewer>

      <StackPanel x:Name="SetLook" Grid.Column="2" Margin="24,20,24,4" Visibility="Collapsed">
        <TextBlock Text="Dil" Style="{StaticResource H2}"/>
        <TextBlock Style="{StaticResource Sub}" Margin="0,2,0,10" Text="Panelin dili. Bağlantı raporu Türkçe kalır."/>
        <Border Background="#66000000" BorderBrush="#1FFFFFFF" BorderThickness="1" CornerRadius="11" Padding="3" HorizontalAlignment="Left"><StackPanel Orientation="Horizontal"><RadioButton x:Name="LangTr" Style="{StaticResource Pill}" GroupName="lang" Content="Türkçe"/><RadioButton x:Name="LangEn" Style="{StaticResource Pill}" GroupName="lang" Content="English"/></StackPanel></Border>
        <Border BorderBrush="{StaticResource Line}" BorderThickness="0,1,0,0" Margin="0,20,0,0" Padding="0,18,0,0"><StackPanel>
          <TextBlock Text="Vurgu rengi" Style="{StaticResource H2}"/>
          <TextBlock Style="{StaticResource Sub}" Margin="0,2,0,12" Text="Düğmelerin ve açık anahtarların rengi. Seçince panel yeniden açılır."/>
          <StackPanel x:Name="ColorList" Orientation="Horizontal" Margin="-3,0,0,0"/>
        </StackPanel></Border>
        <Border BorderBrush="{StaticResource Line}" BorderThickness="0,1,0,0" Margin="0,20,0,0" Padding="0,14,0,0">
          <Grid>
            <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
            <StackPanel VerticalAlignment="Center" Margin="0,0,16,0"><TextBlock Text="Küçük pencere" Style="{StaticResource H2}"/><TextBlock Text="Yalnızca durum ve güç düğmesi. Ekranın köşesinde, diğer pencerelerin üstünde durur." Style="{StaticResource Sub}" Margin="0,2,0,0"/></StackPanel>
            <Button x:Name="LookMini" Grid.Column="1" MinWidth="112" Style="{StaticResource Btn}" VerticalAlignment="Center" Content="Küçük pencere"/>
          </Grid>
        </Border>
      </StackPanel>

      <ScrollViewer x:Name="SetTouch" Grid.Column="2" Margin="24,4,8,4" Padding="0,0,14,0" VerticalScrollBarVisibility="Auto" Focusable="False" Visibility="Collapsed">
        <StackPanel Margin="0,16,0,0">
          <TextBlock Text="EMYDPI bilgisayarında neye dokunuyor?" Style="{StaticResource H2}"/>
          <TextBlock Style="{StaticResource Sub}" Margin="0,2,0,6" Text="Bağlantın hiçbir aracı sunucudan geçmez: doğrudan sitenin kendi sunucusuna gider. EMYDPI yalnızca bağlantının ilk paketini bu bilgisayarda böler. Şifreli içeriği açmaz, sertifika yüklemez."/>
          <StackPanel x:Name="TouchList"/>
          <Border BorderBrush="{StaticResource Line}" BorderThickness="0,1,0,0" Padding="0,14" Margin="0,8,0,0">
            <Grid>
              <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
              <StackPanel VerticalAlignment="Center" Margin="0,0,16,0"><TextBlock Text="Her şeyi eski haline getir" Style="{StaticResource H2}"/><TextBlock Text="Yukarıdaki değişiklikleri geri alır ve EMYDPI'yi kapatır. Program silinmez, ayarların durur." Style="{StaticResource Sub}" Margin="0,2,0,0"/></StackPanel>
              <Button x:Name="RestoreBtn" Grid.Column="1" MinWidth="112" Style="{StaticResource Btn}" VerticalAlignment="Center" Content="Geri al"/>
            </Grid>
          </Border>
        </StackPanel>
      </ScrollViewer>

      <DockPanel Grid.Row="1" Grid.Column="2" Margin="0,16,0,0">
        <Button x:Name="ApplyBtn" DockPanel.Dock="Right" Style="{StaticResource Primary}" MinWidth="112" IsEnabled="False" Content="Uygula"/>
        <TextBlock x:Name="SetHint" Style="{StaticResource Sub}" VerticalAlignment="Center" Margin="0,0,14,0"/>
      </DockPanel>
    </Grid>

    <Grid x:Name="PageHelp" Margin="248,52,32,26" Visibility="Collapsed">
      <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition/></Grid.RowDefinitions>
      <DockPanel Margin="0,0,0,18" LastChildFill="False">
        <TextBlock Text="Ne sorun yaşıyorsun?" Style="{StaticResource H1}" VerticalAlignment="Center"/>
        <Button x:Name="AskBtn" DockPanel.Dock="Right" Style="{StaticResource Btn}" Margin="10,0,0,0" Content="Soru sor veya sorun bildir"/>
        <Button x:Name="RepoBtn" DockPanel.Dock="Right" Style="{StaticResource Btn}" Content="GitHub sayfası"/>
      </DockPanel>
      <UniformGrid Grid.Row="1" Columns="4" Margin="-5,0,-5,14">
        <Button x:Name="AskDiscord" Style="{StaticResource Btn}" Margin="5,0" Content="Discord açılmıyor"/>
        <Button x:Name="AskRoblox" Style="{StaticResource Btn}" Margin="5,0" Content="Roblox açılmıyor"/>
        <Button x:Name="AskSite" Style="{StaticResource Btn}" Margin="5,0" Content="Site açılmıyor"/>
        <Button x:Name="AskDevice" Style="{StaticResource Btn}" Margin="5,0" Content="Konsol, telefon, TV"/>
      </UniformGrid>
      <Border Grid.Row="2" Style="{StaticResource Glass}" Padding="24,6,10,6"><Grid>
        <ScrollViewer x:Name="HelpScroll" VerticalScrollBarVisibility="Auto" Focusable="False"><StackPanel x:Name="HelpList" Margin="0,0,14,0"/></ScrollViewer>
        <DockPanel x:Name="SolveBox" Visibility="Collapsed" Margin="0,12,14,12">
          <DockPanel DockPanel.Dock="Top" Margin="0,0,0,14">
            <Button x:Name="SolveBack" DockPanel.Dock="Right" Style="{StaticResource Btn}" Content="Sorulara dön"/>
            <TextBlock x:Name="SolveTitle" Style="{StaticResource H1}" FontSize="22" VerticalAlignment="Center"/>
          </DockPanel>
          <DockPanel x:Name="SolveFoot" DockPanel.Dock="Bottom" Margin="0,14,0,0" LastChildFill="False" Visibility="Collapsed">
            <Button x:Name="SolveDone" Style="{StaticResource Btn}" Content="Düzeldi"/>
            <Button x:Name="SolveFix" DockPanel.Dock="Right" Style="{StaticResource Primary}" Margin="10,0,0,0"/>
            <Button x:Name="SolveNext" DockPanel.Dock="Right" Style="{StaticResource Btn}" Margin="10,0,0,0"/>
          </DockPanel>
          <ScrollViewer x:Name="SolveScroll" VerticalScrollBarVisibility="Auto" Focusable="False"><StackPanel x:Name="SolveList" Margin="0,0,10,0"/></ScrollViewer>
        </DockPanel>
      </Grid></Border>
    </Grid>

    <!-- ilk açılış: üç adımda kurulum -->
    <Grid x:Name="Welcome" Panel.ZIndex="5" Visibility="Collapsed" Background="#0D0D0D">
      <Grid.ColumnDefinitions><ColumnDefinition Width="432"/><ColumnDefinition/></Grid.ColumnDefinitions>
      <Border Background="#141414" BorderBrush="#262626" BorderThickness="0,0,1,0">
        <Grid Margin="48,44,40,40">
          <Viewbox Width="196" HorizontalAlignment="Left" VerticalAlignment="Top" Margin="0,40,0,0"><Canvas Width="98" Height="100"><Path StrokeThickness="3" StrokeLineJoin="Round" Data="F1 M30.92,12 L92.92,12 L86.46,31 L45.46,31 L42.23,40.5 L57.23,40.5 L50.77,59.5 L35.77,59.5 L32.54,69 L73.54,69 L67.08,88 L5.08,88 Z M66.23,40.5 L81.23,40.5 L74.77,59.5 L59.77,59.5 Z">
            <Path.Fill><LinearGradientBrush MappingMode="Absolute" StartPoint="20,0" EndPoint="80,100"><GradientStop Color="#FFFFFF" Offset="0"/><GradientStop Color="#8A8A8A" Offset="1"/></LinearGradientBrush></Path.Fill>
            <Path.Stroke><LinearGradientBrush MappingMode="Absolute" StartPoint="20,0" EndPoint="80,100"><GradientStop Color="#FFFFFF" Offset="0"/><GradientStop Color="#8A8A8A" Offset="1"/></LinearGradientBrush></Path.Stroke></Path></Canvas></Viewbox>
          <StackPanel VerticalAlignment="Bottom">
            <TextBlock Text="EMYDPI" Style="{StaticResource H1}" FontSize="46" FontWeight="Bold" Margin="-3,0,0,0"/>
            <TextBlock Text="Engellenen siteler bu bilgisayarda yeniden açılır. VPN değildir, bağlantın başka bir sunucudan geçmez." Style="{StaticResource Sub}" FontSize="15" LineHeight="23" Margin="0,6,0,24"/>
            <Border Background="#66000000" BorderBrush="#1FFFFFFF" BorderThickness="1" CornerRadius="11" Padding="3" HorizontalAlignment="Left"><StackPanel Orientation="Horizontal"><RadioButton x:Name="WelTr" Style="{StaticResource Pill}" GroupName="wellang" Content="Türkçe"/><RadioButton x:Name="WelEn" Style="{StaticResource Pill}" GroupName="wellang" Content="English"/></StackPanel></Border>
          </StackPanel>
        </Grid>
      </Border>
      <Grid Grid.Column="1" Margin="64,96,64,40">
        <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
        <Grid Width="132" Height="4" HorizontalAlignment="Left" Margin="0,0,0,26">
          <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition/><ColumnDefinition/></Grid.ColumnDefinitions>
          <Border x:Name="WelBar1" CornerRadius="2" Margin="0,0,6,0" Background="#33FFFFFF"/><Border x:Name="WelBar2" Grid.Column="1" CornerRadius="2" Margin="0,0,6,0" Background="#33FFFFFF"/><Border x:Name="WelBar3" Grid.Column="2" CornerRadius="2" Margin="0,0,6,0" Background="#33FFFFFF"/>
        </Grid>
        <Grid Grid.Row="1">
          <StackPanel x:Name="Wel1">
            <TextBlock Text="Neler açılsın?" Style="{StaticResource H1}" FontSize="34"/>
            <TextBlock Text="Sonra istediğin zaman değiştirebilir, başka siteler ekleyebilirsin." Style="{StaticResource Sub}" FontSize="15" Margin="0,6,0,14"/>
              <ToggleButton Style="{StaticResource SwitchRow}" Padding="0,13" IsChecked="{Binding IsChecked, ElementName=SwAll, Mode=TwoWay}" AutomationProperties.Name="Tüm siteler">
                <StackPanel><TextBlock Text="Tüm siteler" Style="{StaticResource H2}" FontSize="16"/><TextBlock Text="Tarayıcıda açtığın her site" Style="{StaticResource Sub}" Margin="0,1,0,0"/></StackPanel>
              </ToggleButton>
              <ToggleButton Style="{StaticResource SwitchRow}" Padding="0,13" IsChecked="{Binding IsChecked, ElementName=CbDiscord, Mode=TwoWay}" AutomationProperties.Name="Discord">
                <StackPanel><TextBlock Text="Discord" Style="{StaticResource H2}" FontSize="16"/><TextBlock Text="Mesaj ve ses" Style="{StaticResource Sub}" Margin="0,1,0,0"/></StackPanel>
              </ToggleButton>
              <ToggleButton Style="{StaticResource SwitchRow}" Padding="0,13" IsChecked="{Binding IsChecked, ElementName=CbRoblox, Mode=TwoWay}" AutomationProperties.Name="Roblox">
                <StackPanel><TextBlock Text="Roblox" Style="{StaticResource H2}" FontSize="16"/><TextBlock Text="Giriş ve oyun" Style="{StaticResource Sub}" Margin="0,1,0,0"/></StackPanel>
              </ToggleButton>
              <ToggleButton Style="{StaticResource SwitchRow}" Padding="0,13" IsChecked="{Binding IsChecked, ElementName=CbWattpad, Mode=TwoWay}" AutomationProperties.Name="Wattpad">
                <StackPanel><TextBlock Text="Wattpad" Style="{StaticResource H2}" FontSize="16"/><TextBlock Text="Hikâye ve kapak" Style="{StaticResource Sub}" Margin="0,1,0,0"/></StackPanel>
              </ToggleButton>
          </StackPanel>
          <StackPanel x:Name="Wel2" Visibility="Collapsed">
            <TextBlock Text="Ne zaman çalışsın?" Style="{StaticResource H1}" FontSize="34"/>
            <TextBlock Text="Çoğu kişi için ilki uygun. Bunu da sonra değiştirebilirsin." Style="{StaticResource Sub}" FontSize="15" Margin="0,6,0,20"/>
            <RadioButton Style="{StaticResource Opt}" GroupName="welstart" Margin="-10,0,0,6" IsChecked="{Binding IsChecked, ElementName=StartAuto, Mode=TwoWay}"><StackPanel MaxWidth="430"><TextBlock Text="Bilgisayar açılınca kendisi başlasın" Style="{StaticResource H2}" FontSize="16"/><TextBlock Text="Kurduktan sonra bir şey yapman gerekmez." Style="{StaticResource Sub}"/></StackPanel></RadioButton>
            <RadioButton Style="{StaticResource Opt}" GroupName="welstart" Margin="-10,0,0,0" IsChecked="{Binding IsChecked, ElementName=StartManual, Mode=TwoWay}"><StackPanel MaxWidth="430"><TextBlock Text="İstediğim zaman ben başlatırım" Style="{StaticResource H2}" FontSize="16"/><TextBlock Text="Bilgisayar açıldığında kapalı gelir, panelden ya da simgeden açarsın." Style="{StaticResource Sub}"/></StackPanel></RadioButton>
          </StackPanel>
          <StackPanel x:Name="Wel3" Visibility="Collapsed">
            <TextBlock Text="Kuruluma hazır" Style="{StaticResource H1}" FontSize="34"/>
            <TextBlock x:Name="WelSum" Style="{StaticResource Sub}" FontSize="15" LineHeight="23" Margin="0,6,0,18"/>
            <StackPanel x:Name="WelList"/>
          </StackPanel>
        </Grid>
        <DockPanel Grid.Row="2" LastChildFill="False">
          <Button x:Name="WelNext" DockPanel.Dock="Right" Style="{StaticResource Primary}" Height="44" MinWidth="132" FontSize="15" Content="Devam"/>
          <Button x:Name="WelBack" DockPanel.Dock="Right" Style="{StaticResource Btn}" Height="44" FontSize="15" Margin="0,0,10,0" Content="Geri"/>
          <Button x:Name="WelSkip" Style="{StaticResource Btn}" Height="44" FontSize="15" Background="Transparent" BorderBrush="Transparent" Foreground="{StaticResource Muted}" Margin="-17,0,0,0" Content="Paneli aç"/>
        </DockPanel>
      </Grid>
    </Grid>

    <!-- uyarı penceresi -->
    <Border x:Name="Dialog" Panel.ZIndex="10" Visibility="Collapsed" Background="#C4000000">
      <Border Background="#1C1C1C" BorderBrush="{StaticResource GlassEdge}" BorderThickness="1" CornerRadius="20" Width="500" Padding="28,26" VerticalAlignment="Center" HorizontalAlignment="Center">
        <StackPanel>
          <TextBlock x:Name="DlgTitle" Style="{StaticResource H1}" FontSize="22" TextWrapping="Wrap"/>
          <ScrollViewer MaxHeight="300" VerticalScrollBarVisibility="Auto" Margin="0,10,0,24">
            <TextBlock x:Name="DlgText" Foreground="#CFCFCF" FontSize="14" LineHeight="21" TextWrapping="Wrap"/>
          </ScrollViewer>
          <StackPanel x:Name="DlgButtons" Orientation="Horizontal" HorizontalAlignment="Right"/>
        </StackPanel>
      </Border>
    </Border>
  </Grid>
  <!-- küçük pencere -->
  <Border x:Name="Mini" Visibility="Collapsed" Background="#0AFFFFFF">
    <DockPanel Margin="16,0,8,0">
      <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Top" Margin="0,8,0,0">
        <Button x:Name="MiniBig" Style="{StaticResource Chrome}" Width="34" Height="30" FontSize="12" Content="&#xE740;" ToolTip="Paneli büyüt"/>
        <Button x:Name="MiniClose" Style="{StaticResource Chrome}" Width="34" Height="30" Content="&#xE8BB;" ToolTip="Kapat"/>
      </StackPanel>
      <Viewbox Width="60" Height="60" VerticalAlignment="Center"><Button x:Name="MiniPower" Width="136" Height="136" Style="{StaticResource Orb}" Tag="&#xE7E8;"/></Viewbox>
      <StackPanel VerticalAlignment="Center" Margin="16,0,0,2">
        <TextBlock x:Name="MiniState" Style="{StaticResource H1}" FontSize="19" TextTrimming="CharacterEllipsis"/>
        <TextBlock x:Name="MiniSub" Style="{StaticResource FactName}" TextTrimming="CharacterEllipsis"/>
      </StackPanel>
    </DockPanel>
  </Border>
  </Grid>
</Window>
'@
[xml]$xaml = $xamlText.Replace('#ACC0', $Accent).Replace('#ACC1', (Get-Shade $Accent 0.88)).Replace('#ACC2', (Get-Shade $Accent 0.76))
$xamlText = $null

$win = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
try { $win.Icon = [Windows.Media.Imaging.BitmapFrame]::Create([Uri](Join-Path $PSScriptRoot 'emydpi.ico')) } catch { }
$ui = @{}
$xaml.SelectNodes('//*[@*[local-name()="Name"]]') | ForEach-Object {
    $n = $_.Attributes | Where-Object { $_.LocalName -eq 'Name' -and $_.Prefix -eq 'x' } | Select-Object -First 1
    if ($n) { $ui[$n.Value] = $win.FindName($n.Value) }
}
$xaml = $null

# ---------------- pencere ----------------
# Windows 11: köşeler yuvarlanır, pencere çerçevesi koyu olur.
function Set-Frame {
    if ([Environment]::OSVersion.Version.Build -lt 22000 -or -not ('Emy.Native' -as [type])) { return }
    try {
        $handle = (New-Object Windows.Interop.WindowInteropHelper $win).Handle
        $one = 1; $round = 2
        $null = [Emy.Native]::DwmSetWindowAttribute($handle, 20, [ref]$one, 4)
        $null = [Emy.Native]::DwmSetWindowAttribute($handle, 33, [ref]$round, 4)
    } catch { }
}
if (-not $env:EMYDPI_SNAPSHOT) { $win.Add_SourceInitialized({ Set-Frame }) }
# Küçük veya çok ölçekli ekranda pencere taşmasın: her şey aynı oranda küçülür.
$fit = [Math]::Min(1, [Math]::Min([Windows.SystemParameters]::WorkArea.Height / $win.Height, [Windows.SystemParameters]::WorkArea.Width / $win.Width))
if ($fit -lt 1) { $win.Width *= $fit; $win.Height *= $fit; $ui.Root.LayoutTransform = New-Object Windows.Media.ScaleTransform $fit, $fit }

$ui.RailVer.Text = "Sürüm $Version"
if ($English) { [EmyLang]::Attach($win) }

# ---------------- hareket ----------------
# Windows'ta animasyonlar kapalıysa ya da ekran kartı hızlandırması yoksa (uzak masaüstü gibi) panel hareketsiz kalır.
$script:motion = $false
try { $script:motion = [Windows.SystemParameters]::ClientAreaAnimation -and (([Windows.Media.RenderCapability]::Tier -shr 16) -ge 1) } catch { }
if ($env:EMYDPI_SNAPSHOT -and -not $env:EMYDPI_SNAPSHOT_MOTION) { $script:motion = $false }   # MOTION: hareket kodunu test eder
$script:ease = New-Object Windows.Media.Animation.CubicEase
function New-Anim([double]$from, [double]$to, [int]$ms, [switch]$Forever, [switch]$Back, [int]$Delay) {
    $a = New-Object Windows.Media.Animation.DoubleAnimation
    $a.From = $from; $a.To = $to; $a.Duration = [Windows.Duration][TimeSpan]::FromMilliseconds($ms)
    if ($Delay) { $a.BeginTime = [TimeSpan]::FromMilliseconds($Delay) }
    if ($Forever) {
        $a.RepeatBehavior = [Windows.Media.Animation.RepeatBehavior]::Forever
        $a.AutoReverse = [bool]$Back
        [Windows.Media.Animation.Timeline]::SetDesiredFrameRate($a, 30)      # sürekli hareket işlemciyi yormasın
    } else { $a.EasingFunction = $script:ease }
    $a
}
# Yeni görünen bölüm hafifçe yukarı kayarak belirir. Delay: sırayla belirmesi için bekleme (ms).
function Show-In($el, [int]$Delay) {
    if (-not $script:motion -or -not $el) { return }
    $move = New-Object Windows.Media.TranslateTransform
    $el.RenderTransform = $move
    if ($Delay) { $move.Y = 12; $el.Opacity = 0 }
    $fade = New-Anim 0 1 240 -Delay $Delay
    if ($Delay) {
        # Bekleme bitene kadar görünmez kalsın, bitince kalıcı değerine dönsün.
        $fade.Add_Completed({ $el.Opacity = 1; $el.BeginAnimation([Windows.UIElement]::OpacityProperty, $null) }.GetNewClosure())
    }
    $slide = New-Anim 12 0 240 -Delay $Delay
    if ($Delay) { $slide.Add_Completed({ $move.Y = 0; $move.BeginAnimation([Windows.Media.TranslateTransform]::YProperty, $null) }.GetNewClosure()) }
    $move.BeginAnimation([Windows.Media.TranslateTransform]::YProperty, $slide)
    $el.BeginAnimation([Windows.UIElement]::OpacityProperty, $fade)
}
# Bir değere yumuşakça git (menü işareti gibi konum değiştiren parçalar için)
function Move-To($obj, $prop, [double]$to, [int]$ms) {
    if (-not $script:motion) { $obj.BeginAnimation($prop, $null); $obj.SetValue($prop, $to); return }
    $a = New-Object Windows.Media.Animation.DoubleAnimation
    $a.To = $to; $a.Duration = [Windows.Duration][TimeSpan]::FromMilliseconds($ms); $a.EasingFunction = $script:ease
    $obj.BeginAnimation($prop, $a)
}
function Set-Color($obj, $prop, [string]$hex) {
    $c = [Windows.Media.ColorConverter]::ConvertFromString($hex)
    if (-not $script:motion) { $obj.BeginAnimation($prop, $null); $obj.SetValue($prop, $c); return }
    $a = New-Object Windows.Media.Animation.ColorAnimation
    $a.To = $c; $a.Duration = [Windows.Duration][TimeSpan]::FromMilliseconds(450)
    $obj.BeginAnimation($prop, $a)
}
# Güç düğmesinin rengi: düğme, çevresindeki halka ve dalgalar aynı tonu kullanır.
$Tones = @{
    on   = @{ Fill = ('#FF' + $Accent.Substring(1)); Tone = $(if ($AccentKey -eq 'beyaz') { '#FFFFFFFF' } else { '#FF' + $Accent.Substring(1) }); Icon = '#0A0A0A' }     # çalışıyor: düğme yanar
    cta  = @{ Fill = '#2EFFFFFF'; Tone = '#FFFFFFFF'; Icon = '#FFFFFF' }     # kurulmayı bekliyor
    warn = @{ Fill = '#1AFFFFFF'; Tone = '#FFBDBDBD'; Icon = '#FFFFFF' }     # durduruldu, onarım gerekli
    bad  = @{ Fill = '#24FF6B6B'; Tone = '#FFFF9B9B'; Icon = '#FF9B9B' }
    off  = @{ Fill = '#1AFFFFFF'; Tone = '#FF858585'; Icon = '#F7F7F7' }
}
$script:orbFill = New-Object Windows.Media.SolidColorBrush ([Windows.Media.ColorConverter]::ConvertFromString('#1AFFFFFF'))
$script:toneBrush = New-Object Windows.Media.SolidColorBrush ([Windows.Media.ColorConverter]::ConvertFromString('#FF858585'))
$ui.PowerBtn.Background = $script:orbFill; $ui.MiniPower.Background = $script:orbFill
foreach ($n in 'Ripple1', 'Ripple2', 'OrbArc') { $ui[$n].Stroke = $script:toneBrush }
$script:tone = ''
function Set-Tone([string]$key) {
    if ($key -eq $script:tone) { return }
    $script:tone = $key
    $t = $Tones[$key]
    $color = [Windows.Media.SolidColorBrush]::ColorProperty
    Set-Color $script:orbFill $color $t.Fill
    Set-Color $script:toneBrush $color $t.Tone
    $ui.PowerBtn.Foreground = Brush $t.Icon; $ui.MiniPower.Foreground = Brush $t.Icon
}
# Halka: işlem sürerken hızlı döner, çalışırken yavaş döner ve dalga yayar, kapalıyken durur.
$script:orbMode = ''
function Set-Orb {
    $s = $script:status
    $live = [bool]($s -and (Is-Installed) -and $s.proxy)
    $mode = $(if ($script:busy) { 'busy' } elseif ($live) { 'live' } else { 'idle' })
    if (-not $script:motion) { $mode = "still-$mode" }
    if ($mode -eq $script:orbMode) { return }
    $script:orbMode = $mode
    $ang = [Windows.Media.RotateTransform]::AngleProperty
    $x = [Windows.Media.ScaleTransform]::ScaleXProperty; $y = [Windows.Media.ScaleTransform]::ScaleYProperty
    $o = [Windows.UIElement]::OpacityProperty
    $ui.OrbSpin.BeginAnimation($ang, $null)
    foreach ($n in 'Ripple1', 'Ripple2') { $ui["${n}Scale"].BeginAnimation($x, $null); $ui["${n}Scale"].BeginAnimation($y, $null); $ui[$n].BeginAnimation($o, $null) }
    if (-not $script:motion) {
        # Hareket kapalıyken halka tam çember olarak durur.
        $ui.OrbArc.StrokeDashArray = $null
        $ui.OrbArc.Opacity = $(if ($mode -eq 'still-idle') { 0 } else { 1 })
        return
    }
    if ($mode -eq 'idle') { Move-To $ui.OrbArc $o 0 300; return }
    Move-To $ui.OrbArc $o 1 300
    $ui.OrbSpin.BeginAnimation($ang, (New-Anim -90 270 $(if ($mode -eq 'busy') { 1100 } else { 9000 }) -Forever))
    if ($mode -eq 'live') {
        $d = 0
        foreach ($n in 'Ripple1', 'Ripple2') {
            $ui["${n}Scale"].BeginAnimation($x, (New-Anim 1 1.5 2800 -Forever -Delay $d))
            $ui["${n}Scale"].BeginAnimation($y, (New-Anim 1 1.5 2800 -Forever -Delay $d))
            $ui[$n].BeginAnimation($o, (New-Anim 0.5 0 2800 -Forever -Delay $d))
            $d += 1400
        }
    }
}

$brushes = @{}
function Brush([string]$hex) {
    if (-not $brushes[$hex]) { $brushes[$hex] = New-Object Windows.Media.SolidColorBrush ([Windows.Media.ColorConverter]::ConvertFromString($hex)); $brushes[$hex].Freeze() }
    $brushes[$hex]
}
function Icon([int]$code) { [string][char]$code }

# ---------------- uyarı penceresi ----------------
# buttons: @(@{ T = 'Metin'; S = 'Primary|Btn|Danger'; A = { ... } }, ...)
function Show-Dialog([string]$title, [string]$text, $buttons) {
    if (-not $buttons) { $buttons = @(@{ T = 'Tamam'; S = 'Primary' }) }
    Set-Mini $false
    $ui.DlgTitle.Text = $title
    $ui.DlgText.Text = $text
    $ui.DlgButtons.Children.Clear()
    foreach ($b in $buttons) {
        $x = New-Object Windows.Controls.Button
        $x.Content = $b.T
        $x.Style = $win.FindResource($b.S)
        $x.Margin = '10,0,0,0'
        $x.Tag = $b.A
        $x.Add_Click({ param($s, $e) $ui.Dialog.Visibility = 'Collapsed'; if ($s.Tag) { & $s.Tag } })
        $null = $ui.DlgButtons.Children.Add($x)
    }
    $ui.Dialog.Visibility = 'Visible'
    Show-In $ui.Dialog.Child
    $null = $ui.DlgButtons.Children[$ui.DlgButtons.Children.Count - 1].Focus()
}

# ---------------- satır gösterimi ----------------
# "[+] ad: değer" biçimindeki çıktıyı simge + metin + sağda değer olarak gösterir
$Kinds = @{
    '+' = @{ I = 0xE73E; C = '#F7F7F7'; T = '#E8E8E8' }
    '!' = @{ I = 0xE7BA; C = '#FF9B9B'; T = '#FFCFCF' }
    'i' = @{ I = 0xE946; C = '#8F8F8F'; T = '#BDBDBD' }
}
function Add-Row($panel, $scroll, [string]$line, [string]$time, [switch]$Split) {
    $t = $line.Trim()
    if (-not $t -or $t.StartsWith('SONUC:') -or $t.StartsWith('SITES:') -or $t.StartsWith('COZUM:')) { return }      # SONUC: site denetiminin arayüze verdiği kod
    if ($t.StartsWith('# ')) {
        $h = New-Object Windows.Controls.TextBlock
        $h.Text = $t.Substring(2); $h.Style = $win.FindResource('H2')
        $h.Margin = $(if ($panel.Children.Count) { '0,14,0,6' } else { '0,0,0,6' })
        $null = $panel.Children.Add($h)
    } else {
        $kind = 'i'
        if ($t -match '^\[([+!i])\]\s*(.*)$') { $kind = $Matches[1]; $t = $Matches[2] }
        $k = $Kinds[$kind]
        $g = New-Object Windows.Controls.DockPanel
        $g.Margin = '0,3,0,3'
        if ($time) {
            $c = New-Object Windows.Controls.TextBlock
            $c.Text = $time; $c.Width = 66; $c.FontSize = 12.5; $c.Foreground = Brush '#8F8F8F'; $c.VerticalAlignment = 'Top'; $c.Margin = '0,1,0,0'
            $null = $g.Children.Add($c)
        }
        $ic = New-Object Windows.Controls.TextBlock
        $ic.Text = Icon $k.I; $ic.FontFamily = $win.FindResource('Icons'); $ic.FontSize = 13; $ic.Width = 26; $ic.Foreground = Brush $k.C; $ic.VerticalAlignment = 'Top'; $ic.Margin = '0,3,0,0'
        $null = $g.Children.Add($ic)
        if ($Split -and $t -match '^(.{2,48}?): ([^:]{2,40})$') {
            $t = $Matches[1]
            $v = New-Object Windows.Controls.TextBlock
            $v.Text = $Matches[2]; $v.FontSize = 13; $v.Foreground = Brush $k.T
            [Windows.Controls.DockPanel]::SetDock($v, 'Right')
            $null = $g.Children.Add($v)
        }
        $m = New-Object Windows.Controls.TextBlock
        $m.Text = $t; $m.FontSize = 13; $m.TextWrapping = 'Wrap'; $m.Foreground = Brush $k.T; $m.LineHeight = 18
        $null = $g.Children.Add($m)
        $null = $panel.Children.Add($g)
    }
    if ($scroll) { $scroll.ScrollToEnd() }
}

# ---------------- arka planda emydpi.ps1 çalıştırma ----------------
# Arayüz donmasın diye: çıktı geçici dosyaya yazılır, zamanlayıcı okuyup ekrana ekler
$script:job = $null
$script:queue = $null
$timer = New-Object Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromMilliseconds(120)

function Read-New($j) {
    try {
        $fs = [IO.File]::Open($j.Out, 'Open', 'Read', 'ReadWrite')
        try {
            if ($fs.Length -le $j.Pos) { return '' }
            $null = $fs.Seek($j.Pos, 'Begin')
            $buf = New-Object byte[] ($fs.Length - $j.Pos)
            $n = $fs.Read($buf, 0, $buf.Length)
            $j.Pos += $n
            $chars = New-Object char[] ($n + 4)
            $c = $j.Dec.GetChars($buf, 0, $n, $chars, 0)      # yarım kalan Türkçe harfler bozulmasın
            return (New-Object string ($chars, 0, $c)).TrimStart([char]0xFEFF)
        } finally { $fs.Close() }
    } catch { return '' }
}
function Emit-Line($j, [string]$l) {
    $null = $j.All.AppendLine($l)
    if ($j.Panel) { Add-Row $j.Panel $j.Scroll $l -Split:$j.Split }
}

$timer.Add_Tick({
    $j = $script:job
    if (-not $j) { $timer.Stop(); return }
    $exited = $j.P.HasExited
    $j.Partial += (Read-New $j)
    $parts = @($j.Partial -split "`r?`n")
    $j.Partial = $parts[-1]
    for ($k = 0; $k -lt $parts.Count - 1; $k++) { Emit-Line $j $parts[$k] }
    if ($exited) {
        if ($j.Partial) { Emit-Line $j $j.Partial }
        $err = $(try { [IO.File]::ReadAllText($j.Err) } catch { '' })
        Remove-Item $j.Out, $j.Err -ErrorAction SilentlyContinue
        $timer.Stop()
        $script:job = $null
        if ($j.Panel) { Set-Busy $false }
        $exitCode = $j.P.ExitCode
        $j.P.Dispose()
        & $j.Done $exitCode ($j.All.ToString()) $err
        if (-not $script:job -and $script:queue) { $q = $script:queue; $script:queue = $null; & $q }
    }
})

function Start-Emy([string]$argLine, [scriptblock]$done, $panel, $scroll, [switch]$Split) {
    if ($script:job) {
        # sessiz durum okuması sürüyorsa kullanıcının işlemi sıraya girer
        if ($panel) { $a = $argLine; $d = $done; $pn = $panel; $sc = $scroll; $sp = [bool]$Split
            $script:queue = { Start-Emy $a $d $pn $sc -Split:$sp }.GetNewClosure(); Set-Busy $true }
        return
    }
    $out = [IO.Path]::GetTempFileName(); $err = [IO.Path]::GetTempFileName()
    $p = Start-Process powershell.exe -PassThru -NoNewWindow -RedirectStandardOutput $out -RedirectStandardError $err `
           -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$Main`" $argLine"
    $null = $p.Handle   # ExitCode okunabilsin diye
    if ($panel) { $panel.Children.Clear(); Set-Busy $true }
    $script:job = @{ P = $p; Out = $out; Err = $err; Pos = 0; Partial = ''; All = [Text.StringBuilder]::new(); Done = $done; Panel = $panel; Scroll = $scroll
                     Split = [bool]$Split; Dec = (New-Object Text.UTF8Encoding $false).GetDecoder() }
    $timer.Start()
}

$script:busy = $false
function Set-Busy([bool]$busy) {
    $script:busy = $busy
    foreach ($b in 'InstallBtn', 'PowerBtn', 'CbDiscord', 'CbRoblox', 'CbWattpad', 'UninstallBtn', 'TestBtn', 'ModePanel', 'CfDnsBtn', 'DnsPanel',
                   'SwBridge', 'SwTray', 'SwLog', 'SwRestart', 'SwRecipes', 'SwAll', 'SwAwake', 'SwWifi', 'SwDesktop', 'PingBtn', 'AskDiscord', 'AskRoblox', 'AskSite', 'AskDevice', 'SolveFix', 'SolveNext', 'SolveDone', 'SolveBack', 'GetDiscordBtn', 'VoiceBtn', 'ShareBtn', 'CodeBtn', 'PackList', 'MiniPower', 'FixDiscordBtn', 'ClearLogBtn', 'ResetSetBtn', 'BackBtn', 'StartupPanel', 'ProblemBtn',
                   'SiteBox', 'SiteCheckBtn', 'SiteAddBtn', 'SiteList', 'RepairBtn', 'RestoreBtn', 'UpdateBtn', 'LanSwitch', 'LanMark') { $ui[$b].IsEnabled = -not $busy }
    $win.Cursor = $(if ($busy) { [Windows.Input.Cursors]::AppStarting } else { $null })
    if ($busy) { $ui.ApplyBtn.IsEnabled = $false; $ui.PowerLabel.Text = 'İşlem sürüyor'; $ui.MiniSub.Text = 'İşlem sürüyor'; Set-Orb } else { Update-Buttons }
}

# ---------------- yöntem listesi ----------------
$Modes = @(
    @('auto',        'Otomatik (önerilen)', 'Hattına uyan yöntemi kendisi bulur'),
    @('splitsni',    'splitsni',    'En uyumlusu: Cloudflare ve Google Cloud ile çalışır (3 TCP parçası)'),
    @('split2',      'split2',      'İlk 2 baytı ayrı TCP parçasıyla gönderir (Zapret multisplit)'),
    @('tlsrec',      'tlsrec',      'Site adını iki TLS kaydına böler (Vodafone Net AS15924 ile uyumlu)'),
    @('tlsrecmid',   'tlsrecmid',   'Site adının ortasından iki TLS kaydına böler'),
    @('tlsrec2',     'tlsrec2',     'ClientHello başından (5. bayt) iki TLS kaydına böler'),
    @('oob2',        'oob2',        'Hızlı (ByeDPI -o1). Kaspersky ile uyumlu'),
    @('oob',         'oob',         'Alan adının başında tek parça OOB (ByeDPI -o1+s)'),
    @('oobmid',      'oobmid',      'Alan adının ortasında tek parça OOB'),
    @('oobdis',      'oobdis',      'Vodafone profili: OOB + 2 bayt ters sıralı parça (-o1+s -d3+s)'),
    @('disoob',      'disoob',      'Ters sırayla OOB (ByeDPI -q1, Vodafone için)'),
    @('disoobsni',   'disoobsni',   'Alan adında ters sırayla OOB (ByeDPI -q1+s, Vodafone için)'),
    @('splitdis',    'splitdis',    '1 bayt bölme + alan adında ters sıralama (-s1 -d2+s)'),
    @('oobtls',      'oobtls',      'İki TLS kaydı + OOB (--tlsrec 1+s --oob 1+s)'),
    @('disordersni', 'disordersni', 'Alan adının başını ters sırayla gönderir'),
    @('disordertls', 'disordertls', 'İki TLS kaydına bölüp ters sırayla gönderir'),
    @('disorder',    'disorder',    'Paketin ilk 2 baytını ters sırayla gönderir'),
    @('recfrag',     'recfrag',     'Site adını çok küçük parçalara böler'),
    @('multi',       'multi',       'Site adını çok sayıda TLS kaydına böler'),
    @('frag',        'frag',        'En yavaşı, son çare')
)
function Add-Option($panel, [string]$group, [string]$key, [string]$name, [string]$desc, [bool]$checked, [int]$width) {
    $rb = New-Object Windows.Controls.RadioButton
    $rb.Style = $win.FindResource('Opt'); $rb.GroupName = $group; $rb.Tag = $key; $rb.IsChecked = $checked
    $sp = New-Object Windows.Controls.StackPanel; $sp.Orientation = 'Horizontal'
    $a = New-Object Windows.Controls.TextBlock; $a.Text = $name; $a.FontWeight = 'SemiBold'; $a.FontSize = 13.5; $a.Foreground = Brush '#F7F7F7'
    if ($width) { $a.Width = $width } else { $a.Margin = '0,0,12,0' }
    $b = New-Object Windows.Controls.TextBlock; $b.Text = $desc; $b.FontSize = 13; $b.Foreground = Brush '#ADADAD'
    $null = $sp.Children.Add($a); $null = $sp.Children.Add($b)
    $rb.Content = $sp
    $rb.Add_Checked({ Update-Buttons })
    $null = $panel.Children.Add($rb)
}
foreach ($m in $Modes) { Add-Option $ui.ModePanel 'mode' $m[0] $m[1] $m[2] ($m[0] -eq 'auto') $(if ($m[0] -eq 'auto') { 0 } else { 96 }) }

$DnsChoices = @(
    @('auto',       'Otomatik',   'Önce Cloudflare, sonra hattında cevap verenler (önerilen)'),
    @('cloudflare', 'Cloudflare', '1.1.1.1 · şifreli'),
    @('google',     'Google',     '8.8.8.8 · şifreli'),
    @('adguard',    'AdGuard',    '94.140.14.140 · şifreli'),
    @('quad9',      'Quad9',      '9.9.9.10 · port 9953, şifresiz yedek')
)
foreach ($d in $DnsChoices) { Add-Option $ui.DnsPanel 'dns' $d[0] $d[1] $d[2] ($d[0] -eq 'auto') 96 }
function Get-Choice($panel) { [string]($panel.Children | Where-Object { $_.IsChecked } | Select-Object -First 1).Tag }
function Set-Choice($panel, [string]$key) { foreach ($rb in $panel.Children) { if ($rb.Tag -eq $key) { $rb.IsChecked = $true } } }

# Ekrandaki seçimler. Adlar emydpi.ps1 -Action statusjson alanlarıyla aynıdır.
function Get-Settings {
    @{
        mode      = Get-Mode
        dnspref   = Get-Choice $ui.DnsPanel
        bridgeset = $(if ($ui.SwBridge.IsChecked) { 'on' } else { 'off' })
        tray      = $(if ($ui.SwTray.IsChecked) { 'on' } else { 'off' })
        loglevel  = $(if ($ui.SwLog.IsChecked) { 'problems' } else { 'normal' })
        apprestart = $(if ($ui.SwRestart.IsChecked) { 'on' } else { 'off' })
        recipes   = $(if ($ui.SwRecipes.IsChecked) { 'on' } else { 'off' })
        allsites  = $(if ($ui.SwAll.IsChecked) { 'on' } else { 'off' })
        awake     = $(if ($ui.SwAwake.IsChecked) { 'on' } else { 'off' })
        wifiboost = $(if ($ui.SwWifi.IsChecked) { 'on' } else { 'off' })
        desktop   = $(if ($ui.SwDesktop.IsChecked) { 'on' } else { 'off' })
        startup   = $(if ($ui.StartManual.IsChecked) { 'manual' } else { 'auto' })
        lan       = $(if ($script:lanWant) { $script:lanWant } elseif ($script:status.lan -eq 'on') { 'on' } else { 'off' })
    }
}
function Get-ChangedSettings {
    $s = $script:status
    if (-not $s) { return @() }
    $now = Get-Settings
    return @($now.Keys | Where-Object { [string]$s.$_ -ne $now[$_] })
}
function Get-Mode { [string]($ui.ModePanel.Children | Where-Object { $_.IsChecked } | Select-Object -First 1).Tag }

# ---------------- durum ----------------
$script:status = $null
$script:firstStatus = $true

function Get-Selected {
    $svc = @()
    if ($ui.CbDiscord.IsChecked) { $svc += 'Discord' }
    if ($ui.CbRoblox.IsChecked)  { $svc += 'Roblox' }
    if ($ui.CbWattpad.IsChecked) { $svc += 'Wattpad' }
    return $svc
}
# Elle başlatma seçiliyken EMYDPI kapalıysa yönlendirme bilerek yoktur, kurulum yine tamdır.
function Is-Installed { $s = $script:status; return [bool]($s -and $s.task -and ($s.hosts -or $s.dns -or $s.startup -eq 'manual')) }
# Kurulu hizmet bu panelden eski mi?
function Needs-Update {
    $s = $script:status
    if (-not $s -or -not $s.installed) { return $false }
    # "3.0.0" ile "3.0.0.0" aynı sürümdür ama [version] ilkini küçük sayar: yalnızca ilk üç bölümü karşılaştır.
    try { $v = [version][string]$s.installed; return [version]"$($v.Major).$($v.Minor).$($v.Build)" -lt [version]$Version } catch { return $false }
}
function Get-Sites { $s = $script:status; if ($s) { @($s.sites | Where-Object { $_ -and $_.name }) } else { @() } }

# Servis noktası: dolu beyaz = çalışıyor, boş halka = seçildi ama uygulanmadı, sönük = kapalı.
function Set-Route([string]$name, [string]$state) {
    $p = $ui["Route$name"]
    $p.Fill = Brush $(switch ($state) { 'live' { '#FFFFFF' } 'pending' { '#00FFFFFF' } default { '#33FFFFFF' } })
    $p.Stroke = Brush $(if ($state -eq 'pending') { '#FFFFFF' } else { '#00FFFFFF' })
    $p.ToolTip = $(switch ($state) { 'live' { 'Çalışıyor' } 'pending' { 'Henüz uygulanmadı' } default { 'Kapalı' } })
}
function Update-Map {
    $s = $script:status
    $inst = Is-Installed; $on = $inst -and $s.proxy
    foreach ($n in 'Discord', 'Roblox', 'Wattpad') {
        $want = [bool]$ui["Cb$n"].IsChecked
        $have = $inst -and (@($s.services) -contains $n)
        Set-Route $n $(if ($want -ne $have) { 'pending' } elseif ($have -and $on) { 'live' } else { 'off' })
    }
    $want = [bool]$ui.SwAll.IsChecked; $have = $inst -and $s.allsites -eq 'on'
    Set-Route 'All' $(if ($want -ne $have) { 'pending' } elseif ($have -and $on -and $s.allsitesok) { 'live' } else { 'off' })
    $sitesOn = $on -and @(Get-Sites | Where-Object { $_.on }).Count -gt 0
    Set-Route 'Sites' $(if ($sitesOn) { 'live' } else { 'off' })
    Set-Orb
}

# Tüm siteler açılınca diğerleri de açılır, kapatılınca önceki seçim geri gelir. Diğerlerinden biri kapatılırsa Tüm siteler de kapanır.
$script:picked = $null
function Sync-All {
    $all = [bool]$ui.SwAll.IsChecked; $names = 'CbDiscord', 'CbRoblox', 'CbWattpad'
    if ($all) {
        if (-not $script:picked) { $script:picked = @{}; foreach ($n in $names) { $script:picked[$n] = [bool]$ui[$n].IsChecked } }
        foreach ($n in $names) { $ui[$n].IsChecked = $true }
    } elseif ($script:picked) {
        foreach ($n in $names) { $ui[$n].IsChecked = $script:picked[$n] }
        $script:picked = $null
    }
}
function Update-Buttons {
    if ($script:busy) { return }
    $s = $script:status
    if (-not $s) { return }
    Sync-All
    Update-Map
    $inst = Is-Installed
    $startup = $(if ($ui.StartManual.IsChecked) { 'manual' } else { 'auto' })
    $changed = $inst -and (((@($s.services) -join ',') -ne (@(Get-Selected) -join ',')) -or ([string]$s.startup -ne $startup) -or (($s.allsites -eq 'on') -ne [bool]$ui.SwAll.IsChecked))
    $partial = -not $inst -and ($s.taskexists -or $s.hosts -or $s.dns)
    # Tek ana düğme ortadaki güç düğmesidir: kurulu değilse Kur, kuruluysa Başlat / Durdur.
    # Sağ üstteki düğme yalnızca bekleyen bir değişiklik ya da güncelleme varsa görünür.
    $update = $inst -and (Needs-Update)
    $ui.InstallBtn.Content = $(if ($update) { 'Güncelle' } else { 'Değişikliği uygula' })
    $ui.InstallBtn.Visibility = $(if ($inst -and ($changed -or $update)) { 'Visible' } else { 'Collapsed' })
    $power = $(if ($s.proxy) { 'Durdur' } elseif ($inst) { 'Başlat' } elseif ($partial) { 'Onar' } else { 'Kur' })
    $ui.PowerBtn.Content = $power
    $ui.PowerBtn.Tag = Icon $(if ($inst -or $s.proxy) { 0xE7E8 } elseif ($partial) { 0xE90F } else { 0xE896 })
    $ui.PowerLabel.Text = $power
    $ui.MiniPower.Tag = $ui.PowerBtn.Tag; $ui.MiniSub.Text = $(if ($s.proxy) { 'Durdurmak için düğmeye bas' } else { "$power`: düğmeye bas" })
    [Windows.Automation.AutomationProperties]::SetName($ui.MiniPower, $power)
    [Windows.Automation.AutomationProperties]::SetName($ui.PowerBtn, $power)
    $ui.RepairBtn.IsEnabled = [bool]($inst -or $partial)
    $ui.RestoreBtn.IsEnabled = [bool]($s.task -or $s.hosts -or $s.dns -or $s.proxy)
    $ui.UninstallBtn.IsEnabled = [bool]($s.task -or $s.hosts -or $s.dns -or $s.proxy)
    $dirty = @(Get-ChangedSettings).Count -gt 0
    $ui.ApplyBtn.IsEnabled = $inst -and $dirty
    $ui.SetHint.Text = $(if (-not $inst) { 'Seçimlerin, Durum sayfasından kurulum yapınca geçerli olur.' }
                         elseif ($dirty) { 'Kaydedilmemiş değişiklik var.' } else { 'Tüm ayarlar uygulandı.' })
    $ui.FixDiscordBtn.IsEnabled = $inst -and $s.proxy -and (@($s.services) -contains 'Discord')
}

function Set-State([string]$tone, [string]$title, [string]$sub) {
    Set-Tone $tone
    if ($script:motion -and $script:stateTitle -ne $title) { Show-In $ui.StateText }
    $script:stateTitle = $title
    $ui.StateText.Text = $title; $ui.MiniState.Text = $title
    $ui.StateSub.Text = $sub
}

function Show-Status($s) {
    $script:status = $s
    if (Test-Path -LiteralPath (Join-Path $ServiceDir 'emy-service.exe')) { $script:LogFile = Join-Path $ServiceDir 'Data\emydpi.log' }
    $siteCount = @(Get-Sites | Where-Object { $_.on }).Count
    $names = (@(@($s.services) + $(if ($s.allsitesok) { 'tarayıcıdaki tüm siteler' } elseif ($siteCount) { "$siteCount site" })) -join ', ') -replace ', ([^,]+)$', ' ve $1'
    if ((Is-Installed) -and (Needs-Update)) {
        Set-State $(if ($s.proxy) { 'on' } else { 'off' }) 'Güncelleme hazır' "Kurulu sürüm $(([string]$s.installed) -replace '^(\d+\.\d+\.\d+)\.0$', '$1'). $Version sürümüne geçmek için Güncelle'ye bas. Ayarların korunur."
    } elseif ((Is-Installed) -and $s.proxy) {
        Set-State 'on' 'Çalışıyor' "$names açık. Bu pencereyi kapatabilirsin."
    } elseif ((Is-Installed) -and $s.startup -eq 'manual' -and -not $s.hosts -and -not $s.dns) {
        Set-State 'off' 'Kapalı' "Başlat'a basınca $names açılır. Kapalıyken internetin her zamanki gibi çalışır."
    } elseif (Is-Installed) {
        Set-State 'warn' 'Durduruldu' "$names şu an bağlanamaz. Tekrar açmak için Başlat'a bas."
    } elseif ($s.hosts -or $s.taskexists -or $s.dns) {
        Set-State 'warn' 'Onarım gerekli' 'Windows hizmeti veya yönlendirme eksik. Onar''a bas.'
    } else {
        Set-State 'cta' 'Kurulu değil' 'Aşağıdan açmak istediklerini seç ve Kur''a bas. Bir kez kurman yeterli.'
    }
    $m = [string]$s.mode
    $ui.ModeVal.Text = $(if (-not $m) { '-' } elseif ($m -eq 'auto') { 'Otomatik' + $(if ($s.learned) { " ($($s.learned))" }) } else { "$m (elle seçildi)" })
    $ui.DnsVal.Text  = $(if ($s.sysdns) { 'Cloudflare 1.1.1.1 (sistem)' } elseif ($s.dns) { 'Yerel DNS kuralı' } elseif ($s.hosts) { 'Proxy içinde' } else { '-' })
    $ui.CfDnsSub.Text = $(if ($s.sysdns) { 'Açık: Cloudflare DNS (1.1.1.1)' } else { 'Kapalı: mevcut ağ ayarları kullanılıyor' })
    $ui.CfDnsBtn.Content = $(if ($s.sysdns) { "Otomatik DNS'e dön" } else { "Cloudflare'e geçir" })
    $ui.BridgeVal.Text = $(if ($s.bridge) { 'Açık' } elseif (-not (Is-Installed) -or @($s.services) -notcontains 'Discord') { '-' } elseif ($s.bridgeset -eq 'off') { 'Ayarlardan kapalı' } else { 'Çalışmıyor' })

    # Sorun kutusu: tek cümle neden, yanında tek düğme çözüm.
    $c = @($s.conflicts | Where-Object { $_ })
    $wasProblem = $ui.ProblemBox.Visibility -eq 'Visible'
    $ui.ProblemBtn.Content = 'Onar'
    $script:problemAction = { Ask-Install }
    if ($c.Count) {
        $ui.ProblemText.Text = "$($c -join ', ') çalışıyor. EMYDPI ile aynı işi yaptığı için ikisi birlikte çalışamaz."
        $ui.ProblemBtn.Content = 'Durdur ve onar'
        $ui.ProblemBox.Visibility = 'Visible'
    } elseif ($s.portbusy) {
        $ui.ProblemText.Text = "443 portunu $($s.portbusy) kullanıyor, EMYDPI bu yüzden çalışamıyor."
        $ui.ProblemBox.Visibility = 'Visible'
    } elseif ((Is-Installed) -and $s.hostsstale) {
        $ui.ProblemText.Text = "Windows hosts dosyasında eski kayıtlar kaldı, şu adresler açılmayabilir: $($s.hostsstale). Önce Onar'a bas. Uyarı kalırsa antivirüsün dosyayı koruyordur: Nasıl çözülür'e bak."
        $ui.ProblemBtn.Content = $(if ($script:staleTried) { 'Nasıl çözülür?' } else { 'Onar' })
        if ($script:staleTried) { $script:problemAction = { Open-Url "$Repo/blob/main/docs/SORUN-COZME.md#hosts" } }
        else { $script:problemAction = { $script:staleTried = $true; Ask-Install } }
        $ui.ProblemBox.Visibility = 'Visible'
    } else { $ui.ProblemBox.Visibility = 'Collapsed' }
    if (-not $wasProblem -and $ui.ProblemBox.Visibility -eq 'Visible') { Show-In $ui.ProblemBox }

    if ($script:firstStatus) {
        $script:firstStatus = $false
        $svc = @($s.services)
        if ($svc.Count) { $ui.CbDiscord.IsChecked = $svc -contains 'Discord'; $ui.CbRoblox.IsChecked = $svc -contains 'Roblox'; $ui.CbWattpad.IsChecked = $svc -contains 'Wattpad' }
        if ($m) { Set-Choice $ui.ModePanel $m }
        Set-Choice $ui.DnsPanel ([string]$s.dnspref)
        $ui.SwBridge.IsChecked = $s.bridgeset -ne 'off'
        $ui.SwTray.IsChecked = $s.tray -ne 'off'
        $ui.SwLog.IsChecked = $s.loglevel -eq 'problems'
        $ui.SwRestart.IsChecked = $s.apprestart -ne 'off'
        $ui.SwRecipes.IsChecked = $s.recipes -ne 'off'
        $ui.SwAll.IsChecked = $s.allsites -eq 'on'
        $ui.SwAwake.IsChecked = $s.awake -ne 'off'
        $ui.SwDesktop.IsChecked = $s.desktop -ne 'off'
        $ui.SwWifi.IsChecked = $s.wifiboost -eq 'on'
        $ui.SwWifi.Visibility = $(if ($s.wifi) { 'Visible' } else { 'Collapsed' })
        if ($s.startup -eq 'manual') { $ui.StartManual.IsChecked = $true } else { $ui.StartAuto.IsChecked = $true }
        # İlk açılışta bölümler sırayla belirir.
        $d = 40
        foreach ($el in @($ui.Hero, $ui.ServiceCard, $ui.FootBar)) { Show-In $el -Delay $d; $d += 70 }
        $script:startTask = $true
    }
    $script:lanWant = $null
    Update-Sites
    Update-Touch
    Update-Lan
    $script:lastStamp = $null
    Update-Last
    Update-Week
    Update-Buttons
    if ($script:startTask) { $script:startTask = $false; Start-Asked }
}

function Refresh-Status {
    # Geliştirici: README görselleri için hazır bir durum dosyası gösterilebilir.
    if ($env:EMYDPI_SNAPSHOT -and $env:EMYDPI_SNAPSHOT_STATUS) { Show-Status ([IO.File]::ReadAllText($env:EMYDPI_SNAPSHOT_STATUS) | ConvertFrom-Json); return }
    Start-Emy '-Action statusjson' {
        param($code, $all, $err)
        try {
            $json = ($all -split "`n" | Where-Object { $_.Trim().StartsWith('{') } | Select-Object -Last 1)
            Show-Status ($json | ConvertFrom-Json)
        } catch {
            Set-State 'bad' 'Durum okunamadı' 'Windows Güvenliği koruma geçmişini ve PowerShell hata kaydını kontrol et.'
        }
    }
}

# ---------------- günlük ----------------
$script:logOnlyBad = $false
$script:logStamp = ''
$script:lastStamp = $null
$script:visibleRows = @()
function Get-LogStamp {
    $fi = [IO.FileInfo]::new($LogFile)
    if ($fi.Exists) { return "$($fi.Length)/$($fi.LastWriteTimeUtc.Ticks)" }
    return 'missing'
}
function Read-Log([int]$max = 64KB) {
    if (-not (Test-Path $LogFile)) { return @() }
    try {
        $fs = [IO.File]::Open($LogFile, 'Open', 'Read', 'ReadWrite')
        try {
            if ($fs.Length -gt $max) { $null = $fs.Seek(-$max, 'End') }
            $reader = [IO.StreamReader]::new($fs, [Text.Encoding]::UTF8)
            try { $txt = $reader.ReadToEnd() } finally { $reader.Dispose() }
        } finally { $fs.Close() }
        $res = New-Object System.Collections.ArrayList
        foreach ($l in ($txt -split "`r?`n")) {
            if ($l -match '^(\d\d:\d\d:\d\d) (\[[+!i]\] .+)$') { $null = $res.Add(@{ T = $Matches[1]; L = $Matches[2] }) }
        }
        return $res.ToArray()
    } catch { return @() }
}

function Get-DiscordDiagnostic([DateTimeOffset]$now) {
    $culture = [Globalization.CultureInfo]::InvariantCulture
    $since = $now.AddMinutes(-5)
    $phoenix = Join-Path $env:LOCALAPPDATA 'Discord\phoenix\logs'
    $legacy = Join-Path $env:APPDATA 'discord\logs'
    $paths = @(
        (Join-Path $phoenix 'discord-desktop.log')
        (Join-Path $phoenix 'discord-desktop.log.1')
        (Join-Path $phoenix 'process-1\discord-desktop.log')
        (Join-Path $legacy 'Discord_updater_rCURRENT.log')
    )
    $readable = $false
    $events = @(foreach ($path in $paths) {
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { continue }
        try { $lines = @(Get-Content -LiteralPath $path -Tail 400 -Encoding UTF8); $readable = $true }
        catch { continue }
        foreach ($line in $lines) {
            $time = [DateTimeOffset]::MinValue
            if ($line.StartsWith('{')) {
                try { $entry = ConvertFrom-Json -InputObject $line -ErrorAction Stop } catch { continue }
                if ($entry.target -notmatch 'updater') { continue }
                if (-not [DateTimeOffset]::TryParse([string]$entry.timestamp, $culture, [Globalization.DateTimeStyles]::AssumeLocal, [ref]$time)) { continue }
                $message = [string]$entry.message
                $isError = $entry.level -in 'WARN', 'ERROR'
            } elseif ($line -match '^\[(?<stamp>\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}(?:\.\d+)?(?:\s+(?:Z|[+-]\d{2}:?\d{2}))?)\](?<body>.*)$') {
                if (-not [DateTimeOffset]::TryParse($Matches.stamp, $culture, [Globalization.DateTimeStyles]::AssumeLocal, [ref]$time)) { continue }
                $message = $Matches.body
                $isError = $message -match '\b(?:WARN|ERROR|failed)\b'
            } else { continue }
            if ($time -lt $since -or $time -gt $now) { continue }

            # Ham mesajlar, URL yolları ve JSON alanları rapora eklenmez.
            $detail = switch -Regex ($message) {
                '\b(?:10054|ConnectionReset|connection reset|forcibly closed)\b' { 'TCP bağlantısı sıfırlandı (ConnectionReset)'; break }
                '\bNoCurrentVersion\b' { 'Yerel sürüm kaydı bulunamadı (NoCurrentVersion)'; break }
                '\b(?:timed out|timeout error|deadline exceeded)\b' { 'Zaman aşımı'; break }
                '\b(?:certificate|UnknownIssuer|CertExpired)\b' { 'Sertifika ile ilgili olay'; break }
                '\b(?:HTTP[/ ](?:[0-9.]+\s+)?|status(?: code)?\s*[:=]?\s*)([45][0-9]{2})\b' { "HTTP $($Matches[1])"; break }
                '\b(?:TLS|handshake)\b' { 'TLS ile ilgili olay'; break }
                '\b(?:Requesting manifest|fetching manifest|checking for updates)\b' { 'Güncelleme kontrolü'; break }
                'scheduled check ended' { 'Zamanlanmış güncelleme kontrolü sona erdi'; break }
                default { if ($isError) { 'Güncelleyici hata veya uyarı kaydetti' } }
            }
            if ($detail) { [pscustomobject]@{ Time = $time; Text = "Discord · $detail" } }
        }
    })

    $proxyEvents = @(foreach ($entry in (Read-Log)) {
        if ($entry.L -notmatch '(?<![\w.-])(updates\.discord\.com|(?:stable|ptb|canary)\.dl2\.discordapp\.net)(?![\w.-])') { continue }
        $hostName = $Matches[1]
        $local = $now.ToLocalTime()
        $date = $local.Date + [TimeSpan]::ParseExact($entry.T, 'hh\:mm\:ss', $culture)
        if ($date -gt $local.DateTime) { $date = $date.AddDays(-1) }
        $time = [DateTimeOffset]::new($date, [TimeZoneInfo]::Local.GetUtcOffset($date))
        if ($time -lt $since -or $time -gt $now) { continue }
        $detail = switch -Regex ($entry.L) {
            'ConnectionReset|10054|zorla kapatıldı' { 'TCP bağlantısı sıfırlandı'; break }
            'TLS denemesi başarısız' { 'TLS denemesi başarısız'; break }
            'bağlantı sonrası kesildi' { 'Bağlantı sonrası kesildi'; break }
            'istemci bağlantısı kurulamadı|engeli aşılamadı' { 'İstemci bağlantısı kurulamadı'; break }
            'bağlandı' { 'Proxy bağlantısı kuruldu'; break }
            default { if ($entry.L.StartsWith('[!]')) { 'Bağlantı hatası' } }
        }
        if ($entry.L -match 'TLS ClientHello (\d+) bayt · DNS adres sayısı (\d+)') {
            $detail = "TLS ClientHello $($Matches[1]) bayt · DNS adres sayısı $($Matches[2])"
        } elseif ($detail -and $entry.L -match 'TLS denemesi başarısız \(([a-z0-9]+)\)') {
            $detail += " · $($Matches[1])"
            if ($entry.L -match '· (gönderim|sunucu yanıtı) ·') { $detail += " · $($Matches[1])" }
        } elseif ($entry.L -match 'istemci beklemeyi bıraktı · (\d+) ms') {
            $detail = "İstemci beklemeyi bıraktı · $($Matches[1]) ms"
        }
        if ($detail) { [pscustomobject]@{ Time = $time; Text = "EMYDPI · $hostName · $detail" } }
    })
    $rows = @($events + $proxyEvents | Sort-Object Time, Text -Unique | Select-Object -Last 30)
    $summary = @("EMYDPI $Version Discord tanısı", "Yerel saat · $($since.ToLocalTime().ToString('yyyy-MM-dd HH:mm:ss zzz')) – $($now.ToLocalTime().ToString('HH:mm:ss'))")
    if (-not $readable) { $summary += 'Discord günlüğü bulunamadı veya okunamadı.' }
    elseif (-not $events.Count) { $summary += 'Bu aralıkta Discord güncelleyici kaydı bulunamadı.' }
    if (-not $proxyEvents.Count) { $summary += 'Bu aralıkta Discord güncellemesiyle ilgili EMYDPI kaydı bulunamadı.' }
    $summary += @($rows | ForEach-Object { "$($_.Time.ToLocalTime().ToString('HH:mm:ss')) · $($_.Text)" })
    return $summary -join "`r`n"
}

# Günlükteki son bağlantılar: her servis ve eklenen site için "Bağlı · 138 ms" ya da sorun notu.
$ServiceSubs = @{ Discord = 'Mesaj ve ses'; Roblox = 'Giriş ve oyun'; Wattpad = 'Hikâye ve kapak' }
$script:notes = @{}
function Update-Notes {
    $notes = @{}
    foreach ($row in (Read-Log -max 24KB)) {
        $m = [regex]::Match($row.L, '^\[([+!])\] (Discord|Roblox|Wattpad|Site): (\S+)')
        if (-not $m.Success) { continue }
        $key = $m.Groups[2].Value
        if ($key -eq 'Site') { $key = 'site:' + $m.Groups[3].Value.TrimEnd(':') }
        $ok = $m.Groups[1].Value -eq '+'
        $ms = [regex]::Match($row.L, 'kurulum (\d+) ms').Groups[1].Value
        $notes[$key] = $(if ($ok) { 'Bağlı' + $(if ($ms) { " · $ms ms" }) } else { "Sorun var · Günlük'e bak" })
    }
    $script:notes = $notes
    $s = $script:status
    $on = (Is-Installed) -and $s -and $s.proxy
    foreach ($n in 'Discord', 'Roblox', 'Wattpad') {
        $live = $on -and (@($s.services) -contains $n) -and $notes[$n]
        $ui["Sub$n"].Text = $(if ($live) { $notes[$n] } elseif ($n -eq 'Discord' -and $s -and $s.discordapp -eq $false -and (Is-Installed)) { 'Bilgisayarında yok, Ayarlar > Bakım''dan kur' } else { $ServiceSubs[$n] })
        $ui["Sub$n"].Foreground = Brush $(if (-not $live) { '#ADADAD' } elseif ($notes[$n].StartsWith('Bağlı')) { '#F7F7F7' } else { '#FF9B9B' })
    }
    foreach ($row in $ui.SiteList.Children) {
        $name = [string]$row.Tag
        $note = ''
        foreach ($k in $notes.Keys) { if ($k -eq "site:$name" -or $k.EndsWith(".$name")) { $note = $notes[$k] } }
        $label = $row.Children[0].Content.Children[1]
        $isOn = [bool]$row.Children[0].IsChecked
        $label.Text = $(if (-not $isOn) { 'Kapalı' } elseif (-not $on) { 'EMYDPI çalışınca açılır' } elseif ($note) { $note } else { 'Açık · henüz bağlantı görülmedi' })
        $label.Foreground = Brush $(if ($isOn -and $on -and $note.StartsWith('Bağlı')) { '#F7F7F7' } elseif ($isOn -and $on -and $note) { '#FF9B9B' } else { '#ADADAD' })
    }
}

function Invoke-Site([string]$op, [string]$name) {
    $ui.SiteResult.Visibility = 'Visible'
    Start-Emy "-Action sites -SiteOp $op -Site `"$name`"" {
        param($code, $all, $err)
        if ($code -eq 0) { $ui.SiteBox.Text = '' }
        Refresh-Status
    } $ui.SiteOut $ui.SiteScroll
}

function Update-Sites {
    $sites = @(Get-Sites)
    $ui.SiteList.Children.Clear()
    $ui.SiteEmpty.Visibility = $(if ($sites.Count) { 'Collapsed' } else { 'Visible' })
    foreach ($site in $sites) {
        $row = New-Object Windows.Controls.Grid
        $row.Tag = [string]$site.name
        $c1 = New-Object Windows.Controls.ColumnDefinition
        $c2 = New-Object Windows.Controls.ColumnDefinition; $c2.Width = [Windows.GridLength]::Auto
        $row.ColumnDefinitions.Add($c1); $row.ColumnDefinitions.Add($c2)
        $sw = New-Object Windows.Controls.Primitives.ToggleButton
        $sw.Style = $win.FindResource('SwitchRow'); $sw.IsChecked = [bool]$site.on; $sw.Tag = [string]$site.name
        [Windows.Automation.AutomationProperties]::SetName($sw, [string]$site.name)
        $box = New-Object Windows.Controls.StackPanel
        $a = New-Object Windows.Controls.TextBlock; $a.Text = [string]$site.name; $a.Style = $win.FindResource('H2')
        $b = New-Object Windows.Controls.TextBlock; $b.Style = $win.FindResource('FactName'); $b.Margin = '0,2,0,0'
        $null = $box.Children.Add($a); $null = $box.Children.Add($b)
        $sw.Content = $box
        $sw.Add_Click({ param($x, $e) Invoke-Site $(if ($x.IsChecked) { 'enable' } else { 'disable' }) ([string]$x.Tag) })
        $rm = New-Object Windows.Controls.Button
        $rm.Style = $win.FindResource('Chrome'); $rm.Content = Icon 0xE74D; $rm.FontSize = 14; $rm.Margin = '10,0,0,0'
        $rm.Tag = [string]$site.name; $rm.ToolTip = 'Listeden çıkar'; $rm.Focusable = $true
        [Windows.Automation.AutomationProperties]::SetName($rm, "$($site.name) sitesini listeden çıkar")
        $rm.Add_Click({ param($x, $e)
            $script:siteToRemove = [string]$x.Tag
            Show-Dialog 'Site listeden çıkarılsın mı?' "$($script:siteToRemove) artık EMYDPI üzerinden açılmaz. İstediğin zaman yeniden ekleyebilirsin." @(
                @{ T = 'Vazgeç'; S = 'Btn' }, @{ T = 'Çıkar'; S = 'Danger'; A = { Invoke-Site 'remove' $script:siteToRemove } })
        })
        $find = New-Object Windows.Controls.Button
        $find.Style = $win.FindResource('Chrome'); $find.Content = Icon 0xE721; $find.FontSize = 14; $find.Margin = '14,0,0,0'
        $find.Tag = [string]$site.name; $find.ToolTip = 'Resimler gelmiyorsa: yardımcı adresleri bul'; $find.Focusable = $true
        [Windows.Automation.AutomationProperties]::SetName($find, "$($site.name) sitesinin yardımcı adreslerini bul")
        $find.Add_Click({ param($x, $e) Find-Related ([string]$x.Tag) })
        $rm.Margin = '2,0,0,0'
        $tools = New-Object Windows.Controls.StackPanel; $tools.Orientation = 'Horizontal'; $tools.VerticalAlignment = 'Center'
        $null = $tools.Children.Add($find); $null = $tools.Children.Add($rm)
        [Windows.Controls.Grid]::SetColumn($tools, 1)
        $null = $row.Children.Add($sw); $null = $row.Children.Add($tools)
        $null = $ui.SiteList.Children.Add($row)
    }
    $on = @($sites | Where-Object { $_.on }).Count
    $ui.SubSites.Text = $(if (-not $sites.Count) { 'Site ekle' } elseif ($on -eq $sites.Count) { "$on site açık" } else { "$on / $($sites.Count) açık" })
    Update-Notes
}

# Ayarlar > Değişiklikler: EMYDPI'nin bilgisayarda değiştirdiği her şey
function Update-Touch {
    $s = $script:status
    $ui.TouchList.Children.Clear()
    $rows = @(
        @('Windows hosts dosyası', $(if ($s.hostslines) { "$($s.hostslines) satır: seçtiğin sitelerin adları bu bilgisayara yönlendirilir." } else { 'Dokunulmadı.' }), [bool]$s.hostslines),
        @('DNS kuralı', $(if ($s.dnsnames) { "$($s.dnsnames) alan adının sorgusu EMYDPI'ye gelir. Diğer sitelerin DNS'i değişmez." } else { 'Yok.' }), [bool]$s.dnsnames),
        @('Sistem DNS ayarı', $(if ($s.sysdnsset) { "Cloudflare'e çevrildi. Ayarlar > DNS'ten geri alabilirsin." } else { 'Değiştirilmedi.' }), [bool]$s.sysdnsset),
        @('Windows hizmeti', $(if ($s.taskexists) { 'EMYDPIProxy, kısıtlı LocalService hesabıyla çalışır. ' + $(if ($s.startup -eq 'manual') { 'Sen başlatınca açılır.' } else { 'Windows ile başlar.' }) } else { 'Kurulu değil.' }), [bool]$s.taskexists),
        @('Zamanlanmış görevler', $(if ($s.traytask -or $s.boottask) { (@($(if ($s.traytask) { 'bildirim alanı simgesi' }), $(if ($s.boottask) { 'açılış temizliği' })) | Where-Object { $_ }) -join ' ve ' } else { 'Yok.' }), [bool]($s.traytask -or $s.boottask)),
        @('Discord ayarı', $(if ($s.bridge) { "Discord'un güncelleme adresi bu bilgisayardaki köprüye yönlendirildi." } else { 'Değiştirilmedi.' }), [bool]$s.bridge),
        @('Güvenlik duvarı', $(if ($s.lanrules) { 'Ev Modu için yalnızca kendi ev ağına açık izin eklendi.' } else { 'Dokunulmadı.' }), [bool]$s.lanrules),
        @('Tarayıcı bağlantısı', $(if ($s.link) { 'emydpi:// bağlantıları bu paneli açar. Tarayıcı eklentisi bunu kullanır, sen onaylamadan site eklenmez.' } else { 'Yok.' }), [bool]$s.link),
        @('Windows proxy ayarı', $(if ($s.allsitesok) { 'Tüm siteler açık olduğu için tarayıcılar bu bilgisayardaki EMYDPI adresini kullanır.' } elseif ($s.allsites -eq 'on' -and $s.proxy) { 'Başka bir proxy ayarlı olduğu için dokunulmadı.' } else { 'Değiştirilmedi.' }), [bool]$s.allsitesok),
        @('Wi-Fi güç ayarı', $(if ($s.wifiboost -eq 'on') { 'Güç tasarrufu kapatıldı. Eski değeri saklanıyor.' } else { 'Değiştirilmedi.' }), [bool]($s.wifiboost -eq 'on')),
        @('Kısayollar', $(if (-not $s.taskexists) { 'Yok.' } elseif ($s.desktop -ne 'off') { 'Masaüstü ve Başlat menüsü.' } else { 'Başlat menüsü.' }), [bool]$s.taskexists),
        @('İnternetten okunan', $(if ($s.recipes -ne 'off' -and $s.taskexists) { "Günde bir kez GitHub'daki operatör tarifi listesi. Senden veri gönderilmez." } else { 'Yok.' }), [bool]($s.recipes -ne 'off' -and $s.taskexists)),
        @('Program klasörü', $(if ($s.taskexists) { $ServiceDir } else { 'Yok.' }), [bool]$s.taskexists)
    )
    if ($s.hostsstale) { $rows += , @('Silinemeyen kayıtlar', "hosts dosyasında eski satırlar kaldı: $($s.hostsstale)", $true) }
    foreach ($r in $rows) {
        $g = New-Object Windows.Controls.Grid; $g.Margin = '0,9,0,0'
        $c1 = New-Object Windows.Controls.ColumnDefinition; $c1.Width = [Windows.GridLength]::new(176)
        $g.ColumnDefinitions.Add($c1); $g.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition))
        $a = New-Object Windows.Controls.TextBlock; $a.Text = $r[0]; $a.FontSize = 13.5; $a.FontWeight = 'SemiBold'
        $a.Foreground = Brush $(if ($r[0] -eq 'Silinemeyen kayıtlar') { '#FF9B9B' } elseif ($r[2]) { '#F7F7F7' } else { '#8F8F8F' })
        $b = New-Object Windows.Controls.TextBlock; $b.Text = $r[1]; $b.Style = $win.FindResource('Sub'); [Windows.Controls.Grid]::SetColumn($b, 1)
        $null = $g.Children.Add($a); $null = $g.Children.Add($b)
        $null = $ui.TouchList.Children.Add($g)
    }
}

function Update-Last {
    $stamp = Get-LogStamp
    if ($stamp -eq $script:lastStamp) { return }
    $l = @(Read-Log -max 2KB)
    if (!$l.Count -and $stamp -ne 'missing') { $l = @(Read-Log) }
    if ($l.Count -or $stamp -eq 'missing') { $script:lastStamp = $stamp }
    $was = $script:lastText
    if ($l.Count) { $x = $l[-1]; $script:lastText = "$($x.T.Substring(0,5))  " + (Short-Event $x.L) } else { $script:lastText = 'Henüz kayıt yok' }
    $ui.LastVal.Text = $script:lastText; $ui.LastVal.ToolTip = $(if ($l.Count) { $l[-1].L.Substring(4) })
    if ($ui.LastOld) {
        # Yeni olay yukarıdan girer, önceki iki olay sönük renkte altında kalır.
        $dots = @{ '+' = '#F7F7F7'; '!' = '#FF9B9B'; 'i' = '#8F8F8F' }
        $ui.LastDot.Fill = Brush $(if ($l.Count) { $dots[[string]$l[-1].L[1]] } else { '#666666' })
        $ui.LastOld.Children.Clear()
        for ($n = $l.Count - 2; $n -ge 0 -and $n -ge $l.Count - 5; $n--) {
            $row = New-Object Windows.Controls.DockPanel; $row.Height = 27
            $dot = New-Object Windows.Shapes.Ellipse; $dot.Width = 7; $dot.Height = 7; $dot.Margin = '1,1,12,0'; $dot.VerticalAlignment = 'Center'
            $dot.Fill = Brush $dots[[string]$l[$n].L[1]]; $dot.Opacity = 0.6
            $t = New-Object Windows.Controls.TextBlock; $t.Text = "$($l[$n].T.Substring(0,5))  " + (Short-Event $l[$n].L); $t.ToolTip = $l[$n].L.Substring(4)
            $t.FontSize = 13; $t.Foreground = Brush '#8F8F8F'; $t.TextTrimming = 'CharacterEllipsis'; $t.VerticalAlignment = 'Center'
            $null = $row.Children.Add($dot); $null = $row.Children.Add($t)
            $null = $ui.LastOld.Children.Add($row)
        }
        if ($was -and $was -ne $script:lastText) { Show-In $ui.LastRow }
    }
    Update-Notes
}

# Ana sayfadaki kısa hâl: yöntem ve süre atılır, tamamı ipucunda ve Günlük sayfasındadır.
function Short-Event([string]$line) { return (($line.Substring(4) -split ' · ')[0] -replace ' köprüsü \(TLS 1\.3\):', ':') }

function Update-Log([switch]$Force) {
    $stamp = Get-LogStamp
    if (-not $Force -and $stamp -eq $script:logStamp) { return }
    $script:logStamp = $stamp
    $all = @(Read-Log)
    $badCount = 0; $okCount = 0
    $show = [Collections.Generic.List[object]]::new()
    foreach ($row in $all) {
        if ($row.L.StartsWith('[!]')) { $badCount++ }
        if ($row.L -like '*bağlandı*') { $okCount++ }
        if (!$script:logOnlyBad -or !$row.L.StartsWith('[+]')) { $show.Add($row) }
    }
    $ui.LogSum.Text = $(if (-not $all.Count) { 'Proxy çalıştıkça bağlantılar burada görünür.' }
                        elseif ($badCount) { "Son kayıtlarda $okCount bağlantı, $badCount sorun var. Sorunlar sürüyorsa Test sayfasındaki bağlantı testini çalıştır." }
                        else { "Son $okCount bağlantının hepsi başarılı." })
    $atEnd = $ui.LogScroll.VerticalOffset -ge $ui.LogScroll.ScrollableHeight - 30
    if (!$show.Count) {
        $empty = if ($script:logOnlyBad) { '[+] Kayıtlarda sorun yok.' } else { '[i] Henüz kayıt yok.' }
        $show.Add(@{T=''; L=$empty})
    }
    $from = [Math]::Max(0, $show.Count - 150)
    $keys = @(for ($i = $from; $i -lt $show.Count; $i++) { $show[$i].T + $show[$i].L })
    # Yeniden çizmek yerine ekranda kalan satırların WPF nesnelerini koru.
    $previous = $script:visibleRows
    $keep = 0
    if (!$Force -and $previous.Count -eq $ui.LogList.Children.Count) {
        $start = [Array]::IndexOf($previous, $keys[0])
        if ($start -ge 0) {
            while ($keep -lt $keys.Count -and ($start+$keep) -lt $previous.Count -and
                   $keys[$keep] -ceq $previous[$start+$keep]) { $keep++ }
            if ($start) { $ui.LogList.Children.RemoveRange(0, $start) }
        }
    }
    if ($ui.LogList.Children.Count -gt $keep) {
        $ui.LogList.Children.RemoveRange($keep, $ui.LogList.Children.Count - $keep)
    }
    for ($i = $from + $keep; $i -lt $show.Count; $i++) { Add-Row $ui.LogList $null $show[$i].L $show[$i].T }
    $script:visibleRows = $keys
    if ($atEnd -or $Force) { $ui.LogScroll.ScrollToEnd() }
}

# ---------------- işlem sonuçları ----------------
function Show-Work([bool]$on) {
    $was = $ui.WorkBox.Visibility -eq 'Visible'
    $ui.WorkBox.Visibility = $(if ($on) { 'Visible' } else { 'Collapsed' })
    $ui.Facts.Visibility   = $(if ($on) { 'Collapsed' } else { 'Visible' })
    if ($on -ne $was) { Show-In $(if ($on) { $ui.WorkBox } else { $ui.Facts }) }
}

$AfterAction = {
    param($code, $all, $err)
    $retry = @{ T = 'Tekrar dene'; S = 'Primary'; A = { Start-Install } }
    $close = @{ T = 'Kapat'; S = 'Btn' }
    switch ($code) {
        0 { }
        2 { Show-Dialog 'hosts dosyasına yazılamadı' "Windows Güvenliği koruma geçmişini ve dosya izinlerini kontrol et.`n`nPaketi resmî sürümün SHA-256 değeriyle doğrula. Yönetilen bir bilgisayarsa yöneticine danış." @($close, $retry) }
        3 { Show-Dialog 'Bu bilgisayarda çalışmaz' (($all -split "`n" | Where-Object { $_ -match '^\[!\]' }) -replace '^\[!\]\s*', '' -join "`n") }
        4 { $who = [regex]::Match($all, 'kullanıyor: (.+)').Groups[1].Value.Trim()
            $text = "EMYDPI'nin 443 portunu bu programdan önce açması gerekiyor. Port şu an onda:`n$who`n`n"
            if ($all -match 'senin için kapatabilir') {
                $text += $(if ($who -match 'hizmet:') { 'İstersen EMYDPI bu hizmeti durdurur ve Windows açılışında kendiliğinden başlamasını kapatır. Hizmet silinmez. Kurulum bitince Hizmetler ekranından yeniden başlatabilirsin, çoğu program EMYDPI ile birlikte çalışır.' }
                           else { 'İstersen EMYDPI bu programı kapatır. Kurulum bitince programı yeniden açabilirsin, çoğu program EMYDPI ile birlikte çalışır.' })
                Show-Dialog '443 portu dolu' $text @(@{ T = 'Vazgeç'; S = 'Btn' }, @{ T = 'Durdur ve kur'; S = 'Primary'; A = {
                    if ($script:installFlag -notmatch 'FreePort') { $script:installFlag += ' -FreePort' }
                    Start-Install } })
            } else {
                Show-Dialog '443 portu dolu' ($text + 'Bu, Windows''un ortak bir işlemi olduğu için EMYDPI kapatmaz. Portu kullanan özelliği kendin kapat, sonra tekrar dene.') @($close, $retry)
            } }
        7 { Show-Dialog 'Proxy başlamadı' "Günlükte 443 portunu kullanan işlemi ve Windows Güvenliği koruma geçmişini kontrol et.`n`nPaketi resmî sürümün SHA-256 değeriyle doğrula." @($close, $retry) }
        default {
            Add-Row $ui.WorkList $ui.WorkScroll "[!] İşlem tamamlanamadı (kod $code)."
            $first = ($err -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -First 2) -join ' '
            if ($first) { Add-Row $ui.WorkList $ui.WorkScroll "[i] $first" }
        }
    }
    Refresh-Status
    Resume-Solve ($code -eq 0)
}

$script:installFlag = '-NoPrompt'
function Start-Install {
    Go 'NavHome'
    Show-Work $true
    $set = Get-Settings
    $opts = "-Mode $($set.mode) -Dns $($set.dnspref) -Bridge $($set.bridgeset) -Tray $($set.tray) -LogLevel $($set.loglevel) -Startup $($set.startup) -Lan $($set.lan) -AppRestart $($set.apprestart) -Recipes $($set.recipes) -AllSites $($set.allsites) -Awake $($set.awake) -Desktop $($set.desktop) -WifiBoost $($set.wifiboost)"
    # Yalnızca simge, günlük, açılış veya Ev Modu ayarı değiştiyse Discord'u kapatıp açma.
    $changed = @(Get-ChangedSettings)
    if ((Is-Installed) -and $changed.Count -and -not @($changed | Where-Object { $_ -notin 'tray', 'loglevel', 'startup', 'lan', 'apprestart', 'recipes', 'allsites', 'awake', 'desktop', 'wifiboost' }).Count -and
        ((@($script:status.services) -join ',') -eq (@(Get-Selected) -join ','))) { $opts += ' -NoAppRestart' }
    Start-Emy "-Action install -Services `"$((Get-Selected) -join ',')`" $opts $script:installFlag" $AfterAction $ui.WorkList $ui.WorkScroll
}
function Ask-Install {
    if (@(Get-Selected).Count -eq 0) { Show-Dialog 'Servis seçmedin' 'En az bir servis seç.'; return }
    $script:installFlag = '-NoPrompt'
    $c = @(); if ($script:status) { $c = @($script:status.conflicts) }
    if ($c.Count) {
        Show-Dialog 'Çakışan program çalışıyor' "$($c -join ', ') EMYDPI ile aynı işi yapıyor, ikisi birlikte çalışınca bağlantı bozulur.`n`nŞimdi durdurup otomatik başlamasını kapatayım mı? Kalıcı çözüm o programı kaldırmak." @(
            @{ T = 'Vazgeç'; S = 'Btn' },
            @{ T = 'Durdurmadan kur'; S = 'Btn'; A = { Start-Install } },
            @{ T = 'Durdur ve kur'; S = 'Primary'; A = { $script:installFlag = '-StopConflicts'; Start-Install } })
        return
    }
    Start-Install
}

# ---------------- sayfalar ----------------
$Pages = @{ NavHome = 'PageHome'; NavSites = 'PageSites'; NavLan = 'PageLan'; NavTest = 'PageTest'; NavLog = 'PageLog'; NavSet = 'PageSet'; NavHelp = 'PageHelp' }
$NavOrder = 'NavHome', 'NavSites', 'NavLan', 'NavTest', 'NavLog', 'NavSet', 'NavHelp'
function Show-Page([string]$nav) {
    foreach ($k in $Pages.Keys) { $ui[$Pages[$k]].Visibility = $(if ($k -eq $nav) { 'Visible' } else { 'Collapsed' }) }
    Move-To $ui.NavMarkMove ([Windows.Media.TranslateTransform]::YProperty) (44 * [array]::IndexOf($NavOrder, $nav)) 260
    Show-In $ui[$Pages[$nav]]
    if ($nav -eq 'NavSites') { Update-Notes }
    if ($nav -eq 'NavLan') { Update-Lan }
    if ($nav -eq 'NavLog') { Update-Week; Update-Log -Force }
    elseif ($script:visibleRows.Count) { $ui.LogList.Children.Clear(); $script:visibleRows = @() }
    if ($nav -eq 'NavHome') { if (-not $script:busy) { Show-Work $false }; Update-Last }
}
function Go([string]$nav) { if (-not $ui[$nav].IsChecked) { $ui[$nav].IsChecked = $true } }
foreach ($k in @($Pages.Keys)) { $ui[$k].Add_Checked({ param($s, $e) Show-Page $s.Name }) }

$SetTabs = @{ TabGeneral = 'SetGeneral'; TabDns = 'SetDns'; TabMode = 'SetMode'; TabCare = 'SetCare'; TabLook = 'SetLook'; TabTouch = 'SetTouch' }
foreach ($k in @($SetTabs.Keys)) {
    $ui[$k].Add_Checked({ param($s, $e)
        foreach ($n in $SetTabs.Keys) { $ui[$SetTabs[$n]].Visibility = $(if ($n -eq $s.Name) { 'Visible' } else { 'Collapsed' }) }
        Show-In $ui[$SetTabs[$s.Name]]
    })
}

# ---------------- ev modu ----------------
# Cihaz adımları. {IP} bu bilgisayarın ev ağındaki adresi, {GW} modemin adresi, {MAC} ağ kartının adresidir.
# **...** kalın yazılır. Aynı adımlar docs/EV-MODU.md içinde de var: birini değiştirirsen diğerini de değiştir.
$HomeDevices = @(
    @{ Id = 'ps5'; Name = 'PlayStation 5'; Icon = 0xE7FC
       Note = "PS5'te Roblox'un girişi ve menüleri, Discord'un hesap bağlantısı EMYDPI üzerinden gider. Oyunun kendisi ve ses doğrudan bağlanır."
       Setup = @(
           "PS5'i bu bilgisayarla **aynı modeme** bağla. Misafir ağını kullanma.",
           "Sağ üstten **Ayarlar > Ağ > Ayarlar > İnternet Bağlantısını Ayarla** yoluna gir.`n(Settings > Network > Settings > Set Up Internet Connection)",
           "Bağlı olduğun ağın üzerine gel, koldaki **Seçenekler** (Options) düğmesine bas ve **Gelişmiş Ayarlar**'ı (Advanced Settings) aç.",
           "**DNS Ayarları**'nı (DNS Settings) **Manuel** yap.",
           "**Birincil DNS** kutusuna **{IP}** yaz. **İkincil DNS** boş kalsın.",
           "Kaydet. Aynı ağ menüsündeki **İnternet Bağlantısını Test Et** ile internetin geldiğini gör.",
           "Oyunu tamamen kapatıp yeniden aç.")
       Revert = @(
           "**Ayarlar > Ağ > Ayarlar > İnternet Bağlantısını Ayarla** yoluna gir.",
           "Ağının üzerinde **Seçenekler** (Options) düğmesine bas, **Gelişmiş Ayarlar**'ı aç.",
           "**DNS Ayarları**'nı **Manuel**'den **Otomatik**'e (Automatic) çevir ve kaydet.",
           "**İnternet Bağlantısını Test Et**. PS5 artık bu bilgisayara bağlı değil.")
       Tips = @("**İkincil DNS boş kalamıyorsa** oraya da {IP} yaz. Başka bir adres yazarsan PS5 bazen onu kullanır ve engel geri gelir.") }
    @{ Id = 'ps4'; Name = 'PlayStation 4'; Icon = 0xE7FC
       Note = "PS4'te Roblox'un girişi ve menüleri EMYDPI üzerinden gider. Oyunun kendisi doğrudan bağlanır."
       Setup = @(
           "PS4'ü bu bilgisayarla **aynı modeme** bağla.",
           "**Ayarlar > Ağ > İnternet Bağlantısını Ayarla** yoluna gir.`n(Settings > Network > Set Up Internet Connection)",
           "**Wi-Fi Kullan** ya da **LAN Kablosu Kullan**'ı seç, sonra **Özel**'i (Custom) seç.",
           "IP Adresi Ayarları: **Otomatik**. DHCP Ana Bilgisayar Adı: **Belirtme**.",
           "**DNS Ayarları: Manuel**. Birincil DNS'e **{IP}** yaz, ikincil boş kalsın.",
           "MTU Ayarları: **Otomatik**. Proxy Sunucu: **Kullanma**.",
           "**İnternet Bağlantısını Test Et**'i seç, sonra oyunu yeniden aç.")
       Revert = @(
           "**Ayarlar > Ağ > İnternet Bağlantısını Ayarla** yoluna gir.",
           "**Wi-Fi Kullan** ya da **LAN Kablosu Kullan**'ı seç, bu kez **Kolay**'ı (Easy) seç.",
           "Kurulumu bitir. DNS yeniden otomatik olur.",
           "**İnternet Bağlantısını Test Et** ile kontrol et.")
       Tips = @("**İkincil DNS boş kalamıyorsa** oraya da {IP} yaz.") }
    @{ Id = 'xbox'; Name = 'Xbox'; Icon = 0xE990
       Note = "Xbox Series X|S ve Xbox One için. Roblox'un girişi ve menüleri EMYDPI üzerinden gider. Oyunun kendisi ve ses doğrudan bağlanır."
       Setup = @(
           "Xbox'ı bu bilgisayarla **aynı modeme** bağla.",
           "Koldaki Xbox düğmesine bas, **Profil ve sistem > Ayarlar > Genel > Ağ ayarları** yoluna gir.`n(Profile & system > Settings > General > Network settings)",
           "**Gelişmiş ayarlar > DNS ayarları**'nı aç ve **Manuel**'i seç.`n(Advanced settings > DNS settings > Manual)",
           "**Birincil IPv4 DNS** için **{IP}** yaz. **İkincil** için de aynı adresi yaz.",
           "**B** ile geri çık. Xbox bağlantıyı kendisi dener.",
           "Oyunu tamamen kapatıp yeniden aç.")
       Revert = @(
           "**Ayarlar > Genel > Ağ ayarları > Gelişmiş ayarlar > DNS ayarları** yoluna gir.",
           "**Otomatik**'i (Automatic) seç.",
           "**B** ile geri çık ve bağlantının geldiğini gör.")
       Tips = @("**DNS adresi 0.0.0.0'a dönüyorsa** adresi yeniden yaz, sonra Xbox'ı güç düğmesine 10 saniye basarak kapatıp aç.") }
    @{ Id = 'iphone'; Name = 'iPhone ve iPad'; Icon = 0xE8EA
       Note = "Yalnızca evdeki Wi-Fi'da çalışır. Mobil veride ve başka ağlarda etkisi olmaz, telefonun normal çalışır."
       Setup = @(
           "iPhone'u bu bilgisayarla **aynı modemin Wi-Fi ağına** bağla.",
           "**Ayarlar > Wi-Fi** yoluna gir, bağlı ağın yanındaki **(i)** simgesine dokun.",
           "Aynı ekranda **IP Adresi Takibini Sınırla** açıksa kapat.",
           "Aşağı in, **DNS'i Ayarla**'ya dokun ve **Elle**'yi seç.",
           "Listedeki eski sunucuları kırmızı eksiyle sil. **Sunucu Ekle**'ye dokunup **{IP}** yaz.",
           "**Kaydet**'e dokun.",
           "Discord'u uygulama geçişinden yukarı atıp kapat, yeniden aç.")
       Revert = @(
           "**Ayarlar > Wi-Fi** yoluna gir, ağın yanındaki **(i)** simgesine dokun.",
           "**DNS'i Ayarla > Otomatik**'i seç ve **Kaydet**'e dokun.",
           "**IP Adresi Takibini Sınırla**'yı kapattıysan yeniden aç.")
       Tips = @("**iCloud Özel Geçişi veya VPN açıksa** telefon yazdığın DNS'i kullanmaz. Evdeyken kapat.",
                "**Birden çok modem ağın varsa** (2.4 ve 5 GHz gibi) adresi kullandığın ağın her birine ayrı yazman gerekir.") }
    @{ Id = 'samsung'; Name = 'Samsung TV'; Icon = 0xE7F4
       Note = "TV'nin tarayıcısı ve DNS ayarına uyan uygulamalar için."
       Setup = @(
           "TV'yi bu bilgisayarla **aynı modeme** bağla.",
           "Kumandadan **Ayarlar > Tüm Ayarlar > Bağlantı > Ağ > Ağ Durumu** yoluna gir. Bazı modellerde Bağlantı yerine **Genel** yazar.`n(Settings > All Settings > Connection > Network > Network Status)",
           "**IP Ayarları**'nı (IP Settings) aç.",
           "**DNS Ayarı**'nı (DNS Setting) elle girişe (**Enter manually**) çevir.",
           "**{IP}** yaz ve **Tamam**'a bas.",
           "TV'yi kapatıp aç.")
       Revert = @(
           "**Ayarlar > Tüm Ayarlar > Bağlantı** (veya Genel) **> Ağ > Ağ Durumu > IP Ayarları** yoluna gir.",
           "**DNS Ayarı**'nı otomatiğe (**Get automatically**) çevir ve **Tamam**'a bas.",
           "Ağ Durumu ekranında internetin geldiğini gör.")
       Tips = @() }
    @{ Id = 'lg'; Name = 'LG TV'; Icon = 0xE7F4
       Note = "TV'nin tarayıcısı ve DNS ayarına uyan uygulamalar için."
       Setup = @(
           "TV'yi bu bilgisayarla **aynı modeme** bağla.",
           "Kumandadan **Ayarlar > Tüm Ayarlar > Genel > Ağ** yoluna gir. Eski modellerde Genel yerine **Bağlantı** yazar.`n(Settings > All Settings > General > Network)",
           "Kabloluysa **Kablolu Bağlantı > Düzenle**. Wi-Fi ise **Wi-Fi Bağlantısı > Gelişmiş Wi-Fi Ayarları > Düzenle**.`n(Wired Connection / Wi-Fi Connection > Advanced Wi-Fi Settings > Edit)",
           "**Otomatik Ayarla** (Set Automatically) işaretini kaldır.",
           "**DNS Sunucusu** satırına **{IP}** yaz. Diğer satırlara dokunma.",
           "**Bağlan**'a (Connect) bas, sonra TV'yi kapatıp aç.")
       Revert = @(
           "Aynı düzenleme ekranına gir: **Ayarlar > Tüm Ayarlar > Genel > Ağ**.",
           "**Otomatik Ayarla** (Set Automatically) işaretini yeniden koy.",
           "**Bağlan**'a bas.")
       Tips = @() }
    @{ Id = 'googletv'; Name = 'Google TV, Android TV'; Icon = 0xE7F4
       Note = "Bu TV'lerde DNS yazmak için IP ayarının da elle girilmesi gerekir. Önce şu anki değerlerin fotoğrafını çek."
       Setup = @(
           "TV'yi bu bilgisayarla **aynı modeme** bağla.",
           "**Ayarlar > Ağ ve İnternet** yoluna gir, bağlı ağı seç. Yazan **IP adresini** ve **ağ geçidini** not et.`n(Settings > Network & Internet)",
           "**IP ayarları**'nı (IP settings) aç ve **Statik**'i (Static) seç.",
           "**IP adresi:** not ettiğin adresi aynen yaz.",
           "**Ağ geçidi:** not ettiğin adres. Senin modeminde büyük olasılıkla **{GW}**.",
           "**Ağ ön eki uzunluğu:** 24.",
           "**DNS 1:** **{IP}**. **DNS 2:** aynı adresi yaz ya da boş geç.",
           "Bağlanınca TV'yi kapatıp aç.")
       Revert = @(
           "**Ayarlar > Ağ ve İnternet** yoluna gir, bağlı ağı seç.",
           "**IP ayarları**'nı **Statik**'ten **DHCP**'ye çevir.",
           "Bağlantının geldiğini gör. Yazdığın adreslerin hepsi silinir.")
       Tips = @("**IP adresi kullanımda hatası çıkarsa** TV'nin eski adresini yanlış yazmışsındır. DHCP'ye dönüp adresi yeniden not et.") }
    @{ Id = 'other'; Name = 'Başka bir cihaz'; Icon = 0xE703
       Note = "DNS adresi yazılabilen her cihazda mantık aynı: DNS'i elle yap, bu bilgisayarın adresini yaz. Android telefonlarda bunun yerine EMYDPI'nin Android uygulamasını kullan, evin dışında da çalışır."
       Setup = @(
           "Cihazı bu bilgisayarla **aynı modeme** bağla.",
           "Cihazın **ağ** veya **Wi-Fi ayarlarını** aç, bağlı ağın ayrıntısına gir.",
           "**DNS** ayarını **elle** / **manuel** / **manual** seçeneğine çevir.",
           "Şu anki değeri not et. Birinci DNS'e **{IP}** yaz.",
           "İkinci DNS'i boş bırak. Boş kalamıyorsa aynı adresi yaz.",
           "Kaydet ve cihazı yeniden başlat.")
       Revert = @(
           "Aynı ağ ayarını aç.",
           "**DNS** ayarını **otomatik** / **automatic** / **DHCP** seçeneğine çevir.",
           "Kaydet ve internetin geldiğini gör.")
       Tips = @("**Cihazda VPN, Özel DNS veya Güvenli DNS açıksa** kapat. Açıkken yazdığın DNS kullanılmaz.") }
)
# Her cihazda aynı olan sorunlar
$HomeTips = @(
    "**Cihazda internet tamamen gittiyse** bu bilgisayar kapalı, uykuda ya da EMYDPI durdurulmuştur. Bilgisayarı aç, Durum sayfasında Çalışıyor yazdığını gör. Acelen varsa Geri alma adımlarını yap, internet hemen gelir.",
    "**İnternet var ama site açılmıyorsa** Hazırlık sayfasındaki maddelerin hepsinin tamam olduğuna bak, sonra cihazı kapatıp aç.",
    "**Dün çalışıyordu, bugün çalışmıyorsa** modem bu bilgisayara yeni bir adres vermiş olabilir. Buradaki adresi cihazda yazanla karşılaştır.",
    "**Cihaz bağlanamıyorsa** aynı ağda olduğundan emin ol. Misafir Wi-Fi, bazı ağ tekrarlayıcıları ve modemdeki 'istemci yalıtımı' ayarı cihazların birbirini görmesini engeller.",
    "**Oyuna girince kopuyorsa** engel oyunun kendi bağlantısındadır. Ev Modu yalnızca giriş, menü ve site bağlantılarını açar.")

$script:lanWant = $null       # düğmeyle istenen, henüz uygulanmamış seçim
$script:lanPick = 'prep'
function Lan-On { $s = $script:status; return [bool]($s -and $s.lan -eq 'on') }
function Get-HomeDevices { $s = $script:status; if ($s) { @($s.devices | Where-Object { $_ -and $_.id }) } else { @() } }
function Get-DeviceName([string]$id) { [string]($HomeDevices | Where-Object { $_.Id -eq $id } | Select-Object -First 1).Name }
function Get-DeviceNames { @(Get-HomeDevices | ForEach-Object { Get-DeviceName $_.id }) -join ', ' }
function Expand-Guide([string]$t) {
    $s = $script:status
    $ip = $(if ($s -and $s.lanip) { [string]$s.lanip } else { 'bu bilgisayarın adresi' })
    $gw = $(if ($s -and $s.langw) { [string]$s.langw } else { '192.168.1.1' })
    $t.Replace('{IP}', $ip).Replace('{GW}', $gw).Replace('{MAC}', [string]$s.lanmac)
}
# **kalın** bölümleri olan metin
function New-Rich([string]$text) {
    $b = New-Object Windows.Controls.TextBlock
    $b.Style = $win.FindResource('Sub'); $b.FontSize = 14; $b.LineHeight = 21
    $parts = (Expand-Guide (T $text)) -split '\*\*'
    for ($i = 0; $i -lt $parts.Count; $i++) {
        if (-not $parts[$i]) { continue }
        $r = New-Object Windows.Documents.Run $parts[$i]
        if ($i % 2) { $r.FontWeight = 'SemiBold'; $r.Foreground = Brush '#F7F7F7' }
        $null = $b.Inlines.Add($r)
    }
    $b
}
function Add-Step([string]$mark, [string]$text, [bool]$solid, $button) {
    $d = New-Object Windows.Controls.DockPanel; $d.Margin = '0,0,0,14'
    $c = New-Object Windows.Controls.Border; $c.Width = 26; $c.Height = 26; $c.CornerRadius = 13; $c.VerticalAlignment = 'Top'; $c.Margin = '0,-2,14,0'
    $c.Background = Brush $(if ($solid) { '#F7F7F7' } else { '#14FFFFFF' })
    $c.BorderBrush = Brush '#40FFFFFF'; $c.BorderThickness = $(if ($solid) { 0 } else { 1 })
    $n = New-Object Windows.Controls.TextBlock; $n.Text = $mark; $n.FontSize = 12.5; $n.FontWeight = 'SemiBold'
    if ($mark.Length -eq 1 -and [int]$mark[0] -gt 0xE000) { $n.FontFamily = $win.FindResource('Icons'); $n.FontSize = 12 }
    $n.Foreground = Brush $(if ($solid) { '#0A0A0A' } else { '#F7F7F7' }); $n.HorizontalAlignment = 'Center'; $n.VerticalAlignment = 'Center'
    $c.Child = $n
    $null = $d.Children.Add($c)
    if ($button) {
        $x = New-Object Windows.Controls.Button; $x.Style = $win.FindResource('Btn'); $x.Height = 32; $x.Padding = '12,0'; $x.FontSize = 13; $x.Margin = '14,-4,0,0'; $x.VerticalAlignment = 'Top'
        $x.Content = $button.T; $x.Tag = $button.A; $x.Add_Click({ param($o, $e) & $o.Tag })
        [Windows.Controls.DockPanel]::SetDock($x, 'Right'); $null = $d.Children.Add($x)
    }
    $null = $d.Children.Add((New-Rich $text))
    $null = $ui.LanSteps.Children.Add($d)
}
function Add-LanText([string]$text) { $t = New-Rich $text; $t.Margin = '0,0,0,16'; $null = $ui.LanSteps.Children.Add($t) }

# Prize takılıyken kaç dakika sonra uyuyor? 0: hiç. Okunamazsa -1. Çıktının dili değişse de sayılar aynıdır.
function Get-SleepMinutes {
    try {
        $v = @([regex]::Matches((& "$env:SystemRoot\System32\powercfg.exe" /q SCHEME_CURRENT SUB_SLEEP STANDBYIDLE | Out-String), '0x([0-9a-fA-F]{8})\s') | ForEach-Object { [Convert]::ToInt64($_.Groups[1].Value, 16) })
        if ($v.Count -ge 2) { return [int]($v[$v.Count - 2] / 60) }
    } catch { }
    return -1
}
# Hazırlık: bilgisayar tarafında tamam olması gerekenler
function Show-LanPrep {
    $s = $script:status
    $ok = Icon 0xE73E; $no = '!'
    $net = @{ T = 'Ağ ayarını aç'; A = { Open-Url 'ms-settings:network-status' } }
    if (-not (Lan-On)) {
        Add-LanText "Ev Modu bu bilgisayarı evdeki diğer cihazlar için geçit yapar. Cihaza uygulama kurmazsın, yalnızca bir ağ ayarı yazarsın."
        Add-Step '1' "Yukarıdan **Ev Modunu aç**'a bas. Güvenlik duvarına yalnızca kendi ev ağın için izin eklenir." $true $null
        Add-Step '2' "Soldan cihazını seç ve **Kurulum** adımlarını sırayla yap. Yazacağın adres hazır olur." $false $null
        Add-Step '3' "Vazgeçersen önce cihazda **Geri alma** adımlarını yap, sonra Ev Modunu kapat." $false $null
        Add-LanText "**Bilmen gerekenler.** Bu bilgisayar açık olduğu sürece çalışır. Kapanırsa ayarladığın cihazların interneti de durur. Yalnızca giriş, menü ve site bağlantıları açılır. Oyunun ve sesin kendisi doğrudan bağlanır."
        return
    }
    $run = [bool]$s.proxy
    Add-Step $(if ($run) { $ok } else { $no }) $(if ($run) { '**EMYDPI çalışıyor.**' } else { "**EMYDPI durmuş.** Durum sayfasından Başlat'a bas." }) $run $null
    if ($run -and -not $s.lanip) { Add-Step $no "**Ev ağı bulunamadı.** Bilgisayarın modeme bağlı olduğundan emin ol. Ayrıntı Günlük sayfasında, Ev modu satırında." $false $net }
    if ($s.lanip) {
        if ($s.lanpublic) { Add-Step $no "**Windows bu ağı Genel sayıyor** ve cihazları engelliyor. Kendi ev ağınsa bağlı ağı aç ve ağ profilini **Özel ağ** yap." $false $net }
        else { Add-Step $ok '**Ağ türü Özel.** Cihazlar bu bilgisayarı görebilir.' $true $null }
    }
    if ($s.lanrules) { Add-Step $ok '**Güvenlik duvarı izni var.** Yalnızca kendi ağına açık.' $true $null }
    else { Add-Step $no "**Güvenlik duvarı izni eksik.** Ayarlar > Bakım > Kurulumu onar'a bas." $false $null }
    $sleep = Get-SleepMinutes
    $power = @{ T = 'Güç ayarını aç'; A = { Open-Url 'ms-settings:powersleep' } }
    if ($sleep -eq 0) { Add-Step $ok '**Bilgisayar kendiliğinden uyumuyor.**' $true $null }
    elseif ($sleep -gt 0 -and $s.awake -ne 'off') { Add-Step $ok "**Cihazlar kullanırken bilgisayar uyumaz.** Kimse kullanmıyorsa $sleep dakika sonra uyur ve cihazlar yeniden bağlanamaz. Her an hazır olsun istersen uyku süresini **Hiçbir zaman** yap." $true $power }
    elseif ($sleep -gt 0) { Add-Step $no "**Bilgisayar $sleep dakika sonra uyuyor.** Uyuyunca cihazların interneti durur. Prize takılıyken uyku süresini **Hiçbir zaman** yap." $false $power }
    if ($s.startup -eq 'manual') { Add-Step $no "**EMYDPI Windows ile başlamıyor.** Durum sayfasında **Kendisi başlasın**'ı seç, yoksa sen başlatana kadar cihazlar bağlanamaz." $false $null }
    if ($s.lanip) {
        Add-Step 'i' "**Adresi sabitle, yoksa bir gün değişebilir.** Modem arayüzünü aç (**{GW}**), DHCP bölümünde bu bilgisayarın MAC adresini (**{MAC}**) **{IP}** adresine bağla. Menünün adı modeme göre değişir: Statik DHCP, Adres rezervasyonu, IP rezervasyonu." $false $null
        $seen = @(Read-Log | Where-Object { $_.L -match 'Ev modu: ([\d.]+) cihazı bağlandı' } | Select-Object -Last 1)
        if ($seen.Count) { $null = $seen[0].L -match 'Ev modu: ([\d.]+)'; Add-Step $ok "**Son görülen cihaz:** $($Matches[1]), saat $($seen[0].T.Substring(0,5))." $true $null }
        else { Add-Step 'i' '**Henüz bağlanan cihaz yok.** Bir cihazı ayarlayınca burada görünür.' $false $null }
    }
}

function Show-LanGuide {
    $d = $HomeDevices | Where-Object { $_.Id -eq $script:lanPick } | Select-Object -First 1
    $s = $script:status
    $ui.LanSteps.Children.Clear()
    $prep = -not $d
    $ui.LanTabs.Visibility = $(if ($prep) { 'Collapsed' } else { 'Visible' })
    $ui.LanFoot.Visibility = 'Collapsed'
    $has = [bool]($s -and $s.lanip)
    $ui.LanAddrBox.Visibility = $(if ($has) { 'Visible' } else { 'Collapsed' })
    $ui.LanAddr.Text = [string]$s.lanip
    if ($prep) { $ui.LanName.Text = $(if (Lan-On) { 'Hazırlık' } else { 'Nasıl çalışır?' }); Show-LanPrep; return }
    $ui.LanName.Text = $d.Name
    $rec = @(Get-HomeDevices | Where-Object { $_.id -eq $d.Id }) | Select-Object -First 1
    if ($ui.LanTips.IsChecked) {
        if (Lan-On) { Add-Step (Icon 0xE9D9) '**Önce otomatik kontrolü çalıştır.** Bu bilgisayar cihazlara cevap veriyor mu, ağ ve izinler uygun mu tek tek bakar.' $true @{ T = 'Kontrol et'; A = { $script:solve = ''; Start-Solve 'device' } } }
        foreach ($t in @($d.Tips) + $HomeTips) { Add-Step '?' $t $false $null }
    } else {
        $revert = [bool]$ui.LanRevert.IsChecked
        if ($revert) { Add-LanText 'Ev Modunu kapatmadan, EMYDPI''yi kaldırmadan ya da bu bilgisayarı uzun süre kapatmadan **önce** bunları yap. Yapmazsan cihazda internet olmaz.' }
        elseif ($rec -and $has -and $rec.ip -ne $s.lanip) { Add-LanText "**Adres değişti.** Cihazda $($rec.ip) yazıyor, artık **{IP}** yazmalı. Aynı adımlarla yeni adresi gir." }
        elseif (-not (Lan-On)) { Add-LanText '**Önce yukarıdan Ev Modunu aç.** Yazacağın adres açınca belli olur.' }
        else { Add-LanText $d.Note }
        $i = 0
        foreach ($t in $(if ($revert) { $d.Revert } else { $d.Setup })) { $i++; Add-Step "$i" $t $true $null }
        if (Is-Installed) {
            $ui.LanFoot.Visibility = $(if ($rec -or ((Lan-On) -and $has -and -not $revert)) { 'Visible' } else { 'Collapsed' })
            $ui.LanMark.Content = $(if ($revert) { 'Geri aldım' } elseif ($rec -and $rec.ip -ne $s.lanip) { 'Yeni adresi yazdım' } elseif ($rec) { 'Kuruldu' } else { 'Bu cihazda kurdum' })
            $ui.LanMark.IsEnabled = -not $script:busy -and ($revert -or -not $rec -or $rec.ip -ne $s.lanip)
            $ui.LanMarkText.Foreground = Brush '#ADADAD'; $script:seenDevice = $null
            $ui.LanMarkText.Text = $(if ($rec) { "$($rec.date) tarihinde kuruldu." } else { 'İşaretlersen Ev Modunu kapatırken bu cihazı sana hatırlatırım.' })
        }
    }
    $ui.LanScroll.ScrollToTop()
}
function Update-Lan {
    $s = $script:status
    $on = Lan-On
    $ui.LanSwitch.Content = $(if ($on) { 'Ev Modunu kapat' } else { 'Ev Modunu aç' })
    $ui.LanSwitch.Style = $win.FindResource($(if ($on) { 'Btn' } else { 'Primary' }))
    $ui.LanIntro.Text = $(if (-not $on) { 'Evdeki konsol, telefon ve TV bu bilgisayar üzerinden bağlanır. Cihazını seç, adımları sırayla yap.' }
                          elseif ($s.lanip) { 'Açık. Bu bilgisayar açık olduğu sürece ayarladığın cihazlar buradan bağlanır.' } else { 'Açık ama henüz hazır değil. Hazırlık sayfasına bak.' })
    $done = @(Get-HomeDevices | ForEach-Object { $_.id })
    $ui.LanDevices.Children.Clear()
    foreach ($d in @(@{ Id = 'prep'; Name = $(if ($on) { 'Hazırlık' } else { 'Nasıl çalışır?' }); Icon = 0xE9D5 }) + $HomeDevices) {
        $rb = New-Object Windows.Controls.RadioButton
        $rb.Style = $win.FindResource('Tab'); $rb.GroupName = 'landevice'; $rb.Tag = $d.Id
        $p = New-Object Windows.Controls.DockPanel
        $ic = New-Object Windows.Controls.TextBlock; $ic.Style = $win.FindResource('Ico'); $ic.Text = Icon $d.Icon; $ic.FontSize = 16; $ic.Width = 28
        $null = $p.Children.Add($ic)
        if ($done -contains $d.Id) {
            $ck = New-Object Windows.Controls.TextBlock; $ck.Style = $win.FindResource('Ico'); $ck.Text = Icon 0xE73E; $ck.FontSize = 13; $ck.ToolTip = 'Kuruldu'
            [Windows.Controls.DockPanel]::SetDock($ck, 'Right'); $null = $p.Children.Add($ck)
        }
        $t = New-Object Windows.Controls.TextBlock; $t.Text = $d.Name; $t.TextTrimming = 'CharacterEllipsis'; $null = $p.Children.Add($t)
        $rb.Content = $p
        [Windows.Automation.AutomationProperties]::SetName($rb, $d.Name)
        $rb.IsChecked = $d.Id -eq $script:lanPick
        $rb.Add_Checked({ param($x, $e) $script:lanPick = [string]$x.Tag; if ($ui.LanSetup.IsChecked) { Show-LanGuide } else { $ui.LanSetup.IsChecked = $true }; Show-In $ui.LanSteps })
        $null = $ui.LanDevices.Children.Add($rb)
    }
    Show-LanGuide
}
function Set-LanMode([string]$to) { $script:lanWant = $to; Start-Install }
$ui.LanSwitch.Add_Click({
    if (-not (Is-Installed)) { Show-Dialog 'Önce EMYDPI''yi kur' 'Durum sayfasından Kur''a bas, sonra Ev Modunu aç.'; return }
    if (-not (Lan-On)) {
        Show-Dialog 'Ev Modu açılsın mı?' "Evindeki diğer cihazlar bu bilgisayar üzerinden bağlanabilecek. Bunun için Windows güvenlik duvarına yalnızca kendi ev ağına açık bir izin eklenir. İnternetten kimse erişemez.`n`nKapatınca izin silinir." @(
            @{ T = 'Vazgeç'; S = 'Btn' }, @{ T = 'Aç'; S = 'Primary'; A = { Set-LanMode 'on' } })
        return
    }
    $names = Get-DeviceNames
    if ($names) {
        Show-Dialog 'Önce cihazları geri al' "$names hâlâ bu bilgisayarı kullanıyor. Ev Modu kapanınca bu cihazlarda internet durur.`n`nHer birinin Geri alma adımlarını yap ve Geri aldım'a bas, sonra Ev Modunu kapat." @(
            @{ T = 'Vazgeç'; S = 'Btn' }, @{ T = 'Yine de kapat'; S = 'Danger'; A = { Set-LanMode 'off' } },
            @{ T = 'Adımları göster'; S = 'Primary'; A = { $script:lanPick = [string]@(Get-HomeDevices)[0].id; Update-Lan; $ui.LanRevert.IsChecked = $true } })
    } else {
        Show-Dialog 'Ev Modu kapatılsın mı?' "DNS'ini değiştirdiğin bir cihaz varsa önce onda Geri alma adımlarını yap. Yapmazsan o cihazda internet durur." @(
            @{ T = 'Vazgeç'; S = 'Btn' }, @{ T = 'Ev Modunu kapat'; S = 'Primary'; A = { Set-LanMode 'off' } })
    }
})
foreach ($k in 'LanSetup', 'LanRevert', 'LanTips') { $ui[$k].Add_Checked({ Show-LanGuide; Show-In $ui.LanSteps }) }
$ui.LanCopy.Add_Click({ if (Copy-Text ([string]$script:status.lanip)) { $ui.LanCopy.Content = 'Kopyalandı' } })
$ui.LanMark.Add_Click({
    $op = $(if ($ui.LanRevert.IsChecked) { 'remove' } else { 'add' })
    $ui.LanMark.IsEnabled = $false
    Start-Emy "-Action devices -DeviceOp $op -Device $($script:lanPick)" {
        param($code, $all, $err)
        if ($code) { Show-Dialog 'Kaydedilemedi' ((@($all -split "`r?`n" | Where-Object { $_ -match '^\[!\]' }) -replace '^\[!\]\s*', '') -join "`n") }
        Refresh-Status
    }
})
# EMYDPI durunca Ev Modunu kullanan cihazların interneti de durur: önce hatırlat.
function Confirm-Devices([string]$verb, [scriptblock]$go) {
    $names = $(if (Lan-On) { Get-DeviceNames } else { '' })
    if (-not $names) { & $go; return }
    $script:devicesGo = $go
    Show-Dialog 'Evdeki cihazların etkilenir' "$names internete bu bilgisayar üzerinden çıkıyor. EMYDPI $verb bu cihazlarda internet durur. Önce Ev Modu sayfasındaki Geri alma adımlarını yap." @(
        @{ T = 'Vazgeç'; S = 'Btn' }, @{ T = 'Yine de devam et'; S = 'Danger'; A = { & $script:devicesGo } },
        @{ T = 'Adımları göster'; S = 'Primary'; A = { $script:lanPick = [string]@(Get-HomeDevices)[0].id; Go 'NavLan'; $ui.LanRevert.IsChecked = $true } })
}

# ---------------- yardım ----------------
$Help = @(
    @('Discord "Checking for updates" ekranında kalıyor', 'Durum sayfasında Çalışıyor yazmıyorsa Başlat''a bas. Yazıyorsa Test sayfasındaki bağlantı testini çalıştır: hattına uyan yöntemi bulur ve kaydeder. Hâlâ takılıyorsa Ayarlar > Bakım > Discord''u onar''a bas.'),
    @('Vodafone kullanıyorum, bağlanmıyor', 'Yöntem Otomatik, Ayarlar > Genel''deki Discord güncelleme köprüsü açık olsun. Test sayfasındaki bağlantı testini çalıştır, ardından Ayarlar > Bakım > Discord''u onar''a bas. Yine olmazsa "Sorunu bize bildir" ile raporu gönder; hattında hangi yöntemin geçtiğini rapordan görüyoruz.'),
    @('Oyunda pingim yüksek', 'Test sayfasında "Ping testi"ne bas. Gecikme modemden mi, hattan mı, yoksa evde biri indirme yaptığı için mi artıyor söyler. EMYDPI oyun trafiğine dokunmaz, oyun sunucusuna olan uzaklığı da kısaltamaz.'),
    @('Antivirüs uyarı veriyor veya kurulum yarım kalıyor', 'Antivirüsünü kapatma. Uyarının adını ve gösterdiği dosyayı not et, EMYDPI''yi yalnızca GitHub sayfamızdan yeniden indir. Adım adım anlatım GitHub''daki Sorun çözme sayfasında.'),
    @('Yurtta veya okulda çalışır mı?', 'Yurdun engeline bağlı, söz veremeyiz. Önce Wi-Fi giriş sayfasından giriş yap, sonra Test sayfasındaki bağlantı testini çalıştır. Yurt siteyi adına göre engelliyorsa açılabilir; adresini ya da sesi (UDP) kapattıysa EMYDPI açamaz. Yurdunun internet kurallarına da bak, bu tür programlar yasak olabilir.'),
    @('GoodbyeDPI, zapret veya SplitWire kullanıyordum', 'İkisi aynı anda çalışamaz. Önce onu kaldır, sonra Ayarlar > Bakım > Kurulumu onar''a bas.'),
    @('Başka bir siteyi nasıl eklerim?', 'Siteler sayfasına sitenin adresini yaz ve Denetle''ye bas. EMYDPI açabiliyorsa Ekle''ye bas. Yalnızca adına göre engellenen siteler açılır; adresi (IP) engellenen sitelerde işe yaramaz.'),
    @('PS5, Xbox, iPhone veya TV''de nasıl kullanırım?', 'Soldaki Ev Modu sayfasını aç. Ev Modunu açıp cihazını seç: kurulum ve geri alma adımları, yazacağın adresle birlikte orada. Bu bilgisayarın açık kalması gerekir.'),
    @('EMYDPI her zaman açık kalmasın istiyorum', 'Durum sayfasında "Bilgisayar açılınca" bölümünden "Ben başlatırım"ı seç ve Değişikliği uygula''ya bas. Bilgisayar açıldığında EMYDPI kapalı gelir, Başlat''a basınca çalışır. Durdur''a bastığında internetin eski hâline döner.'),
    @('EMYDPI bilgisayarımda neyi değiştiriyor?', 'Ayarlar > Değişiklikler sayfasında tek tek yazar. Aynı sayfadaki "Geri al" düğmesi hepsini eski hâline getirir.'),
    @('Roblox açılmıyor', 'Roblox''u görev yöneticisinden tamamen kapatıp yeniden aç. Durum sayfasında Roblox''un açık olduğundan emin ol.'),
    @('Tarayıcıdan giremiyorum', 'Tarayıcının ayarlarından "Güvenli DNS"i kapat ve tarayıcıyı yeniden başlat.'),
    @('EMYDPI klasörünü taşıdım', 'Yeni yerinden EMYDPI.bat''ı açıp Ayarlar > Bakım > Kurulumu onar''a bas.'),
    @('Discord''da sese giremiyorum', 'Test sayfasında "Ses testi"ne bas. Discord''un ses sunucularına ulaşılıyor mu, ağın ses için gereken bağlantıya izin veriyor mu ayrı ayrı söyler. EMYDPI ses paketlerini değiştirmez.'),
    @('Site açıldı ama resimleri gelmiyor', 'Siteler sayfasında o sitenin satırındaki büyütece bas. Sitenin resim ve dosya sunucularını bulur, engelli olanları eklemeni sorar.'),
    @('Discord bilgisayarımda kurulu değil, indiremiyorum', 'EMYDPI çalışırken Ayarlar > Bakım > Discord''u kur''a bas. Dosya Discord''un kendi sitesinden iner ve imzası doğrulanır.'),
    @('Bağlantı kendiliğinden düzeliyor mu?', 'Evet. Çalışan yöntem bozulursa EMYDPI diğerlerini dener, çalışanı kaydeder ve simgesinden haber verir. Her ağ için çalışan yöntemi ayrı hatırlar.'),
    @('Nasıl güncellerim?', 'Yeni sürüm çıkınca panelin üstünde bir düğme belirir. Ona basıp Şimdi güncelle de: panel indirir, doğrular ve kurar. Ayarların ve eklediğin siteler korunur. İstemezsen aynı sürümde kalabilirsin.')
)
foreach ($h in $Help) {
    $q = New-Object Windows.Controls.Primitives.ToggleButton; $q.Content = $h[0]; $q.Style = $win.FindResource('Faq')
    $a = New-Object Windows.Controls.TextBlock; $a.Text = $h[1]; $a.Style = $win.FindResource('Sub'); $a.Margin = '0,0,40,16'
    $q.Tag = $a
    $q.Add_Checked({ param($s, $e) $s.Tag.Visibility = 'Visible' })
    $q.Add_Unchecked({ param($s, $e) $s.Tag.Visibility = 'Collapsed' })
    $q.IsChecked = -not $ui.HelpList.Children.Count
    if (-not $q.IsChecked) { $a.Visibility = 'Collapsed' }
    $box = New-Object Windows.Controls.StackPanel; $null = $box.Children.Add($q); $null = $box.Children.Add($a)
    $line = New-Object Windows.Controls.Border; $line.BorderBrush = $win.FindResource('Line'); $line.BorderThickness = '0,0,0,1'; $line.Child = $box
    $null = $ui.HelpList.Children.Add($line)
}

# ---------------- sorunumu çöz ----------------
# emydpi.ps1 -Action solve sırayla denetler ve ilk sorunda COZUM:<iş> yazar. Panel o işin düğmesini gösterir, iş bitince yeniden denetler.
$Tips = @{
    discord = @(
        @{ Text = "Discord'u tamamen kapat: saatin yanındaki Discord simgesine sağ tıkla ve Discord'dan çık'ı seç. Sonra yeniden aç." },
        @{ Text = "Discord'un güncelleyicisi takılmış olabilir. Onarınca Discord kapanıp temiz bir bağlantıyla açılır."; T = "Discord'u onar"; A = { Click-Btn 'FixDiscordBtn' } },
        @{ Text = 'Yalnızca sese giremiyorsan ses testini çalıştır. Ağın sese izin veriyor mu, onu söyler.'; T = 'Ses testi'; A = { Go 'NavTest'; Click-Btn 'VoiceBtn' } },
        @{ Text = 'VPN kullanıyorsan kapat. Telefonunun internetini paylaşıp bir de öyle dene: orada açılıyorsa sorun şu an bağlı olduğun ağdadır.' })
    roblox = @(
        @{ Text = "Roblox'u ve Roblox Studio'yu tamamen kapat: Görev Yöneticisi'nde açık kalan Roblox varsa Görevi sonlandır de. Sonra yeniden aç." },
        @{ Text = 'Tarayıcıda açılmıyorsa tarayıcıyı tamamen kapatıp aç. Ayarlarında "Güvenli DNS" açıksa kapat.' },
        @{ Text = 'Hattına uyan yöntem değişmiş olabilir. Bağlantı testi çalışanı bulup kaydeder.'; T = 'Testi başlat'; A = { Run-Test } },
        @{ Text = 'VPN kullanıyorsan kapat. Telefonunun internetini paylaşıp bir de öyle dene: orada açılıyorsa sorun şu an bağlı olduğun ağdadır.' })
    site = @(
        @{ Text = "Siteler sayfasına adresi yaz ve Denetle'ye bas. EMYDPI o siteyi açabiliyor mu söyler."; T = 'Siteler sayfası'; A = { Go 'NavSites' } },
        @{ Text = "Tek tek eklemek istemiyorsan Tüm siteler ayarını aç. Tarayıcıda açtığın her site EMYDPI'den geçer."; T = 'Ayarı göster'; A = { Go 'NavHome' } },
        @{ Text = 'Tarayıcıyı tamamen kapatıp yeniden aç. Ayarlarında "Güvenli DNS" açıksa kapat.' },
        @{ Text = 'Site her yerde mi kapalı? Telefonunun mobil internetiyle dene. Orada da açılmıyorsa sorun sitenin kendisindedir.' })
    device = @(
        @{ Text = 'Cihazı tamamen kapatıp aç. Konsolda dinlenme modu yetmez, TV''yi prizden 30 saniye çek.' },
        @{ Text = 'Cihazdaki DNS alanına yalnızca bu bilgisayarın adresini yaz. İkinci DNS''e 8.8.8.8 gibi başka bir adres yazarsan cihaz EMYDPI''yi atlar.'; T = 'Adımları göster'; A = { Go 'NavLan' } },
        @{ Text = 'Telefonda VPN, Özel DNS ve iCloud Özel Geçişi kapalı olsun. Üçü de EMYDPI''yi devre dışı bırakır.' },
        @{ Text = 'Cihaz ile bilgisayar aynı modeme bağlı olmalı. Misafir ağı ve bazı Wi-Fi genişleticiler cihazları birbirinden ayırır.' })
}
$SolveNames = @{ discord = 'Discord açılmıyor'; roblox = 'Roblox veya Studio açılmıyor'; site = 'Bir site açılmıyor'; device = 'Konsol, telefon veya TV bağlanmıyor' }
$script:solve = ''; $script:solveAgain = $false; $script:lastFix = ''; $script:tip = 0
function Click-Btn([string]$n) { $ui[$n].RaiseEvent((New-Object Windows.RoutedEventArgs ([Windows.Controls.Primitives.ButtonBase]::ClickEvent))) }
function Run-Test { Go 'NavTest'; Click-Btn 'TestBtn' }
function Get-Fix([string]$key) {
    $seen = $key -eq $script:lastFix
    switch ($key) {
        'install'    { @{ T = $(if (Is-Installed) { 'Onar' } else { 'Kur' }); A = { Ask-Install } } }
        'hosts'      { if ($seen) { @{ T = 'Nasıl çözülür?'; A = { Open-Url "$Repo/blob/main/docs/SORUN-COZME.md" }; Stay = $true } } else { @{ T = 'Onar'; A = { Ask-Install } } } }
        'start'      { @{ T = 'Başlat'; A = { Go 'NavHome'; Show-Work $true; Start-Emy '-Action start' $AfterAction $ui.WorkList $ui.WorkScroll } } }
        'test'       { @{ T = 'Testi başlat'; A = { Run-Test } } }
        'getdiscord' { @{ T = 'İndir ve kur'; A = { Click-Btn 'GetDiscordBtn' } } }
        'clock'      { @{ T = 'Saat ayarını aç'; A = { Open-Url 'ms-settings:dateandtime' }; Stay = $true } }
        'network'    { @{ T = 'Ağ ayarını aç'; A = { Open-Url 'ms-settings:network-status' }; Stay = $true } }
        'login'      { @{ T = 'Giriş sayfasını aç'; A = { Open-Url 'http://www.msftconnecttest.com/redirect' }; Stay = $true } }
        'home'       { @{ T = 'Ev Modu sayfası'; A = { Go 'NavLan' }; Stay = $true } }
        'select'     { @{ T = 'Durum sayfası'; A = { Show-Work $false; Go 'NavHome' }; Stay = $true } }
    }
}
function Set-SolveButtons($fix, [string]$next) {
    $ui.SolveFix.Visibility = $(if ($fix) { 'Visible' } else { 'Collapsed' })
    if ($fix) { $ui.SolveFix.Content = $fix.T; $ui.SolveFix.Tag = $fix }
    $ui.SolveNext.Visibility = $(if ($next) { 'Visible' } else { 'Collapsed' }); $ui.SolveNext.Content = $next
    $ui.SolveFoot.Visibility = 'Visible'
}
function Start-Solve([string]$what) {
    if ($what -ne $script:solve) { $script:lastFix = ''; $script:tip = 0 }
    $script:solve = $what; $script:solveAgain = $false
    Go 'NavHelp'
    $ui.HelpScroll.Visibility = 'Collapsed'; $ui.SolveBox.Visibility = 'Visible'
    $ui.SolveTitle.Text = $SolveNames[$what]
    $ui.SolveFoot.Visibility = 'Collapsed'
    Start-Emy "-Action solve -Problem $what" {
        param($code, $all, $err)
        $m = [regex]::Match($all, '(?m)^COZUM:([a-z]+)')
        if (-not $m.Success) { Add-Row $ui.SolveList $ui.SolveScroll ('[!] Kontrol tamamlanamadı: ' + (($err -split "`r?`n" | Select-Object -First 1) -join '')); Set-SolveButtons $null 'Yeniden kontrol et'; $script:solveKey = 'retry'; return }
        $script:solveKey = $m.Groups[1].Value
        if ($script:solveKey -eq 'tips') { $script:lastFix = ''; Show-Tip; return }
        $fix = Get-Fix $script:solveKey
        # Aynı sorun düzeltmeden sonra da sürüyor: sıradaki adıma geçilebilsin.
        $again = $script:lastFix -eq $script:solveKey -and $script:solveKey -notin 'retry', 'login', 'clock', 'network', 'home', 'select'
        if ($again) { Add-Row $ui.SolveList $ui.SolveScroll '[i] Aynı sorun sürüyor. Bir kez daha deneyebilir ya da diğer adımlara geçebilirsin.' }
        Set-SolveButtons $fix $(if ($again) { 'Diğer adımlar' } else { 'Yeniden kontrol et' })
        $script:solveSkip = $again
    } $ui.SolveList $ui.SolveScroll
}
function Show-Tip {
    $list = $Tips[$script:solve]
    $script:solveKey = 'tips'
    if ($script:tip -ge $list.Count) {
        Add-Row $ui.SolveList $ui.SolveScroll '# Buradan sonrasına biz bakalım'
        Add-Row $ui.SolveList $ui.SolveScroll '[i] Bilinen çözümler bitti. Rapor hazırlayıp gönderirsen hattında neyin takıldığını görürüz.'
        Set-SolveButtons @{ T = 'Sorunu bildir'; A = { Click-Btn 'AskBtn' }; Stay = $true } 'Baştan başla'
        return
    }
    $t = $list[$script:tip]
    Add-Row $ui.SolveList $ui.SolveScroll "# Şunu dene ($($script:tip + 1)/$($list.Count))"
    Add-Row $ui.SolveList $ui.SolveScroll "[i] $($t.Text)"
    Set-SolveButtons $(if ($t.T) { @{ T = $t.T; A = $t.A; Stay = $true } } else { $null }) 'Denedim, olmadı'
}
$ui.SolveFix.Add_Click({
    $fix = $ui.SolveFix.Tag
    if (-not $fix.Stay) { $script:solveAgain = $true }
    if ($script:solveKey -ne 'tips') { $script:lastFix = $script:solveKey }
    & $fix.A
})
$ui.SolveNext.Add_Click({
    if ($script:solveKey -eq 'tips') {
        if ($script:tip -ge $Tips[$script:solve].Count) { $script:tip = 0; Start-Solve $script:solve } else { $script:tip++; Show-Tip }
    } elseif ($script:solveSkip) { $script:solveSkip = $false; Show-Tip }
    else { Start-Solve $script:solve }
})
function Close-Solve { $script:solve = ''; $script:solveAgain = $false; $ui.SolveBox.Visibility = 'Collapsed'; $ui.HelpScroll.Visibility = 'Visible' }
$ui.SolveDone.Add_Click({ Close-Solve; Show-Dialog 'Geçmiş olsun' 'Sorun yeniden çıkarsa buradan aynı kontrolü bir daha çalıştırabilirsin.' })
$ui.SolveBack.Add_Click({ Close-Solve })
foreach ($p in @{ B = 'AskDiscord'; P = 'discord' }, @{ B = 'AskRoblox'; P = 'roblox' }, @{ B = 'AskSite'; P = 'site' }, @{ B = 'AskDevice'; P = 'device' }) {
    $ui[$p.B].Tag = $p.P
    $ui[$p.B].Add_Click({ param($o, $e) $script:solve = ''; Start-Solve ([string]$o.Tag) })
}
# Bir düzeltme bitince aynı sorunu yeniden denetler.
function Resume-Solve([bool]$ok) { if ($script:solveAgain -and $script:solve) { $script:solveAgain = $false; if ($ok) { Start-Solve $script:solve } } }

# ---------------- butonlar ----------------
function Open-Url([string]$u) { Start-Process explorer.exe -ArgumentList "`"$u`"" }
function Copy-Text([string]$t) { for ($i = 0; $i -lt 5; $i++) { try { [Windows.Clipboard]::SetDataObject($t, $true); return $true } catch { Start-Sleep -Milliseconds 80 } }; return $false }

$ui.InstallBtn.Add_Click({ Ask-Install })
$ui.RepairBtn.Add_Click({ Ask-Install })
$ui.ProblemBtn.Add_Click({
    if ($ui.ProblemBtn.Content -eq 'Durdur ve onar') {
        if (@(Get-Selected).Count -eq 0) { Show-Dialog 'Servis seçmedin' 'En az bir servis seç.'; return }
        $script:installFlag = '-StopConflicts'; Start-Install
    } elseif ($script:problemAction) { & $script:problemAction }
})
$ui.StartAuto.Add_Checked({ Update-Buttons })
$ui.StartManual.Add_Checked({ Update-Buttons })
$ui.SitesCard.Add_Click({ Go 'NavSites' })
$ui.RestoreBtn.Add_Click({ Confirm-Devices 'kapanınca' {
    Show-Dialog 'Her şey eski haline getirilsin mi?' "Yönlendirmeler, DNS kuralı ve Discord ayarı geri alınır, EMYDPI kapanır. Seçili siteler normal bağlantını kullanır.`n`nProgram silinmez. Yeniden kullanmak için Onar'a basman yeterli." @(
        @{ T = 'Vazgeç'; S = 'Btn' },
        @{ T = 'Geri al'; S = 'Danger'; A = { Go 'NavHome'; Show-Work $true; Start-Emy '-Action restore' $AfterAction $ui.WorkList $ui.WorkScroll } })
} })

# Siteler: yazılan metinden alan adını çıkarır. Yalnızca harf, rakam, nokta ve tire kalır.
function Get-SiteInput {
    $t = ([string]$ui.SiteBox.Text).Trim().ToLowerInvariant() -replace '^[a-z]+://', '' -replace '[/?#:].*$', '' -replace '^www\.', '' -replace '\.$', ''
    if ($t -notmatch '^[a-z0-9]([a-z0-9.-]{0,251}[a-z0-9])?$' -or $t -notmatch '\.') {
        Show-Dialog 'Site adresi anlaşılmadı' 'Yalnızca sitenin adını yaz. Örnek: ornek.com'
        return ''
    }
    return $t
}
$ui.SiteBox.Add_TextChanged({ $ui.SiteHint.Visibility = $(if ($ui.SiteBox.Text) { 'Collapsed' } else { 'Visible' }) })
$ui.SiteBox.Add_KeyDown({ param($s, $e) if ($e.Key -eq 'Return' -and -not $script:busy) { $ui.SiteCheckBtn.RaiseEvent((New-Object Windows.RoutedEventArgs ([Windows.Controls.Primitives.ButtonBase]::ClickEvent))) } })
$ui.SiteCheckBtn.Add_Click({
    if ($ui.SiteBox.Text -cmatch 'EMY1-') { Open-ShareCode $ui.SiteBox.Text; return }
    $name = Get-SiteInput
    if (-not $name) { return }
    $ui.SiteResult.Visibility = 'Visible'
    Start-Emy "-Action checksite -Site `"$name`"" {
        param($code, $all, $err)
        if (-not $all.Trim()) { Add-Row $ui.SiteOut $ui.SiteScroll ('[!] Denetim çalışmadı: ' + (($err -split "`r?`n" | Select-Object -First 2) -join ' ')) }
    } $ui.SiteOut $ui.SiteScroll
})
$ui.SiteAddBtn.Add_Click({
    if ($ui.SiteBox.Text -cmatch 'EMY1-') { Open-ShareCode $ui.SiteBox.Text; return }
    $name = Get-SiteInput
    if (-not $name) { return }
    if (-not (Is-Installed)) { Show-Dialog 'Önce EMYDPI''yi kur' 'Durum sayfasından Kur''a bas, sonra siteni ekle.'; return }
    Invoke-Site 'add' $name
})
$ui.BackBtn.Add_Click({ Show-Work $false })
$ui.ApplyBtn.Add_Click({ $script:solveAgain = $false; Ask-Install })
foreach ($k in 'SwBridge', 'SwTray', 'SwLog', 'SwRestart', 'SwRecipes', 'SwAwake', 'SwWifi', 'SwDesktop') { $ui[$k].Add_Click({ Update-Buttons }) }
$ui.ResetSetBtn.Add_Click({
    Set-Choice $ui.ModePanel 'auto'; Set-Choice $ui.DnsPanel 'auto'
    $ui.SwBridge.IsChecked = $true; $ui.SwTray.IsChecked = $true; $ui.SwLog.IsChecked = $false; $ui.SwRestart.IsChecked = $true; $ui.SwRecipes.IsChecked = $true
    $ui.SwAll.IsChecked = $false; $ui.SwAwake.IsChecked = $true; $ui.SwWifi.IsChecked = $false; $ui.SwDesktop.IsChecked = $true
    $ui.StartAuto.IsChecked = $true
    Update-Buttons
})
$ui.FixDiscordBtn.Add_Click({
    Show-Dialog 'Discord onarılsın mı?' 'Discord kapanıp yeniden açılır. Sesli sohbetteysen bağlantın kesilir. Hesabın ve mesajların etkilenmez.' @(
        @{ T = 'Vazgeç'; S = 'Btn' },
        @{ T = 'Onar'; S = 'Primary'; A = { Go 'NavHome'; Show-Work $true; Start-Emy '-Action fixdiscord' $AfterAction $ui.WorkList $ui.WorkScroll } })
})
$ui.ClearLogBtn.Add_Click({
    Show-Dialog 'Günlük temizlensin mi?' 'Kayıtlı bağlantı geçmişi silinir ve geri alınamaz.' @(
        @{ T = 'Vazgeç'; S = 'Btn' },
        @{ T = 'Temizle'; S = 'Danger'; A = { Go 'NavHome'; Show-Work $true; Start-Emy '-Action clearlog' $AfterAction $ui.WorkList $ui.WorkScroll } })
})
$ui.SwAll.Add_Checked({ Update-Buttons }); $ui.SwAll.Add_Unchecked({ Update-Buttons })
foreach ($n in 'CbDiscord', 'CbRoblox', 'CbWattpad') { $ui[$n].Add_Unchecked({ if ($ui.SwAll.IsChecked) { $script:picked = $null; $ui.SwAll.IsChecked = $false } }) }
$ui.CbDiscord.Add_Click({ Update-Buttons })
$ui.CbRoblox.Add_Click({ Update-Buttons })
$ui.CbWattpad.Add_Click({ Update-Buttons })
$ui.PowerBtn.Add_Click({
    $script:solveAgain = $false
    if (-not $script:status) { return }
    if (-not (Is-Installed) -and -not $script:status.proxy) { Ask-Install; return }
    if ($script:status.proxy) { Confirm-Devices 'durunca' { Show-Work $true; Start-Emy '-Action stop' $AfterAction $ui.WorkList $ui.WorkScroll } }
    else { Show-Work $true; Start-Emy '-Action start' $AfterAction $ui.WorkList $ui.WorkScroll }
})
$ui.UninstallBtn.Add_Click({ Confirm-Devices 'kaldırılınca' {
    Show-Dialog 'EMYDPI kaldırılsın mı?' 'Proxy, otomatik başlatma, DNS kuralı ve hosts kayıtları silinir. Seçili servisler normal bağlantını kullanır.' @(
        @{ T = 'Vazgeç'; S = 'Btn' },
        @{ T = 'Kaldır'; S = 'Danger'; A = { Go 'NavHome'; Show-Work $true; Start-Emy '-Action uninstall' $AfterAction $ui.WorkList $ui.WorkScroll } })
} })

$ui.TestBtn.Add_Click({
    if (@(Get-Selected).Count -eq 0) { Show-Dialog 'Servis seçmedin' 'En az bir servis seç.'; return }
    $ui.CopyBtn.IsEnabled = $false; $ui.IssueBtn.IsEnabled = $false
    $ui.TestBtn.Content = 'Deneniyor...'
    Start-Emy "-Action test -Services $((Get-Selected) -join ',')" {
        param($code, $all, $err)
        $ui.TestBtn.Content = 'Yeniden dene'
        if (-not $all.Trim()) { Add-Row $ui.TestList $ui.TestScroll ('[!] Test çalışmadı: ' + (($err -split "`r?`n" | Select-Object -First 2) -join ' ')) }
        $av = ''
        try { $av = @(Get-CimInstance -Namespace root/SecurityCenter2 -ClassName AntiVirusProduct | ForEach-Object { $_.displayName } | Select-Object -Unique) -join ', ' } catch { }
        $os = [Environment]::OSVersion.Version
        # Kendi eklediğin sitelerin adı rapora yazılmaz.
        $bad = @(Read-Log | Where-Object { $_.L.StartsWith('[!]') } | Select-Object -Last 10 | ForEach-Object { "$($_.T) $($_.L)" -replace '(Site: )\S+', '$1(eklediğin site)' })
        $txt = "EMYDPI $Version bağlantı raporu`r`nTarih: $(Get-Date -Format 'yyyy-MM-dd HH:mm')`r`nWindows: $os`r`nAntivirüs: $av`r`nYöntem ayarı: $(if ($script:status.mode) { $script:status.mode } else { 'görev ayarı okunamadı' })`r`n`r`n" +
               ($all.Trim() -replace "`r?`n", "`r`n") + $(if ($bad.Count) { "`r`n`r`n# Son sorunlar`r`n" + ($bad -join "`r`n") } else { '' })
        $script:report = $txt
        try { [IO.File]::WriteAllText($Report, $txt, (New-Object Text.UTF8Encoding $true)) } catch { }
        $ui.CopyBtn.IsEnabled = $true; $ui.IssueBtn.IsEnabled = $true
        if ($script:reportAfter) {
            $script:reportAfter = $false
            $ui.IssueBtn.RaiseEvent((New-Object Windows.RoutedEventArgs ([Windows.Controls.Primitives.ButtonBase]::ClickEvent)))
        }
        Refresh-Status
        Resume-Solve $true
    } $ui.TestList $ui.TestScroll -Split
})
$ui.CopyBtn.Add_Click({ if (Copy-Text $script:report) { $ui.TestHint.Text = 'Rapor kopyalandı.' } })
$ui.DiscordLogBtn.Add_Click({
    $script:discordDiagnostic = Get-DiscordDiagnostic ([DateTimeOffset]::Now)
    Show-Dialog 'Discord tanısı' ("Özeti inceledikten sonra kopyalayıp bağlantı raporuyla paylaşabilirsin.`r`n`r`n" + $script:discordDiagnostic) @(
        @{ T = 'Kapat'; S = 'Btn' },
        @{ T = 'Özeti kopyala'; S = 'Primary'; A = {
            if (Copy-Text $script:discordDiagnostic) { $ui.TestHint.Text = 'Discord tanısı kopyalandı.' }
            else { Show-Dialog 'Kopyalanamadı' 'Discord tanısını tekrar açıp kopyalamayı dene.' }
        } })
})
$ui.IssueBtn.Add_Click({
    $null = Copy-Text $script:report
    Show-Dialog 'Rapor kopyalandı' "GitHub'da sorun bildirme sayfası açılacak. Rapor kutusuna Ctrl+V ile yapıştır ve gönder.`n`nGitHub hesabın yoksa ücretsiz açabilirsin." @(
        @{ T = 'Vazgeç'; S = 'Btn' }, @{ T = 'Sayfayı aç'; S = 'Primary'; A = { Open-Url "$Repo/issues/new?template=baglanti-sorunu.yml" } })
})
$ui.LogFilterBtn.Add_Click({
    $script:logOnlyBad = -not $script:logOnlyBad
    $ui.LogFilterBtn.Content = $(if ($script:logOnlyBad) { 'Tümünü göster' } else { 'Sadece sorunları göster' })
    Update-Log -Force
})
$ui.LogCopyBtn.Add_Click({
    if (Copy-Text ((@(Read-Log) | Select-Object -Last 150 | ForEach-Object { "$($_.T) $($_.L)" }) -join "`r`n")) { $ui.LogSum.Text = 'Son kayıtlar kopyalandı.' }
})
$ui.CfDnsBtn.Add_Click({
    $act = $(if ($script:status -and $script:status.sysdns) { 'resetdns' } else { 'cfdns' })
    Go 'NavHome'; Show-Work $true
    Start-Emy "-Action $act" $AfterAction $ui.WorkList $ui.WorkScroll
})
$ui.FolderBtn.Add_Click({ Start-Process explorer.exe -ArgumentList "`"$Dir`"" })
$ui.RepoBtn.Add_Click({ Open-Url $Repo })
$ui.AskBtn.Add_Click({
    Show-Dialog 'Sorun bildir' "Önce bağlantı testi çalışır (10-15 saniye) ve rapor hazırlanır. Sonra GitHub'da bildirme sayfası açılır, raporu yapıştırıp gönderirsin.`n`nRaporda ne var: operatörünün adı, Windows sürümü, antivirüsünün adı ve test sonuçları.`nRaporda ne yok: IP adresin, adın ve kendi eklediğin sitelerin adları." @(
        @{ T = 'Vazgeç'; S = 'Btn' },
        @{ T = 'Sadece soru soracağım'; S = 'Btn'; A = { Open-Url "$Repo/issues/new/choose" } },
        @{ T = 'Testi başlat'; S = 'Primary'; A = {
            if (@(Get-Selected).Count -eq 0) { Show-Dialog 'Servis seçmedin' 'Durum sayfasından en az bir servis seç.'; return }
            $script:reportAfter = $true
            Go 'NavTest'
            $ui.TestBtn.RaiseEvent((New-Object Windows.RoutedEventArgs ([Windows.Controls.Primitives.ButtonBase]::ClickEvent)))
        } })
})
# Tek tıkla güncelleme: indirme, doğrulama ve kurulum emydpi.ps1 -Action update içinde.
$AfterUpdate = {
    param($code, $all, $err)
    if ($code -eq 0) {
        # Panelin dosyaları yenilendi: yeni panel açılır, bu pencere kapanır.
        Start-Process conhost.exe -ArgumentList "--headless powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$Dir\emydpi-gui.ps1`" -Updated"
        $win.Close()
        return
    }
    $why = (@($all -split "`r?`n" | Where-Object { $_ -match '^\[!\]' }) -replace '^\[!\]\s*', '' | Select-Object -First 2) -join "`n"
    if (-not $why) { $why = "İşlem tamamlanamadı (kod $code)." }
    $title = $(switch ($code) { 8 { 'Yeni sürüm indirilemedi' } 9 { 'Dosya doğrulanamadı, kurulmadı' } default { 'Güncelleme tamamlanamadı' } })
    Show-Dialog $title "$why`n`nİstersen yeni sürümü GitHub sayfasından kendin indirebilirsin." @(
        @{ T = 'Kapat'; S = 'Btn' }, @{ T = 'GitHub''ı aç'; S = 'Btn'; A = { Open-Url "$Repo/releases/latest" } },
        @{ T = 'Tekrar dene'; S = 'Primary'; A = { Start-Update } })
    Refresh-Status
}
function Start-Update {
    Go 'NavHome'
    Show-Work $true
    Start-Emy '-Action update' $AfterUpdate $ui.WorkList $ui.WorkScroll
}
$ui.UpdateBtn.Add_Click({
    Show-Dialog "$($ui.UpdateBtn.Tag) sürümüne güncellensin mi?" "Yeni sürüm GitHub'dan indirilir, doğrulanır ve kurulur. Panel kendini yeniden açar.`n`nAyarların ve sitelerin korunur. Bağlantın birkaç saniye kesilebilir." @(
        @{ T = 'Sonra'; S = 'Btn' },
        @{ T = 'Neler değişti?'; S = 'Btn'; A = { Open-Url "$Repo/releases/latest" } },
        @{ T = 'Şimdi güncelle'; S = 'Primary'; A = { Start-Update } })
})
$ui.CloseBtn.Add_Click({ $win.Close() })
$ui.MinBtn.Add_Click({ $win.WindowState = 'Minimized' })
foreach ($d in 'TitleBar', 'DragSide', 'Welcome', 'Mini') { $ui[$d].Add_MouseLeftButtonDown({ try { $win.DragMove() } catch { } }) }
$win.Add_KeyDown({ param($s, $e) if ($e.Key -eq 'Escape' -and $ui.Dialog.Visibility -eq 'Visible') { $ui.Dialog.Visibility = 'Collapsed' } })
$win.Add_Closing({ param($s, $e)
    if ($script:busy) { $e.Cancel = $true; Show-Dialog 'İşlem sürüyor' 'Yarım kalmaması için bitmesini bekle. Birkaç saniye sürer.' }
})

# ---------------- hazır paketler, paylaşım kodu, yardımcı adresler ----------------
# Paket: sitenin çalışması için gereken adresler birlikte eklenir.
$Packs = @(
    @{ Name = 'Steam'; Sites = 'steampowered.com', 'steamcommunity.com', 'steamstatic.com', 'steamcontent.com', 'steamusercontent.com', 'steamgames.com', 'steam-chat.com' },
    @{ Name = 'Epic Games'; Sites = 'epicgames.com', 'epicgames.dev', 'epicgamescdn.com', 'unrealengine.com' },
    @{ Name = 'Imgur'; Sites = , 'imgur.com' },
    @{ Name = 'Pastebin'; Sites = , 'pastebin.com' },
    @{ Name = '4shared'; Sites = '4shared.com', '4shared-china.com' }
)
# Listede olmayanları gösterir, onaylanınca hepsini birden ekler.
function Ask-AddSites([string]$title, [string[]]$names, [string]$why) {
    if (-not (Is-Installed)) { Show-Dialog 'Önce EMYDPI''yi kur' 'Durum sayfasından Kur''a bas, sonra siteni ekle.'; return }
    $have = @(Get-Sites | Where-Object { $_.on } | ForEach-Object { [string]$_.name })
    $new = @($names | Where-Object { $have -notcontains $_ })
    if (-not $new.Count) { Show-Dialog 'Zaten listende' 'Bu adreslerin hepsi ekli ve açık.'; return }
    $script:sitesToAdd = $new -join ','
    Show-Dialog $title ("$why`n`n" + ($new -join "`n")) @(@{ T = 'Vazgeç'; S = 'Btn' }, @{ T = 'Ekle'; S = 'Primary'; A = { Invoke-Site 'add' $script:sitesToAdd } })
}
foreach ($p in $Packs) {
    $b = New-Object Windows.Controls.Button
    $b.Style = $win.FindResource('Btn'); $b.Height = 32; $b.Padding = '13,0'; $b.FontSize = 13; $b.Margin = '0,0,8,0'; $b.Content = $p.Name; $b.Tag = $p
    $b.Add_Click({ param($x, $e) Ask-AddSites "$($x.Tag.Name) paketi eklensin mi?" $x.Tag.Sites 'Yalnızca sende açılmıyorsa ekle. Şu adresler EMYDPI üzerinden açılır:' })
    $null = $ui.PackList.Children.Add($b)
}
function Find-Related([string]$name) {
    $script:relatedOf = $name
    $ui.SiteResult.Visibility = 'Visible'
    Start-Emy "-Action related -Site `"$name`"" {
        param($code, $all, $err)
        $list = @([regex]::Match($all, '(?m)^SONUC:([a-z0-9.,-]+)').Groups[1].Value -split ',' | Where-Object { $_ })
        if ($list.Count) { Ask-AddSites 'Yardımcı adresler eklensin mi?' $list "$($script:relatedOf) resimlerini ve dosyalarını şu engelli adreslerden alıyor:" }
    } $ui.SiteOut $ui.SiteScroll
}
$ui.ShareBtn.Add_Click({
    if (-not @(Get-Sites | Where-Object { $_.on }).Count) { Show-Dialog 'Paylaşılacak site yok' 'Önce bir site ekle.'; return }
    Start-Emy '-Action share' {
        param($code, $all, $err)
        $m = [regex]::Match($all, 'EMY1-[A-Za-z0-9_-]+')
        if (-not $m.Success) { Show-Dialog 'Kod hazırlanamadı' 'Birazdan yeniden dene.'; return }
        $ok = Copy-Text $m.Value
        Show-Dialog $(if ($ok) { 'Kod kopyalandı' } else { 'Paylaşım kodu' }) "Arkadaşın bu kodu Siteler sayfasındaki Kodla ekle ile kullanır. Kodda yalnızca eklediğin sitelerin adları var.`n`n$($m.Value)"
    }
})
function Open-ShareCode([string]$text) {
    $m = [regex]::Match(($text -replace '\s', ''), 'EMY1-[A-Za-z0-9_-]{4,20000}-[0-9a-f]{6}')
    if (-not $m.Success) { Show-Dialog 'Bu kod okunamadı' 'Eksik kopyalanmış olabilir. Kodun tamamını yeniden kopyala.'; return }
    Start-Emy "-Action sharecheck -Code $($m.Value)" {
        param($code, $all, $err)
        $list = @([regex]::Match($all, '(?m)^SITES:([a-z0-9.,-]+)').Groups[1].Value -split ',' | Where-Object { $_ })
        if (-not $list.Count) { Show-Dialog 'Bu kod okunamadı' 'Eksik kopyalanmış olabilir. Kodun tamamını yeniden kopyala.'; return }
        $ui.SiteBox.Text = ''
        Ask-AddSites 'Bu siteler eklensin mi?' $list 'Kodda şu siteler var. Tanımadığın bir site görürsen ekleme.'
    }
}
$ui.CodeBtn.Add_Click({
    $clip = ''; try { $clip = [Windows.Clipboard]::GetText() } catch { }
    if ($clip -cmatch 'EMY1-') { Open-ShareCode $clip }
    else { Show-Dialog 'Önce kodu kopyala' 'Sana gönderilen EMY1- ile başlayan kodu kopyala, sonra Kodla ekle''ye yeniden bas.' }
})

# ---------------- Discord: ses testi ve indirme ----------------
$ui.VoiceBtn.Add_Click({
    Start-Emy '-Action voice' {
        param($code, $all, $err)
        if (-not $all.Trim()) { Add-Row $ui.TestList $ui.TestScroll ('[!] Test çalışmadı: ' + (($err -split "`r?`n" | Select-Object -First 2) -join ' ')) }
    } $ui.TestList $ui.TestScroll -Split
})
$ui.PingBtn.Add_Click({
    Start-Emy '-Action ping' {
        param($code, $all, $err)
        if (-not $all.Trim()) { Add-Row $ui.TestList $ui.TestScroll ('[!] Test çalışmadı: ' + (($err -split "`r?`n" | Select-Object -First 2) -join ' ')) }
    } $ui.TestList $ui.TestScroll -Split
})
$ui.GetDiscordBtn.Add_Click({
    if (-not (Is-Installed) -or -not $script:status.proxy) { Show-Dialog 'Önce EMYDPI''yi başlat' 'Discord''un kendi sitesi engelli olabilir. EMYDPI çalışırken indirme sorunsuz ilerler.'; return }
    Show-Dialog 'Discord indirilsin mi?' "Kurulum dosyası Discord'un kendi sitesinden indirilir (yaklaşık 160 MB), dijital imzası doğrulanır ve açılır." @(
        @{ T = 'Vazgeç'; S = 'Btn' }, @{ T = 'İndir ve kur'; S = 'Primary'; A = { Go 'NavHome'; Show-Work $true; Start-Emy '-Action getdiscord' $AfterAction $ui.WorkList $ui.WorkScroll } })
})

# ---------------- son yedi gün ----------------
function Update-Week {
    $w = $script:status.week
    if (-not $w) { $ui.WeekBox.Visibility = 'Collapsed'; return }
    $ui.WeekBox.Visibility = 'Visible'
    $all = @([pscustomobject]@{ N = 'Discord'; C = [int]$w.discord }, [pscustomobject]@{ N = 'Roblox'; C = [int]$w.roblox }, [pscustomobject]@{ N = 'Wattpad'; C = [int]$w.wattpad }, [pscustomobject]@{ N = 'Sitelerim'; C = [int]$w.site })
    $sum = ($all | Measure-Object C -Sum).Sum
    $ui.WeekAll.Text = $sum.ToString('N0', [Globalization.CultureInfo]::GetCultureInfo('tr-TR'))
    $ui.WeekFix.Text = [string][int]$w.repairs
    $ui.WeekTop.Text = $(if ($sum) { ($all | Sort-Object C -Descending | Select-Object -First 1).N } else { '-' })
    $ui.WeekBars.Children.Clear()
    $days = @($w.days); $max = [Math]::Max(1, ($days | Measure-Object -Maximum).Maximum)
    $names = $(if ($English) { 'S', 'M', 'T', 'W', 'T', 'F', 'S' } else { 'Pz', 'Pt', 'Sa', 'Ça', 'Pe', 'Cu', 'Ct' })
    for ($i = 0; $i -lt $days.Count; $i++) {
        $d = (Get-Date).AddDays($i - $days.Count + 1)
        $col = New-Object Windows.Controls.DockPanel; $col.Width = 26; $col.ToolTip = "$($days[$i])"
        $t = New-Object Windows.Controls.TextBlock; $t.Text = $names[[int]$d.DayOfWeek]; $t.FontSize = 11; $t.HorizontalAlignment = 'Center'; $t.Foreground = Brush '#858585'; $t.Tag = $true
        [Windows.Controls.DockPanel]::SetDock($t, 'Bottom'); $null = $col.Children.Add($t)
        $bar = New-Object Windows.Controls.Border; $bar.Width = 10; $bar.CornerRadius = 3; $bar.VerticalAlignment = 'Bottom'; $bar.Margin = '0,0,0,4'
        $bar.Height = [Math]::Max(3, 38 * $days[$i] / $max); $bar.Background = Brush $(if ($i -eq $days.Count - 1) { $Accent } elseif ($days[$i]) { '#80FFFFFF' } else { '#26FFFFFF' })
        $null = $col.Children.Add($bar); $null = $ui.WeekBars.Children.Add($col)
    }
}

# ---------------- Ev Modu: cihaz bağlanınca haber ver ----------------
$script:seenDevice = $null
function Watch-Device {
    if (-not (Lan-On) -or $ui.LanFoot.Visibility -ne 'Visible') { return }
    $row = @(Read-Log -max 16KB | Where-Object { $_.L -match 'Ev modu: [\d.]+ cihazı bağlandı' } | Select-Object -Last 1)
    if (-not $row.Count) { return }
    $key = $row[0].T + $row[0].L
    if ($null -eq $script:seenDevice) { $script:seenDevice = '' }
    if ($key -eq $script:seenDevice) { return }
    $at = [datetime]::MinValue
    if (-not [datetime]::TryParseExact($row[0].T, 'HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture, 'None', [ref]$at)) { return }
    $ago = ((Get-Date) - $at).TotalMinutes
    if ($ago -lt 0 -or $ago -gt 10) { return }
    $script:seenDevice = $key
    $null = $row[0].L -match 'Ev modu: ([\d.]+)'
    $ui.LanMarkText.Text = "Bir cihaz bağlandı: $($Matches[1]). Ayar çalışıyor."
    $ui.LanMarkText.Foreground = Brush '#F7F7F7'
    Show-In $ui.LanMarkText
}

# ---------------- küçük pencere ----------------
$script:mini = $false
function Set-Mini([bool]$on) {
    if ($on -eq $script:mini) { return }
    $script:mini = $on
    if ($on) {
        $script:bigAt = @($win.Left, $win.Top, $win.Width, $win.Height)
        $area = [Windows.SystemParameters]::WorkArea
        $ui.Root.Visibility = 'Collapsed'; $ui.Mini.Visibility = 'Visible'
        $win.Width = 330; $win.Height = 92; $win.Left = $area.Right - 330 - 18; $win.Top = $area.Bottom - 92 - 18; $win.Topmost = $true
    } else {
        $ui.Mini.Visibility = 'Collapsed'; $ui.Root.Visibility = 'Visible'
        $win.Topmost = $false; $win.Width = $script:bigAt[2]; $win.Height = $script:bigAt[3]; $win.Left = $script:bigAt[0]; $win.Top = $script:bigAt[1]
    }
}
$ui.MiniBtn.Add_Click({ if ($ui.Welcome.Visibility -ne 'Visible') { Set-Mini $true } })
$ui.LookMini.Add_Click({ Set-Mini $true })
$ui.MiniBig.Add_Click({ Set-Mini $false })
$ui.MiniClose.Add_Click({ $win.Close() })
$ui.MiniPower.Add_Click({ $ui.PowerBtn.RaiseEvent((New-Object Windows.RoutedEventArgs ([Windows.Controls.Primitives.ButtonBase]::ClickEvent))) })

# ---------------- dil ve renk ----------------
function Restart-Panel([string]$where) {
    if ($script:busy -or $env:EMYDPI_SNAPSHOT) { return }
    Start-Process conhost.exe -ArgumentList ("--headless powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$Dir\emydpi-gui.ps1`"" + ' -Fresh' + $(if ($NoElevate) { ' -NoElevate' }) + $(if ($where) { " -Open $where" }))
    $win.Close()
}
foreach ($k in 'LangTr', 'WelTr') { $ui[$k].IsChecked = -not $English }
foreach ($k in 'LangEn', 'WelEn') { $ui[$k].IsChecked = $English }
$ui.LangTr.Add_Click({ if ($English) { Set-Pref 'Dil' 'tr'; Restart-Panel 'TabLook' } })
$ui.LangEn.Add_Click({ if (-not $English) { Set-Pref 'Dil' 'en'; Restart-Panel 'TabLook' } })
$ui.WelTr.Add_Click({ if ($English) { Set-Pref 'Dil' 'tr'; Restart-Panel '' } })
$ui.WelEn.Add_Click({ if (-not $English) { Set-Pref 'Dil' 'en'; Restart-Panel '' } })
foreach ($k in $Accents.Keys) {
    $rb = New-Object Windows.Controls.RadioButton
    $rb.Style = $win.FindResource('Swatch'); $rb.Background = Brush $Accents[$k]; $rb.Tag = $k; $rb.ToolTip = $AccentNames[$k]; $rb.IsChecked = $k -eq $AccentKey
    [Windows.Automation.AutomationProperties]::SetName($rb, $AccentNames[$k])
    $rb.Add_Click({ param($x, $e) if ($x.Tag -ne $AccentKey) { Set-Pref 'Renk' $x.Tag; Restart-Panel 'TabLook' } })
    $null = $ui.ColorList.Children.Add($rb)
}

# ---------------- ilk kurulum ----------------
$script:welStep = 1
function Show-Welcome {
    $n = $script:welStep
    $ui.Welcome.Visibility = 'Visible'; $ui.MiniBtn.Visibility = 'Collapsed'
    foreach ($i in 1..3) {
        $ui["Wel$i"].Visibility = $(if ($i -eq $n) { 'Visible' } else { 'Collapsed' })
        $ui["WelBar$i"].Background = Brush $(if ($i -le $n) { $Accent } else { '#33FFFFFF' })
    }
    $ui.WelBack.Visibility = $(if ($n -gt 1) { 'Visible' } else { 'Collapsed' })
    $ui.WelNext.Content = $(if ($n -eq 3) { 'Kur' } else { 'Devam' })
    if ($n -eq 3) {
        $names = ((Get-Selected) -join ', ') -replace ', ([^,]+)$', ' ve $1'
        $ui.WelSum.Text = "$names açılacak. Kurulum bir dakikadan kısa sürer, bilgisayarı yeniden başlatman gerekmez."
        $ui.WelList.Children.Clear()
        $rows = @('[+] Ücretsiz ve açık kaynak, reklam yok.', '[+] Şifreli içeriğin açılmaz, sertifika yüklenmez.', "[+] Tek düğmeyle geri alınır, Ayarlar'dan kaldırılır.")
        $c = @($script:status.conflicts | Where-Object { $_ })
        if ($c.Count) { $rows += "[!] $($c -join ', ') çalışıyor. Kur'a basınca durdurmayı soracağım." }
        foreach ($r in $rows) { Add-Row $ui.WelList $null $r }
    }
    Show-In $ui["Wel$n"]
}
$ui.WelNext.Add_Click({
    if ($script:welStep -eq 1 -and -not @(Get-Selected).Count) { Show-Dialog 'Servis seçmedin' 'En az bir servis seç.'; return }
    if ($script:welStep -lt 3) { $script:welStep++; Show-Welcome; return }
    $ui.Welcome.Visibility = 'Collapsed'; $ui.MiniBtn.Visibility = 'Visible'
    Ask-Install
})
$ui.WelBack.Add_Click({ $script:welStep--; Show-Welcome })
$ui.WelSkip.Add_Click({ $ui.Welcome.Visibility = 'Collapsed'; $ui.MiniBtn.Visibility = 'Visible'; Update-Buttons })

# Panel bir iş için açıldıysa (eklenti, tepsi menüsü) ilk durum gelince o işi sorar.
function Start-Asked {
    $s = $script:status
    if ($Open -and $ui[$Open]) { if ($Open.StartsWith('Tab')) { Go 'NavSet' }; $ui[$Open].IsChecked = $true }
    if ($AddSite) {
        Go 'NavSites'
        $script:asked = $AddSite; $script:AddSite = ''
        $ui.SiteBox.Text = $script:asked
        if (Is-Installed) {
            if (@(Get-Sites | Where-Object { $_.on -and $_.name -eq $script:asked }).Count) { Show-Dialog 'Zaten listende' "$($script:asked) ekli ve açık."; return }
            Show-Dialog 'Bu site eklensin mi?' "$($script:asked) EMYDPI üzerinden açılacak. Emin değilsen önce denetle." @(
                @{ T = 'Vazgeç'; S = 'Btn' }, @{ T = 'Önce denetle'; S = 'Btn'; A = { $ui.SiteCheckBtn.RaiseEvent((New-Object Windows.RoutedEventArgs ([Windows.Controls.Primitives.ButtonBase]::ClickEvent))) } },
                @{ T = 'Ekle'; S = 'Primary'; A = { Invoke-Site 'add' $script:asked } })
        } else { Show-Dialog 'Önce EMYDPI''yi kur' 'Durum sayfasından Kur''a bas, sonra siteni ekle.' }
        return
    }
    if ($Repair -and (Is-Installed)) {
        Show-Dialog 'Kurulum onarılsın mı?' 'Hizmet ve yönlendirmeler yeniden kurulur. Ayarların ve sitelerin korunur.' @(@{ T = 'Vazgeç'; S = 'Btn' }, @{ T = 'Onar'; S = 'Primary'; A = { Ask-Install } })
        return
    }
    if (-not $s.taskexists -and -not $s.hosts -and -not $s.dns -and -not $s.proxy -and -not $env:EMYDPI_SNAPSHOT) { Show-Welcome }
}

# ---------------- canlı izleme + yeni sürüm kontrolü ----------------
$script:upd = $null
$live = New-Object Windows.Threading.DispatcherTimer
$live.Interval = [TimeSpan]::FromSeconds(2)
$live.Add_Tick({
    if ($script:upd -and $script:upd.H.IsCompleted) {
        try {
            $tag = [string](($script:upd.H.GetAwaiter().GetResult() | ConvertFrom-Json).tag_name)
            if ($tag -and [version]($tag.TrimStart('v')) -gt [version]$Version) {
                $ui.UpdateBtn.Tag = $tag.TrimStart('v'); $ui.UpdateBtn.Content = "$($ui.UpdateBtn.Tag) sürümüne güncelle"; $ui.UpdateBtn.Visibility = 'Visible'
            }
        } catch { }
        $script:upd.P.Dispose(); $script:upd = $null
    }
    if ($script:busy -or $win.WindowState -eq 'Minimized') { return }
    if ($ui.PageLog.Visibility -eq 'Visible') { Update-Log }
    if ($ui.PageHome.Visibility -eq 'Visible') { Update-Last }
    if ($ui.PageLan.Visibility -eq 'Visible') { Watch-Device }
})

# Simgeye ya da kısayola yeniden basılınca bu pencere öne gelir.
function Show-Front {
    if ($win.WindowState -eq 'Minimized') { $win.WindowState = 'Normal' }
    $win.Show()
    $top = $win.Topmost; $win.Topmost = $true; $win.Topmost = $top
    $null = $win.Activate()
}
$signalTimer = New-Object Windows.Threading.DispatcherTimer
$signalTimer.Interval = [TimeSpan]::FromMilliseconds(300)
$signalTimer.Add_Tick({ if ($PanelSignal -and $PanelSignal.WaitOne(0)) { Show-Front } })

$win.Add_Closed({
    $signalTimer.Stop()
    if ($PanelSignal) { $PanelSignal.Close() }
    $live.Stop()
    if ($script:upd) { $script:upd.P.Dispose(); $script:upd = $null }
})
$win.Add_ContentRendered({
    if ($PanelSignal) { $signalTimer.Start() }
    Refresh-Status
    if ($Updated) {
        Show-Dialog 'Güncelleme tamam' "EMYDPI $Version kullanıyorsun. Ayarların ve sitelerin aynen duruyor." @(
            @{ T = 'Neler değişti?'; S = 'Btn'; A = { Open-Url "$Repo/releases/tag/v$Version" } }, @{ T = 'Tamam'; S = 'Primary' })
    }
    $live.Start()
    if (-not $env:EMYDPI_SNAPSHOT) {
        # Güncelleme kontrolü için ikinci bir PowerShell ortamı açma.
        $client = $null
        try {
            Add-Type -AssemblyName System.Net.Http
            [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]0
            $client = [Net.Http.HttpClient]::new()
            $client.Timeout = [TimeSpan]::FromSeconds(6)
            $client.MaxResponseContentBufferSize = 512KB
            $client.DefaultRequestHeaders.UserAgent.ParseAdd("EMYDPI/$Version")
            $script:upd = @{ P = $client; H = $client.GetStringAsync('https://api.github.com/repos/yigitislamoglu/EMYDPI/releases/latest') }
        } catch { if ($client) { $client.Dispose() } }
    }
})

# Geliştirici: EMYDPI_SNAPSHOT=dosya.png ise pencereyi resme çizip kapanır (README görselleri ve arayüz testi için)
# EMYDPI_SNAPSHOT_PAGE: NavHome, NavTest ...   EMYDPI_SNAPSHOT_CLICK: önce basılacak buton   EMYDPI_SNAPSHOT_WAIT: saniye
if ($env:EMYDPI_SNAPSHOT) {
    $script:snapStep = 0
    $snap = New-Object Windows.Threading.DispatcherTimer
    $snap.Interval = [TimeSpan]::FromSeconds(3)
    $snap.Add_Tick({
        $script:snapStep++
        if ($script:snapStep -eq 1) {
            if ($env:EMYDPI_SNAPSHOT_PAGE) { Go $env:EMYDPI_SNAPSHOT_PAGE }
            if ($env:EMYDPI_SNAPSHOT_STEP) { $script:welStep = [int]$env:EMYDPI_SNAPSHOT_STEP; Show-Welcome }
            if ($env:EMYDPI_SNAPSHOT_DEVICE) { $script:lanPick = $env:EMYDPI_SNAPSHOT_DEVICE; Update-Lan }
            if ($env:EMYDPI_SNAPSHOT_CLICK) {
                $target = $ui[$env:EMYDPI_SNAPSHOT_CLICK]
                if ($target -is [Windows.Controls.RadioButton]) { $target.IsChecked = $true }
                $target.RaiseEvent((New-Object Windows.RoutedEventArgs ([Windows.Controls.Primitives.ButtonBase]::ClickEvent)))
            }
            $snap.Interval = [TimeSpan]::FromSeconds([double]$(if ($env:EMYDPI_SNAPSHOT_WAIT) { $env:EMYDPI_SNAPSHOT_WAIT } else { 1 }))
            return
        }
        # EMYDPI_SNAPSHOT_FRAMES: hareketi görmek için art arda kare kaydeder (dosya-001.png ...)
        if ($env:EMYDPI_SNAPSHOT_FRAMES -and $script:snapStep - 1 -le [int]$env:EMYDPI_SNAPSHOT_FRAMES) {
            $snap.Interval = [TimeSpan]::FromMilliseconds(40)
            $rtb = New-Object Windows.Media.Imaging.RenderTargetBitmap ([int]$win.ActualWidth), ([int]$win.ActualHeight), 96, 96, ([Windows.Media.PixelFormats]::Pbgra32)
            $rtb.Render($win.Content)
            $enc = New-Object Windows.Media.Imaging.PngBitmapEncoder
            $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($rtb))
            $fs = [IO.File]::Create(($env:EMYDPI_SNAPSHOT -replace '\.png$', ('-{0:d3}.png' -f ($script:snapStep - 1)))); $enc.Save($fs); $fs.Close()
            return
        }
        $snap.Stop()
        $win.UpdateLayout()
        $el = $win.Content
        $rtb = New-Object Windows.Media.Imaging.RenderTargetBitmap ([int]($win.ActualWidth * 2)), ([int]($win.ActualHeight * 2)), 192, 192, ([Windows.Media.PixelFormats]::Pbgra32)
        $rtb.Render($el)
        $enc = New-Object Windows.Media.Imaging.PngBitmapEncoder
        $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($rtb))
        $fs = [IO.File]::Create($env:EMYDPI_SNAPSHOT); $enc.Save($fs); $fs.Close()
        if ($English -and $env:EMYDPI_SNAPSHOT_MISSING) { [IO.File]::WriteAllLines($env:EMYDPI_SNAPSHOT_MISSING, [string[]]@([EmyLang]::Missing)) }
        $script:busy = $false
        $win.Close()
    })
    $snap.Start()
}
$null = $win.ShowDialog()
