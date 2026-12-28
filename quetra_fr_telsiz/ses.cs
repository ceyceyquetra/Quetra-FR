// Quetra FR: seslendirme icin ses isleme. 16 bit tek kanal WAV okur, konusani degistirir, yazar.
using System;
using System.IO;

public static class QuetraSes
{
    static float[] Read(byte[] b, out int rate)
    {
        rate = BitConverter.ToInt32(b, 24);
        int bits = BitConverter.ToInt16(b, 34), channels = BitConverter.ToInt16(b, 22);
        if (bits != 16 || channels != 1) throw new Exception("beklenmeyen ses bicimi");
        int p = 12;
        while (p + 8 <= b.Length)
        {
            int size = BitConverter.ToInt32(b, p + 4);
            if (b[p] == 'd' && b[p + 1] == 'a' && b[p + 2] == 't' && b[p + 3] == 'a')
            {
                if (size < 0 || p + 8 + size > b.Length) size = b.Length - p - 8;
                float[] x = new float[size / 2];
                for (int i = 0; i < x.Length; i++) x[i] = BitConverter.ToInt16(b, p + 8 + i * 2) / 32768f;
                return x;
            }
            p += 8 + size + (size & 1);
        }
        throw new Exception("ses verisi yok");
    }

    // Bastaki ve sondaki sessizligi atar.
    static float[] Trim(float[] x, int rate, double before, double after)
    {
        int w = rate / 100, first = -1, last = 0;
        double peak = 0;
        for (int i = 0; i < x.Length; i++) peak = Math.Max(peak, Math.Abs(x[i]));
        double limit = peak * 0.02;
        for (int i = 0; i + w <= x.Length; i += w)
        {
            double e = 0;
            for (int k = 0; k < w; k++) e = Math.Max(e, Math.Abs(x[i + k]));
            if (e > limit) { if (first < 0) first = i; last = i + w; }
        }
        if (first < 0) return x;
        int a = Math.Max(0, first - (int)(before * rate)), z = Math.Min(x.Length, last + (int)(after * rate));
        float[] y = new float[z - a];
        Array.Copy(x, a, y, 0, y.Length);
        int fade = Math.Min(y.Length / 4, rate / 250);
        for (int i = 0; i < fade; i++) { y[i] *= i / (float)fade; y[y.Length - 1 - i] *= i / (float)fade; }
        return y;
    }

    // size: girtlak boyu; 1'den kucukse ses kalinlasir ve yavaslar (hizi SSML dengeler).
    static float[] Resize(float[] x, double size)
    {
        int n = (int)(x.Length / size);
        float[] y = new float[n];
        for (int i = 0; i < n; i++)
        {
            double p = i * size; int k = (int)p; double t = p - k;
            float a = x[Math.Max(0, k - 1)], b = x[Math.Min(k, x.Length - 1)], c = x[Math.Min(k + 1, x.Length - 1)], d = x[Math.Min(k + 2, x.Length - 1)];
            y[i] = (float)(b + 0.5 * t * (c - a + t * (2 * a - 5 * b + 4 * c - d + t * (3 * (b - c) + d - a))));
        }
        return y;
    }

    static void Biquad(float[] x, int rate, string kind, double freq, double q, double gain)
    {
        double w = 2 * Math.PI * freq / rate, cs = Math.Cos(w), al = Math.Sin(w) / (2 * q), A = Math.Pow(10, gain / 40);
        double b0, b1, b2, a0, a1, a2;
        if (kind == "hp") { b0 = (1 + cs) / 2; b1 = -(1 + cs); b2 = b0; a0 = 1 + al; a1 = -2 * cs; a2 = 1 - al; }
        else if (kind == "lp") { b0 = (1 - cs) / 2; b1 = 1 - cs; b2 = b0; a0 = 1 + al; a1 = -2 * cs; a2 = 1 - al; }
        else { b0 = 1 + al * A; b1 = -2 * cs; b2 = 1 - al * A; a0 = 1 + al / A; a1 = -2 * cs; a2 = 1 - al / A; }
        double x1 = 0, x2 = 0, y1 = 0, y2 = 0;
        for (int i = 0; i < x.Length; i++)
        {
            double v = x[i], y = (b0 * v + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2) / a0;
            x2 = x1; x1 = v; y2 = y1; y1 = y; x[i] = (float)y;
        }
    }

