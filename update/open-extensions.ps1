param([switch]$Uninstall)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
[Windows.Forms.Application]::EnableVisualStyles()
function Notice($text) {
    [void][Windows.Forms.MessageBox]::Show($text,'FXT Team New Tab')
}
$folder = Join-Path (Split-Path $PSScriptRoot) 'extension'
$exe = foreach ($base in $env:LOCALAPPDATA,$env:ProgramFiles,${env:ProgramFiles(x86)}) {
    if ($base) {
        $candidate = Join-Path $base 'Google/Chrome/Application/chrome.exe'
        if (Test-Path -LiteralPath $candidate) { $candidate; break }
    }
}
function Confirm-Cleanup {
    $answer = [Windows.Forms.MessageBox]::Show(
        'Вы удалили FXT Team New Tab во всех профилях Chrome? Удалить общие файлы расширения и расписание автообновлений?',
        'Полное удаление FXT Team New Tab', 'YesNo', 'Question', 'Button2')
    if ($answer -eq 'Yes') { exit 20 }
    exit 0
}
if (!$exe) {
    if ($Uninstall) { Confirm-Cleanup }
    Notice "Файлы готовы в папке $folder. Google Chrome не найден. Если браузер установлен в другом месте, откройте chrome://extensions/ вручную и загрузите эту папку."
    return
}
$data = Join-Path $env:LOCALAPPDATA 'Google/Chrome/User Data'
$state = Join-Path $data 'Local State'
$profiles = @()
if (Test-Path -LiteralPath $state) {
    $cache = (Get-Content -Raw -Encoding UTF8 -LiteralPath $state | ConvertFrom-Json).profile.info_cache
    $profiles = @($cache.PSObject.Properties | Where-Object {
        $_.MemberType -eq 'NoteProperty' -and $_.Name -notin '.','..','Guest Profile','System Profile' -and
        $_.Name.IndexOfAny([IO.Path]::GetInvalidFileNameChars()) -lt 0 -and
        (Test-Path -LiteralPath (Join-Path $data $_.Name) -PathType Container)
    } | Sort-Object Name | ForEach-Object {
        [pscustomobject]@{ Key=$_.Name; Label=('{0} ({1})' -f $_.Value.name,$_.Name) }
    })
}
if (!$profiles.Count) { $profiles = @([pscustomobject]@{ Key='Default'; Label='Основной профиль' }) }

