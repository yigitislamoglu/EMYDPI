# EMYDPI arayüzü (WPF). Tüm işlemleri emydpi.ps1'e yaptırır; burada sadece görünüm var.
# https://github.com/yigitislamoglu/EMYDPI  (MIT)
param([switch]$NoElevate)

$ErrorActionPreference = 'Stop'
$Version = '2.7.3'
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

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

[xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="EMYDPI" Width="900" Height="640" WindowStartupLocation="CenterScreen"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent" ResizeMode="CanMinimize"
        FontFamily="Segoe UI" FontSize="14" UseLayoutRounding="True" TextOptions.TextFormattingMode="Display">
  <Window.Resources>
    <SolidColorBrush x:Key="Bg"     Color="#171936"/>
    <SolidColorBrush x:Key="Side"   Color="#111329"/>
    <SolidColorBrush x:Key="Card"   Color="#20234A"/>
    <SolidColorBrush x:Key="Line"   Color="#32376B"/>
    <SolidColorBrush x:Key="Text"   Color="#F1F2FF"/>
    <SolidColorBrush x:Key="Muted"  Color="#AEB4DC"/>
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
      <Rectangle Stroke="#AEB6FF" StrokeThickness="2" RadiusX="9" RadiusY="9" Margin="-2"/>
    </ControlTemplate></Setter.Value></Setter></Style>

    <Style x:Key="Btn" TargetType="Button">
      <Setter Property="Foreground" Value="#F1F2FF"/>
      <Setter Property="Background" Value="#32376B"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Height" Value="40"/>
      <Setter Property="Padding" Value="18,0"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="Button">
          <Grid>
            <Border x:Name="b" Background="{TemplateBinding Background}" CornerRadius="8"/>
            <Border x:Name="h" Background="#FFFFFF" Opacity="0" CornerRadius="8"/>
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
      <Setter Property="Background" Value="#4B2442"/>
      <Setter Property="Foreground" Value="#FFA3A8"/>
    </Style>

    <Style x:Key="Nav" TargetType="RadioButton">
      <Setter Property="Foreground" Value="#AEB4DC"/>
      <Setter Property="FontFamily" Value="Bahnschrift, Segoe UI"/>
      <Setter Property="FontSize" Value="15"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="GroupName" Value="nav"/>
      <Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="RadioButton">
          <Grid Background="Transparent">
            <ContentPresenter VerticalAlignment="Center" Margin="14,0"/>
            <Border x:Name="b" Height="3" CornerRadius="1.5" Margin="14,0" VerticalAlignment="Bottom" Background="Transparent"/>
          </Grid>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True"><Setter Property="Foreground" Value="#FFFFFF"/></Trigger>
            <Trigger Property="IsChecked" Value="True">
              <Setter TargetName="b" Property="Background" Value="#8B96FF"/>
              <Setter Property="Foreground" Value="#FFFFFF"/>
            </Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>

    <Style x:Key="Switch" TargetType="ToggleButton">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="ToggleButton">
          <Border x:Name="card" Background="{StaticResource Card}" BorderBrush="{StaticResource Line}" BorderThickness="1" CornerRadius="10" Padding="16,5">
            <Grid>
              <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
              <ContentPresenter Margin="0,0,14,0" VerticalAlignment="Center" HorizontalAlignment="Left"/>
              <Border Grid.Column="1" x:Name="track" Width="40" Height="22" CornerRadius="11" Background="#4A5088" HorizontalAlignment="Right" VerticalAlignment="Center">
                <Ellipse x:Name="knob" Width="16" Height="16" Fill="#FFFFFF" HorizontalAlignment="Left" Margin="3,0,3,0"/>
              </Border>
            </Grid>
          </Border>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="card" Property="BorderBrush" Value="#565DA0"/></Trigger>
            <Trigger Property="IsChecked" Value="True">
              <Setter TargetName="track" Property="Background" Value="#6270F5"/>
              <Setter TargetName="knob" Property="HorizontalAlignment" Value="Right"/>
            </Trigger>
            <Trigger Property="IsEnabled" Value="False"><Setter TargetName="card" Property="Opacity" Value="0.5"/></Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>

    <Style x:Key="SwitchRow" TargetType="ToggleButton">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="ToggleButton">
          <Border x:Name="card" Background="Transparent" BorderBrush="{StaticResource Line}" BorderThickness="0,0,0,1" Padding="0,11">
            <Grid>
              <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
              <ContentPresenter Margin="0,0,14,0" VerticalAlignment="Center" HorizontalAlignment="Left"/>
              <Border Grid.Column="1" x:Name="track" Width="40" Height="22" CornerRadius="11" Background="#4A5088" HorizontalAlignment="Right" VerticalAlignment="Center">
                <Ellipse x:Name="knob" Width="16" Height="16" Fill="#FFFFFF" HorizontalAlignment="Left" Margin="3,0,3,0"/>
              </Border>
            </Grid>
          </Border>
          <ControlTemplate.Triggers>
            <Trigger Property="IsChecked" Value="True">
              <Setter TargetName="track" Property="Background" Value="#6270F5"/>
              <Setter TargetName="knob" Property="HorizontalAlignment" Value="Right"/>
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
            <TextBlock x:Name="i" DockPanel.Dock="Right" Text="&#xE70D;" Style="{StaticResource Ico}" FontSize="12" Foreground="#AEB4DC" Margin="12,0,4,0"/>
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
            <DockPanel>
              <Grid Width="18" Height="18" Margin="0,0,12,0">
                <Ellipse x:Name="ring" Stroke="#7A81BA" StrokeThickness="2"/>
                <Ellipse x:Name="dot" Width="8" Height="8" Fill="#FFFFFF" Visibility="Collapsed"/>
              </Grid>
              <ContentPresenter VerticalAlignment="Center"/>
            </DockPanel>
          </Border>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#2A2E5C"/></Trigger>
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
      <Setter Property="Foreground" Value="#AEB4DC"/>
      <Setter Property="FontSize" Value="13.5"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Margin" Value="0,0,0,4"/>
      <Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="RadioButton">
          <Border x:Name="b" Background="Transparent" CornerRadius="8" Padding="14,9"><ContentPresenter/></Border>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#20234A"/></Trigger>
            <Trigger Property="IsChecked" Value="True">
              <Setter TargetName="b" Property="Background" Value="#2C3060"/>
              <Setter Property="Foreground" Value="#FFFFFF"/>
            </Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>

    <Style x:Key="Chrome" TargetType="Button">
      <Setter Property="Foreground" Value="#AEB4DC"/>
      <Setter Property="Width" Value="40"/><Setter Property="Height" Value="32"/>
      <Setter Property="FontFamily" Value="Segoe MDL2 Assets"/><Setter Property="FontSize" Value="10"/>
      <Setter Property="Focusable" Value="False"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="Button">
          <Border x:Name="b" Background="Transparent" CornerRadius="6"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
          <ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#32376B"/></Trigger></ControlTemplate.Triggers>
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
              <Border x:Name="t" Background="#4A5088" CornerRadius="3" Margin="3,0,1,0"/>
              <ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="t" Property="Background" Value="#6A71AE"/></Trigger></ControlTemplate.Triggers>
            </ControlTemplate></Thumb.Template></Thumb></Track.Thumb>
          </Track>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>
  </Window.Resources>

  <Border x:Name="Root" Background="{StaticResource Bg}" CornerRadius="12" BorderBrush="{StaticResource Line}" BorderThickness="1" Margin="10">
    <Border.Effect><DropShadowEffect BlurRadius="18" ShadowDepth="0" Opacity="0.5"/></Border.Effect>
    <Grid>
      <!-- üst çubuk -->
      <Border x:Name="TitleBar" Background="{StaticResource Side}" CornerRadius="11,11,0,0" Height="60" VerticalAlignment="Top">
        <DockPanel LastChildFill="False">
          <StackPanel x:Name="DragSide" Background="Transparent" Orientation="Horizontal" Margin="36,0,22,0">
            <Viewbox Width="30" Height="30"><Border CornerRadius="8" Width="32" Height="32">
                <Border.Background><LinearGradientBrush StartPoint="0,0" EndPoint="0,1"><GradientStop Color="#707CFF" Offset="0"/><GradientStop Color="#4A54E1" Offset="1"/></LinearGradientBrush></Border.Background>
                <Canvas>
                  <Path Stroke="#B8C1FF" StrokeThickness="3.1" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round" Data="M21.63,17.09 A7.25,7.25 0 1 1 14.91,10.37"/>
                  <Path Stroke="White" StrokeThickness="3.3" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round" Data="M14.4,17.6 L24.75,7.25 M18.45,7.25 L24.75,7.25 L24.75,13.55"/>
                </Canvas>
              </Border></Viewbox>
            <TextBlock Text="EMYDPI" Foreground="White" FontFamily="Bahnschrift, Segoe UI" FontSize="19" FontWeight="Bold" VerticalAlignment="Center" Margin="11,0,0,0"/>
          </StackPanel>
          <RadioButton x:Name="NavHome" Style="{StaticResource Nav}" Content="Durum" IsChecked="True"/>
          <RadioButton x:Name="NavTest" Style="{StaticResource Nav}" Content="Bağlantı testi"/>
          <RadioButton x:Name="NavLog"  Style="{StaticResource Nav}" Content="Günlük"/>
          <RadioButton x:Name="NavSet"  Style="{StaticResource Nav}" Content="Ayarlar"/>
          <RadioButton x:Name="NavHelp" Style="{StaticResource Nav}" Content="Yardım"/>
          <Button x:Name="CloseBtn" DockPanel.Dock="Right" Style="{StaticResource Chrome}" Margin="0,0,10,0" Content="&#xE8BB;" ToolTip="Kapat"/>
          <Button x:Name="MinBtn" DockPanel.Dock="Right" Style="{StaticResource Chrome}" Content="&#xE921;" ToolTip="Küçült"/>
          <Button x:Name="UpdateBtn" DockPanel.Dock="Right" Visibility="Collapsed" Style="{StaticResource Primary}" Height="32" FontSize="12.5" Padding="12,0" Margin="0,0,8,0" Content="Yeni sürüm var"/>
        </DockPanel>
      </Border>

      <!-- DURUM -->
      <Grid x:Name="PageHome" Margin="36,84,36,28">
        <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition/></Grid.RowDefinitions>
        <Grid>
          <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
          <StackPanel VerticalAlignment="Center" Margin="0,0,24,0">
            <TextBlock x:Name="StateText" Text="Durum okunuyor" Style="{StaticResource H1}"/>
            <TextBlock x:Name="StateSub" Text="Birkaç saniye sürer." Style="{StaticResource Sub}" Margin="0,4,0,0"/>
          </StackPanel>
          <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Top" Margin="0,4,0,0">
            <Button x:Name="PowerBtn" Style="{StaticResource Btn}" Height="44" MinWidth="104" Content="Başlat"/>
            <Button x:Name="InstallBtn" Style="{StaticResource Primary}" Height="44" MinWidth="104" Margin="10,0,0,0" Content="Kur"/>
          </StackPanel>
        </Grid>

        <Border x:Name="ProblemBox" Grid.Row="1" Visibility="Collapsed" Background="#48263F" CornerRadius="8" Padding="16,10" Margin="0,14,0,0">
          <DockPanel>
            <TextBlock Text="&#xE7BA;" Style="{StaticResource Ico}" FontSize="16" Foreground="#FFA3A8" Margin="0,0,12,0"/>
            <TextBlock x:Name="ProblemText" Foreground="#FFD9DC" FontSize="13" TextWrapping="Wrap" LineHeight="19"/>
          </DockPanel>
        </Border>

        <Grid Grid.Row="2" Margin="0,16,0,0">
          <Grid x:Name="Facts">
            <Grid.RowDefinitions><RowDefinition/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
            <!-- bağlantı haritası: hatların rengini Update-Map ayarlar -->
            <Viewbox Stretch="Uniform" StretchDirection="DownOnly" Margin="0,0,0,12">
            <Canvas Width="806" Height="296">
              <Path x:Name="RouteIn" Stroke="#3B4078" StrokeThickness="4" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeDashCap="Round" Data="M124,148 L284,148"/>
              <Path x:Name="RouteDiscord" Stroke="#3B4078" StrokeThickness="4" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeDashCap="Round" Data="M372,148 C454,148 446,28 528,28"/>
              <Path x:Name="RouteRoblox" Stroke="#3B4078" StrokeThickness="4" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeDashCap="Round" Data="M372,148 L528,88"/>
              <Path x:Name="RouteSteam" Stroke="#3B4078" StrokeThickness="4" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeDashCap="Round" Data="M372,148 L528,148"/>
              <Path x:Name="RouteEpic" Stroke="#3B4078" StrokeThickness="4" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeDashCap="Round" Data="M372,148 C454,148 446,208 528,208"/>
              <Path x:Name="RouteWattpad" Stroke="#3B4078" StrokeThickness="4" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeDashCap="Round" Data="M372,148 C454,148 446,268 528,268"/>
              <StackPanel Canvas.Left="0" Canvas.Top="108" Width="112">
                <TextBlock Text="&#xE7F8;" FontFamily="Segoe MDL2 Assets" FontSize="58" Foreground="#C9CEF5" HorizontalAlignment="Center"/>
                <TextBlock Text="Bilgisayarın" Style="{StaticResource H2}" HorizontalAlignment="Center" Margin="0,8,0,0"/>
              </StackPanel>
              <Grid Canvas.Left="280" Canvas.Top="100" Width="96" Height="96">
                <Viewbox Width="96" Height="96"><Border CornerRadius="8" Width="32" Height="32">
                <Border.Background><LinearGradientBrush StartPoint="0,0" EndPoint="0,1"><GradientStop Color="#707CFF" Offset="0"/><GradientStop Color="#4A54E1" Offset="1"/></LinearGradientBrush></Border.Background>
                <Canvas>
                  <Path Stroke="#B8C1FF" StrokeThickness="3.1" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round" Data="M21.63,17.09 A7.25,7.25 0 1 1 14.91,10.37"/>
                  <Path Stroke="White" StrokeThickness="3.3" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round" Data="M14.4,17.6 L24.75,7.25 M18.45,7.25 L24.75,7.25 L24.75,13.55"/>
                </Canvas>
              </Border></Viewbox>
                <Border x:Name="StateBadge" Width="34" Height="34" CornerRadius="17" Background="#4A5088" BorderBrush="{StaticResource Bg}" BorderThickness="3" HorizontalAlignment="Right" VerticalAlignment="Bottom" Margin="0,0,-12,-12">
                  <TextBlock x:Name="StateIcon" Text="&#xE895;" Style="{StaticResource Ico}" FontSize="13" Foreground="#FFFFFF" HorizontalAlignment="Center"/>
                </Border>
              </Grid>
              <ToggleButton x:Name="CbDiscord" Canvas.Left="536" Canvas.Top="0" Width="270" Height="56" Style="{StaticResource Switch}" IsChecked="True" AutomationProperties.Name="Discord">
                <StackPanel><TextBlock Text="Discord" Style="{StaticResource H2}"/><TextBlock Text="Mesaj ve ses" Style="{StaticResource FactName}" Margin="0,2,0,0"/></StackPanel>
              </ToggleButton>
              <ToggleButton x:Name="CbRoblox" Canvas.Left="536" Canvas.Top="60" Width="270" Height="56" Style="{StaticResource Switch}" IsChecked="True" AutomationProperties.Name="Roblox">
                <StackPanel><TextBlock Text="Roblox" Style="{StaticResource H2}"/><TextBlock Text="Giriş ve oyun" Style="{StaticResource FactName}" Margin="0,2,0,0"/></StackPanel>
              </ToggleButton>
              <ToggleButton x:Name="CbSteam" Canvas.Left="536" Canvas.Top="120" Width="270" Height="56" Style="{StaticResource Switch}" IsChecked="False" AutomationProperties.Name="Steam">
                <StackPanel><TextBlock Text="Steam" Style="{StaticResource H2}"/><TextBlock Text="Mağaza ve topluluk" Style="{StaticResource FactName}" Margin="0,2,0,0"/></StackPanel>
              </ToggleButton>
              <ToggleButton x:Name="CbEpic" Canvas.Left="536" Canvas.Top="180" Width="270" Height="56" Style="{StaticResource Switch}" IsChecked="False" AutomationProperties.Name="Epic">
                <StackPanel><TextBlock Text="Epic" Style="{StaticResource H2}"/><TextBlock Text="Launcher ve mağaza" Style="{StaticResource FactName}" Margin="0,2,0,0"/></StackPanel>
              </ToggleButton>
              <ToggleButton x:Name="CbWattpad" Canvas.Left="536" Canvas.Top="240" Width="270" Height="56" Style="{StaticResource Switch}" IsChecked="False" AutomationProperties.Name="Wattpad">
                <StackPanel><TextBlock Text="Wattpad" Style="{StaticResource H2}"/><TextBlock Text="Hikâye ve kapak" Style="{StaticResource FactName}" Margin="0,2,0,0"/></StackPanel>
              </ToggleButton>
            </Canvas>
            </Viewbox>
            <Border Grid.Row="1" BorderBrush="{StaticResource Line}" BorderThickness="0,1,0,0" Padding="0,16,0,0">
              <StackPanel>
            <Grid>
              <Grid.ColumnDefinitions><ColumnDefinition Width="1.05*"/><ColumnDefinition Width="1.35*"/><ColumnDefinition/><ColumnDefinition/></Grid.ColumnDefinitions>
              <StackPanel Grid.Column="0" Margin="0,0,12,0"><TextBlock Text="Yöntem" Style="{StaticResource FactName}"/><TextBlock x:Name="ModeVal" Text="-" Style="{StaticResource FactVal}"/></StackPanel>
              <StackPanel Grid.Column="1" Margin="0,0,12,0"><TextBlock Text="DNS" Style="{StaticResource FactName}"/><TextBlock x:Name="DnsVal" Text="-" Style="{StaticResource FactVal}"/></StackPanel>
              <StackPanel Grid.Column="2" Margin="0,0,12,0"><TextBlock Text="Windows hizmeti" Style="{StaticResource FactName}"/><TextBlock x:Name="TaskVal" Text="-" Style="{StaticResource FactVal}"/></StackPanel>
              <StackPanel Grid.Column="3" Margin="0,0,12,0"><TextBlock Text="Discord köprüsü" Style="{StaticResource FactName}"/><TextBlock x:Name="BridgeVal" Text="-" Style="{StaticResource FactVal}"/></StackPanel>
            </Grid>
            <DockPanel Margin="0,14,0,0"><TextBlock Text="Son olay" Style="{StaticResource FactName}" VerticalAlignment="Center" Margin="0,0,12,0"/><TextBlock x:Name="LastVal" Text="-" Foreground="{StaticResource Text}" FontSize="13" TextTrimming="CharacterEllipsis" VerticalAlignment="Center"/></DockPanel>
              </StackPanel>
            </Border>
          </Grid>
          <Border x:Name="WorkBox" Visibility="Collapsed" Background="{StaticResource Side}" CornerRadius="10" Padding="20,16,12,16">
            <DockPanel>
              <Button x:Name="BackBtn" DockPanel.Dock="Bottom" Style="{StaticResource Btn}" HorizontalAlignment="Left" Margin="0,12,0,0" Content="Haritaya dön"/>
              <ScrollViewer x:Name="WorkScroll" VerticalScrollBarVisibility="Auto" Focusable="False"><StackPanel x:Name="WorkList" Margin="0,0,8,0"/></ScrollViewer>
            </DockPanel>
          </Border>
        </Grid>
      </Grid>

      <!-- BAĞLANTI TESTİ -->
      <Grid x:Name="PageTest" Margin="36,84,36,28" Visibility="Collapsed">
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
      <Grid x:Name="PageLog" Margin="36,84,36,28" Visibility="Collapsed">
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
      <Grid x:Name="PageSet" Margin="36,84,36,28" Visibility="Collapsed">
        <Grid.ColumnDefinitions><ColumnDefinition Width="164"/><ColumnDefinition Width="32"/><ColumnDefinition/></Grid.ColumnDefinitions>
        <Grid.RowDefinitions><RowDefinition/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
        <StackPanel>
          <RadioButton x:Name="TabGeneral" Style="{StaticResource Tab}" Content="Genel" IsChecked="True"/>
          <RadioButton x:Name="TabDns" Style="{StaticResource Tab}" Content="DNS"/>
          <RadioButton x:Name="TabMode" Style="{StaticResource Tab}" Content="Yöntem"/>
          <RadioButton x:Name="TabCare" Style="{StaticResource Tab}" Content="Bakım"/>
        </StackPanel>
        <TextBlock x:Name="VerText" Grid.Row="1" Foreground="#8F96C4" FontSize="12.5" VerticalAlignment="Center" Margin="14,16,0,0"/>

        <ScrollViewer x:Name="SetGeneral" Grid.Column="2" VerticalScrollBarVisibility="Auto" Focusable="False">
          <StackPanel Margin="0,0,12,0">
              <Border BorderBrush="{StaticResource Line}" BorderThickness="0,0,0,1" Padding="0,0,0,14">
                <StackPanel>
                  <DockPanel>
                    <Button x:Name="RefreshAllBtn" DockPanel.Dock="Right" Style="{StaticResource Btn}" Height="34" Margin="8,0,0,0" Content="Tümünü yenile" IsEnabled="False" ToolTip="Kayıtlı tüm sitelerin CDN adreslerini yeniden bul ve uygula"/>
                    <Button x:Name="FindCdnBtn" DockPanel.Dock="Right" Style="{StaticResource Btn}" Height="34" Content="CDN listesi" IsEnabled="False" ToolTip="Her sitenin CDN adreslerini birlikte göster"/>
                    <TextBlock Text="Özel alan adları" Style="{StaticResource H2}" VerticalAlignment="Center"/>
                  </DockPanel>
                  <TextBlock Style="{StaticResource Sub}" Margin="0,2,0,8" Text="Siteleri topluca yapıştır. Uygula düğmesi her satırdaki site için CDN adreslerini bulup kaydeder."/>
                  <TextBox x:Name="TxtCustomDomains" Height="116" AcceptsReturn="True" AcceptsTab="False" TextWrapping="NoWrap" FontFamily="Consolas" TextBlock.LineHeight="21" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Hidden" Background="#111329" Foreground="#F1F2FF" CaretBrush="#F1F2FF" BorderBrush="#32376B" BorderThickness="1" Padding="8,6" FontSize="13" SelectionBrush="#4A54E1"/>
                  <TextBlock x:Name="TxtCustomHint" Style="{StaticResource Sub}" Margin="0,6,0,0" Text="Her satıra bir alan adı. Örn: example.com"/>
                </StackPanel>
              </Border>
              <ToggleButton x:Name="SwBridge" Style="{StaticResource SwitchRow}" IsChecked="True" AutomationProperties.Name="Discord güncelleme köprüsü">
                <StackPanel MaxWidth="500" HorizontalAlignment="Left"><TextBlock Text="Discord güncelleme köprüsü" Style="{StaticResource H2}"/><TextBlock Text="Discord güncellemede takılıyorsa TLS 1.3 köprüsünü açık tut." Style="{StaticResource Sub}" Margin="0,2,0,0"/></StackPanel>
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

        <DockPanel Grid.Row="1" Grid.Column="2" Margin="0,16,0,0">
          <Button x:Name="ApplyBtn" DockPanel.Dock="Right" Style="{StaticResource Primary}" MinWidth="112" IsEnabled="False" Content="Uygula"/>
          <TextBlock x:Name="SetHint" Style="{StaticResource Sub}" VerticalAlignment="Center" Margin="0,0,14,0"/>
        </DockPanel>
      </Grid>

      <!-- YARDIM -->
      <Grid x:Name="PageHelp" Margin="36,84,36,28" Visibility="Collapsed">
        <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition/></Grid.RowDefinitions>
        <DockPanel Margin="0,0,0,10" LastChildFill="False">
          <TextBlock Text="Ne sorun yaşıyorsun?" Style="{StaticResource H1}" VerticalAlignment="Center"/>
          <Button x:Name="AskBtn" DockPanel.Dock="Right" Style="{StaticResource Btn}" Margin="10,0,0,0" Content="Soru sor veya sorun bildir"/>
          <Button x:Name="RepoBtn" DockPanel.Dock="Right" Style="{StaticResource Btn}" Content="GitHub sayfası"/>
        </DockPanel>
        <ScrollViewer Grid.Row="1" VerticalScrollBarVisibility="Auto" Focusable="False"><StackPanel x:Name="HelpList"/></ScrollViewer>
      </Grid>

      <!-- uyarı penceresi -->
      <Border x:Name="Dialog" Visibility="Collapsed" Background="#C00B0C1E" CornerRadius="11">
        <Border Background="#262A57" BorderBrush="#454B8C" BorderThickness="1" CornerRadius="12" Width="480" Padding="28,26" VerticalAlignment="Center" HorizontalAlignment="Center">
          <StackPanel>
            <TextBlock x:Name="DlgTitle" Style="{StaticResource H1}" FontSize="21" TextWrapping="Wrap"/>
            <ScrollViewer MaxHeight="285" VerticalScrollBarVisibility="Auto" Margin="0,10,0,22">
              <TextBlock x:Name="DlgText" Foreground="#D2D6F2" FontSize="13.5" LineHeight="20" TextWrapping="Wrap"/>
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
    $null = $ui.DlgButtons.Children[$ui.DlgButtons.Children.Count - 1].Focus()
}

