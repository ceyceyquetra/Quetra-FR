using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Globalization;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text.RegularExpressions;
using System.Windows.Forms;

[assembly: AssemblyTitle("Quetra FR Kurulum")]
[assembly: AssemblyProduct("Quetra FR")]
[assembly: AssemblyCompany("ceyceyquetra")]
[assembly: AssemblyCopyright("Copyright (c) 2026 ceyceyquetra")]
[assembly: AssemblyVersion("2.9.0.0")]
[assembly: AssemblyFileVersion("2.9.0.0")]

// Kurulum isleri; pencereden bagimsiz.
public static class Kurulum
{
    public const string Surum = "2.9.0";
    public static bool Ingilizce = CultureInfo.CurrentUICulture.TwoLetterISOLanguageName != "tr";
    public static string L(string tr, string en) { return Ingilizce ? en : tr; }

    static readonly string[] Eski = { "QUETRA_SES_KUR.cmd", @"quetra_fr_telsiz\ses.cs", @"quetra_fr_telsiz\ses_kur.ps1" }; // 2.8.0 oncesinin ses uretimi

    // Launcher'in durdugu klasor (masaustu gibi) oyun klasoru sayilmaz.
    public static bool OyunKlasoru(string d)
    {
        try
        {
            if (!Directory.Exists(d)) return false;
            if (File.Exists(Path.Combine(d, "vise_core.dll"))) return true;
            return Directory.GetFiles(d, "victory-*.exe").Length > 0 && Directory.Exists(Path.Combine(d, "scripts"));
        }
        catch { return false; }
    }
    public static bool ViseVar(string d)
    {
        return File.Exists(Path.Combine(d, "vise_core.dll")) && File.Exists(Path.Combine(d, @"plugins\vise-luau.asi")) && File.Exists(Path.Combine(d, @"scripts\lib\ui_kit.luau"));
    }
    public static string KuruluSurum(string d)
    {
        try
        {
            string f = Path.Combine(d, @"scripts\quetra_fr.luau");
            if (!File.Exists(f)) return null;
            Match m = Regex.Match(File.ReadAllText(f), @"quetra_fr (\d+\.\d+\.\d+) yuklendi");
            return m.Success ? m.Groups[1].Value : "?";
        }
        catch { return null; }
    }
    // Launcher'in klasorundeki surumler; launcher'da secili olan, sonra VISE kurulu olanlar once.
    public static string Bul()
    {
        try
        {
            string k = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), @"VIctoryBogdy\launcher");
            string secili = "";
            string ayar = Path.Combine(k, "config.json");
            if (File.Exists(ayar))
            {
                Match m = Regex.Match(File.ReadAllText(ayar), "\"selected\"\\s*:\\s*\"([^\"\\\\/]+)\"");
                if (m.Success) secili = m.Groups[1].Value;
            }
            string v = Path.Combine(k, "versions"), en = null;
            int puan = -1;
            if (!Directory.Exists(v)) return null;
            string[] ds = Directory.GetDirectories(v);
            Array.Sort(ds, StringComparer.OrdinalIgnoreCase);
            foreach (string d in ds)
            {
                if (!OyunKlasoru(d)) continue;
                int p = (ViseVar(d) ? 2 : 0) + (string.Equals(Path.GetFileName(d), secili, StringComparison.OrdinalIgnoreCase) ? 3 : 0);
                if (p >= puan) { puan = p; en = d; }
            }
            return en;
        }
        catch { return null; }
    }
    public static bool OyunAcik()
    {
        bool on = false;
        foreach (Process p in Process.GetProcesses())
        {
            try { if (p.ProcessName.StartsWith("victory-", StringComparison.OrdinalIgnoreCase) && p.ProcessName.IndexOf("launcher", StringComparison.OrdinalIgnoreCase) < 0) on = true; }
            catch { }
            p.Dispose();
        }
        return on;
    }
    public static Stream Kaynak(string ad) { return typeof(Kurulum).Assembly.GetManifestResourceStream(ad); }

    static string Hedef(string kok, string ad)
    {
        string tam = Path.GetFullPath(Path.Combine(kok, ad.Replace('/', '\\')));
        if (!tam.StartsWith(kok.TrimEnd('\\') + "\\", StringComparison.OrdinalIgnoreCase)) throw new IOException(ad);
        return tam;
    }
    static void Kopya(string kok, string f, string yedek)
    {
        if (!File.Exists(f)) return;
        string h = Path.Combine(yedek, f.Substring(kok.TrimEnd('\\').Length + 1));
        Directory.CreateDirectory(Path.GetDirectoryName(h));
        File.Copy(f, h, true);
    }
    static void Yedekle(string kok, string eski)
    {
        string y = Path.Combine(kok, "quetra_fr_yedek", eski == "?" ? "eski" : eski);
        Kopya(kok, Path.Combine(kok, @"scripts\quetra_fr.luau"), y);
        Kopya(kok, Path.Combine(kok, @"scripts\.data\quetra_fr.json"), y);
        Kopya(kok, Path.Combine(kok, @"scripts\quetra_fr_ses\sozler.txt"), y);
        string lib = Path.Combine(kok, @"scripts\lib");
        if (Directory.Exists(lib)) foreach (string f in Directory.GetFiles(lib, "vd_*.luau")) Kopya(kok, f, y);
    }
    public static string KisayolYolu() { return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory), "Quetra FR Telsiz.lnk"); }
    static void Kisayol(string kok)
    {
        Type t = Type.GetTypeFromProgID("WScript.Shell");
        object w = Activator.CreateInstance(t);
        object s = t.InvokeMember("CreateShortcut", BindingFlags.InvokeMethod, null, w, new object[] { KisayolYolu() });
        Action<string, object> yaz = delegate(string ad, object v) { s.GetType().InvokeMember(ad, BindingFlags.SetProperty, null, s, new object[] { v }); };
        yaz("TargetPath", Path.Combine(kok, "QUETRA_TELSIZ.cmd"));
        yaz("WorkingDirectory", kok);
        yaz("IconLocation", Path.Combine(kok, @"quetra_fr_telsiz\quetra-fr.ico") + ",0");
        s.GetType().InvokeMember("Save", BindingFlags.InvokeMethod, null, s, null);
    }
    static List<ZipArchiveEntry> Dosyalar(ZipArchive z)
    {
        List<ZipArchiveEntry> l = new List<ZipArchiveEntry>();
        ZipArchiveEntry son = null;
        foreach (ZipArchiveEntry e in z.Entries)
        {
            if (e.FullName.EndsWith("/")) continue;
            if (e.FullName == "scripts/quetra_fr.luau") son = e; else l.Add(e);
        }
        l.Add(son); // ana dosya en son
        return l;
    }
    // Kisayol olusmazsa kurulum yine tamamdir: false doner.
    public static bool Kur(string kok, bool kisayol, Action<int> ilerle)
    {
        kok = Path.GetFullPath(kok);
        string eski = KuruluSurum(kok);
        if (eski != null) Yedekle(kok, eski);
        using (ZipArchive z = new ZipArchive(Kaynak("paket"), ZipArchiveMode.Read))
        {
            List<ZipArchiveEntry> l = Dosyalar(z);
            long top = 0, bitti = 0;
            foreach (ZipArchiveEntry e in l) top += e.Length;
            foreach (ZipArchiveEntry e in l)
            {
                string h = Hedef(kok, e.FullName);
                Directory.CreateDirectory(Path.GetDirectoryName(h));
                using (Stream a = e.Open())
                using (FileStream b = new FileStream(h, FileMode.Create, FileAccess.Write)) a.CopyTo(b);
                bitti += e.Length;
                if (ilerle != null) ilerle((int)(bitti * 100 / top));
            }
        }
        foreach (string e in Eski) File.Delete(Path.Combine(kok, e).Replace("/", "\\"));
        if (kisayol) { try { Kisayol(kok); } catch { return false; } }
        return true;
    }
    static void BosSil(string d) { if (Directory.Exists(d) && Directory.GetFileSystemEntries(d).Length == 0) Directory.Delete(d); }

    // Yalnizca modun kendi dosyalari; kariyer kaydi ve yedekler kalir.
    public static void Kaldir(string kok)
    {
        kok = Path.GetFullPath(kok);
        List<string> l = new List<string>();
        l.Add(@"scripts\quetra_fr.luau");
        l.AddRange(Eski);
        using (ZipArchive z = new ZipArchive(Kaynak("paket"), ZipArchiveMode.Read)) foreach (ZipArchiveEntry e in Dosyalar(z)) l.Add(e.FullName);
        foreach (string ad in l) { string f = Hedef(kok, ad); if (File.Exists(f)) File.Delete(f); }
        string ses = Path.Combine(kok, @"scripts\quetra_fr_ses"), telsiz = Path.Combine(kok, "quetra_fr_telsiz");
        if (Directory.Exists(ses)) // eski surumlerin urettigi sesler
            foreach (string f in Directory.GetFiles(ses, "*.wav")) if (Regex.IsMatch(Path.GetFileName(f), @"^[a-z]_[0-9a-f]{8}\.wav$")) File.Delete(f);
        foreach (string a in new string[] { "vosk", "model" }) // telsizin ilk acilista indirdikleri
        {
            string d = Path.Combine(telsiz, a);
            if (Directory.Exists(d)) Directory.Delete(d, true);
        }
        BosSil(ses); BosSil(telsiz); BosSil(Path.Combine(kok, "quetra_fr_lisans"));
    }
}