Add-Type -AssemblyName PresentationFramework
[xml]$layout = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        Title="Подключение FXT Team New Tab" Width="540" SizeToContent="Height"
        MinWidth="370" WindowStartupLocation="CenterScreen" ResizeMode="CanResize"
        FontFamily="Segoe UI" FontSize="14" Foreground="White">
  <Window.Resources>
    <Style TargetType="CheckBox">
      <Setter Property="Foreground" Value="White"/><Setter Property="Margin" Value="0,4"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="CheckBox">
            <Border Name="Row" Background="#242426" BorderBrush="Transparent" BorderThickness="2" CornerRadius="10" Padding="10,7">
              <DockPanel>
                <Border Name="Box" Width="24" Height="24" CornerRadius="6" BorderThickness="2" BorderBrush="#666668" Margin="0,0,12,0">
                  <Path Name="Tick" Visibility="Hidden" Data="M 1,5 L 5,9 L 12,1" Stroke="White" StrokeThickness="2"
                        StrokeLineJoin="Round" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                </Border>
                <ContentPresenter VerticalAlignment="Center" RecognizesAccessKey="True"/>
              </DockPanel>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Row" Property="Background" Value="#303033"/></Trigger>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="Box" Property="Background" Value="#2B7FFF"/>
                <Setter TargetName="Box" Property="BorderBrush" Value="#2B7FFF"/>
                <Setter TargetName="Tick" Property="Visibility" Value="Visible"/>
                <Setter TargetName="Row" Property="BorderBrush" Value="#205DB4"/>
                <Setter TargetName="Row" Property="Background" Value="#303033"/>
              </Trigger>
              <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="Row" Property="BorderBrush" Value="#90BFFF"/></Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter TargetName="Row" Property="Opacity" Value=".75"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>
  <Window.Background>
    <LinearGradientBrush StartPoint="0,0" EndPoint="1,1">
      <GradientStop Color="#392D50" Offset="0"/><GradientStop Color="#1E293B" Offset=".5"/>
      <GradientStop Color="#17243A" Offset="1"/>
    </LinearGradientBrush>
  </Window.Background>
  <ScrollViewer VerticalScrollBarVisibility="Auto">
    <Border Margin="16" Padding="24" CornerRadius="16" Background="#F218181B" BorderBrush="#1AFFFFFF" BorderThickness="1">
      <StackPanel>
        <DockPanel Margin="0,0,0,16">
          <Image Name="Logo" Width="44" Height="44" Margin="0,0,12,0" DockPanel.Dock="Left"/>
          <StackPanel VerticalAlignment="Center">
            <TextBlock FontSize="20" FontWeight="SemiBold" Text="FXT Team New Tab"/>
            <TextBlock Name="Subtitle" Foreground="#CBD5E1" Text="Подключение к Google Chrome"/>
          </StackPanel>
        </DockPanel>
        <Border BorderBrush="#1AFFFFFF" BorderThickness="0,1,0,0" Padding="0,14,0,0">
          <TextBlock Name="Prompt" TextWrapping="Wrap" Text="Выберите профили, в которых хотите подключить расширение."/>
        </Border>
        <CheckBox Name="AllProfiles" Content="Все профили"/>
        <Border Margin="0,0,0,8">
          <ScrollViewer MaxHeight="230" VerticalScrollBarVisibility="Auto"><StackPanel Name="Profiles"/></ScrollViewer>
        </Border>
        <CheckBox Name="Updates" Content="Ежедневные автообновления">
          <CheckBox.Template>
            <ControlTemplate TargetType="CheckBox">
              <Border Name="Setting" BorderThickness="1" BorderBrush="Transparent" CornerRadius="8" Background="Transparent" Padding="4,6">
                <DockPanel>
                  <Border Name="Track" DockPanel.Dock="Right" Width="48" Height="28" CornerRadius="14" Padding="4" Background="#464649">
                    <Ellipse Name="Thumb" Fill="White" Width="20" Height="20" HorizontalAlignment="Left"/>
                  </Border>
                  <ContentPresenter VerticalAlignment="Center"/>
                </DockPanel>
              </Border>
              <ControlTemplate.Triggers>
                <Trigger Property="IsChecked" Value="True">
                  <Setter TargetName="Track" Property="Background" Value="#2B7FFF"/>
                  <Setter TargetName="Thumb" Property="HorizontalAlignment" Value="Right"/>
                </Trigger>
                <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="Setting" Property="BorderBrush" Value="#90BFFF"/></Trigger>
              </ControlTemplate.Triggers>
            </ControlTemplate>
          </CheckBox.Template>
        </CheckBox>
        <Button Name="Continue" Margin="0,14,0,0" Padding="12,9" FontWeight="SemiBold" IsDefault="True">
          <Button.Template>
            <ControlTemplate TargetType="Button">
              <Border Name="Surface" Background="#2B7FFF" CornerRadius="14" Padding="{TemplateBinding Padding}">
                <ContentPresenter HorizontalAlignment="Center" TextElement.Foreground="White"/>
              </Border>
              <ControlTemplate.Triggers>
                <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Surface" Property="Background" Value="#196DE7"/></Trigger>
                <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="Surface" Property="Background" Value="#205DB4"/></Trigger>
                <Trigger Property="IsEnabled" Value="False"><Setter TargetName="Surface" Property="Opacity" Value=".5"/></Trigger>
              </ControlTemplate.Triggers>
            </ControlTemplate>
          </Button.Template>
          Скопировать путь и открыть Chrome
        </Button>
      </StackPanel>
    </Border>
  </ScrollViewer>
