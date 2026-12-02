@echo off
rem NicxPlayer: build the app in its own build folder (out\build\nicx inside this repo,
rem git-ignored), run the new unit tests, then start the app. Output also goes to
rem out\nicx-build.log.
rem First run: configures the build folder with the Qt/SDK/dependency paths of the
rem existing C:\veyra-dev\build (which belongs to another source tree and is not touched).
setlocal EnableExtensions
set "SRC=%~dp0"
set "SRC=%SRC:~0,-1%"
set "SRCFWD=%SRC:\=/%"
set "BUILD=%SRC%\out\build\nicx"
set "TEMPLATE=C:\veyra-dev\build\CMakeCache.txt"
set "QTBIN=C:\veyra-dev\qt\6.8.3\msvc2022_64\bin"
set "FFBIN=C:\veyra-dev\v\installed\x64-windows\bin"
set "LOG=%SRC%\out\nicx-build.log"
if not exist "%SRC%\out" mkdir "%SRC%\out"
title NicxPlayer build
echo NicxPlayer build %DATE% %TIME%> "%LOG%"

rem Runtime components (DLSS / RTX Video SR / VFG models, FSR, XeSS...) live in the
rem staged app. Link (directory junctions, nothing copied) the same folders into the
rem build folder so the app finds them; its own settings (user-data*) stay separate.
set "APPDIR=C:\veyra-dev\app"
rem Make the build folder first, so a fresh build gets the runtime links too.
if not exist "%BUILD%" mkdir "%BUILD%"
if exist "%BUILD%" if exist "%APPDIR%\runtime" if not exist "%BUILD%\runtime" mklink /J "%BUILD%\runtime" "%APPDIR%\runtime" >>"%LOG%"
if exist "%BUILD%" if exist "%APPDIR%\runtime_local" (
  if not exist "%BUILD%\runtime_local" mkdir "%BUILD%\runtime_local"
  for /d %%d in ("%APPDIR%\runtime_local\*") do call :linkdir "%%~nxd"
)

tasklist /fi "imagename eq veyra_qml_ui.exe" | find /i "veyra_qml_ui.exe" >nul
if not errorlevel 1 (
  echo [nicx] Runtime components are linked. NicxPlayer is running: close it and run this again to rebuild.
  echo NICX_RESULT=app-running>>"%LOG%"
  goto :fail
)

set "VSWHERE=%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe"
for /f "usebackq delims=" %%i in (`"%VSWHERE%" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath`) do set "VS=%%i"
if not defined VS ( echo [nicx] Visual Studio C++ tools not found. & echo NICX_RESULT=no-msvc>>"%LOG%" & goto :fail )
call "%VS%\VC\Auxiliary\Build\vcvars64.bat" >nul || goto :fail
chcp 65001 >nul
set VSLANG=1033
rem cmake: the one the existing build was made with, else Visual Studio's bundled copy.
set "CMAKE="
if exist "%TEMPLATE%" for /f "tokens=1,* delims==" %%a in ('findstr /b /c:"CMAKE_COMMAND:INTERNAL=" "%TEMPLATE%"') do set "CMAKE=%%b"
if not defined CMAKE set "CMAKE=%VS%\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\cmake.exe"
set "CMAKE=%CMAKE:/=\%"
if not exist "%CMAKE%" ( echo [nicx] cmake not found: %CMAKE% & echo NICX_RESULT=no-cmake>>"%LOG%" & goto :fail )
echo [nicx] cmake: %CMAKE%

