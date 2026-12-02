@echo off
rem NicxPlayer: make the Setup installer (out\installer\NicxPlayer-<version>-win64-setup.exe)
rem from the current build. Run Build-and-Run-NicxPlayer.cmd first so the build is up to date.
rem Needs Inno Setup 6:  winget install --id JRSoftware.InnoSetup -e
setlocal
title NicxPlayer installer
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\installer\package-nicxplayer.ps1" %*
if errorlevel 1 (
  echo.
  echo [nicx-setup] FAILED - see the messages above.
  pause
  exit /b 1
)
explorer "%~dp0out\installer"
pause
