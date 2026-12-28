// PertoPonte - corrige a saida do driver oficial da PertoPrinter ITC-01 (firmware F94JX001).
// O firmware estraga imagens enviadas com GS v 0 e o ESC @ apaga o que ainda nao imprimiu.
// Este servico recebe o trabalho em 127.0.0.1, troca GS v 0 por ESC * 33 (faixas de 24 pontos),
// remove o ESC @ e envia para a fila USB interna.
using System;
using System.Collections.Generic;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.ServiceProcess;
using System.Threading;

public class Conversor
{
    public const int LarguraBytes = 72;      // 576 pontos
    public int LimitePontos = 400;           // acima disso, por 4+ linhas seguidas, clareia para poupar a fonte
    public bool Gaveta = false;              // repassar o pulso de gaveta
    readonly List<byte> o = new List<byte>();
    readonly List<byte[]> linhas = new List<byte[]>();
    int espPedido = -1, espAtual = -2;       // -1 = padrao (ESC 2)
    bool texto = false, alinhou = false;

    static int B(byte[] d, int i) { return i < d.Length ? d[i] : 0; }
    void Poe(params int[] v) { foreach (int x in v) o.Add((byte)x); }
    void Espaco(int n)
    {
        if (espAtual == n) return;
        if (n < 0) Poe(0x1B, 0x32); else Poe(0x1B, 0x33, n);
        espAtual = n;
    }
    void Copia(byte[] d, int i, int n)
    {
        Descarrega(); Espaco(espPedido); texto = true;
        for (int k = i; k < i + n && k < d.Length; k++) o.Add(d[k]);
    }

    public byte[] Converte(byte[] d)
    {
        int i = 0, n = d.Length;
        while (i < n)
        {
            byte b = d[i]; int c = B(d, i + 1);
            if (b == 0x1B) i += Esc(d, i, c);
            else if (b == 0x1D) i += Gs(d, i, c);
            else if (b == 0x1C) { int t = c == 'p' ? 4 : 3; Copia(d, i, t); i += t; }
            else if (b == 0x10 && c == 0x14) { if (Gaveta) { Descarrega(); for (int k = 0; k < 5 && i + k < n; k++) o.Add(d[i + k]); } i += 5; }
            else if (b == 0x10 && c == 0x04) i += 3;
            else if (b == 0x0A && !texto && espPedido == 0) i++;
            else { Copia(d, i, 1); i++; }
        }
        Descarrega();
        Espaco(-1);
        return o.ToArray();
    }

    int Esc(byte[] d, int i, int c)
    {
        switch (c)
        {
            case '@':
                Descarrega(); espPedido = -1;
                if (texto) Poe(0x1B, 0x21, 0, 0x1D, 0x42, 0);
                if (alinhou) Poe(0x1B, 0x61, 0);
                texto = false; alinhou = false; return 2;
            case '3': espPedido = B(d, i + 2); return 3;
            case '2': espPedido = -1; return 2;
            case '$':
                if (B(d, i + 2) == 0 && B(d, i + 3) == 0) return 4;
                Copia(d, i, 4); return 4;
            case '*':
                {
                    int col = B(d, i + 3) + 256 * B(d, i + 4);
                    int t = 5 + col * (B(d, i + 2) >= 32 ? 3 : 1); Copia(d, i, t); return t;
                }
            case 'D':
                { int k = i + 2; while (k < d.Length && d[k] != 0) k++; Copia(d, i, k - i + 1); return k - i + 1; }
            case 'a': alinhou = true; Copia(d, i, 3); return 3;
            case 'p': if (Gaveta) Copia(d, i, 5); return 5;
            case 'c': case '\\': Copia(d, i, 4); return 4;
            case '<': case 'L': case 'S': case 'i': case 'm': case 0x0C: Copia(d, i, 2); return 2;
            default: Copia(d, i, 3); return 3;
        }
    }

    int Gs(byte[] d, int i, int c)
    {
        int t;
        switch (c)
        {
            case 'v':
                {
                    int larg = B(d, i + 4) + 256 * B(d, i + 5), alt = B(d, i + 6) + 256 * B(d, i + 7);
                    for (int y = 0; y < alt; y++)
                    {
                        byte[] l = new byte[LarguraBytes]; int ini = i + 8 + y * larg;
                        for (int x = 0; x < larg && x < LarguraBytes; x++) if (ini + x < d.Length) l[x] = d[ini + x];
                        linhas.Add(l);
                    }
                    return 8 + larg * alt;
                }
            case 'V':
                Descarrega(); t = B(d, i + 2) >= 65 ? 4 : 3;
                for (int k = 0; k < t && i + k < d.Length; k++) o.Add(d[i + k]);
                return t;
            case '(': t = 5 + B(d, i + 3) + 256 * B(d, i + 4); break;
            case 'k':
                if (B(d, i + 2) >= 65) t = 4 + B(d, i + 3);
                else { int k = i + 3; while (k < d.Length && d[k] != 0) k++; t = k - i + 1; }
                break;
            case '*': t = 4 + B(d, i + 2) * B(d, i + 3) * 8; break;
            case 'L': case 'W': case '$': case '\\': case 'P': t = 4; break;
            case '^': t = 5; break;
            default: t = 3; break;
        }
        Copia(d, i, t); return t;
    }

    static int Pontos(byte[] l) { int s = 0; foreach (byte b in l) { int v = b; while (v != 0) { s += v & 1; v >>= 1; } } return s; }

