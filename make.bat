@echo off
rem =====================================================================
rem make.bat - build NcuFuck.exe (compiler) and NcuLauncher.exe (text menu)
rem
rem Usage: make              build both
rem        make compiler     build NcuFuck.exe only
rem        make launcher     build NcuLauncher.exe only
rem
rem Finds Visual Studio by itself (18 = VS 2026, 2022 = VS 2022); no need to
rem edit the path. Irvine32 must be in C:\Irvine.
rem (no debug info, so no .pdb / .ilk; the .obj is deleted afterwards)
rem =====================================================================
setlocal
cd /d "%~dp0"

rem ---- find the 32-bit tools (ml / link) only if they are not on PATH ----
where ml >nul 2>&1
if not errorlevel 1 goto have_tools

set "VCVARS="
for %%V in (18 2022) do for %%E in (Community Professional Enterprise BuildTools) do if not defined VCVARS if exist "C:\Program Files\Microsoft Visual Studio\%%V\%%E\VC\Auxiliary\Build\vcvars32.bat" set "VCVARS=C:\Program Files\Microsoft Visual Studio\%%V\%%E\VC\Auxiliary\Build\vcvars32.bat"
if not defined VCVARS (
    echo Cannot find Visual Studio ^(vcvars32.bat^). Install "Desktop development with C++".
    exit /b 1
)
call "%VCVARS%" >nul 2>&1

where ml >nul 2>&1
if errorlevel 1 (
    echo ml.exe still not found. Is the C++ desktop workload installed?
    exit /b 1
)

:have_tools
if /i "%~1"=="launcher" goto only_launcher
call :build NcuFuck
if errorlevel 1 exit /b 1
if /i "%~1"=="compiler" exit /b 0

:only_launcher
call :build NcuLauncher
if errorlevel 1 exit /b 1
exit /b 0

rem ---------------------------------------------------------------------
rem :build <name>   NcuXxx.asm -> NcuXxx.exe
rem ---------------------------------------------------------------------
:build
if not exist "%~1.asm" (
    echo File not found: %~1.asm
    exit /b 1
)
ml /nologo /c /coff /I C:\Irvine %~1.asm
if errorlevel 1 goto build_fail
link /nologo /SUBSYSTEM:CONSOLE /ENTRY:start /LIBPATH:C:\Irvine %~1.obj Irvine32.lib kernel32.lib user32.lib
if errorlevel 1 goto build_fail
del %~1.obj 2>nul
echo OK: %~1.exe
exit /b 0

:build_fail
del %~1.obj 2>nul
echo Build FAILED: %~1
exit /b 1