</Window>
'@
$reader = New-Object Xml.XmlNodeReader $layout
try { $form = [Windows.Markup.XamlReader]::Load($reader) } finally { $reader.Close() }
$form.MaxHeight = [Windows.SystemParameters]::WorkArea.Height
$icon = Join-Path $folder 'icons/icon48.png'
if (Test-Path -LiteralPath $icon) {
    $image = [Windows.Media.Imaging.BitmapImage]::new()
    $stream = [IO.File]::OpenRead($icon)
    try {
        $image.BeginInit()
        $image.CacheOption = 'OnLoad'
        $image.StreamSource = $stream
        $image.EndInit()
        $image.Freeze()
    } finally { $stream.Dispose() }
    $form.Icon = $image
    $form.FindName('Logo').Source = $image
}
$list = $form.FindName('Profiles')
$all = $form.FindName('AllProfiles')
$go = $form.FindName('Continue')
if ($Uninstall) {
    $form.Title = 'Удаление FXT Team New Tab'
    $form.FindName('Subtitle').Text = 'Удаление из Google Chrome'
    $form.FindName('Prompt').Text = 'Выберите профили, из которых хотите удалить расширение.'
    $form.FindName('Updates').Visibility = 'Collapsed'
    $go.Content = 'Открыть Chrome для удаления'
}
$go.IsEnabled = $profiles.Count -eq 1
foreach ($p in $profiles) {
    $box = New-Object Windows.Controls.CheckBox
    $box.Content = $p.Label
    $box.Tag = $p
    $box.IsChecked = $profiles.Count -eq 1
    $box.Add_Checked({ $go.IsEnabled = $true })
    $box.Add_Unchecked({ $go.IsEnabled = @($list.Children | Where-Object IsChecked).Count -gt 0 })
    [void]$list.Children.Add($box)
}
if ($profiles.Count -eq 1) { $all.Visibility = 'Collapsed' }
$all.Add_Checked({
    foreach ($box in $list.Children) { $box.IsChecked = $true }
    $list.IsEnabled = $false
})
$all.Add_Unchecked({
    $list.IsEnabled = $true
    foreach ($box in $list.Children) { $box.IsChecked = $false }
})
$go.Add_Click({ $form.DialogResult = $true })
if ($form.ShowDialog() -ne $true) { return }
$selected = @($list.Children | Where-Object IsChecked | ForEach-Object { $_.Tag })
$enable = $form.FindName('Updates').IsChecked
if ($enable) {
    try { & (Join-Path $PSScriptRoot 'windows.ps1') -Action Enable }
    catch { Notice "Не удалось включить автообновления. Подключение в Chrome можно продолжить. $($_.Exception.Message)" }
}
$guide = ([uri](Join-Path $PSScriptRoot 'install-help.html')).AbsoluteUri
Add-Type -Namespace FXT -Name ChromeWindow -MemberDefinition @"
private delegate bool EnumCallback(System.IntPtr hwnd, System.IntPtr unused);
[System.Runtime.InteropServices.DllImport("user32.dll")] private static extern bool EnumWindows(EnumCallback callback, System.IntPtr data);
[System.Runtime.InteropServices.DllImport("user32.dll", CharSet=System.Runtime.InteropServices.CharSet.Unicode)]
private static extern int GetWindowText(System.IntPtr hwnd, System.Text.StringBuilder text, int length);
[System.Runtime.InteropServices.DllImport("user32.dll")] private static extern uint GetWindowThreadProcessId(System.IntPtr hwnd, out uint pid);
[System.Runtime.InteropServices.DllImport("user32.dll")] private static extern bool PostMessage(System.IntPtr hwnd, uint message, System.IntPtr command, System.IntPtr data);
public static bool OpenExtensions(string title) {
    bool sent = false;
    EnumWindows(delegate(System.IntPtr hwnd, System.IntPtr unused) {
        var text = new System.Text.StringBuilder(512);
        GetWindowText(hwnd, text, text.Capacity);
        if (!text.ToString().StartsWith(title, System.StringComparison.Ordinal)) return true;
        uint pid;
        GetWindowThreadProcessId(hwnd, out pid);
        using (var process = System.Diagnostics.Process.GetProcessById((int)pid)) {
            if (process.ProcessName != "chrome") return true;
        }
        // WM_COMMAND: Chromium's IDC_MANAGE_EXTENSIONS menu action.
        sent = PostMessage(hwnd, 0x0111, new System.IntPtr(40022), System.IntPtr.Zero);
        return !sent;
    }, System.IntPtr.Zero);
    return sent;
}
"@
foreach ($p in $selected) {
    if ($p -ne $selected[0]) {
        $answer = [Windows.Forms.MessageBox]::Show("Следующий профиль — $($p.Label). Завершите действия в предыдущем окне и нажмите ОК. Отмена завершит мастер.",'FXT Team New Tab','OKCancel')
        if ($answer -ne 'OK') { return }
    }
    $copied = 0
    if (!$Uninstall) { try { [Windows.Forms.Clipboard]::SetText($folder); $copied = 1 } catch {} }
    $title = 'FXT Team New Tab ' + [guid]::NewGuid().ToString('N')
    $url = $guide + '#folder=' + [uri]::EscapeDataString($folder) + '&profile=' + [uri]::EscapeDataString($p.Label) + '&copied=' + $copied
    if ($Uninstall) { $url += '&mode=uninstall' }
    $url += '&window=' + [uri]::EscapeDataString($title)
    Start-Process -FilePath $exe -ArgumentList ('--profile-directory="'+$p.Key+'" --new-window "'+$url+'"')
    $deadline = [DateTime]::UtcNow.AddSeconds(8)
    do {
        if ([FXT.ChromeWindow]::OpenExtensions($title)) { break }
        Start-Sleep -Milliseconds 150
    } while ([DateTime]::UtcNow -lt $deadline)
}

if ($Uninstall) {
    if ($selected.Count -eq $profiles.Count) { Confirm-Cleanup }
    Notice 'Завершите удаление в выбранном профиле Chrome. Общие файлы и расписание сохранены для остальных профилей.'
}
