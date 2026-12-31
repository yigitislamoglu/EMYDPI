# EMYDPI arayüzü (WPF). Tüm işlemleri emydpi.ps1'e yaptırır; burada sadece görünüm var.
# https://github.com/yigitislamoglu/EMYDPI  (MIT)
param([switch]$NoElevate, [switch]$Updated)

$ErrorActionPreference = 'Stop'
$Version = '2.9.0'
$Dir     = Split-Path -Parent $MyInvocation.MyCommand.Path
$Main    = Join-Path $Dir 'emydpi.ps1'
$ServiceDir = Join-Path $env:ProgramFiles 'EMYDPI'
$LogFile = if (Test-Path -LiteralPath (Join-Path $ServiceDir 'emy-service.exe')) {
    Join-Path $ServiceDir 'Data\emydpi.log'
} else { Join-Path $Dir 'emydpi.log' }
$Report  = Join-Path $Dir 'emydpi-rapor.txt'
$Repo    = 'https://github.com/yigitislamoglu/EMYDPI'

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin -and -not $NoElevate) {
    # hosts, DNS kuralı ve Windows hizmeti için yönetici izni gerekli
    Start-Process powershell.exe -Verb RunAs -WindowStyle Hidden `
        -ArgumentList "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$($MyInvocation.MyCommand.Path)`""
    exit
}

