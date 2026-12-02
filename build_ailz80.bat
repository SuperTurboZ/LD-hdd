@echo off
setlocal
set "TGT=hdd"
if /I "%~1"=="m2k" set "TGT=hddm2k"
if /I "%~1"=="m7" set "TGT=hddm7"
if not "%~1"=="" if /I not "%~1"=="m2k" if /I not "%~1"=="m7" (
    echo Usage: %~nx0 [m2k]
    exit /b 2
)
cd /d "%~dp0"
if not defined AILZ80ASM if exist "..\..\tool\AILZ80ASM.exe" set "AILZ80ASM=..\..\tool\AILZ80ASM.exe"
if not defined AILZ80ASM if exist "..\..\tool\AILZ80\AILZ80ASM.exe" set "AILZ80ASM=..\..\tool\AILZ80\AILZ80ASM.exe"
if not defined AILZ80ASM set "AILZ80ASM=AILZ80ASM.exe"
"%AILZ80ASM%" -f -sym -lst -bin "%TGT%.com" -i "%TGT%.asm"
exit /b %errorlevel%