    void Clareia()
    {
        int ini = -1;
        for (int y = 0; y <= linhas.Count; y++)
        {
            bool pesada = y < linhas.Count && Pontos(linhas[y]) > LimitePontos;
            if (pesada) { if (ini < 0) ini = y; continue; }
            if (ini >= 0 && y - ini >= 4)
                for (int k = ini; k < y; k++)
                    for (int x = 0; x < LarguraBytes * 8; x++)
                        if ((x + k) % 3 == 0) linhas[k][x >> 3] &= (byte)~(0x80 >> (x & 7));
            ini = -1;
        }
    }

    void Descarrega()
    {
        if (linhas.Count == 0) return;
        Clareia(); Espaco(0);
        for (int y = 0; y < linhas.Count; y += 24)
        {
            byte[] col = new byte[LarguraBytes * 8 * 3]; int ult = 0;
            for (int r = 0; r < 24 && y + r < linhas.Count; r++)
            {
                byte[] l = linhas[y + r];
                for (int x = 0; x < LarguraBytes * 8; x++)
                    if ((l[x >> 3] & (0x80 >> (x & 7))) != 0) { col[x * 3 + (r >> 3)] |= (byte)(0x80 >> (r & 7)); if (x > ult) ult = x; }
            }
            int w = ult + 1;
            Poe(0x1B, 0x2A, 33, w & 255, w >> 8);
            for (int k = 0; k < w * 3; k++) o.Add(col[k]);
            Poe(0x0A);
        }
        linhas.Clear(); texto = false;
    }
}

public static class Fila
{
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    class DI { public string Nome; public string Saida; public string Tipo; }
    [DllImport("winspool.drv", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool OpenPrinterW(string n, out IntPtr h, IntPtr d);
    [DllImport("winspool.drv", CharSet = CharSet.Unicode, SetLastError = true)] static extern int StartDocPrinterW(IntPtr h, int l, [In] DI d);
    [DllImport("winspool.drv", SetLastError = true)] static extern bool StartPagePrinter(IntPtr h);
    [DllImport("winspool.drv", SetLastError = true)] static extern bool WritePrinter(IntPtr h, byte[] b, int c, out int w);
    [DllImport("winspool.drv")] static extern bool EndPagePrinter(IntPtr h);
    [DllImport("winspool.drv")] static extern bool EndDocPrinter(IntPtr h);
    [DllImport("winspool.drv")] static extern bool ClosePrinter(IntPtr h);
    public static void Envia(string fila, byte[] b)
    {
        IntPtr h;
        if (!OpenPrinterW(fila, out h, IntPtr.Zero)) throw new Exception("OpenPrinter " + Marshal.GetLastWin32Error());
        try
        {
            DI d = new DI(); d.Nome = "Perto ITC-01"; d.Tipo = "RAW";
            if (StartDocPrinterW(h, 1, d) == 0) throw new Exception("StartDoc " + Marshal.GetLastWin32Error());
            StartPagePrinter(h); int w; bool ok = WritePrinter(h, b, b.Length, out w); int e = Marshal.GetLastWin32Error();
            EndPagePrinter(h); EndDocPrinter(h);
            if (!ok || w != b.Length) throw new Exception("WritePrinter " + e);
        }
        finally { ClosePrinter(h); }
    }
}

public class Servico : ServiceBase
{
    public const int Porta = 9131;
    public const string FilaUsb = "Perto ITC-01 USB (interna)";
    const int Maximo = 64 * 1024 * 1024;
    TcpListener ouvinte; Thread linha; volatile bool parar;
    public Servico() { ServiceName = "PertoPonte"; }
    protected override void OnStart(string[] a) { Inicia(); }
    protected override void OnStop() { parar = true; if (ouvinte != null) ouvinte.Stop(); }
    void Inicia()
    {
        ouvinte = new TcpListener(IPAddress.Loopback, Porta); ouvinte.Start();
        linha = new Thread(Laco); linha.IsBackground = true; linha.Start(); Log("servico iniciado");
    }
    void Laco()
    {
        while (!parar)
        {
            try
            {
                using (TcpClient c = ouvinte.AcceptTcpClient())
                {
                    c.ReceiveTimeout = 120000; MemoryStream m = new MemoryStream();
                    NetworkStream s = c.GetStream(); byte[] t = new byte[65536]; int n;
                    while ((n = s.Read(t, 0, t.Length)) > 0) { m.Write(t, 0, n); if (m.Length > Maximo) throw new Exception("trabalho grande demais"); }
                    if (m.Length == 0) continue;
                    byte[] saida = new Conversor().Converte(m.ToArray());
                    Fila.Envia(FilaUsb, saida);
                    Log("ok entrada=" + m.Length + " saida=" + saida.Length);
                }
            }
            catch (Exception e) { if (!parar) { Log("erro: " + e.Message); Thread.Sleep(200); } }
        }
    }
    static void Log(string t)
    {
        try
        {
            string f = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData), "PertoITC01\\ponte.log");
            if (File.Exists(f) && new FileInfo(f).Length > 500000) File.Delete(f);
            File.AppendAllText(f, DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss ") + t + "\r\n");
        }
        catch { }
    }
    public static int Main(string[] a)
    {
        if (a.Length == 3 && a[0] == "--converte") { File.WriteAllBytes(a[2], new Conversor().Converte(File.ReadAllBytes(a[1]))); return 0; }
        ServiceBase.Run(new Servico()); return 0;
    }
}
