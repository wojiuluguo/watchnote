# setup-emulator.ps1 -- install a Wear OS emulator for WristNote.
# ASCII only on purpose: PowerShell 5.1 reads non-BOM files as ANSI, so Chinese here breaks parsing.
$ErrorActionPreference = "Stop"

param(
    [string]$Sdk = "",
    [string]$Avd = "wristnote_wear34",
    [string]$Image = "system-images;android-34;android-wear;x86_64",
    [switch]$Force
)

function Say($m) { Write-Host "[setup] $m" }
function Warn($m) { Write-Host "[setup] $m" -ForegroundColor Yellow }
function Die($m) { Write-Host "[setup] ERROR: $m" -ForegroundColor Red; exit 1 }
$NL = [char]10

# ---- 1. locate the SDK -------------------------------------------------------
if (-not $Sdk) {
    if ($env:ANDROID_HOME) { $Sdk = $env:ANDROID_HOME }
    elseif ($env:ANDROID_SDK_ROOT) { $Sdk = $env:ANDROID_SDK_ROOT }
    else { $Sdk = Join-Path $env:LOCALAPPDATA "Android\Sdk" }
}
if (-not (Test-Path $Sdk)) { Die "no Android SDK at $Sdk (install Android Studio once, or pass -Sdk <path>)" }
$env:ANDROID_HOME = $Sdk
$env:ANDROID_SDK_ROOT = $Sdk
Say "SDK = $Sdk"

$emulator = Join-Path $Sdk "emulator\emulator.exe"
$adb = Join-Path $Sdk "platform-tools\adb.exe"
$sdkManager = Join-Path $Sdk "cmdline-tools\latest\bin\sdkmanager.bat"
$avdManager = Join-Path $Sdk "cmdline-tools\latest\bin\avdmanager.bat"
if (-not (Test-Path $emulator)) { Die "emulator.exe missing -- run: sdkmanager --install emulator" }
if (-not (Test-Path $sdkManager)) { Die "cmdline-tools missing: unzip commandlinetools-win-*.zip into $Sdk\cmdline-tools\latest" }

# ---- 2. hardware acceleration ------------------------------------------------
# The emulator refuses to run x86_64 images without WHPX (Windows Hypervisor Platform) or AEHD.
$accelOk = $false
try {
    $accel = (& $emulator -accel-check 2>&1 | Out-String)
    Say ($accel.Trim())
    if ($accel -match "is installed and usable|HAXM is installed") { $accelOk = $true }
} catch { }
if (-not $accelOk) {
    Write-Host ""
    Warn "hardware acceleration is NOT available; the emulator will not boot at usable speed."
    Write-Host "  Pick one (both need an ADMIN console, one reboot):"
    Write-Host "    A) Windows Hypervisor Platform:  dism /Online /Enable-Feature /FeatureName:HypervisorPlatform /All"
    Write-Host "    B) Android Emulator hypervisor driver:"
    Write-Host "         & '$sdkManager' --install 'extras;google;Android_Emulator_Hypervisor_Driver'"
    Write-Host "         then as admin: $Sdk\extras\google\Android_Emulator_Hypervisor_Driver\silent_install.bat"
    Write-Host ""
    if (-not $Force) { Die "enable acceleration, then re-run setup-emulator.ps1 (use -Force to skip this check)" }
    Warn "-Force given, continuing without acceleration (expect a very slow boot)"
}

# ---- 3. system image ---------------------------------------------------------
$imageRoot = Join-Path $Sdk ($Image -replace ";", "\")
if ((Test-Path $imageRoot) -and -not $Force) {
    Say "image already installed: $Image"
} else {
    Say "installing $Image (about 1.2 GB, a few minutes) ..."
    # Passing "system-images;..." straight to sdkmanager.bat gets split by cmd on the semicolons,
    # so hand it a --package_file instead (one argument, no splitting).
    $pf = Join-Path $env:TEMP ("wn-sdk-" + [guid]::NewGuid().ToString("n") + ".txt")
    Set-Content -Path $pf -Value $Image -Encoding ASCII
    try {
        (("y" + $NL) * 200) | & $sdkManager --sdk_root="$Sdk" --package_file="$pf"
        if ($LASTEXITCODE -ne 0) { Die "sdkmanager exited with $LASTEXITCODE" }
    } finally { Remove-Item $pf -Force -ErrorAction SilentlyContinue }
    if (-not (Test-Path $imageRoot)) { Die "image still missing after install: $imageRoot" }
}

# ---- 4. AVD ------------------------------------------------------------------
$avds = @(& $emulator -list-avds 2>&1 | ForEach-Object { "$_".Trim() })
if (($avds -contains $Avd) -and -not $Force) {
    Say "AVD already exists: $Avd"
} else {
    if ($avds -contains $Avd) {
        Say "removing old AVD $Avd"
        & $avdManager delete avd -n $Avd | Out-Null
    }
    Say "creating AVD $Avd ..."
    # wearos_small_round is the small round profile that matches her watch panel.
    (("no" + $NL)) | & $avdManager create avd -n $Avd -k $Image -d "wearos_small_round" --force
    if ($LASTEXITCODE -ne 0) {
        Say "device profile not accepted, retrying without -d"
        (("no" + $NL)) | & $avdManager create avd -n $Avd -k $Image --force
        if ($LASTEXITCODE -ne 0) { Die "avdmanager create failed" }
    }
}

# ---- 5. done -----------------------------------------------------------------
Write-Host ""
Say "ready. Next:"
Say "  .\dev-loop.ps1                                # build, boot emulator, install, start, tail plugin log"
Say "  .\build-plugin.ps1 -Src <your-plugin-folder>  # build a .wplugin and push it into the emulator"