public static class Renk
{
    public static readonly Color Zemin = Color.FromArgb(12, 11, 32), Kart = Color.FromArgb(27, 25, 60), Cizgi = Color.FromArgb(62, 58, 112);
    public static readonly Color Krem = Color.FromArgb(255, 242, 223), Soluk = Color.FromArgb(173, 168, 205), Kapali = Color.FromArgb(120, 115, 155);
    public static readonly Color Pembe = Color.FromArgb(255, 79, 158), Turuncu = Color.FromArgb(255, 149, 84);
    public static readonly Color Mavi = Color.FromArgb(77, 148, 255), Kirmizi = Color.FromArgb(255, 92, 112), Yesil = Color.FromArgb(94, 214, 150);
    public static GraphicsPath Yuvarlak(RectangleF r, float c)
    {
        GraphicsPath p = new GraphicsPath();
        c *= 2;
        p.AddArc(r.X, r.Y, c, c, 180, 90);
        p.AddArc(r.Right - c, r.Y, c, c, 270, 90);
        p.AddArc(r.Right - c, r.Bottom - c, c, c, 0, 90);
        p.AddArc(r.X, r.Bottom - c, c, c, 90, 90);
        p.CloseFigure();
        return p;
    }
}

public class Dugme : Button
{
    public bool Ana, Yalin;
    bool ustunde;
    public Dugme()
    {
        SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer, true);
        Cursor = Cursors.Hand;
    }
    protected override void OnMouseEnter(EventArgs e) { ustunde = true; Invalidate(); base.OnMouseEnter(e); }
    protected override void OnMouseLeave(EventArgs e) { ustunde = false; Invalidate(); base.OnMouseLeave(e); }
    protected override void OnPaint(PaintEventArgs e)
    {
        Graphics g = e.Graphics;
        g.Clear(Renk.Zemin);
        g.SmoothingMode = SmoothingMode.AntiAlias;
        float k = g.DpiX / 96f;
        Color yazi = Renk.Krem;
        using (GraphicsPath p = Renk.Yuvarlak(new RectangleF(1.5f * k, 1.5f * k, Width - 3f * k - 1, Height - 3f * k - 1), 9 * k))
        {
            if (Ana && Enabled)
            {
                Color a = ustunde ? ControlPaint.Light(Renk.Pembe, .25f) : Renk.Pembe, b = ustunde ? ControlPaint.Light(Renk.Turuncu, .25f) : Renk.Turuncu;
                using (LinearGradientBrush f = new LinearGradientBrush(new RectangleF(0, 0, Width, Height), a, b, 0f)) g.FillPath(f, p);
                yazi = Renk.Zemin;
            }
            else if (Ana || !Yalin || ustunde)
            {
                using (SolidBrush f = new SolidBrush(ustunde && Enabled ? Renk.Cizgi : Renk.Kart)) g.FillPath(f, p);
            }
            if (!Enabled) yazi = Renk.Kapali;
            else if (Yalin && !ustunde) yazi = Renk.Soluk;
            if (Focused && ShowFocusCues) using (Pen c = new Pen(Renk.Krem, 1.6f * k)) g.DrawPath(c, p);
        }
        TextRenderer.DrawText(g, Text, Font, ClientRectangle, yazi, TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine);
    }
}

