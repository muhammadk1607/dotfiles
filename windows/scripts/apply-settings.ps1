# Windows settings that match the COSMIC ones in config/cosmic/. Values are
# read from those files, so changing COSMIC and running
# scripts/export-cosmic-config.sh carries over to Windows too.
#
# Carried over: dark mode, accent colour, wallpaper, clock format, first day
# of the week, keyboard layouts and repeat rate, never sleeping or blanking
# the screen, and the panel never auto-hiding. COSMIC's top panel has no
# Windows equivalent (Windows 11 keeps the taskbar at the bottom), and tiling
# and focus-follows-mouse aren't set up.

. "$PSScriptRoot/../lib/common.ps1"

$cosmic = Join-Path $DotfilesRoot 'config/cosmic'

# The raw text of one COSMIC setting, or nothing if it isn't tracked.
function Get-CosmicValue([string]$Component, [string]$Key) {
    $file = Get-ChildItem (Join-Path $cosmic $Component) -Recurse -Filter $Key -File -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if ($file) { (Get-Content -Raw $file.FullName).Trim() }
}

Write-Step 'Theme'

$personalize = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Themes\Personalize'
$light = if ((Get-CosmicValue 'com.system76.CosmicTheme.Mode' 'is_dark') -eq 'false') { 1 } else { 0 }
Set-RegistryValue $personalize AppsUseLightTheme $light
Set-RegistryValue $personalize SystemUsesLightTheme $light
Write-Info $(if ($light) { 'Light mode' } else { 'Dark mode' })

# COSMIC stores the accent as Some("#RRGGBBAA"); None means its default, which
# here means letting Windows pick one from the wallpaper.
$accent = Get-CosmicValue 'com.system76.CosmicTheme.Dark.Builder' 'accent'
if ($accent -match '#([0-9A-Fa-f]{2})([0-9A-Fa-f]{2})([0-9A-Fa-f]{2})') {
    $r = [Convert]::ToByte($Matches[1], 16)
    $g = [Convert]::ToByte($Matches[2], 16)
    $b = [Convert]::ToByte($Matches[3], 16)
    # Windows stores accents as 0xAABBGGRR, and the start menu palette as eight
    # RGBA shades; one shade repeated is enough for it to use the colour.
    $abgr = [BitConverter]::ToInt32([byte[]]@($r, $g, $b, 0xFF), 0)
    $palette = [byte[]](@(1..8 | ForEach-Object { $r, $g, $b, 0 }))
    Set-RegistryValue 'HKCU:\Control Panel\Desktop' AutoColorization 0
    Set-RegistryValue 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Accent' AccentColorMenu $abgr
    Set-RegistryValue 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Accent' StartColorMenu $abgr
    Set-RegistryValue 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Accent' AccentPalette $palette -Type Binary
    Set-RegistryValue 'HKCU:\SOFTWARE\Microsoft\Windows\DWM' AccentColor $abgr
    Write-Info "Accent colour #$($Matches[1])$($Matches[2])$($Matches[3])"
} else {
    Set-RegistryValue 'HKCU:\Control Panel\Desktop' AutoColorization 1
    Write-Info 'Accent colour picked from the wallpaper'
}

Write-Step 'Wallpaper'

# COSMIC records the full path, e.g. Path("/home/me/Pictures/wallpapers/red-sunset.png").
# Only the file name matters; the assets step copies the same files here.
$background = Get-CosmicValue 'com.system76.CosmicBackground' 'all'
if ($background -match 'Path\("[^"]*/([^"/]+)"\)') {
    $name = $Matches[1]
    $wallpaper = Join-Path ([Environment]::GetFolderPath('MyPictures')) "wallpapers\$name"
    if (-not (Test-Path $wallpaper)) { $wallpaper = Join-Path $DotfilesRoot "wallpapers/$name" }
    if (Test-Path $wallpaper) {
        # 10 = Fill, COSMIC's "Zoom".
        Set-RegistryValue 'HKCU:\Control Panel\Desktop' WallpaperStyle '10' -Type String
        Set-RegistryValue 'HKCU:\Control Panel\Desktop' TileWallpaper '0' -Type String
        Add-Type -Namespace Dotfiles -Name Wallpaper -MemberDefinition @'
[DllImport("user32.dll", CharSet = CharSet.Unicode)]
public static extern int SystemParametersInfo(int action, int param, string value, int flags);
'@
        # SPI_SETDESKWALLPAPER, saved to the profile and broadcast to open apps.
        [Dotfiles.Wallpaper]::SystemParametersInfo(0x14, 0, (Resolve-Path $wallpaper).Path, 0x3) | Out-Null
        Write-Info $name
    } else {
        Write-Warn "COSMIC's wallpaper $name isn't in wallpapers/"
    }
}

Write-Step 'Clock and calendar'

