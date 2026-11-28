# dev-loop.ps1 -- build WristNote from source, boot the emulator, install, start, tail plugin logs.
# ASCII only (PowerShell 5.1 reads non-BOM files as ANSI).
param(
    [string]$Avd = "wristnote_wear34",
    [string]$Sdk = "",
    [switch]$NoBuild,
    [switch]$NoStart,
    [switch]$DebugBuild,
    [switch]$ClearLog
)
$ErrorActionPreference = "Stop"
function Say($m) { Write-Host "[dev] $m" }
function Die($m) { Write-Host "[dev] ERROR: $m" -ForegroundColor Red; exit 1 }

$root = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
if (-not (Test-Path (Join-Path $root "settings.gradle.kts"))) { Die "cannot find project root from $PSScriptRoot" }
if (-not $Sdk) {
    if ($env:ANDROID_HOME) { $Sdk = $env:ANDROID_HOME }
    elseif ($env:ANDROID_SDK_ROOT) { $Sdk = $env:ANDROID_SDK_ROOT }
    else { $Sdk = Join-Path $env:LOCALAPPDATA "Android\Sdk" }
}
$env:ANDROID_HOME = $Sdk
$env:ANDROID_SDK_ROOT = $Sdk
$adb = Join-Path $Sdk "platform-tools\adb.exe"
$emulator = Join-Path $Sdk "emulator\emulator.exe"
$javaHome = "C:\Program Files\Eclipse Adoptium\jdk-17.0.20.8-hotspot"
if ((Test-Path $javaHome) -and -not $env:JAVA_HOME) { $env:JAVA_HOME = $javaHome }
Say "project = $root"
Say "SDK     = $Sdk"

# ---- gradle ------------------------------------------------------------------
function Find-Gradle {
    $wrapper = Join-Path $root "gradlew.bat"
    if (Test-Path $wrapper) { return $wrapper }
    if ($env:GRADLE_HOME) {
        $g = Join-Path $env:GRADLE_HOME "bin\gradle.bat"
        if (Test-Path $g) { return $g }
    }
    $cmd = Get-Command gradle.bat -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    foreach ($drive in @("C:\", "D:\")) {
        $hit = Get-ChildItem -Path $drive -Filter "gradle.bat" -Recurse -Depth 4 -ErrorAction SilentlyContinue |
               Where-Object { $_.FullName -match "\\bin\\gradle\.bat$" } | Select-Object -First 1
        if ($hit) { return $hit.FullName }
    }
    Die "gradle not found -- install Gradle 8+, or run 'gradle wrapper' once inside $root"
}
$gradle = Find-Gradle
Say "gradle  = $gradle"

# ---- build -------------------------------------------------------------------
$variant = if ($DebugBuild) { "Debug" } else { "Release" }
$lower = $variant.ToLower()
$apk = $null
if (-not $NoBuild) {
    Say "building :app:assemble$variant (2-4 min) ..."
    Push-Location $root
    try {
        & $gradle ":app:assemble$variant" --console=plain --project-dir "$root"
        if ($LASTEXITCODE -ne 0) { Die "gradle build failed" }
    } finally { Pop-Location }
}
foreach ($c in @(
    (Join-Path $root "out\app\outputs\apk\$lower\app-$lower.apk"),
    (Join-Path $root "app\build\outputs\apk\$lower\app-$lower.apk")
)) { if (Test-Path $c) { $apk = $c } }
if (-not $apk) {
    $apk = Get-ChildItem -Path (Join-Path $root "out"), (Join-Path $root "app\build") -Filter "*.apk" -Recurse -ErrorAction SilentlyContinue |
           Where-Object { $_.FullName -match [regex]::Escape($lower) } |
           Sort-Object LastWriteTime -Descending | Select-Object -First 1 -ExpandProperty FullName
}
if (-not $apk) { Die "no $variant apk found" }
Say "apk = $apk ($((Get-Item $apk).Length) bytes)"

# ---- emulator ----------------------------------------------------------------
function Emulator-Up {
    $avds = @(& $emulator -list-avds 2>&1 | ForEach-Object { "$_".Trim() })
    if (-not ($avds -contains $Avd)) { Die "AVD $Avd not found -- run .\setup-emulator.ps1 first" }
    & $adb start-server | Out-Null
    $state = (& $adb devices) -join " "
    if ($state -match "emulator-\d+\s+device") { Say "an emulator is already running"; return }
    Say "booting $Avd (windowless; the first boot can take minutes) ..."
    Start-Process -FilePath $emulator -ArgumentList @(
        "-avd", $Avd, "-no-snapshot-load", "-gpu", "swiftshader_indirect",
        "-no-boot-anim", "-netdelay", "none", "-netspeed", "full"
    ) -WindowStyle Minimized | Out-Null
    $deadline = (Get-Date).AddMinutes(10)
    while ((Get-Date) -lt $deadline) {
        Start-Sleep -Seconds 5
        $done = & $adb shell getprop sys.boot_completed 2>$null
        if ("$done".Trim() -eq "1") { Say "booted"; return }
    }
    Die "emulator did not finish booting in 10 min (check 'emulator -accel-check')"
}
if (-not $NoStart) { Emulator-Up }
& $adb wait-for-device | Out-Null

# ---- install + launch --------------------------------------------------------
Say "installing ..."
& $adb install -r -g "$apk" | Out-String | Write-Host
if ($LASTEXITCODE -ne 0) { Die "adb install failed" }
if ($ClearLog) { & $adb logcat -c | Out-Null }
Say "launching ..."
& $adb shell am start -n "com.ioo.watchnote/.MainActivity" | Out-String | Write-Host
Start-Sleep -Seconds 2
Write-Host ""
Write-Host "---- plugin log (Ctrl+C to stop) ------------------------------------------" -ForegroundColor Cyan
Say "plugin errors look like:  E WristPlugin: [com.example.mine] page com.example.mine:main action tap"
& $adb logcat -s "WristPlugin:V" "AndroidRuntime:E" "ActivityManager:I"