public class Secim : CheckBox
{
    public Secim()
    {
        SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer, true);
        Cursor = Cursors.Hand;
    }
    protected override void OnPaint(PaintEventArgs e)
    {
        Graphics g = e.Graphics;
        g.Clear(Renk.Zemin);
        g.SmoothingMode = SmoothingMode.AntiAlias;
        float k = g.DpiX / 96f, b = 18 * k, y = (Height - b) / 2;
        using (GraphicsPath p = Renk.Yuvarlak(new RectangleF(1.5f * k, y, b, b), 5 * k))
        {
            using (SolidBrush f = new SolidBrush(Checked ? Renk.Pembe : Renk.Kart)) g.FillPath(f, p);
            using (Pen c = new Pen(Focused && ShowFocusCues ? Renk.Krem : Checked ? Renk.Pembe : Renk.Cizgi, 1.4f * k)) g.DrawPath(c, p);
        }
        if (Checked)
            using (Pen c = new Pen(Renk.Zemin, 2.2f * k))
                g.DrawLines(c, new PointF[] { new PointF(6 * k, y + 9.5f * k), new PointF(9.3f * k, y + 12.8f * k), new PointF(15 * k, y + 5.8f * k) });
        int x = (int)(28 * k);
        TextRenderer.DrawText(g, Text, Font, new Rectangle(x, 0, Width - x, Height), Enabled ? Renk.Krem : Renk.Kapali, TextFormatFlags.VerticalCenter | TextFormatFlags.Left | TextFormatFlags.EndEllipsis);
    }
}

