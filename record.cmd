@echo off
REM ---------------------------------------------------------------------------
REM  CIVITAS - offline capture with Godot Movie Maker
REM
REM  record.cmd [mode] [seed] [camera] [speed] [seconds] [profile]
REM    mode    h = 1920x1080 60fps (YouTube)      [default]
REM            v = 1080x1920 60fps (Shorts/Reels)
REM            p = 1280x720  30fps (quick preview)
REM    seed    simulation seed, same seed = same city      [default 1337]
REM    camera  0 free, 1 follow, 2 orbit, 3 director       [default 3]
REM    speed   0 paused, 1 = 1x, 2 = 2x, 3 = 5x, 4 = 10x   [default 2]
REM    seconds clip length in seconds, 0 = until you quit  [default 60]
REM    profile calm / balanced / chaos / hardcore / story (crime ramps up with the day) [default balanced]
REM    hideui  1 hides the panels, the subtitle stays; 0 keeps the whole HUD            [default 1]
REM
REM  Speed guide (1 city day = 432 s at 1x; video length per city day):
REM    speed 1 = 1x  -> 7:12      speed 3 = 5x  -> 1:26
REM    speed 2 = 2x  -> 3:36      speed 4 = 10x -> 0:43
REM    One city week at speed 4 is about 5 minutes of footage: record it, then
REM    cut from out\highlights.md (video time of every big event, written on exit).
REM
REM  Disk: the AVI is raw. 720p30 is about 200 MB per minute; 1080p60 is several
REM  times that (extrapolated, not measured). Check free space before long takes.
REM
REM  Examples:
REM    record.cmd                       REM 60s 1080p, director camera, seed 1337
REM    record.cmd h 42 2 3 90           REM 90s orbit, seed 42
REM    record.cmd v 7 1 2 30            REM vertical short, follows a citizen
REM    record.cmd h 7 3 3 120 hardcore  REM collapse run: no death caps, no migration
REM    record.cmd h 1337 3 2 60 balanced 0  REM keep the HUD panels in frame
REM ---------------------------------------------------------------------------
setlocal enabledelayedexpansion

REM Point this at your Godot 4.4 executable, or leave "godot" if it is on PATH.
REM Set GODOT=... in your own environment to override without editing this file.
if not defined GODOT set GODOT="C:\Users\Ahoura\Desktop\Godot_v4.4-stable_win64.exe"

set MODE=%1
if "%MODE%"=="" set MODE=h
set SEED=%2
if "%SEED%"=="" set SEED=1337
set CAM=%3
if "%CAM%"=="" set CAM=3
set SPEED=%4
if "%SPEED%"=="" set SPEED=2
set SECS=%5
if "%SECS%"=="" set SECS=60

set PROFILE=%6
if "%PROFILE%"=="" set PROFILE=balanced
set HIDEUI=%7
if "%HIDEUI%"=="" set HIDEUI=1

set RES=1920x1080
set FPS=60
if /I "%MODE%"=="v" (
  set RES=1080x1920
  set FPS=60
)
if /I "%MODE%"=="p" (
  set RES=1280x720
  set FPS=30
)

set PROJ=%~dp0
if "%PROJ:~-1%"=="\" set PROJ=%PROJ:~0,-1%
set OUTDIR=%PROJ%\recordings
if not exist "%OUTDIR%" mkdir "%OUTDIR%"
set OUTFILE=%OUTDIR%\city_%MODE%_s%SEED%_cam%CAM%_%PROFILE%.avi

set QUITARG=
if not "%SECS%"=="0" (
  set /a FRAMES=%SECS%*%FPS%
  set QUITARG=--quit-after !FRAMES!
)

echo Recording %RES% at %FPS% fps, seed %SEED%, camera %CAM%, speed %SPEED%, profile %PROFILE%
echo Output: %OUTFILE%
echo Raw AVI is large: check free disk space (see docs\RECORDING.md).
%GODOT% --path "%PROJ%" --write-movie "%OUTFILE%" --fixed-fps %FPS% --resolution %RES% %QUITARG% -- --seed=%SEED% --camera=%CAM% --speed=%SPEED% --profile=%PROFILE% --hideui=%HIDEUI% --litnight=1

echo.
echo Done. File: %OUTFILE%
echo Cut list: %PROJ%\out\highlights.md
endlocal
