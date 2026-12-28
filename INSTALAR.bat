@echo off
title Instalador - PertoPrinter ITC-01
set "EU=%~f0"
if not exist "%~dp0instalar.ps1" (
  echo Extraia o ZIP inteiro para uma pasta antes de rodar este arquivo.
  pause
  exit /b 1
)
net session >nul 2>&1
if errorlevel 1 (
  echo Pedindo permissao de administrador...
  powershell -NoProfile -Command "Start-Process -FilePath $env:EU -Verb RunAs"
  exit /b
)
echo.
echo  Instalando a impressora PertoPrinter ITC-01
echo  Deixe a impressora LIGADA e conectada no USB.
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0instalar.ps1"
if errorlevel 1 (
  echo.
  echo  NAO INSTALOU. Veja a mensagem de erro acima.
  pause
  exit /b 1
)
echo.
echo  PRONTO. Nos programas, escolha a impressora "Perto ITC-01".
echo.
set "R="
set /p "R= Imprimir uma nota de teste agora? (S/N): "
if /i "%R%"=="S" powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0testar.ps1"
pause