public class Afis : Control
{
    Image im;
    EventHandler h;
    public Afis(Image i)
    {
        im = i;
        SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer, true);
        h = delegate { try { if (IsHandleCreated) BeginInvoke((MethodInvoker)delegate { Invalidate(); }); } catch { } };
    }
    protected override void OnHandleCreated(EventArgs e) { base.OnHandleCreated(e); if (ImageAnimator.CanAnimate(im)) ImageAnimator.Animate(im, h); }
    protected override void OnHandleDestroyed(EventArgs e) { ImageAnimator.StopAnimate(im, h); base.OnHandleDestroyed(e); }
    protected override void OnPaint(PaintEventArgs e)
    {
        ImageAnimator.UpdateFrames(im);
        e.Graphics.InterpolationMode = InterpolationMode.HighQualityBilinear;
        e.Graphics.PixelOffsetMode = PixelOffsetMode.Half;
        e.Graphics.DrawImage(im, ClientRectangle);
    }
}

public class Cubuk : Control
{
    int deger;
    public int Deger { get { return deger; } set { deger = value; Invalidate(); } }
    public Cubuk() { SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer, true); }
    protected override void OnPaint(PaintEventArgs e)
    {
        Graphics g = e.Graphics;
        g.Clear(Renk.Zemin);
        g.SmoothingMode = SmoothingMode.AntiAlias;
        float r = (Height - 1) / 2f, w = (Width - 1) * deger / 100f;
        using (GraphicsPath p = Renk.Yuvarlak(new RectangleF(0, 0, Width - 1, Height - 1), r))
        using (SolidBrush f = new SolidBrush(Renk.Kart)) g.FillPath(f, p);
        if (w < Height) return;
        using (GraphicsPath p = Renk.Yuvarlak(new RectangleF(0, 0, w, Height - 1), r))
        using (LinearGradientBrush f = new LinearGradientBrush(new RectangleF(0, 0, Width, Height), Renk.Mavi, Renk.Kirmizi, 0f)) g.FillPath(f, p);
    }
}

