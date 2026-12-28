# Instala o corretor da PertoPrinter ITC-01 (precisa de administrador).
# Instala tambem o driver oficial "PERTO Printer TEC" , se faltar (baixa e confere o SHA-256).
# O que faz: servico local PertoPonte (so escuta em 127.0.0.1) + porta de impressora + fila USB interna.
$ErrorActionPreference = 'Stop'
$log = Join-Path $PSScriptRoot 'instalar.log'
function Diz([string]$t) { $t; Add-Content -Path $log -Value $t }
Set-Content -Path $log -Value "Inicio $(Get-Date)"
$fila = 'Perto ITC-01'; $interna = 'Perto ITC-01 USB (interna)'; $portaTcp = 'PERTO_PONTE'
try {
    if (-not [Environment]::Is64BitOperatingSystem) { throw 'Precisa de Windows de 64 bits.' }
    $oficial = 'PERTO Printer TEC'
    if (-not (Get-PrinterDriver -Name $oficial -ErrorAction SilentlyContinue)) {
        $setup = Join-Path $PSScriptRoot 'driver-oficial\setup-ptptrtec_2.5.exe'
        if (-not (Test-Path $setup)) {
            Diz 'Baixando o driver oficial da Perto...'
            [Net.ServicePointManager]::SecurityProtocol = 'Tls12'; $ProgressPreference = 'SilentlyContinue'
            $zip = Join-Path $env:TEMP ('perto_' + [guid]::NewGuid().ToString('N') + '.zip')
            try {
                Invoke-WebRequest 'https://suporte.pediraqui.com/driver_impressoras/pertoPrinter-windows.zip' -OutFile $zip -UseBasicParsing
                Add-Type -AssemblyName System.IO.Compression.FileSystem
                New-Item -ItemType Directory -Force -Path (Split-Path $setup) | Out-Null
                $arq = [IO.Compression.ZipFile]::OpenRead($zip)
                try { [IO.Compression.ZipFileExtensions]::ExtractToFile(($arq.Entries | Where-Object { $_.Name -eq 'setup-ptptrtec_2.5.exe' } | Select-Object -First 1), $setup, $true) } finally { $arq.Dispose() }
            } catch { throw "Nao consegui baixar o driver oficial. Coloque o setup-ptptrtec_2.5.exe na pasta driver-oficial e rode de novo. ($($_.Exception.Message))" }
            finally { Remove-Item $zip -Force -ErrorAction SilentlyContinue }
        }
        if ((Get-FileHash $setup -Algorithm SHA256).Hash -ne '96D7EE4E926DC7D108327B0226F3DDC711265E1366F91D5B554C670A0CC3526A') { throw 'O instalador oficial esta corrompido ou foi alterado.' }
        Diz 'Instalando o driver oficial da Perto...'
        Start-Process $setup -ArgumentList '/VERYSILENT','/SUPPRESSMSGBOXES','/NORESTART' -Wait
        if (-not (Get-PrinterDriver -Name $oficial -ErrorAction SilentlyContinue)) {
            $inf = Get-ChildItem "$env:SystemRoot\System32\DriverStore\FileRepository\pertoptrtec.inf_amd64_*\pertoptrtec.inf" -ErrorAction SilentlyContinue | Select-Object -First 1
            if (-not $inf) { throw 'O driver oficial nao foi instalado. Rode o arquivo da pasta driver-oficial manualmente.' }
            Add-PrinterDriver -Name $oficial -InfPath $inf.FullName
        }
        Diz 'Driver oficial instalado'
    }
    $dev = Get-PnpDevice -PresentOnly | Where-Object { $_.InstanceId -match '^USBPRINT\\PERTO' } | Select-Object -First 1
    if (-not $dev) { throw 'Impressora nao encontrada no USB. Ligue-a e rode de novo.' }
    $usb = ($dev.InstanceId -split '&')[-1]

    $prog = Join-Path $env:ProgramFiles 'PertoITC01'; $dados = Join-Path $env:ProgramData 'PertoITC01'
    if (Get-Service PertoPonte -ErrorAction SilentlyContinue) { Stop-Service PertoPonte -Force; Start-Sleep 2 }
    New-Item -ItemType Directory -Force -Path $prog, $dados | Out-Null
    & "$env:SystemRoot\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /optimize /target:exe "/out:$prog\PertoPonte.exe" /r:System.ServiceProcess.dll "$PSScriptRoot\PertoPonte.cs" | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'Falha ao compilar o PertoPonte.' }
    icacls $dados /grant '*S-1-5-19:(OI)(CI)M' | Out-Null
    Diz "Programa em $prog"

    if (-not (Get-Service PertoPonte -ErrorAction SilentlyContinue)) {
        New-Service -Name PertoPonte -BinaryPathName "`"$prog\PertoPonte.exe`"" -DisplayName 'Perto ITC-01 - corretor de impressao' -StartupType Automatic | Out-Null
    }
    # conta com poucos privilegios, em vez de SYSTEM
    sc.exe config PertoPonte obj= 'NT AUTHORITY\LocalService' | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Falha ao definir a conta do servico ($LASTEXITCODE)" }
    sc.exe failure PertoPonte reset= 86400 actions= restart/5000/restart/5000/restart/60000 | Out-Null

    if (-not (Get-Printer -Name $interna -ErrorAction SilentlyContinue)) {
        if (-not (Get-PrinterDriver -Name 'Generic / Text Only' -ErrorAction SilentlyContinue)) { Add-PrinterDriver -Name 'Generic / Text Only' }
        Add-Printer -Name $interna -DriverName 'Generic / Text Only' -PortName $usb -Comment 'Usada pelo PertoPonte. Nao imprima direto aqui.'
        Diz "Fila interna criada em $usb"
    }
    Start-Service PertoPonte; (Get-Service PertoPonte).WaitForStatus('Running', '00:00:15'); Diz 'Servico rodando'

    if (-not (Get-PrinterPort -Name $portaTcp -ErrorAction SilentlyContinue)) {
        Add-PrinterPort -Name $portaTcp -PrinterHostAddress '127.0.0.1' -PortNumber 9131
        Diz 'Porta criada'
    }
    if (Get-Printer -Name $fila -ErrorAction SilentlyContinue) { Set-Printer -Name $fila -PortName $portaTcp }
    else { Add-Printer -Name $fila -DriverName 'PERTO Printer TEC' -PortName $portaTcp }
    # filas que o driver oficial tenha criado direto no USB tambem passam pelo corretor
    Get-Printer | Where-Object { $_.DriverName -eq 'PERTO Printer TEC' -and $_.PortName -like 'USB*' } | ForEach-Object { Set-Printer -Name $_.Name -PortName $portaTcp; Diz "Fila '$($_.Name)' ligada ao corretor" }
    Diz "Impressora '$fila' ligada ao corretor"
    Get-ChildItem "$env:SystemRoot\Temp" -Directory -Filter 'itc01k_*' -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
    Diz 'OK'
} catch { Diz "ERRO: $($_.Exception.Message)"; exit 1 }
