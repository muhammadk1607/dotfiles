# Everything React Native / Expo development on Android needs on the Windows
# side: the SDK, emulator and NDK, scrcpy, and the hypervisor the emulator
# runs on. Metro and Expo run in WSL and reach this adb server through
# ADB_SERVER_SOCKET (see dot/.bashrc). The Windows counterpart of
# setup-android.sh and install-android-sdk.sh.
#
#   windows/scripts/setup-android.ps1           install the SDK, or update it
#   windows/scripts/setup-android.ps1 -Update   only update an SDK already installed

param([switch]$Update)

. "$PSScriptRoot/../lib/common.ps1"

# Android Studio's default location on Windows, so Studio finds it if added later.
$sdk = Join-Path $env:LOCALAPPDATA 'Android\Sdk'
$tools = Join-Path $sdk 'cmdline-tools'
$sdkmanager = Join-Path $tools 'latest\bin\sdkmanager.bat'

# What a fresh install gets; the same as install-android-sdk.sh. The NDK is the
# one current React Native pins.
$packages = @(
    'platform-tools'
    'emulator'
    'platforms;android-36'
    'build-tools;36.0.0'
    'ndk;27.1.12297006'
)

if ($Update -and -not (Test-Path $sdkmanager)) { exit 0 }

$restartNeeded = $false

if (-not $Update) {
    Write-Step 'Hardware acceleration for the emulator'

    # The emulator uses the Windows Hypervisor Platform. The wsl step turns it
    # on too, so usually this is already done.
    $feature = Get-WindowsOptionalFeature -Online -FeatureName HypervisorPlatform
    if ($feature.State -eq 'Enabled') {
        Write-Skip 'HypervisorPlatform'
    } else {
        Write-Info 'Turning on HypervisorPlatform'
        $result = Enable-WindowsOptionalFeature -Online -FeatureName HypervisorPlatform -All -NoRestart
        if ($result.RestartNeeded) { $restartNeeded = $true }
    }

    Write-Step 'Java and scrcpy'

    # sdkmanager needs Java. On Linux it comes from mise, which lives in WSL here.
    $null = Install-WingetPackage 'EclipseAdoptium.Temurin.21.JDK'
    $null = Install-WingetPackage 'Genymobile.scrcpy'
}

Write-Step 'Android SDK'

# The Temurin installer doesn't set JAVA_HOME by default, so find the JDK.
if (-not $env:JAVA_HOME -or -not (Test-Path (Join-Path $env:JAVA_HOME 'bin\java.exe'))) {
    $jdk = Get-ChildItem 'C:\Program Files\Eclipse Adoptium' -Directory -Filter 'jdk-21*' -ErrorAction SilentlyContinue |
        Sort-Object Name -Descending | Select-Object -First 1
    if (-not $jdk) {
        Write-Err 'Java 21 is not installed; run ./install.ps1 android again once Temurin is in place'
        exit 1
    }
    Set-UserEnv 'JAVA_HOME' $jdk.FullName
}

Set-UserEnv 'ANDROID_HOME' $sdk
Set-UserEnv 'ANDROID_SDK_ROOT' $sdk
foreach ($folder in 'platform-tools', 'emulator', 'cmdline-tools\latest\bin') {
    Add-UserPath (Join-Path $sdk $folder)
}

# sdkmanager can't replace the copy it runs from, so it installs the new one
# next to it as latest-2.
function Move-NewTools {
    $next = Join-Path $tools 'latest-2'
    if (Test-Path $next) {
        Remove-Item -Recurse -Force (Join-Path $tools 'latest')
        Move-Item $next (Join-Path $tools 'latest')
    }
}

if (-not (Test-Path $sdkmanager)) {
    Write-Info 'Installing the Android command-line tools'
    # Start from a fixed older release; its sdkmanager installs the latest
    # tools. https://developer.android.com/studio#command-tools
    $zip = Get-Download 'https://dl.google.com/android/repository/commandlinetools-win-11076708_latest.zip' 'tools.zip'
    $unpacked = Split-Path $zip
    Expand-Archive -LiteralPath $zip -DestinationPath $unpacked
    $bootstrap = Join-Path $unpacked 'cmdline-tools\bin\sdkmanager.bat'

    1..30 | ForEach-Object { 'y' } | & $bootstrap "--sdk_root=$sdk" --licenses | Out-Null
    & $bootstrap "--sdk_root=$sdk" 'cmdline-tools;latest'
    Remove-Item -Recurse -Force $unpacked
    if (-not (Test-Path $sdkmanager)) { Write-Err 'Could not install the Android command-line tools'; exit 1 }

    Write-Info "Installing $($packages -join ', ')"
    & $sdkmanager "--sdk_root=$sdk" @packages
    if ($LASTEXITCODE -ne 0) { Write-Err 'sdkmanager failed'; exit 1 }
} else {
    Write-Info 'Updating installed SDK packages'
    & $sdkmanager "--sdk_root=$sdk" --update
    if ($LASTEXITCODE -ne 0) { Write-Err 'sdkmanager failed'; exit 1 }
    Move-NewTools
}

if ($restartNeeded) { exit $RestartExitCode }
exit 0
