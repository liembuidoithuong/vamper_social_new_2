@echo off
setlocal

title Vamper Social - Flutter Debug (Chrome)
cd /d "%~dp0"

if not exist "pubspec.yaml" (
    echo ERROR: pubspec.yaml was not found.
    echo Put this BAT file in the Flutter project root.
    pause
    exit /b 1
)

set "FLUTTER=C:\flutter\bin\flutter.bat"
if not exist "%FLUTTER%" (
    where flutter >nul 2>&1
    if errorlevel 1 (
        echo ERROR: Flutter was not found at C:\flutter\bin\flutter.bat or in PATH.
        pause
        exit /b 1
    )
    set "FLUTTER=flutter"
)

if not exist ".dart_tool\package_config.json" (
    echo Getting Flutter dependencies...
    call "%FLUTTER%" pub get
    if errorlevel 1 goto failed
)

echo Starting Flutter Debug on Chrome...
echo Press q in this window to stop the app.
call "%FLUTTER%" run -d chrome --no-pub
if errorlevel 1 goto failed

echo.
echo Debug session ended.
pause
exit /b 0

:failed
set "EXIT_CODE=%ERRORLEVEL%"
echo.
echo Flutter stopped with error code %EXIT_CODE%.
pause
exit /b %EXIT_CODE%
