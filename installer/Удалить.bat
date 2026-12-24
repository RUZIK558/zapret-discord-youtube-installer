@echo off
net session >nul 2>&1
if %errorlevel% neq 0 (
  powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
  exit /b
)
echo Stopping zapret...
sc.exe stop zapret >nul 2>&1
sc.exe delete zapret >nul 2>&1
taskkill /f /im winws2.exe >nul 2>&1
echo Stopping WinDivert...
sc.exe stop WinDivert >nul 2>&1
sc.exe delete WinDivert >nul 2>&1
timeout /t 3 /nobreak >nul
echo Removing C:\zapret...
rmdir /s /q C:\zapret >nul 2>&1
if exist C:\zapret (
  echo WARNING: C:\zapret could not be removed completely.
) else (
  echo Done.
)
pause