# Eski bir klasördeki EMYDPI.bat açıldıysa kurulu olan daha yeni paneli aç. DNS yedeği bu klasördeyse burada kal.
if (-not $env:EMYDPI_SNAPSHOT -and $Dir.TrimEnd('\') -ine $ServiceDir -and -not (Test-Path -LiteralPath (Join-Path $Dir 'emydpi-sysdns.json'))) {
    $newer = $false
    try { $newer = [version](Get-Item -LiteralPath (Join-Path $ServiceDir 'emy-service.exe') -ErrorAction Stop).VersionInfo.FileVersion -gt [version]"$Version.0" } catch { }
    $panel = Join-Path $ServiceDir 'emydpi-gui.ps1'
    if ($newer -and (Test-Path -LiteralPath $panel)) {
        Start-Process conhost.exe -ArgumentList "--headless powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$panel`""
        exit
    }
}

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

[xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="EMYDPI" Width="960" Height="668" WindowStartupLocation="CenterScreen"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent" ResizeMode="CanMinimize"
        FontFamily="Segoe UI" FontSize="14" UseLayoutRounding="True" TextOptions.TextFormattingMode="Display">
  <Window.Resources>
    <SolidColorBrush x:Key="Bg"     Color="#0E0F12"/>
    <SolidColorBrush x:Key="Side"   Color="#090A0C"/>
    <SolidColorBrush x:Key="Card"   Color="#14161A"/>
    <SolidColorBrush x:Key="Line"   Color="#24272E"/>
    <SolidColorBrush x:Key="Text"   Color="#F2F3F5"/>
    <SolidColorBrush x:Key="Muted"  Color="#9BA1AD"/>
    <SolidColorBrush x:Key="Accent" Color="#6270F5"/>

    <Style x:Key="Ico" TargetType="TextBlock">
      <Setter Property="FontFamily" Value="Segoe MDL2 Assets"/>
      <Setter Property="VerticalAlignment" Value="Center"/>
    </Style>
    <Style x:Key="H1" TargetType="TextBlock">
      <Setter Property="Foreground" Value="{StaticResource Text}"/>
      <Setter Property="FontFamily" Value="Bahnschrift, Segoe UI"/>
      <Setter Property="FontSize" Value="28"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
    </Style>
    <Style x:Key="H2" TargetType="TextBlock">
      <Setter Property="Foreground" Value="{StaticResource Text}"/>
      <Setter Property="FontSize" Value="15"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
    </Style>
    <Style x:Key="Sub" TargetType="TextBlock">
      <Setter Property="Foreground" Value="{StaticResource Muted}"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="TextWrapping" Value="Wrap"/>
      <Setter Property="LineHeight" Value="19"/>
    </Style>
    <Style x:Key="FactName" TargetType="TextBlock">
      <Setter Property="Foreground" Value="{StaticResource Muted}"/>
      <Setter Property="FontSize" Value="12.5"/>
    </Style>
    <Style x:Key="FactVal" TargetType="TextBlock">
      <Setter Property="Foreground" Value="{StaticResource Text}"/>
      <Setter Property="FontSize" Value="14"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Margin" Value="0,3,0,0"/>
      <Setter Property="TextTrimming" Value="CharacterEllipsis"/>
    </Style>

    <Style x:Key="Focus"><Setter Property="Control.Template"><Setter.Value><ControlTemplate>
      <Rectangle Stroke="#AEB6FF" StrokeThickness="2" RadiusX="12" RadiusY="12" Margin="-2"/>
    </ControlTemplate></Setter.Value></Setter></Style>

    <Style x:Key="Btn" TargetType="Button">
      <Setter Property="Foreground" Value="#F2F3F5"/>
      <Setter Property="Background" Value="#24272E"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Height" Value="40"/>
      <Setter Property="Padding" Value="18,0"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="Button">
          <Grid>
            <Border x:Name="b" Background="{TemplateBinding Background}" CornerRadius="10"/>
            <Border x:Name="h" Background="#FFFFFF" Opacity="0" CornerRadius="10"/>
            <ContentPresenter x:Name="c" HorizontalAlignment="Center" VerticalAlignment="Center" Margin="{TemplateBinding Padding}"/>
          </Grid>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="h" Property="Opacity" Value="0.08"/></Trigger>
            <Trigger Property="IsPressed" Value="True"><Setter TargetName="h" Property="Opacity" Value="0.16"/></Trigger>
            <Trigger Property="IsEnabled" Value="False"><Setter TargetName="b" Property="Opacity" Value="0.45"/><Setter TargetName="c" Property="Opacity" Value="0.5"/></Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>
    <Style x:Key="Primary" TargetType="Button" BasedOn="{StaticResource Btn}">
      <Setter Property="Background" Value="{StaticResource Accent}"/>
      <Setter Property="Foreground" Value="#FFFFFF"/>
    </Style>
    <Style x:Key="Danger" TargetType="Button" BasedOn="{StaticResource Btn}">
      <Setter Property="Background" Value="#33191E"/>
      <Setter Property="Foreground" Value="#FFA3A8"/>
    </Style>

    <Style x:Key="Nav" TargetType="RadioButton">
      <Setter Property="Foreground" Value="#737986"/>
      <Setter Property="FontSize" Value="11.5"/>
      <Setter Property="Height" Value="62"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="GroupName" Value="nav"/>
      <Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="RadioButton">
          <Grid Background="Transparent">
            <StackPanel VerticalAlignment="Center">
              <TextBlock Text="{Binding Tag, RelativeSource={RelativeSource TemplatedParent}}" FontFamily="Segoe MDL2 Assets" FontSize="18" HorizontalAlignment="Center"/>
              <ContentPresenter HorizontalAlignment="Center" Margin="0,7,0,0"/>
            </StackPanel>
          </Grid>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True"><Setter Property="Foreground" Value="#D5D8DE"/></Trigger>
            <Trigger Property="IsChecked" Value="True"><Setter Property="Foreground" Value="#FFFFFF"/></Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>

    <!-- ortadaki büyük güç düğmesi: simge Tag'den, renk Background'dan gelir -->
    <Style x:Key="Orb" TargetType="Button">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Foreground" Value="#F2F3F5"/>
      <Setter Property="Background" Value="#22252B"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="Button">
          <Grid x:Name="g" RenderTransformOrigin="0.5,0.5">
            <Grid.RenderTransform><ScaleTransform x:Name="press" ScaleX="1" ScaleY="1"/></Grid.RenderTransform>
            <Ellipse Fill="{TemplateBinding Background}"/>
            <Ellipse Stroke="#FFFFFF" StrokeThickness="1" Opacity="0.12"/>
            <Ellipse x:Name="hover" Fill="#FFFFFF" Opacity="0"/>
            <Ellipse x:Name="focus" Stroke="#AEB6FF" StrokeThickness="2" Margin="-6" Visibility="Collapsed"/>
            <TextBlock Text="{Binding Tag, RelativeSource={RelativeSource TemplatedParent}}" FontFamily="Segoe MDL2 Assets" FontSize="34" Foreground="{TemplateBinding Foreground}" HorizontalAlignment="Center" VerticalAlignment="Center"/>
          </Grid>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="hover" Property="Opacity" Value="0.10"/></Trigger>
            <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="focus" Property="Visibility" Value="Visible"/></Trigger>
            <Trigger Property="IsPressed" Value="True">
              <Trigger.EnterActions><BeginStoryboard><Storyboard>
                <DoubleAnimation Storyboard.TargetName="press" Storyboard.TargetProperty="ScaleX" To="0.94" Duration="0:0:0.09"/>
                <DoubleAnimation Storyboard.TargetName="press" Storyboard.TargetProperty="ScaleY" To="0.94" Duration="0:0:0.09"/>
              </Storyboard></BeginStoryboard></Trigger.EnterActions>
              <Trigger.ExitActions><BeginStoryboard><Storyboard>
                <DoubleAnimation Storyboard.TargetName="press" Storyboard.TargetProperty="ScaleX" To="1" Duration="0:0:0.22"><DoubleAnimation.EasingFunction><BackEase EasingMode="EaseOut" Amplitude="0.6"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                <DoubleAnimation Storyboard.TargetName="press" Storyboard.TargetProperty="ScaleY" To="1" Duration="0:0:0.22"><DoubleAnimation.EasingFunction><BackEase EasingMode="EaseOut" Amplitude="0.6"/></DoubleAnimation.EasingFunction></DoubleAnimation>
              </Storyboard></BeginStoryboard></Trigger.ExitActions>
            </Trigger>
            <Trigger Property="IsEnabled" Value="False"><Setter TargetName="g" Property="Opacity" Value="0.6"/></Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>

    <Style x:Key="Tile" TargetType="ToggleButton">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="ToggleButton">
          <Border x:Name="card" BorderBrush="#24272E" BorderThickness="1" CornerRadius="14" Padding="16">
            <Border.Background><SolidColorBrush x:Name="cardBrush" Color="#14161A"/></Border.Background>
            <Grid>
              <ContentPresenter VerticalAlignment="Top" HorizontalAlignment="Left"/>
              <Border x:Name="track" Width="40" Height="22" CornerRadius="11" HorizontalAlignment="Right" VerticalAlignment="Top" Margin="0,6,0,0">
                <Border.Background><SolidColorBrush x:Name="trackBrush" Color="#3A3E48"/></Border.Background>
                <Ellipse x:Name="knob" Width="16" Height="16" Fill="#FFFFFF" HorizontalAlignment="Left" Margin="3,0,3,0">
                  <Ellipse.RenderTransform><TranslateTransform x:Name="knobMove" X="0"/></Ellipse.RenderTransform>
                </Ellipse>
              </Border>
            </Grid>
          </Border>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True">
              <Setter TargetName="card" Property="BorderBrush" Value="#3A3E48"/>
              <Trigger.EnterActions><BeginStoryboard><Storyboard><ColorAnimation Storyboard.TargetName="cardBrush" Storyboard.TargetProperty="Color" To="#191C21" Duration="0:0:0.12"/></Storyboard></BeginStoryboard></Trigger.EnterActions>
              <Trigger.ExitActions><BeginStoryboard><Storyboard><ColorAnimation Storyboard.TargetName="cardBrush" Storyboard.TargetProperty="Color" To="#14161A" Duration="0:0:0.2"/></Storyboard></BeginStoryboard></Trigger.ExitActions>
            </Trigger>
            <Trigger Property="IsChecked" Value="True">
              <Trigger.EnterActions><BeginStoryboard><Storyboard>
                <DoubleAnimation Storyboard.TargetName="knobMove" Storyboard.TargetProperty="X" To="18" Duration="0:0:0.18"><DoubleAnimation.EasingFunction><CubicEase EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                <ColorAnimation Storyboard.TargetName="trackBrush" Storyboard.TargetProperty="Color" To="#2FCB7C" Duration="0:0:0.18"/>
              </Storyboard></BeginStoryboard></Trigger.EnterActions>
              <Trigger.ExitActions><BeginStoryboard><Storyboard>
                <DoubleAnimation Storyboard.TargetName="knobMove" Storyboard.TargetProperty="X" To="0" Duration="0:0:0.18"><DoubleAnimation.EasingFunction><CubicEase EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                <ColorAnimation Storyboard.TargetName="trackBrush" Storyboard.TargetProperty="Color" To="#3A3E48" Duration="0:0:0.18"/>
              </Storyboard></BeginStoryboard></Trigger.ExitActions>
            </Trigger>
            <Trigger Property="IsEnabled" Value="False"><Setter TargetName="card" Property="Opacity" Value="0.55"/></Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>

    <Style x:Key="SwitchRow" TargetType="ToggleButton">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="ToggleButton">
          <Border x:Name="card" Background="Transparent" BorderBrush="{StaticResource Line}" BorderThickness="0,0,0,1" Padding="0,16">
            <Grid>
              <ContentPresenter VerticalAlignment="Center" HorizontalAlignment="Left"/>
              <Border x:Name="track" Width="40" Height="22" CornerRadius="11" HorizontalAlignment="Right" VerticalAlignment="Center">
                <Border.Background><SolidColorBrush x:Name="trackBrush" Color="#3A3E48"/></Border.Background>
                <Ellipse x:Name="knob" Width="16" Height="16" Fill="#FFFFFF" HorizontalAlignment="Left" Margin="3,0,3,0">
                  <Ellipse.RenderTransform><TranslateTransform x:Name="knobMove" X="0"/></Ellipse.RenderTransform>
                </Ellipse>
              </Border>
            </Grid>
          </Border>
          <ControlTemplate.Triggers>
            <Trigger Property="IsChecked" Value="True">
              <Trigger.EnterActions><BeginStoryboard><Storyboard>
                <DoubleAnimation Storyboard.TargetName="knobMove" Storyboard.TargetProperty="X" To="18" Duration="0:0:0.18"><DoubleAnimation.EasingFunction><CubicEase EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                <ColorAnimation Storyboard.TargetName="trackBrush" Storyboard.TargetProperty="Color" To="#2FCB7C" Duration="0:0:0.18"/>
              </Storyboard></BeginStoryboard></Trigger.EnterActions>
              <Trigger.ExitActions><BeginStoryboard><Storyboard>
                <DoubleAnimation Storyboard.TargetName="knobMove" Storyboard.TargetProperty="X" To="0" Duration="0:0:0.18"><DoubleAnimation.EasingFunction><CubicEase EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                <ColorAnimation Storyboard.TargetName="trackBrush" Storyboard.TargetProperty="Color" To="#3A3E48" Duration="0:0:0.18"/>
              </Storyboard></BeginStoryboard></Trigger.ExitActions>
            </Trigger>
            <Trigger Property="IsEnabled" Value="False"><Setter TargetName="card" Property="Opacity" Value="0.5"/></Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>
    <Style x:Key="Faq" TargetType="ToggleButton">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Foreground" Value="{StaticResource Text}"/>
      <Setter Property="FontSize" Value="15"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="ToggleButton">
          <DockPanel Background="Transparent">
            <TextBlock x:Name="i" DockPanel.Dock="Right" Text="&#xE70D;" Style="{StaticResource Ico}" FontSize="12" Foreground="#9BA1AD" Margin="12,0,4,0"/>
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
          <Border x:Name="b" Background="Transparent" CornerRadius="6" Padding="10,7">
            <StackPanel Orientation="Horizontal">
              <Grid Width="18" Height="18" Margin="0,0,12,0">
                <Ellipse x:Name="ring" Stroke="#6B7280" StrokeThickness="2"/>
                <Ellipse x:Name="dot" Width="8" Height="8" Fill="#FFFFFF" Visibility="Collapsed"/>
              </Grid>
              <ContentPresenter VerticalAlignment="Center"/>
            </StackPanel>
          </Border>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#191C21"/></Trigger>
            <Trigger Property="IsChecked" Value="True">
              <Setter TargetName="ring" Property="Stroke" Value="#6270F5"/><Setter TargetName="ring" Property="Fill" Value="#6270F5"/>
              <Setter TargetName="dot" Property="Visibility" Value="Visible"/>
            </Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>

    <Style x:Key="Tab" TargetType="RadioButton">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="GroupName" Value="settab"/>
      <Setter Property="Foreground" Value="#9BA1AD"/>
      <Setter Property="FontSize" Value="13.5"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Margin" Value="0,0,0,4"/>
      <Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="RadioButton">
          <Border x:Name="b" Background="Transparent" CornerRadius="8" Padding="14,9"><ContentPresenter/></Border>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#14161A"/></Trigger>
            <Trigger Property="IsChecked" Value="True">
              <Setter TargetName="b" Property="Background" Value="#1D2026"/>
              <Setter Property="Foreground" Value="#FFFFFF"/>
            </Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>

    <Style x:Key="Pill" TargetType="RadioButton">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Foreground" Value="#9BA1AD"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="RadioButton">
          <Border x:Name="b" Background="Transparent" CornerRadius="7" Padding="12,6"><ContentPresenter HorizontalAlignment="Center"/></Border>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True"><Setter Property="Foreground" Value="#FFFFFF"/></Trigger>
            <Trigger Property="IsChecked" Value="True">
              <Setter TargetName="b" Property="Background" Value="#2B2F38"/>
              <Setter Property="Foreground" Value="#FFFFFF"/>
            </Trigger>
            <Trigger Property="IsEnabled" Value="False"><Setter TargetName="b" Property="Opacity" Value="0.5"/></Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>

    <Style x:Key="Input" TargetType="TextBox">
      <Setter Property="Foreground" Value="#F2F3F5"/>
      <Setter Property="CaretBrush" Value="#F2F3F5"/>
      <Setter Property="FontSize" Value="14"/>
      <Setter Property="Height" Value="40"/>
      <Setter Property="VerticalContentAlignment" Value="Center"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="TextBox">
          <Border x:Name="b" Background="#090A0C" BorderBrush="#24272E" BorderThickness="1" CornerRadius="8" Padding="12,0">
            <ScrollViewer x:Name="PART_ContentHost" VerticalAlignment="Center"/>
          </Border>
          <ControlTemplate.Triggers>
            <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="#8B96FF"/></Trigger>
            <Trigger Property="IsEnabled" Value="False"><Setter TargetName="b" Property="Opacity" Value="0.5"/></Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>

    <Style x:Key="TileBtn" TargetType="Button">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="Button">
          <Border x:Name="card" BorderBrush="#24272E" BorderThickness="1" CornerRadius="14" Padding="16">
            <Border.Background><SolidColorBrush x:Name="cardBrush" Color="#14161A"/></Border.Background>
            <Grid>
              <ContentPresenter VerticalAlignment="Top" HorizontalAlignment="Left"/>
              <TextBlock x:Name="go" Text="&#xE76C;" Style="{StaticResource Ico}" FontSize="12" Foreground="#737986" HorizontalAlignment="Right" VerticalAlignment="Top" Margin="0,11,2,0">
                <TextBlock.RenderTransform><TranslateTransform x:Name="goMove" X="0"/></TextBlock.RenderTransform>
              </TextBlock>
            </Grid>
          </Border>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True">
              <Setter TargetName="card" Property="BorderBrush" Value="#3A3E48"/>
              <Setter TargetName="go" Property="Foreground" Value="#FFFFFF"/>
              <Trigger.EnterActions><BeginStoryboard><Storyboard>
                <ColorAnimation Storyboard.TargetName="cardBrush" Storyboard.TargetProperty="Color" To="#191C21" Duration="0:0:0.12"/>
                <DoubleAnimation Storyboard.TargetName="goMove" Storyboard.TargetProperty="X" To="3" Duration="0:0:0.15"/>
              </Storyboard></BeginStoryboard></Trigger.EnterActions>
              <Trigger.ExitActions><BeginStoryboard><Storyboard>
                <ColorAnimation Storyboard.TargetName="cardBrush" Storyboard.TargetProperty="Color" To="#14161A" Duration="0:0:0.2"/>
                <DoubleAnimation Storyboard.TargetName="goMove" Storyboard.TargetProperty="X" To="0" Duration="0:0:0.2"/>
              </Storyboard></BeginStoryboard></Trigger.ExitActions>
            </Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>

    <Style x:Key="Chrome" TargetType="Button">
      <Setter Property="Foreground" Value="#9BA1AD"/>
      <Setter Property="Width" Value="40"/><Setter Property="Height" Value="32"/>
      <Setter Property="FontFamily" Value="Segoe MDL2 Assets"/><Setter Property="FontSize" Value="10"/>
      <Setter Property="Focusable" Value="False"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="Button">
          <Border x:Name="b" Background="Transparent" CornerRadius="6"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
          <ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#24272E"/></Trigger></ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>

    <!-- ince kaydırma çubuğu -->
    <Style TargetType="ScrollBar">
      <Setter Property="Width" Value="10"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="ScrollBar">
          <Track x:Name="PART_Track" IsDirectionReversed="True">
            <Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType="Thumb">
              <Border x:Name="t" Background="#3A3E48" CornerRadius="3" Margin="3,0,1,0"/>
              <ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="t" Property="Background" Value="#555B67"/></Trigger></ControlTemplate.Triggers>
            </ControlTemplate></Thumb.Template></Thumb></Track.Thumb>
          </Track>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>
  </Window.Resources>

  <Border x:Name="Root" Background="{StaticResource Bg}" CornerRadius="12" BorderBrush="#1D2026" BorderThickness="1" Margin="10">
    <Border.Effect><DropShadowEffect BlurRadius="20" ShadowDepth="0" Opacity="0.6"/></Border.Effect>
    <Grid>
      <!-- sol şerit: logo ve menü. Seçili sayfanın işareti Show-Page ile kayar -->
      <Border x:Name="DragSide" Width="84" HorizontalAlignment="Left" Background="{StaticResource Side}" CornerRadius="11,0,0,11">
        <Grid>
          <Viewbox Width="34" Height="34" VerticalAlignment="Top" Margin="0,22,0,0"><Border CornerRadius="8" Width="32" Height="32">
                <Border.Background><LinearGradientBrush StartPoint="0,0" EndPoint="0,1"><GradientStop Color="#707CFF" Offset="0"/><GradientStop Color="#4A54E1" Offset="1"/></LinearGradientBrush></Border.Background>
                <Canvas>
                  <Path Stroke="#B8C1FF" StrokeThickness="3.1" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round" Data="M21.63,17.09 A7.25,7.25 0 1 1 14.91,10.37"/>
                  <Path Stroke="White" StrokeThickness="3.3" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round" Data="M14.4,17.6 L24.75,7.25 M18.45,7.25 L24.75,7.25 L24.75,13.55"/>
                </Canvas>
              </Border></Viewbox>
          <Grid VerticalAlignment="Top" Margin="0,84,0,0">
            <Grid x:Name="NavMark" Height="62" VerticalAlignment="Top" IsHitTestVisible="False">
              <Grid.RenderTransform><TranslateTransform x:Name="NavMarkMove" Y="0"/></Grid.RenderTransform>
              <Border Width="66" Height="56" CornerRadius="14" Background="#191C21"/>
              <Border Width="3" Height="18" CornerRadius="1.5" Background="#8B96FF" HorizontalAlignment="Left" Margin="9,0,0,0"/>
            </Grid>
            <StackPanel>
              <RadioButton x:Name="NavHome" Style="{StaticResource Nav}" Tag="&#xE80F;" Content="Durum" IsChecked="True"/>
              <RadioButton x:Name="NavSites" Style="{StaticResource Nav}" Tag="&#xE774;" Content="Siteler"/>
              <RadioButton x:Name="NavTest" Style="{StaticResource Nav}" Tag="&#xE9D9;" Content="Test"/>
              <RadioButton x:Name="NavLog"  Style="{StaticResource Nav}" Tag="&#xE8FD;" Content="Günlük"/>
              <RadioButton x:Name="NavSet"  Style="{StaticResource Nav}" Tag="&#xE713;" Content="Ayarlar"/>
              <RadioButton x:Name="NavHelp" Style="{StaticResource Nav}" Tag="&#xE897;" Content="Yardım"/>
            </StackPanel>
          </Grid>
          <TextBlock x:Name="RailVer" Foreground="#4E535D" FontSize="11" HorizontalAlignment="Center" VerticalAlignment="Bottom" Margin="0,0,0,16"/>
        </Grid>
      </Border>

      <!-- üst kenar: pencereyi tutup taşıma alanı ve pencere düğmeleri -->
      <Border x:Name="TitleBar" Height="46" VerticalAlignment="Top" Margin="84,0,0,0" Background="Transparent">
        <DockPanel LastChildFill="False">
          <Button x:Name="CloseBtn" DockPanel.Dock="Right" Style="{StaticResource Chrome}" Margin="0,0,10,0" Content="&#xE8BB;" ToolTip="Kapat"/>
          <Button x:Name="MinBtn" DockPanel.Dock="Right" Style="{StaticResource Chrome}" Content="&#xE921;" ToolTip="Küçült"/>
          <Button x:Name="UpdateBtn" DockPanel.Dock="Right" Visibility="Collapsed" Style="{StaticResource Primary}" Height="30" FontSize="12.5" Padding="12,0" Margin="0,0,8,0" Content="Yeni sürüm var"/>
        </DockPanel>
      </Border>

      <!-- DURUM -->
      <Grid x:Name="PageHome" Margin="116,50,32,26">
        <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition/></Grid.RowDefinitions>
        <!-- büyük durum alanı: rengi ve hareketi Set-State / Set-Orb ayarlar -->
        <Border x:Name="Hero" Height="228" CornerRadius="18" Background="#121418" BorderBrush="#22252B" BorderThickness="1">
          <Grid>
            <Grid.Clip><RectangleGeometry Rect="0,0,790,226" RadiusX="17" RadiusY="17"/></Grid.Clip>
            <Ellipse x:Name="Glow" Width="620" Height="620" HorizontalAlignment="Left" VerticalAlignment="Center" Margin="-196,0,0,0" IsHitTestVisible="False" Opacity="0.16" RenderTransformOrigin="0.5,0.5">
              <Ellipse.RenderTransform><ScaleTransform x:Name="GlowScale" ScaleX="1" ScaleY="1"/></Ellipse.RenderTransform>
              <Ellipse.Fill><RadialGradientBrush><GradientStop x:Name="GlowA" Color="#3A3E48" Offset="0"/><GradientStop x:Name="GlowB" Color="#003A3E48" Offset="1"/></RadialGradientBrush></Ellipse.Fill>
            </Ellipse>
            <Grid Width="164" Height="164" HorizontalAlignment="Left" VerticalAlignment="Top" Margin="32,14,0,0">
              <Ellipse x:Name="Ripple1" Width="112" Height="112" StrokeThickness="1.5" Opacity="0" IsHitTestVisible="False" RenderTransformOrigin="0.5,0.5">
                <Ellipse.RenderTransform><ScaleTransform x:Name="Ripple1Scale" ScaleX="1" ScaleY="1"/></Ellipse.RenderTransform>
              </Ellipse>
              <Ellipse x:Name="Ripple2" Width="112" Height="112" StrokeThickness="1.5" Opacity="0" IsHitTestVisible="False" RenderTransformOrigin="0.5,0.5">
                <Ellipse.RenderTransform><ScaleTransform x:Name="Ripple2Scale" ScaleX="1" ScaleY="1"/></Ellipse.RenderTransform>
              </Ellipse>
              <Ellipse Width="140" Height="140" Stroke="#23262D" StrokeThickness="2" IsHitTestVisible="False"/>
              <Ellipse x:Name="OrbArc" Width="140" Height="140" StrokeThickness="3" StrokeDashArray="30 120" StrokeDashCap="Round" Opacity="0" IsHitTestVisible="False" RenderTransformOrigin="0.5,0.5">
                <Ellipse.RenderTransform><RotateTransform x:Name="OrbSpin" Angle="-90"/></Ellipse.RenderTransform>
              </Ellipse>
              <Button x:Name="PowerBtn" Width="112" Height="112" Style="{StaticResource Orb}" Tag="&#xE7E8;" Content="Başlat"/>
            </Grid>
            <TextBlock x:Name="PowerLabel" Text="Başlat" Width="164" TextAlignment="Center" HorizontalAlignment="Left" VerticalAlignment="Top" Margin="32,184,0,0" Foreground="{StaticResource Text}" FontSize="13.5" FontWeight="SemiBold" IsHitTestVisible="False"/>
            <StackPanel Margin="228,0,24,0" VerticalAlignment="Center">
              <TextBlock x:Name="StateText" Text="Durum okunuyor" Style="{StaticResource H1}" FontSize="38"/>
              <TextBlock x:Name="StateSub" Text="Birkaç saniye sürer." Style="{StaticResource Sub}" FontSize="13.5" LineHeight="20" Margin="0,6,0,0" MaxWidth="400" HorizontalAlignment="Left"/>
              <WrapPanel Margin="0,14,0,0">
                <Border Background="#1A1D22" CornerRadius="8" Padding="10,6" Margin="0,4,8,0"><StackPanel Orientation="Horizontal"><TextBlock Text="Yöntem" Style="{StaticResource FactName}"/><TextBlock x:Name="ModeVal" Text="-" Style="{StaticResource FactVal}" FontSize="12.5" Margin="8,0,0,0"/></StackPanel></Border>
                <Border Background="#1A1D22" CornerRadius="8" Padding="10,6" Margin="0,4,8,0"><StackPanel Orientation="Horizontal"><TextBlock Text="DNS" Style="{StaticResource FactName}"/><TextBlock x:Name="DnsVal" Text="-" Style="{StaticResource FactVal}" FontSize="12.5" Margin="8,0,0,0"/></StackPanel></Border>
                <Border Background="#1A1D22" CornerRadius="8" Padding="10,6" Margin="0,4,0,0"><StackPanel Orientation="Horizontal"><TextBlock Text="Discord köprüsü" Style="{StaticResource FactName}"/><TextBlock x:Name="BridgeVal" Text="-" Style="{StaticResource FactVal}" FontSize="12.5" Margin="8,0,0,0"/></StackPanel></Border>
              </WrapPanel>
            </StackPanel>
            <Button x:Name="InstallBtn" Style="{StaticResource Primary}" Height="42" MinWidth="112" HorizontalAlignment="Right" VerticalAlignment="Top" Margin="0,22,22,0" Content="Kur"/>
          </Grid>
        </Border>

        <Border x:Name="ProblemBox" Grid.Row="1" Visibility="Collapsed" Background="#33191E" BorderBrush="#57262F" BorderThickness="1" CornerRadius="12" Padding="16,10" Margin="0,12,0,0">
          <DockPanel>
            <TextBlock Text="&#xE7BA;" Style="{StaticResource Ico}" FontSize="16" Foreground="#FFA3A8" Margin="0,0,12,0"/>
            <Button x:Name="ProblemBtn" DockPanel.Dock="Right" Style="{StaticResource Btn}" Height="34" Padding="14,0" Margin="14,0,0,0" VerticalAlignment="Center" Background="#57262F" Content="Onar"/>
            <TextBlock x:Name="ProblemText" Foreground="#FFD9DC" FontSize="13" TextWrapping="Wrap" LineHeight="19" VerticalAlignment="Center"/>
          </DockPanel>
        </Border>

        <Grid Grid.Row="2" Margin="0,18,0,0">
          <Grid x:Name="Facts">
            <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
            <TextBlock Text="Neler açılsın?" Style="{StaticResource FactName}" Margin="2,0,0,10"/>
            <!-- servis kutuları: alttaki çizgi canlıyken yeşildir ve üzerinde noktalar akar (Update-Map) -->
            <Grid x:Name="Tiles" Grid.Row="1" Height="140">
              <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="12"/><ColumnDefinition/><ColumnDefinition Width="12"/><ColumnDefinition/><ColumnDefinition Width="12"/><ColumnDefinition/></Grid.ColumnDefinitions>
              <Grid Grid.Column="0">
                <ToggleButton x:Name="CbDiscord" Style="{StaticResource Tile}" IsChecked="True" AutomationProperties.Name="Discord">
                  <StackPanel>
                    <Border Width="34" Height="34" CornerRadius="10" Background="#5865F2" HorizontalAlignment="Left"><TextBlock Text="D" FontFamily="Bahnschrift, Segoe UI" FontWeight="Bold" FontSize="17" Foreground="#FFFFFF" HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
                    <TextBlock Text="Discord" Style="{StaticResource H2}" Margin="0,14,0,0"/>
                    <TextBlock x:Name="SubDiscord" Text="Mesaj ve ses" Style="{StaticResource FactName}" Margin="0,3,0,0" Width="154" TextTrimming="CharacterEllipsis"/>
                  </StackPanel>
                </ToggleButton>
                <Path x:Name="RouteDiscord" Stroke="#2A2D35" StrokeThickness="3" Margin="17,0,0,15" HorizontalAlignment="Left" VerticalAlignment="Bottom" IsHitTestVisible="False" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeDashCap="Round" Data="M1.5,1.5 L154,1.5"/>
                <Path x:Name="FlowDiscord" Visibility="Collapsed" Stroke="#FFFFFF" Opacity="0.85" StrokeThickness="1.6" StrokeDashArray="0.1 9" Margin="17,0,0,15" HorizontalAlignment="Left" VerticalAlignment="Bottom" IsHitTestVisible="False" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeDashCap="Round" Data="M1.5,1.5 L154,1.5"/>
              </Grid>
              <Grid Grid.Column="2">
                <ToggleButton x:Name="CbRoblox" Style="{StaticResource Tile}" IsChecked="True" AutomationProperties.Name="Roblox">
                  <StackPanel>
                    <Border Width="34" Height="34" CornerRadius="10" Background="#E8EAEE" HorizontalAlignment="Left"><TextBlock Text="R" FontFamily="Bahnschrift, Segoe UI" FontWeight="Bold" FontSize="17" Foreground="#15171B" HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
                    <TextBlock Text="Roblox" Style="{StaticResource H2}" Margin="0,14,0,0"/>
                    <TextBlock x:Name="SubRoblox" Text="Giriş ve oyun" Style="{StaticResource FactName}" Margin="0,3,0,0" Width="154" TextTrimming="CharacterEllipsis"/>
                  </StackPanel>
                </ToggleButton>
                <Path x:Name="RouteRoblox" Stroke="#2A2D35" StrokeThickness="3" Margin="17,0,0,15" HorizontalAlignment="Left" VerticalAlignment="Bottom" IsHitTestVisible="False" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeDashCap="Round" Data="M1.5,1.5 L154,1.5"/>
                <Path x:Name="FlowRoblox" Visibility="Collapsed" Stroke="#FFFFFF" Opacity="0.85" StrokeThickness="1.6" StrokeDashArray="0.1 9" Margin="17,0,0,15" HorizontalAlignment="Left" VerticalAlignment="Bottom" IsHitTestVisible="False" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeDashCap="Round" Data="M1.5,1.5 L154,1.5"/>
              </Grid>
              <Grid Grid.Column="4">
                <ToggleButton x:Name="CbWattpad" Style="{StaticResource Tile}" IsChecked="False" AutomationProperties.Name="Wattpad">
                  <StackPanel>
                    <Border Width="34" Height="34" CornerRadius="10" Background="#FF6122" HorizontalAlignment="Left"><TextBlock Text="W" FontFamily="Bahnschrift, Segoe UI" FontWeight="Bold" FontSize="17" Foreground="#FFFFFF" HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
                    <TextBlock Text="Wattpad" Style="{StaticResource H2}" Margin="0,14,0,0"/>
                    <TextBlock x:Name="SubWattpad" Text="Hikâye ve kapak" Style="{StaticResource FactName}" Margin="0,3,0,0" Width="154" TextTrimming="CharacterEllipsis"/>
                  </StackPanel>
                </ToggleButton>
                <Path x:Name="RouteWattpad" Stroke="#2A2D35" StrokeThickness="3" Margin="17,0,0,15" HorizontalAlignment="Left" VerticalAlignment="Bottom" IsHitTestVisible="False" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeDashCap="Round" Data="M1.5,1.5 L154,1.5"/>
                <Path x:Name="FlowWattpad" Visibility="Collapsed" Stroke="#FFFFFF" Opacity="0.85" StrokeThickness="1.6" StrokeDashArray="0.1 9" Margin="17,0,0,15" HorizontalAlignment="Left" VerticalAlignment="Bottom" IsHitTestVisible="False" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeDashCap="Round" Data="M1.5,1.5 L154,1.5"/>
              </Grid>
              <Grid Grid.Column="6">
                <Button x:Name="SitesCard" Style="{StaticResource TileBtn}" AutomationProperties.Name="Sitelerim">
                  <StackPanel>
                    <Border Width="34" Height="34" CornerRadius="10" Background="#23262D" HorizontalAlignment="Left"><TextBlock Text="&#xE774;" Style="{StaticResource Ico}" FontSize="16" Foreground="#F2F3F5" HorizontalAlignment="Center"/></Border>
                    <TextBlock Text="Sitelerim" Style="{StaticResource H2}" Margin="0,14,0,0"/>
                    <TextBlock x:Name="SubSites" Text="Site ekle" Style="{StaticResource FactName}" Margin="0,3,0,0" Width="154" TextTrimming="CharacterEllipsis"/>
                  </StackPanel>
                </Button>
                <Path x:Name="RouteSites" Stroke="#2A2D35" StrokeThickness="3" Margin="17,0,0,15" HorizontalAlignment="Left" VerticalAlignment="Bottom" IsHitTestVisible="False" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeDashCap="Round" Data="M1.5,1.5 L154,1.5"/>
                <Path x:Name="FlowSites" Visibility="Collapsed" Stroke="#FFFFFF" Opacity="0.85" StrokeThickness="1.6" StrokeDashArray="0.1 9" Margin="17,0,0,15" HorizontalAlignment="Left" VerticalAlignment="Bottom" IsHitTestVisible="False" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeDashCap="Round" Data="M1.5,1.5 L154,1.5"/>
              </Grid>
            </Grid>
            <!-- alt bölüm: son olaylar ve açılış seçimi. Yer daralırsa eski olaylar kırpılır. -->
            <Grid x:Name="FootBar" Grid.Row="2" Grid.RowSpan="2" Margin="0,18,0,0">
              <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition/></Grid.RowDefinitions>
              <DockPanel LastChildFill="False">
                <TextBlock Text="Son olaylar" Style="{StaticResource FactName}" VerticalAlignment="Center" Margin="2,0,0,0"/>
                <Border DockPanel.Dock="Right" Background="{StaticResource Side}" BorderBrush="#1D2026" BorderThickness="1" CornerRadius="10" Padding="3">
                  <StackPanel x:Name="StartupPanel" Orientation="Horizontal">
                    <RadioButton x:Name="StartAuto" Style="{StaticResource Pill}" GroupName="startup" IsChecked="True" Content="Kendisi başlasın"/>
                    <RadioButton x:Name="StartManual" Style="{StaticResource Pill}" GroupName="startup" Content="Ben başlatırım"/>
                  </StackPanel>
                </Border>
                <TextBlock DockPanel.Dock="Right" Text="Bilgisayar açılınca" Style="{StaticResource FactName}" VerticalAlignment="Center" Margin="0,0,12,0"/>
              </DockPanel>
              <StackPanel Grid.Row="1" Margin="2,6,0,0" ClipToBounds="True">
                <DockPanel x:Name="LastRow" Height="24">
                  <Ellipse x:Name="LastDot" Width="6" Height="6" Fill="#3A3E48" VerticalAlignment="Center" Margin="2,1,12,0"/>
                  <TextBlock x:Name="LastVal" Text="-" Foreground="#E4E6EA" FontSize="12.5" TextTrimming="CharacterEllipsis" VerticalAlignment="Center"/>
                </DockPanel>
                <StackPanel x:Name="LastOld"/>
              </StackPanel>
            </Grid>
          </Grid>
          <Border x:Name="WorkBox" Visibility="Collapsed" Background="{StaticResource Side}" BorderBrush="#1D2026" BorderThickness="1" CornerRadius="14" Padding="20,16,12,16">
            <DockPanel>
              <Button x:Name="BackBtn" DockPanel.Dock="Bottom" Style="{StaticResource Btn}" HorizontalAlignment="Left" Margin="0,12,0,0" Content="Geri dön"/>
              <ScrollViewer x:Name="WorkScroll" VerticalScrollBarVisibility="Auto" Focusable="False"><StackPanel x:Name="WorkList" Margin="0,0,8,0"/></ScrollViewer>
            </DockPanel>
          </Border>
        </Grid>
      </Grid>

      <!-- SİTELER -->
      <Grid x:Name="PageSites" Margin="116,50,32,26" Visibility="Collapsed">
        <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
        <StackPanel Margin="0,0,0,16">
          <TextBlock Text="Sitelerim" Style="{StaticResource H1}"/>
          <TextBlock Style="{StaticResource Sub}" Margin="0,4,0,0" Text="Açılmayan bir sitenin adresini yaz. Denetle, sitenin neden açılmadığını ve EMYDPI'nin açıp açamayacağını söyler."/>
        </StackPanel>
        <Grid Grid.Row="1">
          <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
          <TextBox x:Name="SiteBox" Style="{StaticResource Input}" MaxLength="253" AutomationProperties.Name="Site adresi"/>
          <TextBlock x:Name="SiteHint" Text="ornek.com" Foreground="#5F6570" FontSize="14" Margin="14,0,0,0" VerticalAlignment="Center" IsHitTestVisible="False"/>
          <Button x:Name="SiteCheckBtn" Grid.Column="1" Style="{StaticResource Btn}" Margin="10,0,0,0" Content="Denetle"/>
          <Button x:Name="SiteAddBtn" Grid.Column="2" Style="{StaticResource Primary}" Margin="10,0,0,0" Content="Ekle"/>
        </Grid>
        <Border x:Name="SiteResult" Grid.Row="2" Visibility="Collapsed" Background="{StaticResource Side}" CornerRadius="10" Padding="18,14,10,14" Margin="0,14,0,0" MaxHeight="170">
          <ScrollViewer x:Name="SiteScroll" VerticalScrollBarVisibility="Auto" Focusable="False"><StackPanel x:Name="SiteOut" Margin="0,0,8,0"/></ScrollViewer>
        </Border>
        <ScrollViewer Grid.Row="3" VerticalScrollBarVisibility="Auto" Focusable="False" Margin="0,10,0,0">
          <StackPanel>
            <StackPanel x:Name="SiteList"/>
            <TextBlock x:Name="SiteEmpty" Style="{StaticResource Sub}" Margin="0,18,0,0" Text="Henüz site eklemedin."/>
          </StackPanel>
        </ScrollViewer>
        <TextBlock Grid.Row="4" Style="{StaticResource Sub}" Margin="0,12,0,0" Text="EMYDPI yalnızca adına göre engellenen siteleri açabilir. Adresi (IP) engellenen sitelerde ve oyunların kendi bağlantılarında işe yaramaz. Tarayıcında Güvenli DNS açıksa sitenin alt adresleri açılmayabilir."/>
      </Grid>

      <!-- BAĞLANTI TESTİ -->
      <Grid x:Name="PageTest" Margin="116,50,32,26" Visibility="Collapsed">
        <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
        <Grid Margin="0,0,0,18">
          <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
          <StackPanel Margin="0,0,24,0">
            <TextBlock Text="Hattında ne çalışıyor?" Style="{StaticResource H1}"/>
            <TextBlock Style="{StaticResource Sub}" Margin="0,4,0,0" Text="Tüm yöntemleri dener, en uygun olanı seçip kaydeder. 10-15 saniye sürer."/>
          </StackPanel>
          <Button x:Name="TestBtn" Grid.Column="1" Style="{StaticResource Primary}" Height="44" VerticalAlignment="Top" Margin="0,4,0,0" Content="Testi başlat"/>
        </Grid>
        <Border Grid.Row="1" Background="{StaticResource Side}" CornerRadius="10" Padding="20,16,10,16">
          <ScrollViewer x:Name="TestScroll" VerticalScrollBarVisibility="Auto" Focusable="False">
            <StackPanel x:Name="TestList" Margin="0,0,10,0">
              <TextBlock Style="{StaticResource Sub}" Text="Seçtiğin servis açılmıyorsa, yavaşsa ya da operatör değiştirdiysen testi başlat. Sonuçlar burada görünür."/>
            </StackPanel>
          </ScrollViewer>
        </Border>
        <DockPanel Grid.Row="2" Margin="0,16,0,0">
          <Button x:Name="CopyBtn"  Style="{StaticResource Btn}" IsEnabled="False" Content="Raporu kopyala"/>
          <Button x:Name="IssueBtn" Style="{StaticResource Btn}" IsEnabled="False" Margin="10,0,0,0" Content="Sorunu bize bildir"/>
          <Button x:Name="DiscordLogBtn" Style="{StaticResource Btn}" Margin="10,0,16,0" Content="Discord tanısı"/>
          <TextBlock x:Name="TestHint" Style="{StaticResource Sub}" VerticalAlignment="Center" Text="Discord takıldıysa tanı, son 5 dakikayı özetler."/>
        </DockPanel>
      </Grid>

      <!-- GÜNLÜK -->
      <Grid x:Name="PageLog" Margin="116,50,32,26" Visibility="Collapsed">
        <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition/></Grid.RowDefinitions>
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
        <Border Grid.Row="1" Background="{StaticResource Side}" CornerRadius="10" Padding="20,16,10,16">
          <ScrollViewer x:Name="LogScroll" VerticalScrollBarVisibility="Auto" Focusable="False"><StackPanel x:Name="LogList" Margin="0,0,10,0"/></ScrollViewer>
        </Border>
      </Grid>

      <!-- AYARLAR -->
      <Grid x:Name="PageSet" Margin="116,50,32,26" Visibility="Collapsed">
        <Grid.ColumnDefinitions><ColumnDefinition Width="164"/><ColumnDefinition Width="32"/><ColumnDefinition/></Grid.ColumnDefinitions>
        <Grid.RowDefinitions><RowDefinition/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
        <StackPanel>
          <RadioButton x:Name="TabGeneral" Style="{StaticResource Tab}" Content="Genel" IsChecked="True"/>
          <RadioButton x:Name="TabDns" Style="{StaticResource Tab}" Content="DNS"/>
          <RadioButton x:Name="TabMode" Style="{StaticResource Tab}" Content="Yöntem"/>
          <RadioButton x:Name="TabCare" Style="{StaticResource Tab}" Content="Bakım"/>
          <RadioButton x:Name="TabTouch" Style="{StaticResource Tab}" Content="Değişiklikler"/>
        </StackPanel>
        <TextBlock x:Name="VerText" Grid.Row="1" Foreground="#7A808C" FontSize="12.5" VerticalAlignment="Center" Margin="14,16,0,0"/>

        <ScrollViewer x:Name="SetGeneral" Grid.Column="2" VerticalScrollBarVisibility="Auto" Focusable="False">
          <StackPanel Margin="0,-12,0,0">
              <ToggleButton x:Name="SwBridge" Style="{StaticResource SwitchRow}" IsChecked="True" AutomationProperties.Name="Discord güncelleme köprüsü">
                <StackPanel MaxWidth="500" HorizontalAlignment="Left"><TextBlock Text="Discord güncelleme köprüsü" Style="{StaticResource H2}"/><TextBlock Text="Güncelleyiciyi bu bilgisayar üzerinden TLS 1.3 ile bağlar. Discord güncellemede takılıyorsa açık kalsın." Style="{StaticResource Sub}" Margin="0,2,0,0"/></StackPanel>
              </ToggleButton>
              <ToggleButton x:Name="SwTray" Style="{StaticResource SwitchRow}" IsChecked="True" AutomationProperties.Name="Bildirim alanı simgesi">
                <StackPanel MaxWidth="500" HorizontalAlignment="Left"><TextBlock Text="Bildirim alanı simgesi" Style="{StaticResource H2}"/><TextBlock Text="Oturum açılınca simge başlar. Kapatsan da bağlantı arka planda çalışır." Style="{StaticResource Sub}" Margin="0,2,0,0"/></StackPanel>
              </ToggleButton>
              <ToggleButton x:Name="SwLog" Style="{StaticResource SwitchRow}" IsChecked="False" AutomationProperties.Name="Günlüğe yalnızca sorunları yaz">
                <StackPanel MaxWidth="500" HorizontalAlignment="Left"><TextBlock Text="Günlüğe yalnızca sorunları yaz" Style="{StaticResource H2}"/><TextBlock Text="Başarılı bağlantılar kaydedilmez. Sorun bildireceksen kapalı tut." Style="{StaticResource Sub}" Margin="0,2,0,0"/></StackPanel>
              </ToggleButton>
          </StackPanel>
        </ScrollViewer>

        <ScrollViewer x:Name="SetDns" Grid.Column="2" VerticalScrollBarVisibility="Auto" Focusable="False" Visibility="Collapsed">
          <StackPanel Margin="0,4,0,0">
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

        <DockPanel x:Name="SetMode" Grid.Column="2" Margin="0,4,0,0" Visibility="Collapsed">
          <TextBlock DockPanel.Dock="Top" Text="Bağlantı yöntemi" Style="{StaticResource H2}"/>
          <TextBlock DockPanel.Dock="Top" Style="{StaticResource Sub}" Margin="0,2,0,10" Text="Otomatik'te bırak. Elle seçim sadece sorun giderirken gerekir."/>
          <ScrollViewer VerticalScrollBarVisibility="Auto" Focusable="False"><StackPanel x:Name="ModePanel" Margin="-10,0,8,0"/></ScrollViewer>
        </DockPanel>

        <ScrollViewer x:Name="SetCare" Grid.Column="2" VerticalScrollBarVisibility="Auto" Focusable="False" Visibility="Collapsed">
          <StackPanel Margin="0,-10,0,0">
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

        <ScrollViewer x:Name="SetTouch" Grid.Column="2" VerticalScrollBarVisibility="Auto" Focusable="False" Visibility="Collapsed">
          <StackPanel Margin="0,4,0,0">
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

      <!-- YARDIM -->
      <Grid x:Name="PageHelp" Margin="116,50,32,26" Visibility="Collapsed">
        <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition/></Grid.RowDefinitions>
        <DockPanel Margin="0,0,0,10" LastChildFill="False">
          <TextBlock Text="Ne sorun yaşıyorsun?" Style="{StaticResource H1}" VerticalAlignment="Center"/>
          <Button x:Name="AskBtn" DockPanel.Dock="Right" Style="{StaticResource Btn}" Margin="10,0,0,0" Content="Soru sor veya sorun bildir"/>
          <Button x:Name="RepoBtn" DockPanel.Dock="Right" Style="{StaticResource Btn}" Content="GitHub sayfası"/>
        </DockPanel>
        <ScrollViewer Grid.Row="1" VerticalScrollBarVisibility="Auto" Focusable="False"><StackPanel x:Name="HelpList"/></ScrollViewer>
      </Grid>

      <!-- uyarı penceresi -->
      <Border x:Name="Dialog" Visibility="Collapsed" Background="#D0060709" CornerRadius="11">
        <Border Background="#17191E" BorderBrush="#2E323B" BorderThickness="1" CornerRadius="12" Width="480" Padding="28,26" VerticalAlignment="Center" HorizontalAlignment="Center">
          <StackPanel>
            <TextBlock x:Name="DlgTitle" Style="{StaticResource H1}" FontSize="21" TextWrapping="Wrap"/>
            <ScrollViewer MaxHeight="285" VerticalScrollBarVisibility="Auto" Margin="0,10,0,22">
              <TextBlock x:Name="DlgText" Foreground="#C9CDD6" FontSize="13.5" LineHeight="20" TextWrapping="Wrap"/>
            </ScrollViewer>
            <StackPanel x:Name="DlgButtons" Orientation="Horizontal" HorizontalAlignment="Right"/>
          </StackPanel>
        </Border>
      </Border>
    </Grid>
  </Border>
</Window>
'@

$win = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
try { $win.Icon = [Windows.Media.Imaging.BitmapFrame]::Create([Uri](Join-Path $PSScriptRoot 'emydpi.ico')) } catch { }
$ui = @{}
$xaml.SelectNodes('//*[@*[local-name()="Name"]]') | ForEach-Object {
    $n = $_.Attributes | Where-Object { $_.LocalName -eq 'Name' -and $_.Prefix -eq 'x' } | Select-Object -First 1
    if ($n) { $ui[$n.Value] = $win.FindName($n.Value) }
}
$xaml = $null
$ui.VerText.Text = "Sürüm $Version"
$ui.RailVer.Text = $Version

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
# Çalışan servisin çizgisi üzerinde akan noktalar
function Set-Flow([string]$name, [bool]$on) {
    $p = $ui["Flow$name"]
    $prop = [Windows.Shapes.Shape]::StrokeDashOffsetProperty
    if ($on -and $script:motion) {
        if ($p.Visibility -ne 'Visible') { $p.Visibility = 'Visible'; $p.BeginAnimation($prop, (New-Anim 0 -9.1 1100 -Forever)) }
    } elseif ($p.Visibility -eq 'Visible') { $p.BeginAnimation($prop, $null); $p.Visibility = 'Collapsed' }
}

# Güç düğmesinin rengi: düğme, çevresindeki halka, dalgalar ve arkadaki ışık aynı tonu kullanır.
$Tones = @{
    on   = @{ Fill = '#2FCB7C'; Tone = '#2FCB7C'; Icon = '#04180E'; Glow = 0.30 }     # çalışıyor
    cta  = @{ Fill = '#6270F5'; Tone = '#6270F5'; Icon = '#FFFFFF'; Glow = 0.26 }     # kurulmayı bekliyor
    warn = @{ Fill = '#22252B'; Tone = '#F2B544'; Icon = '#F2B544'; Glow = 0.18 }     # durduruldu, onarım gerekli
    bad  = @{ Fill = '#22252B'; Tone = '#FF6B73'; Icon = '#FF8086'; Glow = 0.20 }
    off  = @{ Fill = '#22252B'; Tone = '#3A3E48'; Icon = '#F2F3F5'; Glow = 0.14 }
}
$script:orbFill = New-Object Windows.Media.SolidColorBrush ([Windows.Media.ColorConverter]::ConvertFromString('#22252B'))
$script:toneBrush = New-Object Windows.Media.SolidColorBrush ([Windows.Media.ColorConverter]::ConvertFromString('#3A3E48'))
$ui.PowerBtn.Background = $script:orbFill
foreach ($n in 'Ripple1', 'Ripple2', 'OrbArc') { $ui[$n].Stroke = $script:toneBrush }
$script:tone = ''
function Set-Tone([string]$key) {
    if ($key -eq $script:tone) { return }
    $script:tone = $key
    $t = $Tones[$key]
    $color = [Windows.Media.SolidColorBrush]::ColorProperty
    Set-Color $script:orbFill $color $t.Fill
    Set-Color $script:toneBrush $color $t.Tone
    Set-Color $ui.GlowA ([Windows.Media.GradientStop]::ColorProperty) $t.Tone
    Set-Color $ui.GlowB ([Windows.Media.GradientStop]::ColorProperty) ('#00' + $t.Tone.Substring(1))
    $ui.PowerBtn.Foreground = Brush $t.Icon
    Move-To $ui.Glow ([Windows.UIElement]::OpacityProperty) $t.Glow 450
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
    $ui.GlowScale.BeginAnimation($x, $null); $ui.GlowScale.BeginAnimation($y, $null)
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
        $ui.GlowScale.BeginAnimation($x, (New-Anim 1 1.1 3600 -Forever -Back))
        $ui.GlowScale.BeginAnimation($y, (New-Anim 1 1.1 3600 -Forever -Back))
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
    '+' = @{ I = 0xE73E; C = '#4ADE94'; T = '#E4E6EA' }
    '!' = @{ I = 0xE7BA; C = '#FF8086'; T = '#FFC9CC' }
    'i' = @{ I = 0xE946; C = '#7A808C'; T = '#B4B9C3' }
}
function Add-Row($panel, $scroll, [string]$line, [string]$time, [switch]$Split) {
    $t = $line.Trim()
    if (-not $t -or $t.StartsWith('SONUC:')) { return }      # SONUC: site denetiminin arayüze verdiği kod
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
            $c.Text = $time; $c.Width = 66; $c.FontSize = 12.5; $c.Foreground = Brush '#7A808C'; $c.VerticalAlignment = 'Top'; $c.Margin = '0,1,0,0'
            $null = $g.Children.Add($c)
        }
        $ic = New-Object Windows.Controls.TextBlock
        $ic.Text = Icon $k.I; $ic.FontFamily = 'Segoe MDL2 Assets'; $ic.FontSize = 13; $ic.Width = 26; $ic.Foreground = Brush $k.C; $ic.VerticalAlignment = 'Top'; $ic.Margin = '0,3,0,0'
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
                   'SwBridge', 'SwTray', 'SwLog', 'FixDiscordBtn', 'ClearLogBtn', 'ResetSetBtn', 'BackBtn', 'StartupPanel', 'ProblemBtn',
                   'SiteBox', 'SiteCheckBtn', 'SiteAddBtn', 'SiteList', 'RepairBtn', 'RestoreBtn', 'UpdateBtn') { $ui[$b].IsEnabled = -not $busy }
    $win.Cursor = $(if ($busy) { [Windows.Input.Cursors]::AppStarting } else { $null })
    if ($busy) { $ui.ApplyBtn.IsEnabled = $false; $ui.PowerLabel.Text = 'İşlem sürüyor'; Set-Orb } else { Update-Buttons }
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
    $a = New-Object Windows.Controls.TextBlock; $a.Text = $name; $a.FontWeight = 'SemiBold'; $a.FontSize = 13.5; $a.Foreground = Brush '#F2F3F5'
    if ($width) { $a.Width = $width } else { $a.Margin = '0,0,12,0' }
    $b = New-Object Windows.Controls.TextBlock; $b.Text = $desc; $b.FontSize = 13; $b.Foreground = Brush '#9BA1AD'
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
        startup   = $(if ($ui.StartManual.IsChecked) { 'manual' } else { 'auto' })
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
    try { return [version]([string]$s.installed) -lt [version]"$Version.0" } catch { return $false }
}
function Get-Sites { $s = $script:status; if ($s) { @($s.sites | Where-Object { $_ -and $_.name }) } else { @() } }