    // Konusma gucunu esitler, tepeleri yumusatir.
    static void Level(float[] x, double target, double drive)
    {
        double peak = 0; for (int i = 0; i < x.Length; i++) peak = Math.Max(peak, Math.Abs(x[i]));
        if (peak < 1e-5) return;
        double sum = 0; int n = 0;
        for (int i = 0; i < x.Length; i++) if (Math.Abs(x[i]) > peak * 0.05) { sum += x[i] * x[i]; n++; }
        double g = target * drive / Math.Sqrt(sum / Math.Max(1, n));
        for (int i = 0; i < x.Length; i++) x[i] = (float)(0.95 * Math.Tanh(x[i] * g) / Math.Tanh(Math.Max(1, drive)));
    }

    static byte[] Write(float[] x, int rate)
    {
        MemoryStream m = new MemoryStream(); BinaryWriter w = new BinaryWriter(m);
        w.Write(new char[] { 'R', 'I', 'F', 'F' }); w.Write(36 + x.Length * 2); w.Write(new char[] { 'W', 'A', 'V', 'E', 'f', 'm', 't', ' ' });
        w.Write(16); w.Write((short)1); w.Write((short)1); w.Write(rate); w.Write(rate * 2); w.Write((short)2); w.Write((short)16);
        w.Write(new char[] { 'd', 'a', 't', 'a' }); w.Write(x.Length * 2);
        for (int i = 0; i < x.Length; i++) w.Write((short)Math.Round(Math.Max(-1, Math.Min(1, x[i])) * 32000));
        w.Flush(); return m.ToArray();
    }

    static readonly Random R = new Random(7);

    public static void Run(byte[] wav, string path, double size, bool radio, bool piece)
    {
        int rate; float[] x = Read(wav, out rate);
        x = Trim(x, rate, 0.01, piece ? 0.03 : 0.06);
        if (size != 1) x = Resize(x, size);
        if (radio)
        {
            Biquad(x, rate, "hp", 380, 0.8, 0); Biquad(x, rate, "hp", 380, 0.7, 0);
            Biquad(x, rate, "lp", 3000, 0.8, 0); Biquad(x, rate, "pk", 1700, 0.9, 5);
            Level(x, 0.26, 2.2);
            Biquad(x, rate, "lp", 3400, 0.7, 0);
            for (int i = 0; i < x.Length; i++) x[i] += (float)((R.NextDouble() - 0.5) * 0.012);
        }
        else
        {
            Biquad(x, rate, "hp", 75, 0.7, 0);
            if (size < 0.95) Biquad(x, rate, "pk", 180, 0.8, 2.5);
            Biquad(x, rate, "pk", 2800, 0.9, 2);
            Level(x, 0.22, 1.2);
        }
        File.WriteAllBytes(path, Write(x, rate));
    }

    // Telsiz acilis ve kapanis sesi.
    public static void Squelch(string path, bool open)
    {
        int rate = 16000, n = (int)(rate * (open ? 0.09 : 0.15));
        float[] x = new float[n];
        for (int i = 0; i < n; i++)
        {
            double t = i / (double)n, e = open ? Math.Min(1, t * 8) * (1 - t * 0.7) : Math.Pow(1 - t, 0.6);
            x[i] = (float)((R.NextDouble() - 0.5) * 0.55 * e);
        }
        Biquad(x, rate, "hp", 700, 0.8, 0); Biquad(x, rate, "lp", 3200, 0.8, 0);
        for (int i = 0; i < rate / 200; i++) x[(open ? n - rate / 200 : 0) + i] += (float)(0.25 * Math.Sin(i * 0.5));
        File.WriteAllBytes(path, Write(x, rate));
    }
}
