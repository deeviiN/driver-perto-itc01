# Imprime uma nota de exemplo com QR Code.
#  -Offline: grava a saida do driver oficial, converte e compara ponto a ponto, sem gastar papel
#  -Envia:   com -Offline, manda o resultado convertido direto para a impressora
param([string]$Fila = 'Perto ITC-01', [switch]$Offline, [switch]$Envia)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$qr = '1fc4227f/105ca541/17500d5d/1749665d/175dbc5d/1055a241/1fd5557f/163d00/1a63c076/1dbb1149/12d3179e/1f0fb616/866f1cb/4129380/772517f/1e82c9ca/186d1d22/f3559e9/154348b3/3216db3/1379d3f4/1adb17/1fd88152/1044d11c/174889f2/17580f7e/174f871d/105aeb92/1fd069fa' -split '/'
$pd = New-Object System.Drawing.Printing.PrintDocument
$pd.PrinterSettings.PrinterName = $Fila
$pd.DocumentName = 'Nota de teste'
$pd.PrintController = New-Object System.Drawing.Printing.StandardPrintController
$prn = Join-Path $env:TEMP 'perto_nota.prn'; $out = Join-Path $env:TEMP 'perto_nota_ok.prn'
if ($Offline) { $pd.PrinterSettings.PrintToFile = $true; $pd.PrinterSettings.PrintFileName = $prn }
$pd.add_PrintPage({ param($s, $e)
    $g = $e.Graphics; $g.PageUnit = [System.Drawing.GraphicsUnit]::Pixel; $k = [System.Drawing.Brushes]::Black
    $f = { param($t, $n = 'Regular') New-Object System.Drawing.Font('Arial', $t, [System.Drawing.FontStyle]$n, [System.Drawing.GraphicsUnit]::Pixel) }
    $c = New-Object System.Drawing.StringFormat; $c.Alignment = 'Center'
    $d = New-Object System.Drawing.StringFormat; $d.Alignment = 'Far'
    $r = { param($y, $h = 40) New-Object System.Drawing.RectangleF(0, $y, 570, $h) }
    $g.DrawString('LOJA DE EXEMPLO', (& $f 38 'Bold'), $k, (& $r 0 50), $c)
    $g.DrawString('TESTE DE IMPRESSAO - SEM VALOR FISCAL', (& $f 22), $k, (& $r 50), $c)
    $g.FillRectangle($k, 0, 86, 570, 2)
    $y = 96
    foreach ($i in @('001 Cafe torrado 500g', '18,90'), @('002 Pao de queijo 1kg', '32,50'), @('003 Acucar refinado 1kg', '5,49')) {
        $g.DrawString($i[0], (& $f 24), $k, 0, $y); $g.DrawString($i[1], (& $f 24), $k, (& $r $y), $d); $y += 32 }
    $g.FillRectangle($k, 0, 198, 570, 2)
    $g.DrawString('TOTAL R$', (& $f 34 'Bold'), $k, 0, 206); $g.DrawString('56,89', (& $f 34 'Bold'), $k, (& $r 206 50), $d)
    $g.DrawString('Consulte pelo QR Code (codigo de teste)', (& $f 20), $k, (& $r 262), $c)
    $m = 9; $x0 = [int]((570 - 29 * $m) / 2)
    for ($l = 0; $l -lt 29; $l++) { $v = [Convert]::ToInt64($qr[$l], 16)
        for ($q = 0; $q -lt 29; $q++) { if (($v -shr (28 - $q)) -band 1) { $g.FillRectangle($k, ($x0 + $q * $m), (310 + $l * $m), $m, $m) } } }
    # espaco em branco grande de proposito, para conferir o avanco do papel
    $g.DrawString('Fim da nota - deve cortar aqui', (& $f 24), $k, (& $r 700), $c)
    $e.HasMorePages = $false })
$pd.Print()
if (-not $Offline) { 'Enviado pelo Windows'; exit }
Start-Sleep 4
$exe = Join-Path $env:ProgramFiles 'PertoITC01\PertoPonte.exe'
& $exe --converte $prn $out | Out-Null; Start-Sleep 1
Add-Type -TypeDefinition @'
using System; using System.Collections.Generic; using System.Text;
public static class Cmp {
  public static string Olha(byte[] a, byte[] b) {
    List<byte[]> A = new List<byte[]>(), C = new List<byte[]>(); StringBuilder s = new StringBuilder(); int i = 0;
    while (i < a.Length) {
      if (a[i]==0x1D && a[i+1]==0x76) { int w=a[i+4]+256*a[i+5], h=a[i+6]+256*a[i+7];
        for (int y=0;y<h;y++){ byte[] l=new byte[72]; for(int x=0;x<w&&x<72;x++) l[x]=a[i+8+y*w+x]; A.Add(l);} s.Append("v"+w+"x"+h+" "); i+=8+w*h; }
      else { s.Append(a[i].ToString("X2")+" "); i++; } }
    s.Append("\nsaida: "); i = 0;
    while (i < b.Length) {
      if (b[i]==0x1B && b[i+1]==0x2A) { int w=b[i+3]+256*b[i+4]; byte[][] r=new byte[24][]; for(int y=0;y<24;y++) r[y]=new byte[72];
        for(int x=0;x<w;x++) for(int y=0;y<24;y++) if((b[i+5+x*3+(y>>3)]&(0x80>>(y&7)))!=0) r[y][x>>3]|=(byte)(0x80>>(x&7));
        C.AddRange(r); i+=5+w*3+1; s.Append("*"); }
      else { s.Append(b[i].ToString("X2")+" "); i++; } }
    int dif=0; for(int y=0;y<Math.Max(A.Count,C.Count);y++) for(int x=0;x<72;x++) if((y<A.Count?A[y][x]:0)!=(y<C.Count?C[y][x]:0)) dif++;
    return "entrada: "+s+"\nlinhas entrada="+A.Count+" saida="+C.Count+" bytes diferentes="+dif;
  } }
'@
[Cmp]::Olha([IO.File]::ReadAllBytes($prn), [IO.File]::ReadAllBytes($out))
if ($Envia) {
    [void][Reflection.Assembly]::Load([IO.File]::ReadAllBytes($exe))
    [Fila]::Envia($Fila, [IO.File]::ReadAllBytes($out)); 'Convertido enviado para a impressora'
}
Remove-Item $prn, $out
