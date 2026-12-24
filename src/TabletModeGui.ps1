# Touch-friendly window for choosing how Windows picks its tablet/desktop posture:
#   FORCE DESKTOP      - holds ConvertibleSlateMode = 1 via the "ForceSlateMode" task
#   LET WINDOWS DECIDE - removes the task and hands the value back to Windows
#                        (1 if a Surface Type Cover is present, otherwise 0)
# The task runs Watch-SlateMode.ps1 elevated at every logon.
# There is no "force tablet": holding the value at 0 does not override Windows 11's
# own posture rules when a keyboard is attached, so it would do nothing useful.
#
# Asks for elevation once at launch. With -Mode, applies that mode without
# showing the window (used by Uninstall.ps1).

param(
    [ValidateSet('Auto', 'Desktop')][string]$Mode,
    [string]$User = "$env:USERDOMAIN\$env:USERNAME"
)

$TaskName    = 'ForceSlateMode'
$LegacyTask  = 'ForceDesktopMode'            # created by the old two-way toggle
$Watcher     = Join-Path $PSScriptRoot 'Watch-SlateMode.ps1'
$RegPath     = 'HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl'

# --- self-elevate (pass the original user so the task is created for them) ---
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
           ).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden',
                 '-File', "`"$PSCommandPath`"", '-User', "`"$User`"")
    if ($Mode) {
        # Headless: wait so callers (Uninstall.ps1) know when it is done.
        try {
            $p = Start-Process powershell.exe -Verb RunAs -WindowStyle Hidden -Wait -PassThru `
                    -ArgumentList ($argList + @('-Mode', $Mode)) -ErrorAction Stop
            exit $p.ExitCode
        }
        catch { Write-Error $_; exit 1 }   # e.g. UAC prompt declined
    }
    Start-Process powershell.exe -Verb RunAs -WindowStyle Hidden -ArgumentList $argList
    return
}

Add-Type -Namespace SlateMode -Name Native -MemberDefinition @'
[DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
public static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint Msg, UIntPtr wParam,
    string lParam, uint fuFlags, uint uTimeout, out UIntPtr lpdwResult);
'@

# ------------------------------------------------------------------ backend --

function Get-SlateValue {
    (Get-ItemProperty $RegPath -ErrorAction SilentlyContinue).ConvertibleSlateMode
}

function Set-SlateMode([int]$Value) {
    Set-ItemProperty $RegPath -Name ConvertibleSlateMode -Value $Value -Type DWord -ErrorAction Stop
    $r = [UIntPtr]::Zero
    [void][SlateMode.Native]::SendMessageTimeout([IntPtr]0xffff, 0x1A, [UIntPtr]::Zero,
        'ConvertibleSlateMode', 2, 1000, [ref]$r)
}

# Returns @{ Mode = 'Auto'|'Desktop'; NeedsRepair = bool }.
# NeedsRepair: the task is the legacy one, points at a watcher that moved, or is
# a leftover "force tablet" task (-Value 0), which is switched back to Auto.
function Get-CurrentMode {
    $task = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    if ($task) {
        $args0 = $task.Actions[0].Arguments
        if ($args0 -match '-Value\s+0') { return @{ Mode = 'Auto'; NeedsRepair = $true } }
        return @{ Mode = 'Desktop'; NeedsRepair = ($args0 -notlike "*$Watcher*") }
    }
    if (Get-ScheduledTask -TaskName $LegacyTask -ErrorAction SilentlyContinue) {
        return @{ Mode = 'Desktop'; NeedsRepair = $true }
    }
    @{ Mode = 'Auto'; NeedsRepair = $false }
}

function Remove-ForceTask {
    foreach ($name in $TaskName, $LegacyTask) {
        if (Get-ScheduledTask -TaskName $name -ErrorAction SilentlyContinue) {
            Stop-ScheduledTask       -TaskName $name -ErrorAction SilentlyContinue
            Unregister-ScheduledTask -TaskName $name -Confirm:$false -ErrorAction Stop
        }
    }
    # Stop-ScheduledTask returns before the watcher is gone (and may only kill its
    # conhost parent). Kill the watcher explicitly and wait, or it will see our
    # next write and flip the value straight back.
    $procs = Get-CimInstance Win32_Process -Filter "Name='powershell.exe' OR Name='conhost.exe'" |
             Where-Object { $_.CommandLine -like '*Watch-SlateMode.ps1*' -or
                            $_.CommandLine -like '*Watch-DesktopMode.ps1*' }
    foreach ($p in $procs) { Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue }
    foreach ($p in $procs) { Wait-Process -Id $p.ProcessId -Timeout 5 -ErrorAction SilentlyContinue }
}

function Set-Mode([ValidateSet('Auto', 'Desktop')][string]$Target) {
    Remove-ForceTask

    if ($Target -eq 'Auto') {
        $cover = Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue |
                 Where-Object FriendlyName -like '*Type Cover*'
        $value = if ($cover) { 1 } else { 0 }
        Set-SlateMode $value
        Start-Sleep -Milliseconds 1500
        if ((Get-SlateValue) -ne $value) { Set-SlateMode $value }   # one retry if something raced us
        return
    }

    $value  = 1
    $action = New-ScheduledTaskAction -Execute 'conhost.exe' -Argument (
        "--headless powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$Watcher`" -Value $value")
    $trigger   = New-ScheduledTaskTrigger -AtLogOn -User $User
    $principal = New-ScheduledTaskPrincipal -UserId $User -LogonType Interactive -RunLevel Highest
    $settings  = New-ScheduledTaskSettingsSet -ExecutionTimeLimit ([TimeSpan]::Zero) `
                    -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -MultipleInstances IgnoreNew

    Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger `
        -Principal $principal -Settings $settings -ErrorAction Stop `
        -Description "Holds ConvertibleSlateMode=$value. Change with the Tablet Mode app." | Out-Null
    Set-SlateMode $value
    Start-ScheduledTask -TaskName $TaskName -ErrorAction Stop
}

# ----------------------------------------------------------------- headless --

if ($Mode) {
    try   { Set-Mode $Mode; exit 0 }
    catch { Write-Error $_; exit 1 }
}

# ---------------------------------------------------------------------- GUI --

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

[xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Tablet Mode" Width="440" Height="440" MinWidth="320" MinHeight="360"
        WindowStartupLocation="CenterScreen" Background="#F3F3F3"
        FontFamily="Segoe UI Variable Text, Segoe UI">
  <Window.Resources>
    <Style x:Key="ModeButton" TargetType="RadioButton">
      <Setter Property="GroupName" Value="Mode"/>
      <Setter Property="Margin" Value="0,0,0,12"/>
      <Setter Property="MinHeight" Value="100"/>
      <Setter Property="Background" Value="White"/>
      <Setter Property="Foreground" Value="#1A1A1A"/>
      <Setter Property="BorderBrush" Value="#D6D6D6"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Stylus.IsPressAndHoldEnabled" Value="False"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="RadioButton">
            <Border x:Name="Bd" Background="{TemplateBinding Background}"
                    BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1"
                    CornerRadius="10" Padding="20,14">
              <ContentPresenter VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="#F9F9F9"/>
              </Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="#EBEBEB"/>
              </Trigger>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="#0067C0"/>
                <Setter TargetName="Bd" Property="BorderBrush" Value="#0067C0"/>
                <Setter Property="Foreground" Value="White"/>
              </Trigger>
              <Trigger Property="IsEnabled" Value="False">
                <Setter TargetName="Bd" Property="Opacity" Value="0.55"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Glyph" TargetType="TextBlock">
      <Setter Property="FontFamily" Value="Segoe Fluent Icons, Segoe MDL2 Assets"/>
      <Setter Property="FontSize" Value="34"/>
      <Setter Property="VerticalAlignment" Value="Center"/>
      <Setter Property="Margin" Value="0,0,20,0"/>
    </Style>
    <Style x:Key="Label" TargetType="TextBlock">
      <Setter Property="FontSize" Value="22"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
    </Style>
    <Style x:Key="Hint" TargetType="TextBlock">
      <Setter Property="FontSize" Value="14"/>
      <Setter Property="Opacity" Value="0.8"/>
      <Setter Property="TextWrapping" Value="Wrap"/>
      <Setter Property="Margin" Value="0,2,0,0"/>
    </Style>
  </Window.Resources>

  <DockPanel Margin="20">
    <TextBlock DockPanel.Dock="Top" Text="Tablet mode" FontSize="28" FontWeight="SemiBold"
               Foreground="#1A1A1A" Margin="2,0,0,16"/>

    <StackPanel DockPanel.Dock="Bottom" Margin="2,4,0,0">
      <TextBlock x:Name="PostureText" FontSize="16" Foreground="#1A1A1A" TextWrapping="Wrap"/>
      <TextBlock x:Name="MessageText" FontSize="14" Foreground="#5C5C5C" TextWrapping="Wrap"
                 Margin="0,4,0,0"/>
    </StackPanel>

    <ScrollViewer VerticalScrollBarVisibility="Auto" PanningMode="VerticalOnly">
      <StackPanel>
        <RadioButton x:Name="BtnDesktop" Tag="Desktop" Style="{StaticResource ModeButton}">
          <Grid>
            <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition/></Grid.ColumnDefinitions>
            <TextBlock Style="{StaticResource Glyph}" Text="&#xE7F4;"/>
            <StackPanel Grid.Column="1" VerticalAlignment="Center">
              <TextBlock Style="{StaticResource Label}" Text="Force desktop"/>
              <TextBlock Style="{StaticResource Hint}" Text="Stay in desktop posture, e.g. with a Bluetooth keyboard"/>
            </StackPanel>
          </Grid>
        </RadioButton>
        <RadioButton x:Name="BtnAuto" Tag="Auto" Style="{StaticResource ModeButton}">
          <Grid>
            <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition/></Grid.ColumnDefinitions>
            <TextBlock Style="{StaticResource Glyph}" Text="&#xE895;"/>
            <StackPanel Grid.Column="1" VerticalAlignment="Center">
              <TextBlock Style="{StaticResource Label}" Text="Let Windows decide"/>
              <TextBlock Style="{StaticResource Hint}" Text="Follow the Type Cover, as Windows normally does"/>
            </StackPanel>
          </Grid>
        </RadioButton>
      </StackPanel>
    </ScrollViewer>
  </DockPanel>
</Window>
'@

$window  = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
$buttons = @{
    Desktop = $window.FindName('BtnDesktop')
    Auto    = $window.FindName('BtnAuto')
}
$postureText = $window.FindName('PostureText')
$messageText = $window.FindName('MessageText')
$script:current = $null

function Show-Message([string]$Text, [switch]$IsError) {
    $messageText.Text = $Text
    $color = if ($IsError) { '#C42B1C' } else { '#5C5C5C' }
    $messageText.Foreground = (New-Object Windows.Media.BrushConverter).ConvertFromString($color)
}

function Update-View {
    $state = Get-CurrentMode
    $script:current = $state.Mode
    foreach ($k in $buttons.Keys) { $buttons[$k].IsChecked = ($k -eq $state.Mode) }
    $posture = switch (Get-SlateValue) { 0 { 'tablet' } 1 { 'desktop' } default { 'unknown' } }
    $postureText.Text = "Windows is in $posture posture."
    $state
}

function Invoke-ModeChange([string]$Target, [string]$Done) {
    foreach ($b in $buttons.Values) { $b.IsEnabled = $false }
    Show-Message 'Switching...'
    # Let WPF paint the disabled state and message before the blocking work.
    $window.Dispatcher.Invoke([Windows.Threading.DispatcherPriority]::Background, [action]{})
    try {
        Set-Mode $Target
        [void](Update-View)
        Show-Message $Done
    }
    catch {
        [void](Update-View)
        Show-Message "Could not switch: $($_.Exception.Message)" -IsError
    }
    finally {
        foreach ($b in $buttons.Values) { $b.IsEnabled = $true }
    }
}

$labels = @{ Desktop = 'Desktop mode forced.'; Auto = 'Windows decides automatically.' }

foreach ($b in $buttons.Values) {
    $b.Add_Click({
        param($btn, $e)
        $target = [string]$btn.Tag
        if ($target -eq $script:current) { return }
        Invoke-ModeChange $target $labels[$target]
    })
}

$initial = Update-View
$window.Add_ContentRendered({
    if ($initial.NeedsRepair) {
        # Old ForceDesktopMode task, a leftover force-tablet task, or the repo
        # moved: re-apply the mode so the task is current.
        Invoke-ModeChange $initial.Mode 'Updated an outdated startup task.'
    }
})

[void]$window.ShowDialog()
