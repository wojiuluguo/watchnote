# build-plugin.ps1 -- compile an external .wplugin from Java source, and push it to the emulator/device.
# ASCII only (PowerShell 5.1 treats non-BOM files as ANSI).
#
# Your plugin folder must look like:
#   <Src>\plugin.json         <- manifest (schemaVersion / id / name / version / minApi / entryClass ...)
#   <Src>\src\**\*.java       <- your sources (any depth)
#
# Example:
#   .\build-plugin.ps1 -Src C:\dev\my-plugin
#   .\build-plugin.ps1 -Src C:\dev\my-plugin -Push      # also adb push to /sdcard/Download
param(
    [Parameter(Mandatory = $true)][string]$Src,
    [string]$Out = "",
    [string]$Sdk = "",
    [switch]$Push,
    [switch]$KeepWork
)
$ErrorActionPreference = "Stop"
function Say($m) { Write-Host "[plugin] $m" }
function Die($m) { Write-Host "[plugin] ERROR: $m" -ForegroundColor Red; exit 1 }

$root = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$Src = (Resolve-Path $Src).Path
if (-not (Test-Path (Join-Path $Src "plugin.json"))) { Die "no plugin.json in $Src" }

if (-not $Sdk) {
    if ($env:ANDROID_HOME) { $Sdk = $env:ANDROID_HOME }
    elseif ($env:ANDROID_SDK_ROOT) { $Sdk = $env:ANDROID_SDK_ROOT }
    else { $Sdk = Join-Path $env:LOCALAPPDATA "Android\Sdk" }
}
$env:ANDROID_HOME = $Sdk

$javaHome = if ($env:JAVA_HOME) { $env:JAVA_HOME } else { "C:\Program Files\Eclipse Adoptium\jdk-17.0.20.8-hotspot" }
if (-not (Test-Path (Join-Path $javaHome "bin\javac.exe"))) { Die "javac not found; set JAVA_HOME (JDK 17)" }
$javac = Join-Path $javaHome "bin\javac.exe"
$jar = Join-Path $javaHome "bin\jar.exe"

# Host classes: the compiled app is the plugin API. Build the app once with dev-loop.ps1.
$classes = Join-Path $root "out\app\intermediates\built_in_kotlinc\release\compileReleaseKotlin\classes"
if (-not (Test-Path $classes)) {
    $classes = Join-Path $root "app\build\tmp\kotlin-classes\release"
}
if (-not (Test-Path $classes)) { Die "host classes missing -- run .\dev-loop.ps1 once (it builds :app:assembleRelease)" }

$kt = Get-ChildItem -Path (Join-Path $env:USERPROFILE ".gradle\caches\modules-2\files-2.1\org.jetbrains.kotlin\kotlin-stdlib") -Filter "kotlin-stdlib-*.jar" -Recurse -ErrorAction SilentlyContinue |
      Where-Object { $_.Name -notmatch "sources|javadoc" } | Sort-Object LastWriteTime -Descending | Select-Object -First 1
if (-not $kt) { Die "kotlin-stdlib jar not found in the gradle cache" }
$androidJar = Get-ChildItem -Path (Join-Path $Sdk "platforms") -Filter "android.jar" -Recurse -ErrorAction SilentlyContinue |
              Sort-Object FullName -Descending | Select-Object -First 1
if (-not $androidJar) { Die "android.jar not found under $Sdk\platforms" }
$d8 = Join-Path $Sdk "build-tools\36.0.0\d8.bat"
if (-not (Test-Path $d8)) {
    $d8 = Get-ChildItem -Path (Join-Path $Sdk "build-tools") -Filter "d8.bat" -Recurse -ErrorAction SilentlyContinue |
          Sort-Object FullName -Descending | Select-Object -First 1 -ExpandProperty FullName
}
if (-not $d8) { Die "d8.bat not found under $Sdk\build-tools" }

Say "src     = $Src"
Say "classes = $classes"
Say "stdlib  = $($kt.FullName)"

$work = Join-Path $env:TEMP ("wn-plugin-" + [guid]::NewGuid().ToString("n"))
$workClasses = Join-Path $work "classes"
$workJar = Join-Path $work "jar"
$workDex = Join-Path $work "dex"
$workPkg = Join-Path $work "pkg"
New-Item -ItemType Directory -Force -Path $workClasses, $workJar, $workDex, $workPkg | Out-Null

try {
    # 1. javac against the host app + stdlib (no compose/android libs on purpose:
    #    external plugins can only touch the plugin API surface).
    $sources = @(Get-ChildItem -Path (Join-Path $Src "src") -Filter "*.java" -Recurse -ErrorAction SilentlyContinue)
    if ($sources.Count -eq 0) { Die "no .java files under $Src\src" }
    Say "javac: $($sources.Count) file(s)"
    & $javac -encoding UTF-8 -source 17 -target 17 -nowarn -cp "$classes;$($kt.FullName)" -d $workClasses @($sources.FullName)
    if ($LASTEXITCODE -ne 0) { Die "javac failed (this is usually the plugin's own compile error)" }

    # 2. jar (d8 wants a jar or a class dir)
    $jarPath = Join-Path $workJar "plugin.jar"
    & $jar cf $jarPath -C $workClasses .
    if ($LASTEXITCODE -ne 0) { Die "jar failed" }

    # 3. d8 -> classes.dex
    & $d8 --release --min-api 26 --lib "$($androidJar.FullName)" --lib "$($kt.FullName)" --output $workDex $jarPath
    if ($LASTEXITCODE -ne 0) { Die "d8 failed" }
    $dex = Join-Path $workDex "classes.dex"
    if (-not (Test-Path $dex)) { Die "d8 produced no classes.dex" }

    # 4. package: plugin.json + classes.dex only (the loader also accepts plugin.sig and assets\)
    Copy-Item $dex (Join-Path $workPkg "classes.dex") -Force
    Copy-Item (Join-Path $Src "plugin.json") (Join-Path $workPkg "plugin.json") -Force
    $manifest = Get-Content (Join-Path $Src "plugin.json") -Raw
    try { $parsed = $manifest | ConvertFrom-Json } catch { Die "plugin.json is not valid JSON: $($_.Exception.Message)" }
    if ($parsed.schemaVersion -ne 1) { Die "schemaVersion must be 1 (got $($parsed.schemaVersion))" }
    $id = $parsed.id
    Say "plugin  = $id v$($parsed.version)"

    if (-not $Out) { $Out = Join-Path $Src ("dist\" + $id + ".wplugin") }
    $outDir = Split-Path $Out -Parent
    if ($outDir -and -not (Test-Path $outDir)) { New-Item -ItemType Directory -Force -Path $outDir | Out-Null }
    if (Test-Path $Out) { Remove-Item $Out -Force }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [System.IO.Compression.ZipFile]::CreateFromDirectory($workPkg, $Out, [System.IO.Compression.CompressionLevel]::Optimal, $false)
    Say "wrote   = $Out ($((Get-Item $Out).Length) bytes)"

    if ($Push) {
        $adb = Join-Path $Sdk "platform-tools\adb.exe"
        & $adb push $Out "/sdcard/Download/" | Out-String | Write-Host
        if ($LASTEXITCODE -ne 0) { Die "adb push failed (is the emulator/device connected?)" }
        Say "pushed to /sdcard/Download: in the app open 设置 > 插件 > 第三方插件 > 选择文件安装"
    }
} finally {
    if (-not $KeepWork) { Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue }
    else { Say "work dir kept: $work" }
}