# Servis çizgisi: yeşil = çalışıyor, kesik sarı = seçildi ama uygulanmadı, sönük = kapalı.
function Set-Route([string]$name, [string]$state) {
    $p = $ui["Route$name"]
    $p.Stroke = Brush $(switch ($state) { 'live' { '#2FCB7C' } 'pending' { '#F2B544' } default { '#2A2D35' } })
    $dash = New-Object Windows.Media.DoubleCollection
    if ($state -eq 'pending') { $dash.Add(0.1); $dash.Add(2.4) }
    $p.StrokeDashArray = $dash
}
function Update-Map {
    $s = $script:status
    $inst = Is-Installed; $on = $inst -and $s.proxy
    foreach ($n in 'Discord', 'Roblox', 'Wattpad') {
        $want = [bool]$ui["Cb$n"].IsChecked
        $have = $inst -and (@($s.services) -contains $n)
        Set-Route $n $(if ($want -ne $have) { 'pending' } elseif ($have -and $on) { 'live' } else { 'off' })
        Set-Flow $n ($want -and $have -and $on)
    }
    $sitesOn = $on -and @(Get-Sites | Where-Object { $_.on }).Count -gt 0
    Set-Route 'Sites' $(if ($sitesOn) { 'live' } else { 'off' })
    Set-Flow 'Sites' $sitesOn
    Set-Orb
}