$international = 'HKCU:\Control Panel\International'
if ((Get-CosmicValue 'com.system76.CosmicAppletTime' 'military_time') -eq 'true') {
    Set-RegistryValue $international sShortTime 'HH:mm' -Type String
    Set-RegistryValue $international sTimeFormat 'HH:mm:ss' -Type String
    Write-Info '24-hour clock'
} else {
    Set-RegistryValue $international sShortTime 'h:mm tt' -Type String
    Set-RegistryValue $international sTimeFormat 'h:mm:ss tt' -Type String
    Write-Info '12-hour clock'
}

# COSMIC counts Monday as 0 and Sunday as 6, the same as Windows.
$firstDay = Get-CosmicValue 'com.system76.CosmicAppletTime' 'first_day_of_week'
if ($firstDay -match '^[0-6]$') {
    Set-RegistryValue $international iFirstDayOfWeek $firstDay -Type String
    Write-Info "Week starts on $([DayOfWeek](([int]$firstDay + 1) % 7))"
}

Write-Step 'Keyboard'

$xkb = Get-CosmicValue 'com.system76.CosmicComp' 'xkb_config'
if ($xkb -match 'layout:\s*"([^"]*)"') {
    # xkb layout -> Windows language. Add a line here for a new layout.
    $languages = @{ us = 'en-US'; gb = 'en-GB'; pk = 'ur-PK'; de = 'de-DE'; fr = 'fr-FR'; ara = 'ar-SA' }
    $list = Get-WinUserLanguageList
    $changed = $false
    foreach ($layout in $Matches[1] -split ',') {
        $tag = $languages[$layout.Trim()]
        if (-not $tag) { Write-Warn "No Windows language mapped for xkb layout '$layout'"; continue }
        if ($list.LanguageTag -notcontains $tag) {
            $list.Add($tag)
            $changed = $true
        }
        Write-Info "Keyboard: $tag"
    }
    if ($changed) { Set-WinUserLanguageList $list -Force }
}

# COSMIC gives the delay in ms and the rate in keys per second. Windows has
# four delays (250-1000 ms) and a 0-31 speed scale from about 2.5 to 30 per second.
if ($xkb -match 'repeat_delay:\s*(\d+)') {
    $delay = [Math]::Min(3, [Math]::Max(0, [Math]::Round(([int]$Matches[1] - 250) / 250)))
    Set-RegistryValue 'HKCU:\Control Panel\Keyboard' KeyboardDelay "$delay" -Type String
}
if ($xkb -match 'repeat_rate:\s*(\d+)') {
    $speed = [Math]::Min(31, [Math]::Max(0, [Math]::Round(([int]$Matches[1] - 2.5) / 27.5 * 31)))
    Set-RegistryValue 'HKCU:\Control Panel\Keyboard' KeyboardSpeed "$speed" -Type String
}

Write-Step 'Power'

# COSMIC's idle times are None (never) or Some(<ms>). powercfg takes minutes; 0 is never.
function ConvertTo-Minutes([string]$Value) {
    if ($Value -match 'Some\((\d+)\)') { [Math]::Max(1, [Math]::Round([int64]$Matches[1] / 60000)) } else { 0 }
}
$screenOff = ConvertTo-Minutes (Get-CosmicValue 'com.system76.CosmicIdle' 'screen_off_time')
$sleepAc = ConvertTo-Minutes (Get-CosmicValue 'com.system76.CosmicIdle' 'suspend_on_ac_time')
$sleepBattery = ConvertTo-Minutes (Get-CosmicValue 'com.system76.CosmicIdle' 'suspend_on_battery_time')
powercfg /change monitor-timeout-ac $screenOff
powercfg /change monitor-timeout-dc $screenOff
powercfg /change standby-timeout-ac $sleepAc
powercfg /change standby-timeout-dc $sleepBattery
Write-Info "Screen off: $(if ($screenOff) { "$screenOff min" } else { 'never' }), sleep: $(if ($sleepAc) { "$sleepAc min" } else { 'never' })"

Write-Step 'Taskbar'

# The taskbar never auto-hides when COSMIC's panel doesn't. The setting is
# byte 8 of StuckRects3: 3 hides it, 2 doesn't.
$autohide = (Get-CosmicValue 'com.system76.CosmicPanel.Panel' 'autohide') -notmatch '^None|^Never'
$stuck = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\StuckRects3'
$rects = (Get-ItemProperty -Path $stuck -Name Settings -ErrorAction SilentlyContinue).Settings
if ($rects) {
    $want = if ($autohide) { 3 } else { 2 }
    if ($rects[8] -ne $want) {
        $rects[8] = $want
        Set-RegistryValue $stuck Settings $rects -Type Binary
    }
    Write-Info $(if ($autohide) { 'Auto-hide on' } else { 'Auto-hide off' })
}

# Explorer reads the accent and taskbar settings when it starts. It restarts
# by itself when stopped.
Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
Write-Info 'Restarted Explorer to apply the changes'

exit 0