# ---------------- satır gösterimi ----------------
# "[+] ad: değer" biçimindeki çıktıyı simge + metin + sağda değer olarak gösterir
$Kinds = @{
    '+' = @{ I = 0xE73E; C = '#6FDCA4'; T = '#E6E8FB' }
    '!' = @{ I = 0xE7BA; C = '#FF8086'; T = '#FFC9CC' }
    'i' = @{ I = 0xE946; C = '#8F96C4'; T = '#C3C8EA' }
}
function Add-Row($panel, $scroll, [string]$line, [string]$time, [switch]$Split) {
    $t = $line.Trim()
    if (-not $t) { return }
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
            $c.Text = $time; $c.Width = 66; $c.FontSize = 12.5; $c.Foreground = Brush '#8F96C4'; $c.VerticalAlignment = 'Top'; $c.Margin = '0,1,0,0'
            $null = $g.Children.Add($c)
        }
        $ic = New-Object Windows.Controls.TextBlock
        $ic.Text = Icon $k.I; $ic.FontFamily = 'Segoe MDL2 Assets'; $ic.FontSize = 13; $ic.Width = 26; $ic.Foreground = Brush $k.C; $ic.VerticalAlignment = 'Top'; $ic.Margin = '0,3,0,0'
        $null = $g.Children.Add($ic)
        if ($Split -and $t -match '^(.{2,48}?): ([^:]{2,40})$') {
            $t = $Matches[1]
            $v = New-Object Windows.Controls.TextBlock
            $v.Text = $Matches[2]; $v.Margin = '16,0,0,0'; $v.FontSize = 13; $v.Foreground = Brush $k.T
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
    foreach ($b in 'InstallBtn', 'PowerBtn', 'CbDiscord', 'CbRoblox', 'CbSteam', 'CbEpic', 'CbWattpad', 'TxtCustomDomains', 'FindCdnBtn', 'RefreshAllBtn', 'UninstallBtn', 'TestBtn', 'ModePanel', 'CfDnsBtn', 'DnsPanel',
                   'SwBridge', 'SwTray', 'SwLog', 'FixDiscordBtn', 'ClearLogBtn', 'ResetSetBtn', 'BackBtn') { $ui[$b].IsEnabled = -not $busy }
    $win.Cursor = $(if ($busy) { [Windows.Input.Cursors]::AppStarting } else { $null })
    if ($busy) { $ui.ApplyBtn.IsEnabled = $false } else { Update-Buttons }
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
    $sp = New-Object Windows.Controls.DockPanel
    $a = New-Object Windows.Controls.TextBlock; $a.Text = $name; $a.FontWeight = 'SemiBold'; $a.FontSize = 13.5; $a.Foreground = Brush '#F1F2FF'
    if ($width) { $a.MinWidth = $width }; $a.Margin = '0,0,12,0'
    $b = New-Object Windows.Controls.TextBlock; $b.Text = $desc; $b.TextWrapping = 'Wrap'; $b.FontSize = 13; $b.Foreground = Brush '#AEB4DC'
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

# Özel alan adı doğrulaması (emydpi.ps1 ConvertTo-CustomDomainList ile aynı kurallar)
function ConvertTo-CustomInput([string]$Raw) {
    if ([string]::IsNullOrWhiteSpace($Raw)) { return @() }
    $idn = New-Object Globalization.IdnMapping
    $seen = New-Object 'System.Collections.Generic.HashSet[string]'
    $out = New-Object 'System.Collections.Generic.List[string]'
    $lines = $Raw -split '\r\n?|\n|\u2028|\u2029'
    for ($li = 0; $li -lt $lines.Count; $li++) {
        # Virgül ve noktalı virgül bir bağlantının yolunda veya sorgusunda yer alabilir.
        $parts = foreach ($token in ($lines[$li].Trim() -split '\s+')) {
            if ($token -match '[?#]') { $token }
            elseif ($token -match '/') { $token -split '[,;](?=https?://)' }
            else { $token -split '[,;]+' }
        }
        foreach ($part in $parts) {
            $rawPart = $part.Trim()
            if (-not $rawPart) { continue }
            if ($rawPart -match '^https?://' -or ($rawPart -notmatch '://' -and $rawPart -match '^[^/]+[/?#]')) {
                $address = $(if ($rawPart -match '^https?://') { $rawPart } else { "https://$rawPart" })
                $uri = $null
                if ($address -match '[\s\\]' -or -not [Uri]::TryCreate($address, [UriKind]::Absolute, [ref]$uri) -or
                    $uri.UserInfo -or -not $uri.IsDefaultPort -or $uri.HostNameType -ne [UriHostNameType]::Dns) {
                    throw "Satır $($li + 1) için geçerli bir site adresi gir."
                }
                $rawPart = $uri.Host
            }
            $bad = ''
            if ($rawPart -match '://') { $bad = 'adres şeması (http:// gibi) kullanılamaz' }
            elseif ($rawPart -match '[/\\?#@]') { $bad = 'yol, sorgu veya özel karakter içeremez' }
            elseif ($rawPart -match ':') { $bad = 'port veya IPv6 adresi içeremez' }
            elseif ($rawPart -match '\*') { $bad = 'wildcard (*) kullanılamaz' }
            $d = $rawPart.ToLowerInvariant().TrimEnd('.')
            if (-not $bad -and -not $d) { $bad = 'boş' }
            if (-not $bad) {
                try { $d = $idn.GetAscii($d).ToLowerInvariant() } catch { $bad = 'geçersiz uluslararası karakter' }
            }
            if (-not $bad) {
                $labels = @($d -split '\.')
                if ($d.Length -gt 253) { $bad = '253 karakterden uzun' }
                elseif (@($labels | Where-Object { -not $_ }).Count) { $bad = 'boş etiket (..)' }
                elseif (@($labels | Where-Object { $_.Length -gt 63 }).Count) { $bad = 'etiket 63 karakterden uzun' }
                elseif ($labels.Count -lt 2) { $bad = 'en az iki etiketli olmalı (ör. example.com)' }
                elseif ($d -notmatch '^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?(\.[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?)+$') { $bad = 'geçersiz karakter veya etiket başı/sonu tire' }
                else {
                    $ip = $null
                    $tld = $labels[$labels.Count - 1]
                    if ([Net.IPAddress]::TryParse($d, [ref]$ip)) { $bad = 'IP adresi olamaz' }
                    elseif ($tld -notmatch '[a-z]') { $bad = 'üst düzey alan adı en az bir harf içermeli' }
                }
            }
            if ($bad) { throw "Geçersiz özel alan adı '$rawPart' (satır $($li + 1)): $bad." }
            if ($seen.Add($d)) { $out.Add($d) }
        }
    }
    return $out.ToArray()
}
# Kutudaki metni doğrular: Text = virgülle birleşik kanonik liste, Error = ilk hata (yoksa boş).
function Get-CustomInput {
    $raw = ''
    if ($ui.TxtCustomDomains) { $raw = [string]$ui.TxtCustomDomains.Text }
    if ([string]::IsNullOrWhiteSpace($raw)) { return @{ Text = ''; Error = '' } }
    try {
        $list = @(ConvertTo-CustomInput $raw)
        return @{ Text = ($list -join ','); Error = '' }
    } catch {
        return @{ Text = ($raw.Trim() -replace '\s+', ' '); Error = $_.Exception.Message }
    }
}
function Get-StatusCustom($s) { if (-not $s) { return '' }; return (@($s.custom) -join ',') }

# Ekrandaki seçimler. Adlar emydpi.ps1 -Action statusjson alanlarıyla aynıdır.
function Get-Settings {
    @{
        mode      = Get-Mode
        dnspref   = Get-Choice $ui.DnsPanel
        bridgeset = $(if ($ui.SwBridge.IsChecked) { 'on' } else { 'off' })
        tray      = $(if ($ui.SwTray.IsChecked) { 'on' } else { 'off' })
        loglevel  = $(if ($ui.SwLog.IsChecked) { 'problems' } else { 'normal' })
        custom    = (Get-CustomInput).Text
    }
}
function Get-ChangedSettings {
    $s = $script:status
    if (-not $s) { return @() }
    $now = Get-Settings
    return @($now.Keys | Where-Object {
        if ($_ -eq 'custom') { [string]$now[$_] -ne (Get-StatusCustom $s) } else { [string]$s.$_ -ne [string]$now[$_] }
    })
}
function Get-Mode { [string]($ui.ModePanel.Children | Where-Object { $_.IsChecked } | Select-Object -First 1).Tag }

# ---------------- durum ----------------
$script:status = $null
$script:firstStatus = $true

function Get-Selected {
    $svc = @()
    if ($ui.CbDiscord.IsChecked) { $svc += 'Discord' }
    if ($ui.CbRoblox.IsChecked)  { $svc += 'Roblox' }
    if ($ui.CbSteam.IsChecked)   { $svc += 'Steam' }
    if ($ui.CbEpic.IsChecked)    { $svc += 'Epic' }
    if ($ui.CbWattpad.IsChecked) { $svc += 'Wattpad' }
    return $svc
}
function Is-Installed { $s = $script:status; return [bool]($s -and $s.task -and ($s.hosts -or $s.dns)) }

# Hatlar: dolu = çalışıyor, kesik parlak = seçildi ama uygulanmadı, sönük = kapalı.
function Set-Route([string]$name, [string]$state) {
    $p = $ui["Route$name"]
    $p.Stroke = Brush $(switch ($state) { 'live' { '#8B96FF' } 'pending' { '#B8C1FF' } default { '#3B4078' } })
    $dash = New-Object Windows.Media.DoubleCollection
    if ($state -ne 'live') { $dash.Add(0.1); $dash.Add(2.6) }
    $p.StrokeDashArray = $dash
}
function Update-Map {
    $s = $script:status
    $inst = Is-Installed; $on = $inst -and $s.proxy
    Set-Route 'In' $(if ($on) { 'live' } else { 'off' })
    foreach ($n in 'Discord', 'Roblox', 'Steam', 'Epic', 'Wattpad') {
        $want = [bool]$ui["Cb$n"].IsChecked
        $have = $inst -and (@($s.services) -contains $n)
        Set-Route $n $(if ($want -ne $have) { 'pending' } elseif ($have -and $on) { 'live' } else { 'off' })
    }
}

function Update-Buttons {
    if ($script:busy) { return }
    $s = $script:status
    if (-not $s) { return }
    Update-Map
    $inst = Is-Installed
    $ci = Get-CustomInput
    $svcChanged = (@($s.services) -join ',') -ne (@(Get-Selected) -join ',')
    $customChanged = $ci.Text -ne (Get-StatusCustom $s)
    $changed = $inst -and ($svcChanged -or $customChanged)
    $partial = -not $inst -and ($s.taskexists -or $s.hosts -or $s.dns)
    $ui.InstallBtn.Content = $(if ($partial) { 'Onar' } elseif (-not $inst) { 'Kur' } elseif ($changed) { 'Değişikliği uygula' } else { 'Onar' })
    # her şey yolundayken ana buton öne çıkmasın
    $ui.InstallBtn.Style = $win.FindResource($(if ($inst -and -not $changed) { 'Btn' } else { 'Primary' }))
    $ui.PowerBtn.Style = $win.FindResource($(if ($inst -and -not $changed -and -not $s.proxy) { 'Primary' } else { 'Btn' }))
    $ui.PowerBtn.Content = $(if ($s.proxy) { 'Durdur' } else { 'Başlat' })
    $ui.PowerBtn.IsEnabled = $inst -or $s.proxy
    $ui.UninstallBtn.IsEnabled = [bool]($s.task -or $s.hosts -or $s.dns -or $s.proxy)
    $dirty = @(Get-ChangedSettings).Count -gt 0
    $ui.FindCdnBtn.IsEnabled = [bool]($ci.Text -and -not $ci.Error)
    $ui.RefreshAllBtn.IsEnabled = $inst -and $ui.FindCdnBtn.IsEnabled -and -not $dirty -and -not $svcChanged
    $listed = @($ci.Text -split ',')
    $cdnCount = @($s.cdn | Where-Object { $_ -and $listed -contains ($_ -split '\|', 2)[0] } | ForEach-Object { ($_ -split '\|', 2)[1] } | Sort-Object -Unique).Count
    $ui.ApplyBtn.IsEnabled = $inst -and $dirty -and -not $ci.Error
    if ($ci.Error) {
        $ui.TxtCustomHint.Text = "Geçersiz: $($ci.Error)"
        $ui.TxtCustomHint.Foreground = Brush '#FF8086'
    } else {
        $n = @($ci.Text -split ',' | Where-Object { $_ }).Count
        $ui.TxtCustomHint.Text = $(if ($n) { "$n site · $cdnCount kayıtlı CDN adresi · HTTPS (443)" } else { 'Her satıra bir alan adı. Örn: example.com' })
        $ui.TxtCustomHint.Foreground = Brush '#AEB4DC'
    }
    $ui.SetHint.Text = $(if ($ci.Error) { 'Özel alan adları geçersiz. Kutudaki hatayı düzelt.' }
                         elseif (-not $inst) { 'Seçimlerin, Durum sayfasından kurulum yapınca geçerli olur.' }
                         elseif ($customChanged -and $ci.Text) { "Uygula ile $n site birlikte taranacak." }
                         elseif ($dirty) { 'Kaydedilmemiş değişiklik var.' } else { 'Tüm ayarlar uygulandı.' })
    $ui.SetHint.Foreground = Brush $(if ($ci.Error) { '#FF8086' } else { '#AEB4DC' })
    $ui.FixDiscordBtn.IsEnabled = $inst -and $s.proxy -and (@($s.services) -contains 'Discord')
}

function Set-State([string]$color, [int]$icon, [string]$title, [string]$sub) {
    $ui.StateBadge.Background = Brush $color
    $ui.StateIcon.Text = Icon $icon
    $ui.StateText.Text = $title
    $ui.StateSub.Text = $sub
}

function Show-Status($s) {
    $script:status = $s
    if (Test-Path -LiteralPath (Join-Path $ServiceDir 'emy-service.exe')) { $script:LogFile = Join-Path $ServiceDir 'Data\emydpi.log' }
    $names = (@($s.services) -join ', ') -replace ', ([^,]+)$', ' ve $1'
    if ((Is-Installed) -and $s.proxy) {
        Set-State '#2F8F57' 0xE73E 'Çalışıyor' "$names açık. Bu pencereyi kapatabilirsin."
    } elseif (Is-Installed) {
        Set-State '#A86B12' 0xE769 'Durduruldu' "$names şu an bağlanamaz. Tekrar açmak için Başlat'a bas."
    } elseif ($s.hosts -or $s.taskexists -or $s.dns) {
        Set-State '#A86B12' 0xE7BA 'Onarım gerekli' 'Windows hizmeti veya yönlendirme eksik. Onar''a bas.'
    } else {
        Set-State '#4A5088' 0xE896 'Kurulu değil' 'Haritadan servisleri seç ve Kur''a bas. Bir kez kurman yeterli.'
    }
    $m = [string]$s.mode
    $ui.ModeVal.Text = $(if (-not $m) { '-' } elseif ($m -eq 'auto') { 'Otomatik' + $(if ($s.learned) { " ($($s.learned))" }) } else { "$m (elle seçildi)" })
    $ui.DnsVal.Text  = $(if ($s.sysdns) { 'Cloudflare 1.1.1.1 (sistem)' } elseif ($s.dns) { 'Yerel DNS kuralı' } elseif ($s.hosts) { 'Proxy içinde' } else { '-' })
    $ui.CfDnsSub.Text = $(if ($s.sysdns) { 'Açık: Cloudflare DNS (1.1.1.1)' } else { 'Kapalı: mevcut ağ ayarları kullanılıyor' })
    $ui.CfDnsBtn.Content = $(if ($s.sysdns) { "Otomatik DNS'e dön" } else { "Cloudflare'e geçir" })
    $ui.TaskVal.Text = $(if ($s.task) { 'Otomatik başlar' } elseif ($s.taskexists) { 'Onarım gerekli' } else { '-' })

    $ui.BridgeVal.Text = $(if ($s.bridge) { 'Açık' } elseif (-not (Is-Installed) -or @($s.services) -notcontains 'Discord') { '-' } elseif ($s.bridgeset -eq 'off') { 'Ayarlardan kapalı' } else { 'Çalışmıyor' })

    $c = @($s.conflicts | Where-Object { $_ })
    if ($c.Count) {
        $ui.ProblemText.Text = "$($c -join ', ') çalışıyor. EMYDPI ile aynı işi yaptığı için ikisi birlikte çalışamaz. $(if (Is-Installed) { 'Onar' } else { 'Kur' })'a basınca durdurmayı seçebilirsin."
        $ui.ProblemBox.Visibility = 'Visible'
    } else { $ui.ProblemBox.Visibility = 'Collapsed' }

    if ($script:firstStatus) {
        $script:firstStatus = $false
        $svc = @($s.services)
        if ($svc.Count) {
            $ui.CbDiscord.IsChecked = $svc -contains 'Discord'; $ui.CbRoblox.IsChecked = $svc -contains 'Roblox'
            $ui.CbSteam.IsChecked = $svc -contains 'Steam'; $ui.CbEpic.IsChecked = $svc -contains 'Epic'
            $ui.CbWattpad.IsChecked = $svc -contains 'Wattpad'
        }
        $custom = @($s.custom | Where-Object { $_ })
        $ui.TxtCustomDomains.Text = ($custom -join "`r`n")
        if ($m) { Set-Choice $ui.ModePanel $m }
        Set-Choice $ui.DnsPanel ([string]$s.dnspref)
        $ui.SwBridge.IsChecked = $s.bridgeset -ne 'off'
        $ui.SwTray.IsChecked = $s.tray -ne 'off'
        $ui.SwLog.IsChecked = $s.loglevel -eq 'problems'
    }
    Update-Last
    Update-Buttons
}

function Refresh-Status {
    Start-Emy '-Action statusjson' {
        param($code, $all, $err)
        try {
            $json = ($all -split "`n" | Where-Object { $_.Trim().StartsWith('{') } | Select-Object -Last 1)
            Show-Status ($json | ConvertFrom-Json)
        } catch {
            Set-State '#A8323A' 0xE7BA 'Durum okunamadı' 'Windows Güvenliği koruma geçmişini ve PowerShell hata kaydını kontrol et.'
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

function Update-Last {
    $stamp = Get-LogStamp
    if ($stamp -eq $script:lastStamp) { return }
    $l = @(Read-Log -max 2KB)
    if (!$l.Count -and $stamp -ne 'missing') { $l = @(Read-Log) }
    if ($l.Count -or $stamp -eq 'missing') { $script:lastStamp = $stamp }
    if ($l.Count) { $x = $l[-1]; $ui.LastVal.Text = "$($x.T.Substring(0,5))  " + $x.L.Substring(4) } else { $ui.LastVal.Text = 'Henüz kayıt yok' }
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
                        elseif ($badCount) { "Son kayıtlarda $okCount bağlantı, $badCount sorun var. Sorunlar sürüyorsa Bağlantı testi'ni çalıştır." }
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
    $ui.WorkBox.Visibility = $(if ($on) { 'Visible' } else { 'Collapsed' })
    $ui.Facts.Visibility   = $(if ($on) { 'Collapsed' } else { 'Visible' })
}

$AfterAction = {
    param($code, $all, $err)
    $retry = @{ T = 'Tekrar dene'; S = 'Primary'; A = { Start-Install } }
    $close = @{ T = 'Kapat'; S = 'Btn' }
    $fromSettings = $script:returnToSettings
    $script:returnToSettings = $false
    switch ($code) {
        0 {
            if ($fromSettings) {
                $ui.TxtCustomDomains.Text = (Get-CustomInput).Text.Replace(',', "`r`n")
                Go 'NavSet'
                $failed = @($all -split "`r?`n" | Where-Object { $_ -match 'CDN taraması tamamlanamadı' } | ForEach-Object { $_ -replace '^\[i\] ', '' })
                if ($failed.Count) {
                    Show-Dialog 'Bazı siteler yanıt vermedi' ("Diğer siteler işlendi. Önceki kayıtlar korundu. Tümünü yenile ile tekrar deneyebilirsin.`r`n`r`n" + ($failed -join "`r`n"))
                }
            }
        }
        2 { Show-Dialog 'hosts dosyasına yazılamadı' "Windows Güvenliği koruma geçmişini ve dosya izinlerini kontrol et.`n`nPaketi resmî sürümün SHA-256 değeriyle doğrula. Yönetilen bir bilgisayarsa yöneticine danış." @($close, $retry) }
        3 { Show-Dialog 'Bu bilgisayarda çalışmaz' (($all -split "`n" | Where-Object { $_ -match '^\[!\]' }) -replace '^\[!\]\s*', '' -join "`n") }
        4 { $who = [regex]::Match($all, 'kullanıyor: (.+)').Groups[1].Value.Trim()
            Show-Dialog '443 portu dolu' "EMYDPI'nin kullandığı 443 portunu başka bir program kullanıyor:`n$who`n`nBu programı kapat, sonra tekrar dene." @($close, $retry) }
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
    $script:returnToSettings = $ui.NavSet.IsChecked
    Go 'NavHome'
    $ci = Get-CustomInput
    if ($ci.Error) { Show-Dialog 'Özel alan adları geçersiz' $ci.Error; return }
    Show-Work $true
    $set = Get-Settings
    $opts = "-Mode $($set.mode) -Dns $($set.dnspref) -Bridge $($set.bridgeset) -Tray $($set.tray) -LogLevel $($set.loglevel) -CustomDomains `"$($ci.Text)`""
    # Uygula, Onar ve tekrar deneme açık uygulamaları değiştirmesin.
    $opts += ' -NoAppRestart'
    if ($ci.Text -and ($script:refreshAllCdn -or $ci.Text -ne (Get-StatusCustom $script:status))) { $opts += ' -RefreshAllCdn' }
    elseif ($script:refreshCdnSite -and $script:refreshCdnSite -in ($ci.Text -split ',')) { $opts += " -RefreshCdn $script:refreshCdnSite" }
    Start-Emy "-Action install -Services `"$((Get-Selected) -join ',')`" $opts $script:installFlag" $AfterAction $ui.WorkList $ui.WorkScroll
}
function Ask-Install([switch]$RefreshAll, [string]$RefreshSite = '') {
    $script:refreshCdnSite = $RefreshSite
    $script:refreshAllCdn = [bool]$RefreshAll
    if (@(Get-Selected).Count -eq 0) { Show-Dialog 'Servis seçmedin' 'En az bir servis seç.'; return }
    $ci = Get-CustomInput
    if ($ci.Error) { Show-Dialog 'Özel alan adları geçersiz' $ci.Error; return }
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
$Pages = @{ NavHome = 'PageHome'; NavTest = 'PageTest'; NavLog = 'PageLog'; NavSet = 'PageSet'; NavHelp = 'PageHelp' }
function Show-Page([string]$nav) {
    foreach ($k in $Pages.Keys) { $ui[$Pages[$k]].Visibility = $(if ($k -eq $nav) { 'Visible' } else { 'Collapsed' }) }
    if ($nav -eq 'NavLog') { Update-Log -Force }
    elseif ($script:visibleRows.Count) { $ui.LogList.Children.Clear(); $script:visibleRows = @() }
    if ($nav -eq 'NavHome') { if (-not $script:busy) { Show-Work $false }; Update-Last }
}
function Go([string]$nav) { if (-not $ui[$nav].IsChecked) { $ui[$nav].IsChecked = $true } }
foreach ($k in @($Pages.Keys)) { $ui[$k].Add_Checked({ param($s, $e) Show-Page $s.Name }) }

$SetTabs = @{ TabGeneral = 'SetGeneral'; TabDns = 'SetDns'; TabMode = 'SetMode'; TabCare = 'SetCare' }
foreach ($k in @($SetTabs.Keys)) {
    $ui[$k].Add_Checked({ param($s, $e)
        foreach ($n in $SetTabs.Keys) { $ui[$SetTabs[$n]].Visibility = $(if ($n -eq $s.Name) { 'Visible' } else { 'Collapsed' }) }
    })
}

# ---------------- yardım ----------------
$Help = @(
    @('Discord "Checking for updates" ekranında kalıyor', 'Durum sayfasında Çalışıyor yazmıyorsa Başlat''a bas. Yazıyorsa Bağlantı testi''ni çalıştır: hattına uyan yöntemi bulur ve kaydeder. Hâlâ takılıyorsa Ayarlar > Bakım > Discord''u onar''a bas.'),
    @('Vodafone kullanıyorum, bağlanmıyor', 'Yöntem Otomatik, Ayarlar > Genel''deki Discord güncelleme köprüsü açık olsun. Bağlantı testi''ni çalıştır, ardından Ayarlar > Bakım > Discord''u onar''a bas. Yine olmazsa "Sorunu bize bildir" ile raporu gönder; hattında hangi yöntemin geçtiğini rapordan görüyoruz.'),
    @('Antivirüs uyarı veriyor veya kurulum yarım kalıyor', 'Antivirüsünü kapatma. Uyarının adını ve gösterdiği dosyayı not et, EMYDPI''yi yalnızca GitHub sayfamızdan yeniden indir. Adım adım anlatım GitHub''daki Sorun çözme sayfasında.'),
    @('GoodbyeDPI, zapret veya SplitWire kullanıyordum', 'İkisi aynı anda çalışamaz. Önce onu kaldır, sonra EMYDPI''de Onar''a bas.'),
    @('Roblox açılmıyor', 'Roblox''u görev yöneticisinden tamamen kapatıp yeniden aç. Durum sayfasında Roblox''un açık olduğundan emin ol.'),
    @('Tarayıcıdan giremiyorum', 'Tarayıcının ayarlarından "Güvenli DNS"i kapat ve tarayıcıyı yeniden başlat.'),
    @('EMYDPI klasörünü taşıdım', 'Yeni yerinden EMYDPI.bat''ı açıp Onar''a bas.')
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
$ui.BackBtn.Add_Click({ Show-Work $false })
$ui.ApplyBtn.Add_Click({ Ask-Install })
foreach ($k in 'SwBridge', 'SwTray', 'SwLog') { $ui[$k].Add_Click({ Update-Buttons }) }
$ui.ResetSetBtn.Add_Click({
    Set-Choice $ui.ModePanel 'auto'; Set-Choice $ui.DnsPanel 'auto'
    $ui.SwBridge.IsChecked = $true; $ui.SwTray.IsChecked = $true; $ui.SwLog.IsChecked = $false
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
$ui.CbSteam.Add_Click({ Update-Buttons })
$ui.CbEpic.Add_Click({ Update-Buttons })
$ui.CbWattpad.Add_Click({ Update-Buttons })
$ui.TxtCustomDomains.Add_TextChanged({ Update-Buttons })
# Geçerli bir yapıştırmayı tek işlemde satırlara ayır. Hatalı girdiyi düzenlenebilir bırak.
[Windows.DataObject]::AddPastingHandler($ui.TxtCustomDomains, [Windows.DataObjectPastingEventHandler]{
    param($box, $eventArgs)
    if (-not $eventArgs.DataObject.GetDataPresent([Windows.DataFormats]::UnicodeText)) { return }
    $raw = [string]$eventArgs.DataObject.GetData([Windows.DataFormats]::UnicodeText)
    try { $rows = @(ConvertTo-CustomInput $raw) } catch { return }
    if (-not $rows.Count) { return }
    $start = $box.SelectionStart
    $end = $start + $box.SelectionLength
    $text = $rows -join "`r`n"
    if ($start -gt 0 -and $box.Text[$start - 1] -notmatch '\s') { $text = "`r`n" + $text }
    if ($end -lt $box.Text.Length -and $box.Text[$end] -notmatch '\s') { $text += "`r`n" }
    $eventArgs.CancelCommand()
    $box.SelectedText = $text
    $box.Select($start + $text.Length, 0)
    if ($box.CaretIndex -eq $box.Text.Length) { $box.ScrollToEnd() }
})

function Get-CdnReport([string[]]$Sites, $Status) {
    $groups = @{}
    foreach ($pair in @($Status.cdn)) {
        if (-not $pair) { continue }
        $owner, $name = $pair -split '\|', 2
        if (-not $groups.ContainsKey($owner)) { $groups[$owner] = [Collections.Generic.List[string]]::new() }
        $groups[$owner].Add($name)
    }
    $sections = for ($i = 0; $i -lt $Sites.Count; $i++) {
        $site = $Sites[$i]
        $names = @($groups[$site] | Where-Object { $_ } | Sort-Object -Unique)
        $description = $(if (@($Status.custom) -notcontains $site) { 'Uygula ile taranacak.' }
            elseif (-not $names.Count) { 'Kayıtlı kaynak yok.' }
            else { $names -join "`r`n" })
        "$($i + 1). $site  ·  $($names.Count) adres`r`n$description"
    }
    return ($sections -join "`r`n`r`n")
}

$ui.FindCdnBtn.Add_Click({
    $ci = Get-CustomInput
    if ($ci.Error -or -not $ci.Text) { return }
    $sites = @($ci.Text -split ',')
    $buttons = @(@{ T = 'Kapat'; S = 'Btn' })
    if ($ui.RefreshAllBtn.IsEnabled) {
        $box = $ui.TxtCustomDomains
        $line = ($box.Text.Substring(0, $box.CaretIndex) -split "\n").Count - 1
        $selected = @(ConvertTo-CustomInput (($box.Text -split "\n")[$line]))
        if ($sites.Count -gt 1 -and $selected.Count -eq 1) {
            $script:cdnSite = $selected[0]
            $number = [Array]::IndexOf($sites, $script:cdnSite) + 1
            $buttons += @{ T = "$number. siteyi yenile"; S = 'Btn'; A = { Ask-Install -RefreshSite $script:cdnSite } }
        }
        $buttons += @{ T = 'Tümünü yenile'; S = 'Primary'; A = { Ask-Install -RefreshAll } }
    }
    Show-Dialog "CDN listesi · $($sites.Count) site" (Get-CdnReport $sites $script:status) $buttons
})
$ui.RefreshAllBtn.Add_Click({ Ask-Install -RefreshAll })

$ui.PowerBtn.Add_Click({
    Show-Work $true
    Start-Emy $(if ($script:status.proxy) { '-Action stop' } else { '-Action start -NoAppRestart' }) $AfterAction $ui.WorkList $ui.WorkScroll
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
        $bad = @(Read-Log | Where-Object { $_.L.StartsWith('[!]') } | Select-Object -Last 10 | ForEach-Object { "$($_.T) $($_.L)" })
        $txt = "EMYDPI $Version bağlantı raporu`r`nTarih: $(Get-Date -Format 'yyyy-MM-dd HH:mm')`r`nWindows: $os`r`nAntivirüs: $av`r`nYöntem ayarı: $(if ($script:status.mode) { $script:status.mode } else { 'görev ayarı okunamadı' })`r`n`r`n" +
               ($all.Trim() -replace "`r?`n", "`r`n") + $(if ($bad.Count) { "`r`n`r`n# Son sorunlar`r`n" + ($bad -join "`r`n") } else { '' })
        $script:report = $txt
        try { [IO.File]::WriteAllText($Report, $txt, (New-Object Text.UTF8Encoding $true)) } catch { }
        $ui.CopyBtn.IsEnabled = $true; $ui.IssueBtn.IsEnabled = $true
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
$ui.AskBtn.Add_Click({ Open-Url "$Repo/issues/new/choose" })
$ui.UpdateBtn.Add_Click({ Open-Url "$Repo/releases/latest" })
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
            if ($tag -and [version]($tag.TrimStart('v')) -gt [version]$Version) { $ui.UpdateBtn.Content = "Yeni sürüm: $tag"; $ui.UpdateBtn.Visibility = 'Visible' }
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