function Update-Buttons {
    if ($script:busy) { return }
    $s = $script:status
    if (-not $s) { return }
    Update-Map
    $inst = Is-Installed
    $startup = $(if ($ui.StartManual.IsChecked) { 'manual' } else { 'auto' })
    $changed = $inst -and (((@($s.services) -join ',') -ne (@(Get-Selected) -join ',')) -or ([string]$s.startup -ne $startup))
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
    if ($script:motion -and $ui.StateText.Text -ne $title) { Show-In $ui.StateText }
    $ui.StateText.Text = $title
    $ui.StateSub.Text = $sub
}

function Show-Status($s) {
    $script:status = $s
    if (Test-Path -LiteralPath (Join-Path $ServiceDir 'emy-service.exe')) { $script:LogFile = Join-Path $ServiceDir 'Data\emydpi.log' }
    $siteCount = @(Get-Sites | Where-Object { $_.on }).Count
    $names = (@(@($s.services) + $(if ($siteCount) { "$siteCount site" })) -join ', ') -replace ', ([^,]+)$', ' ve $1'
    if ((Is-Installed) -and (Needs-Update)) {
        Set-State $(if ($s.proxy) { 'on' } else { 'off' }) 'Güncelleme hazır' "Kurulu sürüm $(([string]$s.installed) -replace '\.0$', ''). $Version sürümüne geçmek için Güncelle'ye bas. Ayarların korunur."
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
        if ($s.startup -eq 'manual') { $ui.StartManual.IsChecked = $true } else { $ui.StartAuto.IsChecked = $true }
        # İlk açılışta bölümler sırayla belirir.
        $d = 40
        foreach ($el in @($ui.Hero, $ui.CbDiscord.Parent, $ui.CbRoblox.Parent, $ui.CbWattpad.Parent, $ui.SitesCard.Parent, $ui.FootBar)) { Show-In $el -Delay $d; $d += 70 }
    }
    Update-Sites
    Update-Touch
    $script:lastStamp = $null
    Update-Last
    Update-Buttons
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
        $ui["Sub$n"].Text = $(if ($live) { $notes[$n] } else { $ServiceSubs[$n] })
        $ui["Sub$n"].Foreground = Brush $(if (-not $live) { '#9BA1AD' } elseif ($notes[$n].StartsWith('Bağlı')) { '#4ADE94' } else { '#FF8086' })
    }
    foreach ($row in $ui.SiteList.Children) {
        $name = [string]$row.Tag
        $note = ''
        foreach ($k in $notes.Keys) { if ($k -eq "site:$name" -or $k.EndsWith(".$name")) { $note = $notes[$k] } }
        $label = $row.Children[0].Content.Children[1]
        $isOn = [bool]$row.Children[0].IsChecked
        $label.Text = $(if (-not $isOn) { 'Kapalı' } elseif (-not $on) { 'EMYDPI çalışınca açılır' } elseif ($note) { $note } else { 'Açık · henüz bağlantı görülmedi' })
        $label.Foreground = Brush $(if ($isOn -and $on -and $note.StartsWith('Bağlı')) { '#4ADE94' } elseif ($isOn -and $on -and $note) { '#FF8086' } else { '#9BA1AD' })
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
        [Windows.Controls.Grid]::SetColumn($rm, 1)
        $null = $row.Children.Add($sw); $null = $row.Children.Add($rm)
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
        @('Program klasörü', $(if ($s.taskexists) { $ServiceDir } else { 'Yok.' }), [bool]$s.taskexists)
    )
    if ($s.hostsstale) { $rows += , @('Silinemeyen kayıtlar', "hosts dosyasında eski satırlar kaldı: $($s.hostsstale)", $true) }
    foreach ($r in $rows) {
        $g = New-Object Windows.Controls.Grid; $g.Margin = '0,9,0,0'
        $c1 = New-Object Windows.Controls.ColumnDefinition; $c1.Width = [Windows.GridLength]::new(176)
        $g.ColumnDefinitions.Add($c1); $g.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition))
        $a = New-Object Windows.Controls.TextBlock; $a.Text = $r[0]; $a.FontSize = 13.5; $a.FontWeight = 'SemiBold'
        $a.Foreground = Brush $(if ($r[0] -eq 'Silinemeyen kayıtlar') { '#FF8086' } elseif ($r[2]) { '#F2F3F5' } else { '#7A808C' })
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
    $was = $ui.LastVal.Text
    if ($l.Count) { $x = $l[-1]; $ui.LastVal.Text = "$($x.T.Substring(0,5))  " + $x.L.Substring(4) } else { $ui.LastVal.Text = 'Henüz kayıt yok' }
    if ($ui.LastOld) {
        # Yeni olay yukarıdan girer, önceki iki olay sönük renkte altında kalır.
        $dots = @{ '+' = '#2FCB7C'; '!' = '#FF6B73'; 'i' = '#555B67' }
        $ui.LastDot.Fill = Brush $(if ($l.Count) { $dots[[string]$l[-1].L[1]] } else { '#3A3E48' })
        $ui.LastOld.Children.Clear()
        for ($n = $l.Count - 2; $n -ge 0 -and $n -ge $l.Count - 3; $n--) {
            $row = New-Object Windows.Controls.DockPanel; $row.Height = 24
            $dot = New-Object Windows.Shapes.Ellipse; $dot.Width = 6; $dot.Height = 6; $dot.Margin = '2,1,12,0'; $dot.VerticalAlignment = 'Center'
            $dot.Fill = Brush $dots[[string]$l[$n].L[1]]; $dot.Opacity = 0.6
            $t = New-Object Windows.Controls.TextBlock; $t.Text = "$($l[$n].T.Substring(0,5))  " + $l[$n].L.Substring(4)
            $t.FontSize = 12.5; $t.Foreground = Brush '#7A808C'; $t.TextTrimming = 'CharacterEllipsis'; $t.VerticalAlignment = 'Center'
            $null = $row.Children.Add($dot); $null = $row.Children.Add($t)
            $null = $ui.LastOld.Children.Add($row)
        }
        if ($was -ne '-' -and $was -ne $ui.LastVal.Text) { Show-In $ui.LastRow }
    }
    Update-Notes
}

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
}

