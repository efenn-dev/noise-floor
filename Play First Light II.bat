@echo off
setlocal
cd /d "%~dp0"
title Noise Floor - First Light II
echo.
echo   NOISE FLOOR    /    FIRST LIGHT II
echo.
echo   1   Main Street at sunrise    - normal play
echo   2   Market Street             - quiet walk
echo   3   Industrial park           - quiet walk
echo   4   Main Street after dark    - quiet walk
echo   5   Main Street in winter     - quiet walk
echo   6   Five residents and rifle  - press V to inspect
echo   7   Workbench                 - damaged rifle and supplies
echo.
echo   Each visit starts fresh, with separate preview saves.
echo   Keep this window open. Close the game to release the PC lock.
echo.
choice /c 1234567 /n /m "   Choose 1-7, or wait for Main Street " /t 8 /d 1
python tools\first_light_ii.py %errorlevel%
if errorlevel 1 pause
