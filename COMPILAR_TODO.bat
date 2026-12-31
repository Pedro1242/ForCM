@echo off
title PROJECT VANGUARD — Compilador Android APK + Windows EXE
echo ============================================================
echo   PROJECT VANGUARD: ZERO PROTOCOL — Compilando versiones...
echo ============================================================
set GODOT=C:\Users\Pedro\Downloads\Godot_v4.8-stable_win64_console.exe
set PROJ=c:\ForCM

if not exist "%PROJ%\builds\android" mkdir "%PROJ%\builds\android"
if not exist "%PROJ%\builds\windows" mkdir "%PROJ%\builds\windows"

echo [1/3] Validando proyecto en Godot 4.8...
"%GODOT%" --headless --path "%PROJ%" --editor --quit
if errorlevel 1 goto :error

echo [2/3] Compilando Android APK...
"%GODOT%" --headless --path "%PROJ%" --export-debug "Android" "%PROJ%\builds\android\ProjectVanguard.apk"
if errorlevel 1 goto :error

echo [3/3] Compilando Windows EXE...
"%GODOT%" --headless --path "%PROJ%" --export-release "Windows Desktop" "%PROJ%\builds\windows\ProjectVanguard.exe"
if errorlevel 1 goto :error

echo.
echo ============================================================
echo   LISTO! Archivos actualizados:
echo   - %PROJ%\builds\android\ProjectVanguard.apk
echo   - %PROJ%\builds\windows\ProjectVanguard.exe
echo ============================================================
pause
exit /b 0

:error
echo.
echo [ERROR] Fallo la compilacion. Revisa los mensajes de arriba.
pause
exit /b 1