public class Pencere : Form
{
    [DllImport("user32")] static extern bool ReleaseCapture();
    [DllImport("user32")] static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, IntPtr l);
    [DllImport("dwmapi")] static extern int DwmSetWindowAttribute(IntPtr h, int a, ref int v, int n);

    float k = 1;
    string klasor, sonuc;
    bool calisiyor;
    Color isik;
    Dugme kur, kaldir, degistir, kapat, kucult, dil;
    Secim kisayol;
    Cubuk cubuk;
    Label baslik, etiket, yol, durum, alt;
    LinkLabel git;
    ToolTip ipucu = new ToolTip();

    int S(float v) { return (int)Math.Round(v * k); }
    static string L(string tr, string en) { return Kurulum.L(tr, en); }
    Label Yazi(float x, float y, float w, float h, float punto, FontStyle st, Color c)
    {
        Label l = new Label();
        l.SetBounds(S(x), S(y), S(w), S(h));
        l.Font = new Font("Segoe UI", punto, st);
        l.ForeColor = c; l.BackColor = Renk.Zemin;
        l.AutoEllipsis = true; l.UseMnemonic = false;
        l.TextAlign = ContentAlignment.MiddleLeft;
        Controls.Add(l);
        return l;
    }
    Dugme Tus(float x, float y, float w, float h, float punto, EventHandler f)
    {
        Dugme d = new Dugme();
        d.SetBounds(S(x), S(y), S(w), S(h));
        d.Font = new Font("Segoe UI Semibold", punto);
        d.Click += f;
        Controls.Add(d);
        return d;
    }
    void Surukle(object o, MouseEventArgs e)
    {
        if (e.Button == MouseButtons.Left) { ReleaseCapture(); SendMessage(Handle, 0xA1, (IntPtr)2, IntPtr.Zero); }
    }

    public Pencere()
    {
        using (Graphics g = Graphics.FromHwnd(IntPtr.Zero)) k = g.DpiX / 96f;
        Text = "Quetra FR " + Kurulum.Surum;
        FormBorderStyle = FormBorderStyle.None;
        StartPosition = FormStartPosition.CenterScreen;
        AutoScaleMode = AutoScaleMode.None;
        BackColor = Renk.Zemin;
        DoubleBuffered = true;
        ClientSize = new Size(S(720), S(540));
        using (Stream s = Kurulum.Kaynak("simge")) Icon = new Icon(s);

        kur = Tus(36, 444, 420, 48, 12, delegate { Basla(false); });
        kur.Ana = true;
        kaldir = Tus(468, 444, 216, 48, 10, delegate { Basla(true); });
        degistir = Tus(572, 295, 112, 38, 9.5f, delegate { Sec(); });
        kisayol = new Secim();
        kisayol.SetBounds(S(36), S(382), S(648), S(28));
        kisayol.Font = new Font("Segoe UI", 9.5f);
        kisayol.Checked = true;
        Controls.Add(kisayol);
        dil = Tus(552, 8, 82, 30, 9, delegate { Kurulum.Ingilizce = !Kurulum.Ingilizce; sonuc = null; Tazele(); });
        dil.Yalin = true;
        kucult = Tus(638, 8, 36, 30, 10, delegate { WindowState = FormWindowState.Minimized; });
        kucult.Text = "\u2013"; kucult.Yalin = true;
        kapat = Tus(676, 8, 36, 30, 10, delegate { Close(); });
        kapat.Text = "\u2715"; kapat.Yalin = true;

        baslik = Yazi(36, 230, 648, 36, 15, FontStyle.Bold, Renk.Krem);
        etiket = Yazi(36, 271, 300, 20, 9, FontStyle.Regular, Renk.Soluk);
        yol = Yazi(46, 299, 506, 30, 9.5f, FontStyle.Regular, Renk.Krem);
        yol.BackColor = Renk.Kart;
        durum = Yazi(54, 338, 630, 40, 9.5f, FontStyle.Regular, Renk.Soluk);
        alt = Yazi(36, 504, 540, 22, 8.5f, FontStyle.Regular, Renk.Soluk);
        cubuk = new Cubuk();
        cubuk.SetBounds(S(36), S(422), S(648), S(8));
        cubuk.Visible = false;
        Controls.Add(cubuk);
        git = new LinkLabel();
        git.SetBounds(S(584), S(504), S(100), S(22));
        git.Text = "GitHub";
        git.TextAlign = ContentAlignment.MiddleRight;
        git.Font = new Font("Segoe UI", 8.5f);
        git.LinkColor = Renk.Pembe; git.ActiveLinkColor = Renk.Turuncu; git.BackColor = Renk.Zemin;
        git.LinkClicked += delegate { try { Process.Start("https://github.com/ceyceyquetra/Quetra-FR"); } catch { } };
        Controls.Add(git);
        Afis a = new Afis(Image.FromStream(Kurulum.Kaynak("afis")));
        a.SetBounds(0, 0, S(720), S(225));
        a.MouseDown += Surukle;
        Controls.Add(a);
        a.SendToBack();
        MouseDown += Surukle;
        baslik.MouseDown += Surukle;

        klasor = Kurulum.Bul();
        AcceptButton = kur;
        Tazele();
    }
    protected override CreateParams CreateParams
    {
        get { CreateParams p = base.CreateParams; p.ClassStyle |= 0x20000; p.Style |= 0x20000; return p; } // golge; gorev cubugundan kucultme
    }
    protected override void OnHandleCreated(EventArgs e)
    {
        base.OnHandleCreated(e);
        try { int v = 2; DwmSetWindowAttribute(Handle, 33, ref v, 4); } catch { } // Windows 11: yuvarlak kose
    }
    protected override void OnShown(EventArgs e) { base.OnShown(e); (kur.Enabled ? kur : degistir).Focus(); }
    protected override void OnFormClosing(FormClosingEventArgs e)
    {
        if (calisiyor && e.CloseReason == CloseReason.UserClosing) e.Cancel = true;
        base.OnFormClosing(e);
    }
    protected override void OnPaint(PaintEventArgs e)
    {
        base.OnPaint(e);
        Graphics g = e.Graphics;
        g.SmoothingMode = SmoothingMode.AntiAlias;
        using (GraphicsPath p = Renk.Yuvarlak(new RectangleF(S(36), S(295), S(526), S(38)), 9 * k))
        {
            using (SolidBrush f = new SolidBrush(Renk.Kart)) g.FillPath(f, p);
            using (Pen c = new Pen(Renk.Cizgi, k)) g.DrawPath(c, p);
        }
        using (SolidBrush f = new SolidBrush(isik)) g.FillEllipse(f, S(38), S(353), S(10), S(10));
    }
    void Tazele()
    {
        string v = klasor == null ? null : Kurulum.KuruluSurum(klasor);
        bool tam = klasor != null && Kurulum.OyunKlasoru(klasor);
        dil.Text = L("English", "Türkçe");
        baslik.Text = L("Quetra FR " + Kurulum.Surum + " kurulumu", "Quetra FR " + Kurulum.Surum + " setup");
        etiket.Text = L("Oyun klasörü", "Game folder");
        degistir.Text = L("Değiştir", "Change");
        yol.Text = klasor ?? L("Bulunamadı, klasörü sen seç", "Not found, please choose it");
        ipucu.SetToolTip(yol, klasor);
        kisayol.Text = L("Masaüstüne telsiz kısayolu ekle (kendi sesinle konuşmak için)", "Add a radio shortcut to the desktop (for talking with your own voice)");
        kaldir.Text = L("Modu kaldır", "Uninstall");
        kaldir.Visible = v != null;
        kur.Width = S(v != null ? 420 : 648);
        kur.Text = v == null ? L("Kur", "Install") : v == Kurulum.Surum ? L("Yeniden kur", "Reinstall") : L("Güncelle", "Update");
        alt.Text = L("Ücretsizdir; değiştirmek ve yeniden yayınlamak yasaktır. Sesler makineyle üretildi.", "Free to use; no modification or re-uploading. Voices are machine generated.");
        kapat.AccessibleName = L("Kapat", "Close");
        kucult.AccessibleName = L("Küçült", "Minimise");
        kur.Enabled = tam && !calisiyor;
        kaldir.Enabled = degistir.Enabled = kisayol.Enabled = dil.Enabled = kapat.Enabled = !calisiyor;
        if (sonuc != null) durum.Text = sonuc;
        else if (!tam)
        {
            durum.Text = L("Oyun sürümünün klasörünü seç: içinde victory-amd.exe ve scripts klasörü olmalı.", "Choose the folder of the game version: it holds victory-amd.exe and a scripts folder.");
            isik = Renk.Kirmizi;
        }
        else if (!Kurulum.ViseVar(klasor))
        {
            durum.Text = L("Bu klasörde VISE 0.9.10 eksik görünüyor. Mod kurulur ama VISE olmadan çalışmaz.", "VISE 0.9.10 seems to be missing here. The mod can be installed but will not run without it.");
            isik = Renk.Turuncu;
        }
        else
        {
            durum.Text = v == null ? L("VISE bulundu, kuruluma hazır.", "VISE found, ready to install.")
                : L("VISE bulundu. Kurulu sürüm: " + v + ". Kariyerin korunur, eski sürüm yedeklenir.", "VISE found. Installed version: " + v + ". Your career is kept and the old version is backed up.");
            isik = Renk.Yesil;
        }
        durum.ForeColor = Renk.Krem;
        Invalidate();
    }
    void Sec()
    {
        using (FolderBrowserDialog d = new FolderBrowserDialog())
        {
            d.Description = L("victory-amd.exe dosyasının bulunduğu klasörü seç", "Choose the folder that contains victory-amd.exe");
            d.ShowNewFolderButton = false;
            if (klasor != null) d.SelectedPath = klasor;
            if (d.ShowDialog(this) != DialogResult.OK) return;
            klasor = d.SelectedPath;
            sonuc = null;
            cubuk.Visible = false;
            Tazele();
        }
    }
    void Bitti(string s, Color c) { sonuc = s; isik = c; Tazele(); }
    void Basla(bool sil)
    {
        if (Kurulum.OyunAcik())
        {
            Bitti(L("Oyun açık. Önce oyunu kapat, sonra yeniden dene.", "The game is running. Close it first, then try again."), Renk.Turuncu);
            return;
        }
        if (sil && MessageBox.Show(this, L("Quetra FR bu klasörden kaldırılsın mı?\nKariyer kaydın ve yedekler kalır.", "Remove Quetra FR from this folder?\nYour career and the backups are kept."),
            "Quetra FR", MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes) return;
        string d = klasor;
        bool ks = kisayol.Checked, ksOldu = true;
        int onceki = -1;
        calisiyor = true;
        cubuk.Deger = 0;
        cubuk.Visible = !sil;
        Bitti(sil ? L("Kaldırılıyor...", "Removing...") : L("Kuruluyor...", "Installing..."), Renk.Mavi);
        BackgroundWorker w = new BackgroundWorker();
        w.WorkerReportsProgress = true;
        w.DoWork += delegate
        {
            if (sil) Kurulum.Kaldir(d);
            else ksOldu = Kurulum.Kur(d, ks, delegate(int p) { if (p != onceki) { onceki = p; w.ReportProgress(p); } });
        };
        w.ProgressChanged += delegate(object o, ProgressChangedEventArgs e) { cubuk.Deger = e.ProgressPercentage; };
        w.RunWorkerCompleted += delegate(object o, RunWorkerCompletedEventArgs e)
        {
            calisiyor = false;
            if (e.Error is UnauthorizedAccessException)
                Bitti(L("Bu klasöre yazılamadı. Telsiz açıksa kapat; olmazsa kurulumu yönetici olarak çalıştır.", "Could not write to this folder. Close the radio window if it is open, or run the setup as administrator."), Renk.Kirmizi);
            else if (e.Error != null) Bitti(L("Tamamlanamadı: ", "Not completed: ") + e.Error.Message, Renk.Kirmizi);
            else if (sil) Bitti(L("Mod kaldırıldı. Kariyer kaydın duruyor.", "The mod was removed. Your career file is still there."), Renk.Yesil);
            else Bitti(L("Kurulum tamam. Oyunu başlat, kaydını yükle ve B tuşuna bas.", "All done. Start the game, load your save and press B.")
                + (ksOldu ? "" : L(" Kısayol oluşturulamadı.", " The shortcut could not be created.")), Renk.Yesil);
        };
        w.RunWorkerAsync();
    }
}

public static class Giris
{
    [STAThread]
    public static int Main(string[] a)
    {
        if (a.Length == 2 && (a[0] == "/kur" || a[0] == "/kaldir")) // penceresiz: /kur "klasor"
        {
            try
            {
                if (!Kurulum.OyunKlasoru(a[1])) return 2;
                if (Kurulum.OyunAcik()) return 3;
                if (a[0] == "/kur") Kurulum.Kur(a[1], false, null); else Kurulum.Kaldir(a[1]);
                return 0;
            }
            catch { return 1; }
        }
        Application.EnableVisualStyles();
        Application.SetCompatibleTextRenderingDefault(false);
        Application.Run(new Pencere());
        return 0;
    }
}
