# Desfaz o instalar.ps1 (precisa de administrador). O driver oficial da Perto continua instalado.
$ErrorActionPreference = 'Continue'
$usb = (Get-Printer -Name 'Perto ITC-01 USB (interna)' -ErrorAction SilentlyContinue).PortName
if ($usb) { Set-Printer -Name 'Perto ITC-01' -PortName $usb }
Stop-Service PertoPonte -Force -ErrorAction SilentlyContinue
sc.exe delete PertoPonte | Out-Null
Remove-Printer -Name 'Perto ITC-01 USB (interna)' -ErrorAction SilentlyContinue
Start-Sleep 2
Remove-PrinterPort -Name 'PERTO_PONTE' -ErrorAction SilentlyContinue
Remove-Item "$env:ProgramFiles\PertoITC01", "$env:ProgramData\PertoITC01" -Recurse -Force -ErrorAction SilentlyContinue
'Removido'