$script:installFlag = '-NoPrompt'
function Start-Install {
    Go 'NavHome'
    Show-Work $true
    $set = Get-Settings
    $opts = "-Mode $($set.mode) -Dns $($set.dnspref) -Bridge $($set.bridgeset) -Tray $($set.tray) -LogLevel $($set.loglevel) -Startup $($set.startup)"
    # Yalnızca simge veya günlük ayarı değiştiyse Discord'u kapatıp açma.
    $changed = @(Get-ChangedSettings)
    if ((Is-Installed) -and $changed.Count -and -not @($changed | Where-Object { $_ -notin 'tray', 'loglevel', 'startup' }).Count -and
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
$Pages = @{ NavHome = 'PageHome'; NavSites = 'PageSites'; NavTest = 'PageTest'; NavLog = 'PageLog'; NavSet = 'PageSet'; NavHelp = 'PageHelp' }
$NavOrder = 'NavHome', 'NavSites', 'NavTest', 'NavLog', 'NavSet', 'NavHelp'
function Show-Page([string]$nav) {
    foreach ($k in $Pages.Keys) { $ui[$Pages[$k]].Visibility = $(if ($k -eq $nav) { 'Visible' } else { 'Collapsed' }) }
    Move-To $ui.NavMarkMove ([Windows.Media.TranslateTransform]::YProperty) (62 * [array]::IndexOf($NavOrder, $nav)) 260
    Show-In $ui[$Pages[$nav]]
    if ($nav -eq 'NavSites') { Update-Notes }
    if ($nav -eq 'NavLog') { Update-Log -Force }
    elseif ($script:visibleRows.Count) { $ui.LogList.Children.Clear(); $script:visibleRows = @() }
    if ($nav -eq 'NavHome') { if (-not $script:busy) { Show-Work $false }; Update-Last }
}
function Go([string]$nav) { if (-not $ui[$nav].IsChecked) { $ui[$nav].IsChecked = $true } }
foreach ($k in @($Pages.Keys)) { $ui[$k].Add_Checked({ param($s, $e) Show-Page $s.Name }) }

$SetTabs = @{ TabGeneral = 'SetGeneral'; TabDns = 'SetDns'; TabMode = 'SetMode'; TabCare = 'SetCare'; TabTouch = 'SetTouch' }
foreach ($k in @($SetTabs.Keys)) {
    $ui[$k].Add_Checked({ param($s, $e)
        foreach ($n in $SetTabs.Keys) { $ui[$SetTabs[$n]].Visibility = $(if ($n -eq $s.Name) { 'Visible' } else { 'Collapsed' }) }
        Show-In $ui[$SetTabs[$s.Name]]
    })
}

# ---------------- yardım ----------------
$Help = @(
    @('Discord "Checking for updates" ekranında kalıyor', 'Durum sayfasında Çalışıyor yazmıyorsa Başlat''a bas. Yazıyorsa Test sayfasındaki bağlantı testini çalıştır: hattına uyan yöntemi bulur ve kaydeder. Hâlâ takılıyorsa Ayarlar > Bakım > Discord''u onar''a bas.'),
    @('Vodafone kullanıyorum, bağlanmıyor', 'Yöntem Otomatik, Ayarlar > Genel''deki Discord güncelleme köprüsü açık olsun. Test sayfasındaki bağlantı testini çalıştır, ardından Ayarlar > Bakım > Discord''u onar''a bas. Yine olmazsa "Sorunu bize bildir" ile raporu gönder; hattında hangi yöntemin geçtiğini rapordan görüyoruz.'),
    @('Antivirüs uyarı veriyor veya kurulum yarım kalıyor', 'Antivirüsünü kapatma. Uyarının adını ve gösterdiği dosyayı not et, EMYDPI''yi yalnızca GitHub sayfamızdan yeniden indir. Adım adım anlatım GitHub''daki Sorun çözme sayfasında.'),
    @('GoodbyeDPI, zapret veya SplitWire kullanıyordum', 'İkisi aynı anda çalışamaz. Önce onu kaldır, sonra Ayarlar > Bakım > Kurulumu onar''a bas.'),
    @('Başka bir siteyi nasıl eklerim?', 'Siteler sayfasına sitenin adresini yaz ve Denetle''ye bas. EMYDPI açabiliyorsa Ekle''ye bas. Yalnızca adına göre engellenen siteler açılır; adresi (IP) engellenen sitelerde işe yaramaz.'),
    @('EMYDPI her zaman açık kalmasın istiyorum', 'Durum sayfasında "Bilgisayar açılınca" bölümünden "Ben başlatırım"ı seç ve Değişikliği uygula''ya bas. Bilgisayar açıldığında EMYDPI kapalı gelir, Başlat''a basınca çalışır. Durdur''a bastığında internetin eski hâline döner.'),
    @('EMYDPI bilgisayarımda neyi değiştiriyor?', 'Ayarlar > Değişiklikler sayfasında tek tek yazar. Aynı sayfadaki "Geri al" düğmesi hepsini eski hâline getirir.'),
    @('Roblox açılmıyor', 'Roblox''u görev yöneticisinden tamamen kapatıp yeniden aç. Durum sayfasında Roblox''un açık olduğundan emin ol.'),
    @('Tarayıcıdan giremiyorum', 'Tarayıcının ayarlarından "Güvenli DNS"i kapat ve tarayıcıyı yeniden başlat.'),
    @('EMYDPI klasörünü taşıdım', 'Yeni yerinden EMYDPI.bat''ı açıp Ayarlar > Bakım > Kurulumu onar''a bas.'),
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
$ui.RestoreBtn.Add_Click({
    Show-Dialog 'Her şey eski haline getirilsin mi?' "Yönlendirmeler, DNS kuralı ve Discord ayarı geri alınır, EMYDPI kapanır. Seçili siteler normal bağlantını kullanır.`n`nProgram silinmez. Yeniden kullanmak için Onar'a basman yeterli." @(
        @{ T = 'Vazgeç'; S = 'Btn' },
        @{ T = 'Geri al'; S = 'Danger'; A = { Go 'NavHome'; Show-Work $true; Start-Emy '-Action restore' $AfterAction $ui.WorkList $ui.WorkScroll } })
})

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
    $name = Get-SiteInput
    if (-not $name) { return }
    $ui.SiteResult.Visibility = 'Visible'
    Start-Emy "-Action checksite -Site `"$name`"" {
        param($code, $all, $err)
        if (-not $all.Trim()) { Add-Row $ui.SiteOut $ui.SiteScroll ('[!] Denetim çalışmadı: ' + (($err -split "`r?`n" | Select-Object -First 2) -join ' ')) }
    } $ui.SiteOut $ui.SiteScroll
})
$ui.SiteAddBtn.Add_Click({
    $name = Get-SiteInput
    if (-not $name) { return }
    if (-not (Is-Installed)) { Show-Dialog 'Önce EMYDPI''yi kur' 'Durum sayfasından Kur''a bas, sonra siteni ekle.'; return }
    Invoke-Site 'add' $name
})
$ui.BackBtn.Add_Click({ Show-Work $false })
$ui.ApplyBtn.Add_Click({ Ask-Install })
foreach ($k in 'SwBridge', 'SwTray', 'SwLog') { $ui[$k].Add_Click({ Update-Buttons }) }
$ui.ResetSetBtn.Add_Click({
    Set-Choice $ui.ModePanel 'auto'; Set-Choice $ui.DnsPanel 'auto'
    $ui.SwBridge.IsChecked = $true; $ui.SwTray.IsChecked = $true; $ui.SwLog.IsChecked = $false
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
$ui.CbDiscord.Add_Click({ Update-Buttons })
$ui.CbRoblox.Add_Click({ Update-Buttons })
$ui.CbWattpad.Add_Click({ Update-Buttons })
$ui.PowerBtn.Add_Click({
    if (-not $script:status) { return }
    if (-not (Is-Installed) -and -not $script:status.proxy) { Ask-Install; return }
    Show-Work $true
    Start-Emy $(if ($script:status.proxy) { '-Action stop' } else { '-Action start' }) $AfterAction $ui.WorkList $ui.WorkScroll
})
$ui.UninstallBtn.Add_Click({
    Show-Dialog 'EMYDPI kaldırılsın mı?' 'Proxy, otomatik başlatma, DNS kuralı ve hosts kayıtları silinir. Seçili servisler normal bağlantını kullanır.' @(
        @{ T = 'Vazgeç'; S = 'Btn' },
        @{ T = 'Kaldır'; S = 'Danger'; A = { Go 'NavHome'; Show-Work $true; Start-Emy '-Action uninstall' $AfterAction $ui.WorkList $ui.WorkScroll } })
})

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
foreach ($d in 'TitleBar', 'DragSide') { $ui[$d].Add_MouseLeftButtonDown({ try { $win.DragMove() } catch { } }) }
$win.Add_KeyDown({ param($s, $e) if ($e.Key -eq 'Escape' -and $ui.Dialog.Visibility -eq 'Visible') { $ui.Dialog.Visibility = 'Collapsed' } })
$win.Add_Closing({ param($s, $e)
    if ($script:busy) { $e.Cancel = $true; Show-Dialog 'İşlem sürüyor' 'Yarım kalmaması için bitmesini bekle. Birkaç saniye sürer.' }
})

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
})

$win.Add_Closed({
    $live.Stop()
    if ($script:upd) { $script:upd.P.Dispose(); $script:upd = $null }
})
$win.Add_ContentRendered({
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
        $script:busy = $false
        $win.Close()
    })
    $snap.Start()
}
$null = $win.ShowDialog()