if exist "%BUILD%\CMakeCache.txt" (
  findstr /i /c:"CMAKE_HOME_DIRECTORY:INTERNAL=%SRCFWD%" "%BUILD%\CMakeCache.txt" >nul
  if errorlevel 1 ( echo [nicx] %BUILD% belongs to another source folder; not touching it. & echo NICX_RESULT=wrong-tree>>"%LOG%" & goto :fail )
  if exist "%BUILD%\build.ninja" goto :build
)
if not exist "%TEMPLATE%" ( echo [nicx] No existing build to copy settings from: %TEMPLATE% & echo NICX_RESULT=no-template>>"%LOG%" & goto :fail )
echo [nicx] Configuring %BUILD% from the settings of C:\veyra-dev\build ...
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$cache=Get-Content -LiteralPath '%TEMPLATE%';" ^
  "$gen=(($cache | Select-String '^CMAKE_GENERATOR:INTERNAL=(.+)$').Matches | Select-Object -First 1).Groups[1].Value; if(!$gen){$gen='Ninja'};" ^
  "$a=@('-S','%SRC%','-B','%BUILD%','-G',$gen,'-DCMAKE_BUILD_TYPE=Release');" ^
  "$keepCmake=@('CMAKE_PREFIX_PATH','CMAKE_MAKE_PROGRAM','CMAKE_TOOLCHAIN_FILE');" ^
  "foreach($l in $cache){ if($l -match '^([A-Za-z0-9_.+-]+):(PATH|FILEPATH|STRING|BOOL)=(.+)$'){ $n=$matches[1];$t=$matches[2];$v=$matches[3]; if(($n -like 'CMAKE_*' -and $keepCmake -notcontains $n) -or $v -match 'NOTFOUND' -or $v -match 'veyra-dev[/\\]build([/\\]|$)'){continue}; $a+=('-D'+$n+':'+$t+'='+$v) } };" ^
  "if(-not ($a | Where-Object { $_ -like '-DOPENSSL_ROOT_DIR*' })){ $a+='-DOPENSSL_ROOT_DIR:PATH=C:/veyra-dev/v/installed/x64-windows' };" ^
  "Write-Host ('cmake ' + ($a -join ' '));" ^
  "$ErrorActionPreference='Continue'; & '%CMAKE%' @a 2>&1 | Tee-Object -FilePath '%LOG%' -Append; exit $LASTEXITCODE"
if errorlevel 1 ( echo [nicx] CONFIGURE FAILED - see out\nicx-build.log & echo NICX_RESULT=configure-failed>>"%LOG%" & goto :fail )

:build
echo [nicx] Building in %BUILD% (first build takes a while) ...
powershell -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Continue'; & '%CMAKE%' --build '%BUILD%' --parallel 8 --target veyra_qml_ui veyra_hardware_profile_tests veyra_trophy_logic_tests veyra_discord_ipc_tests 2>&1 | Tee-Object -FilePath '%LOG%' -Append; exit $LASTEXITCODE"
if errorlevel 1 ( echo [nicx] BUILD FAILED - see out\nicx-build.log & echo NICX_RESULT=build-failed>>"%LOG%" & goto :fail )

echo [nicx] Running unit tests ...
"%BUILD%\veyra_hardware_profile_tests.exe" >>"%LOG%" 2>&1 || ( echo [nicx] hardware profile tests FAILED & echo NICX_RESULT=tests-failed>>"%LOG%" & goto :fail )
"%BUILD%\veyra_trophy_logic_tests.exe" >>"%LOG%" 2>&1 || ( echo [nicx] trophy logic tests FAILED & echo NICX_RESULT=tests-failed>>"%LOG%" & goto :fail )
"%BUILD%\veyra_discord_ipc_tests.exe" >>"%LOG%" 2>&1 || ( echo [nicx] Discord tests FAILED & echo NICX_RESULT=tests-failed>>"%LOG%" & goto :fail )
echo [nicx] Tests passed.

echo [nicx] Starting NicxPlayer ...
set "PATH=%QTBIN%;%FFBIN%;%PATH%"
start "" /d "%BUILD%" "%BUILD%\veyra_qml_ui.exe"
echo NICX_RESULT=started>>"%LOG%"
timeout /t 5 >nul
exit /b 0

:linkdir
rem %~1 = folder name inside runtime_local. Keep this build's own settings and logs.
echo %~1| findstr /i /b /c:"user-data" /c:"logs" >nul && exit /b 0
if exist "%BUILD%\runtime_local\%~1" exit /b 0
mklink /J "%BUILD%\runtime_local\%~1" "%APPDIR%\runtime_local\%~1" >>"%LOG%"
exit /b 0

:fail
echo.
pause
exit /b 1
