@echo off
rem Compila Apophysis MS su Windows a 64 bit con Lazarus (gratuito): https://www.lazarus-ide.org
rem Uso: windows\build.cmd [programma]
rem   programmi: ApophysisMS (predefinito), tests\apotests
rem   LAZ = cartella di Lazarus, se non e' C:\lazarus
rem Risultato: windows\build\ApophysisMS.exe. I plugin (.dll) vanno in windows\build\Plugins
rem In alternativa: aprire ApophysisMS.lpi in Lazarus
setlocal enabledelayedexpansion
set "D=%~dp0"
set "R=%~dp0.."
set "S=%R%"
set "L=%R%\linux"
set "O=%~dp0build"
if "%LAZ%"=="" set "LAZ=C:\lazarus"
if "%FPC%"=="" for /d %%v in ("%LAZ%\fpc\*") do if exist "%%v\bin\x86_64-win64\fpc.exe" set "FPC=%%v\bin\x86_64-win64\fpc.exe"
if not exist "%FPC%" (
  echo Free Pascal non trovato in %LAZ%. Installa Lazarus a 64 bit oppure imposta LAZ.
  exit /b 2
)
if exist "%O%\units" rmdir /s /q "%O%\units"
mkdir "%O%\units"

set "U=%LAZ%\lcl\units\x86_64-win64"
set OPT=-gl -Mdelphi -Sh -Sm -O2 -vew -l- -dLCLwin32 "-FU%O%\units" "-FE%O%"
for %%d in (ColorMap Compat Core FineTextures Flame Forms IO Rendering System Variations) do set OPT=!OPT! "-Fu%S%\%%d" "-Fi%S%\%%d"
set OPT=%OPT% "-Fu%U%" "-Fu%U%\win32" "-Fu%LAZ%\components\lazutils\lib\x86_64-win64" "-Fu%LAZ%\packager\units\x86_64-win64"

if "%~1"=="" (
  call :compile ApophysisMS || exit /b 1
) else (
  call :compile "%~1" || exit /b 1
)
copy /y "%~dp0libwebp\libwebp.dll" "%O%" >nul
copy /y "%~dp0svg\apophysis-svg.dll" "%O%" >nul
echo Fatto: %O%
exit /b 0

:compile
echo Compilo %~1...
set "P=%S%\%~1.lpr"
if not exist "%P%" set "P=%L%\%~1.lpr"
"%FPC%" %OPT% "%P%" > "%O%\compila.log" 2>&1
if errorlevel 1 (
  findstr /c:"Error" /c:"Fatal" "%O%\compila.log"
  echo Compilazione di %~1 non riuscita: vedi %O%\compila.log
  exit /b 1
)
exit /b 0
