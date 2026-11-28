@echo off
rem enable-acceleration.bat -- one-time, MUST run as Administrator (right click > Run as administrator).
rem Installs the Android Emulator hypervisor driver (AEHD) so the x86_64 Wear OS image can boot.
rem Your account is not in the Administrators group, so this cannot be done from the agent side.
setlocal
chcp 65001 >nul
net session >nul 2>&1
if errorlevel 1 (
  echo.
  echo   This script needs Administrator rights.
  echo   Right click enable-acceleration.bat -^> "Run as administrator".
  echo.
  pause
  exit /b 1
)

if "%ANDROID_HOME%"=="" set ANDROID_HOME=%LOCALAPPDATA%\Android\Sdk
if "%ANDROID_SDK_ROOT%"=="" set ANDROID_SDK_ROOT=%ANDROID_HOME%
echo SDK = %ANDROID_HOME%

echo.
echo [1/3] Disabling Hyper-V leftovers (AEHD and Hyper-V cannot coexist) ...
dism /Online /Disable-Feature /FeatureName:Microsoft-Hyper-V-All /NoRestart >nul 2>&1
bcdedit /set hypervisorlaunchtype off >nul 2>&1

echo [2/3] Installing the hypervisor driver package ...
call "%ANDROID_HOME%\cmdline-tools\latest\bin\sdkmanager.bat" --sdk_root="%ANDROID_HOME%" --install "extras;google;Android_Emulator_Hypervisor_Driver"
if errorlevel 1 (
  echo   sdkmanager failed - is JAVA_HOME pointing at a JDK 17?
)

echo [3/3] Installing the driver ...
set AEHD=%ANDROID_HOME%\extras\google\Android_Emulator_Hypervisor_Driver
if exist "%AEHD%\silent_install.bat" (
  pushd "%AEHD%"
  call silent_install.bat
  popd
) else (
  echo   silent_install.bat not found under %AEHD%
)

echo.
echo Verifying ...
call "%ANDROID_HOME%\emulator\emulator.exe" -accel-check
echo.
echo If it says the driver is installed and usable, reboot Windows once, then run setup-emulator.ps1 again.
pause
