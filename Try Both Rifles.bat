@echo off
setlocal
cd /d "%~dp0"
title Noise Floor - Rifle practice
echo.
echo     NOISE FLOOR   /   RIFLE PRACTICE
echo.
echo     1   Practice range     1 pistol, 2 bolt action, 5 SKS
echo     2   Main Street        SKS
echo     3   Main Street        Hunting rifle
echo     4   Main Street        Pistol
echo.
echo     Left click fires once.  Right click aims.  R reloads.
echo     V inspects.  At the range T resets and Esc exits.
echo     Preview saves are separate. Leave this window open during play.
echo.
choice /c 1234 /n /m "    Choose 1-4 or wait for the range " /t 6 /d 1
set "pick=%errorlevel%"
set "mode=range"
if "%pick%"=="2" set "mode=sks"
if "%pick%"=="3" set "mode=rifle"
if "%pick%"=="4" set "mode=pistol"
python tools\first_light_ii.py %mode%
if errorlevel 1 pause
