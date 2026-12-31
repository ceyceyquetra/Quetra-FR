using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Globalization;
using System.IO;
using System.IO.Compression;
using System.Net;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Windows.Forms;

[assembly: AssemblyTitle("Quetra FR Kurulum")]
[assembly: AssemblyProduct("Quetra FR")]
[assembly: AssemblyCompany("ceyceyquetra")]
[assembly: AssemblyCopyright("Copyright (c) 2026 ceyceyquetra")]
[assembly: AssemblyVersion("3.6.0.0")]
[assembly: AssemblyFileVersion("3.6.0.0")]

// Oyunun hangi portu ve modun hangi klasore gidecegi. Klasor kurallari VISE'in kendi kurucusuyla ayni.
public class Port
{
    public string Ad, Kok, Vise, Launcher, Program, Arg = " --play"; // Vise: gereken en dusuk surum; Launcher: beklenen dosya adi
    public bool Deneysel = true;

    static bool Var(string d, string f) { return File.Exists(Path.Combine(d, f)); }
    static Port Yeni(string ad, string kok, string vise, string launcher)
    {
        Port p = new Port();
        p.Ad = ad; p.Kok = kok; p.Vise = vise; p.Launcher = launcher;
        return p;
    }
    // Secilen klasor (launcher'in, oyunun ya da VISE'in klasoru) -> port; taninmazsa null.
    public static Port Tani(string d)
    {
        try
        {
            if (string.IsNullOrEmpty(d) || !Directory.Exists(d)) return null;
            d = Path.GetFullPath(d);
            if (d.Length > 3) d = d.TrimEnd('\\');
            string ust = Path.GetDirectoryName(d), son = Path.GetFileName(d).ToLowerInvariant();

            foreach (string a in new string[] { ust, d, Path.Combine(d, "native") }) // Suspect Native
            {
                if (a == null || !Var(a, "suspect-native.exe")) continue;
                string ic = Path.Combine(a, "native");
                if (Var(ic, "suspect_native.dll") || Var(ic, "darner_native.dll")) return Yeni("Suspect Native", ic, "1.2.1", "Suspect-Launcher.exe");
            }
            string kok = ust != null && (son == "bin" || son == "native") ? ust : d;
            string bin = Path.Combine(kok, "bin"), nat = Path.Combine(kok, "native");
            if (Var(kok, "darner.exe"))
            {
                bool icte = Var(nat, "xinput1_4.dll") || (Var(nat, "xinput1_4.dll.off") && !Var(kok, "xinput1_4.dll"));
                Port p = Yeni("Darner", icte ? nat : kok, "1.2.0", "darner.exe");
                p.Program = Path.Combine(kok, "darner.exe"); p.Arg = "";
                return p;
            }
            if (Var(kok, "larp-launcher.exe") || Var(kok, "larp_runtime.dll") || Var(kok, "larp-manifest.json") || Var(kok, "moonshot-setup.json"))
            {
                bool yeni = Var(kok, "larp.exe"); // 0.9 ve sonrasi: oyun ana klasorde
                if (yeni || Var(bin, "larp.exe"))
                {
                    Port p = Yeni("Larp More Better", yeni ? kok : bin, yeni ? "1.1.0" : "0.9.10", "larp-launcher.exe");
                    if (Var(kok, p.Launcher)) p.Program = Path.Combine(kok, p.Launcher);
                    return p;
                }
            }
            bool devam = Var(d, "vodka-continued.exe");
            if (devam || Var(d, "vodka.exe"))
            {
                Port p = Yeni(devam ? "Vodka Continued" : "VODKA", d, "0.9.10", devam ? "vodka-continued-launcher.exe" : "vodka-launcher.exe");
                if (Var(d, p.Launcher)) p.Program = Path.Combine(d, p.Launcher);
                return p;
            }
            if (Var(d, "suspect-classic.exe") || Var(d, "victory-suspect.exe")) return Yeni("Suspect Classic", d, "0.9.10", "Suspect-Launcher.exe");
            if (Directory.GetFiles(d, "victory-*.exe").Length > 0 && Directory.Exists(Path.Combine(d, "scripts")))
            {
                Port p = Yeni("Victory Bogdy", d, "0.9.10", "VIctory-Bogdy-Launcher.exe");
                p.Deneysel = false;
                return p;
            }
            if (Var(d, "vise_core.dll")) return Yeni(Kurulum.L("Tanınmayan port", "Unknown port"), d, "0.9.10", "");
        }
        catch (IOException) { }
        catch (UnauthorizedAccessException) { }
        catch (ArgumentException) { }
        return null;
    }
}

// Kurulum isleri; pencereden bagimsiz.
public static class Kurulum
{
    public const string Surum = "3.6.0";
#if ERKEN
    public static readonly bool Erken = true; // erken erisim paketi
#else
    public static readonly bool Erken = false;
#endif
    public const string Depo = "ceyceyquetra/Quetra-FR";
    const string DilDosyasi = "scripts/lib/vd_dil.luau"; // kullanicinin secimini tutar: onarim bozuk saymaz
    public static bool Ingilizce = CultureInfo.CurrentUICulture.TwoLetterISOLanguageName != "tr";
    public static string L(string tr, string en) { return Ingilizce ? en : tr; }

    static readonly string[] Eski = { "QUETRA_SES_KUR.cmd", @"quetra_fr_telsiz\ses.cs", @"quetra_fr_telsiz\ses_kur.ps1" }; // 2.8.0 oncesinin ses uretimi

    public static bool Ayni(string a, string b) { return string.Equals(Path.GetFullPath(a).TrimEnd('\\'), Path.GetFullPath(b).TrimEnd('\\'), StringComparison.OrdinalIgnoreCase); }
    public static bool OyunKlasoru(string d)
    {
        Port p = Port.Tani(d);
        return p != null && Ayni(p.Kok, d);
    }
    // Launcher ya da ust klasor secildiyse modun gidecegi klasor
    public static string Coz(string d)
    {
        Port p = Port.Tani(d);
        return p != null ? p.Kok : d;
    }
    public static bool ViseVar(string d)
    {
        return File.Exists(Path.Combine(d, "vise_core.dll")) && File.Exists(Path.Combine(d, @"plugins\vise-luau.asi")) && File.Exists(Path.Combine(d, @"scripts\lib\ui_kit.luau"));
    }
    public static string ViseSurumu(string d)
    {
        try
        {
            string f = Path.Combine(d, "vise-bundle.json");
            Match m = File.Exists(f) ? Regex.Match(File.ReadAllText(f), "\"version\"\\s*:\\s*\"v?(\\d+\\.\\d+\\.\\d+)") : Match.Empty;
            return m.Success ? m.Groups[1].Value : null;
        }
        catch { return null; }
    }
    // Bilinen VISE surumu bu port icin eski mi
    public static bool ViseEski(string d)
    {
        Port p = Port.Tani(d);
        string v = ViseSurumu(d);
        return p != null && v != null && new Version(v) < new Version(p.Vise);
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
    // Victory Bogdy launcher'inin surumleri; launcher'da secili olan, sonra VISE kurulu olanlar once.
    static string BulBogdy()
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
    static void Ekle(List<string> l, string d)
    {
        Port p = Port.Tani(d);
        if (p == null) return;
        foreach (string x in l) if (Ayni(x, p.Kok)) return;
        l.Add(p.Kok);
    }
    static void AltEkle(List<string> l, string d)
    {
        try { if (Directory.Exists(d)) foreach (string x in Directory.GetDirectories(d)) Ekle(l, x); }
        catch (IOException) { }
        catch (UnauthorizedAccessException) { }
    }
    static string Indirilenler { get { return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), "Downloads"); } }
    // Bilinen yerlerdeki portlar; ilki onerilen. Kullanici klasoru her zaman kendisi de secebilir.
    public static List<string> BulHepsi()
    {
        List<string> l = new List<string>();
        Ekle(l, Path.GetDirectoryName(Application.ExecutablePath)); // exe oyunun yanina konduysa
        string b = BulBogdy();
        if (b != null) Ekle(l, b);
        try
        {
            string f = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), @"app.skuza.vodka\launcher-config.json");
            Match m = File.Exists(f) ? Regex.Match(File.ReadAllText(f), "\"larpExe\"\\s*:\\s*\"((?:[^\"\\\\]|\\\\.)+)\"") : Match.Empty;
            if (m.Success) Ekle(l, Path.GetDirectoryName(Regex.Unescape(m.Groups[1].Value)));
        }
        catch { }
        string yerel = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
        foreach (string s in new string[] { "Suspect", "VIctorySuspect" })
        {
            Ekle(l, Path.Combine(yerel, s, "native"));
            AltEkle(l, Path.Combine(yerel, s, "versions"));
        }
        AltEkle(l, Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory));
        AltEkle(l, Indirilenler);
        return l;
    }
    public static string Bul()
    {
        List<string> l = BulHepsi();
        foreach (string d in l) if (ViseVar(d)) return d;
        return l.Count > 0 ? l[0] : null;
    }
    // Portlarin oyun programlari; launcher'lar sayilmaz.
    static readonly Regex OyunAdi = new Regex(@"^(victory-.+|vodka|vodka-continued|larp|larp-znver5|darner|suspect-(classic|native).*)$", RegexOptions.IgnoreCase);
    public static bool OyunMu(string ad)
    {
        return OyunAdi.IsMatch(ad) && ad.IndexOf("launcher", StringComparison.OrdinalIgnoreCase) < 0 && !ad.EndsWith("-maker", StringComparison.OrdinalIgnoreCase);
    }
    public static bool OyunAcik()
    {
        bool on = false;
        foreach (Process p in Process.GetProcesses())
        {
            try { if (OyunMu(p.ProcessName)) on = true; }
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
    // Oyundaki ayarlar: VISE'in kayit dosyasindaki "ayar" nesnesi (icinde baska nesne yoktur).
    public static string KayitYolu(string kok) { return Path.Combine(kok, @"scripts\.data\quetra_fr.json"); }
    static readonly Regex AyarNesnesi = new Regex("\"ayar\"\\s*:\\s*\\{([^{}]*)\\}");
    static Regex AyarDegeri(string ad) { return new Regex("(\"" + ad + "\"\\s*:\\s*)(\"[^\"]*\"|[^,\\s}]+)"); }
    public static string AyarOku(string kok, string ad)
    {
        try
        {
            string f = KayitYolu(kok);
            if (!File.Exists(f)) return null;
            Match a = AyarNesnesi.Match(File.ReadAllText(f));
            Match d = a.Success ? AyarDegeri(ad).Match(a.Groups[1].Value) : Match.Empty;
            return d.Success ? d.Groups[2].Value.Trim('"') : null;
        }
        catch (IOException) { return null; }
        catch (UnauthorizedAccessException) { return null; }
    }
    // deger: JSON yazimiyla (true, 2, "en")
    public static void AyarYaz(string kok, string ad, string deger)
    {
        string f = KayitYolu(kok), s = File.Exists(f) ? File.ReadAllText(f) : "";
        if (s.Trim().Length == 0) s = "{}";
        if (!Kayit(s)) throw new InvalidDataException(L("kayıt dosyası okunamıyor", "the save file cannot be read"));
        string yeni = "\"" + ad + "\":" + deger;
        Match a = AyarNesnesi.Match(s);
        if (a.Success)
        {
            Group ic = a.Groups[1];
            string y = AyarDegeri(ad).IsMatch(ic.Value)
                ? AyarDegeri(ad).Replace(ic.Value, delegate(Match m) { return m.Groups[1].Value + deger; }, 1)
                : ic.Value.Trim().Length == 0 ? yeni : yeni + "," + ic.Value;
            s = s.Substring(0, ic.Index) + y + s.Substring(ic.Index + ic.Length);
        }
        else
        {
            int i = s.IndexOf('{') + 1;
            s = s.Substring(0, i) + "\"ayar\":{" + yeni + "}" + (s.Substring(i).Trim() == "}" ? "" : ",") + s.Substring(i);
        }
        Yaz(f, s);
    }
    static bool Kayit(string s) { s = s.Trim(); return s.StartsWith("{") && s.EndsWith("}"); }
    // Yarim kalan yazma eski dosyayi bozmasin
    static void Yaz(string f, string s)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(f));
        string g = f + ".yeni";
        File.WriteAllText(g, s, new UTF8Encoding(false));
        if (File.Exists(f)) File.Replace(g, f, null); else File.Move(g, f);
    }
    static string PaketDili(string kok)
    {
        string f = Path.Combine(kok, DilDosyasi.Replace('/', '\\'));
        Match m = File.Exists(f) ? Regex.Match(File.ReadAllText(f), "lang = \"(tr|en)\"") : Match.Empty;
        return m.Success ? m.Groups[1].Value : null;
    }
    public static string Dil(string kok) { return AyarOku(kok, "lang") ?? PaketDili(kok) ?? "tr"; }
    static void PaketDiliYaz(string kok, string d)
    {
        string f = Path.Combine(kok, DilDosyasi.Replace('/', '\\'));
        if (File.Exists(f)) Yaz(f, Regex.Replace(File.ReadAllText(f), "lang = \"(tr|en)\"", "lang = \"" + d + "\""));
    }
    public static void DilYaz(string kok, string d) { AyarYaz(kok, "lang", "\"" + d + "\""); PaketDiliYaz(kok, d); }

    public static void KariyerYedekle(string kok, string hedef) { File.Copy(KayitYolu(kok), hedef, true); }
    // Simdiki kayit once yedeklenir.
    public static void KariyerYukle(string kok, string kaynak)
    {
        string s = File.ReadAllText(kaynak), f = KayitYolu(kok);
        if (!Kayit(s) || s.IndexOf("\"kariyer\"", StringComparison.Ordinal) < 0) throw new InvalidDataException(L("bu dosya bir Quetra FR kariyer kaydı değil", "this file is not a Quetra FR career save"));
        if (File.Exists(f))
        {
            string y = Path.Combine(kok, @"quetra_fr_yedek\kariyer");
            Directory.CreateDirectory(y);
            File.Copy(f, Path.Combine(y, "quetra_fr-" + DateTime.Now.ToString("yyyyMMdd-HHmmss", CultureInfo.InvariantCulture) + ".json"), true);
        }
        Yaz(f, s);
    }
    // GitHub'daki son surum; yalnizca dugmeye basilinca sorulur.
    public static string SonSurum()
    {
        ServicePointManager.SecurityProtocol = (SecurityProtocolType)3072; // TLS 1.2
        using (WebClient w = new WebClient())
        {
            w.Headers["User-Agent"] = "Quetra-FR-Setup";
            Match m = Regex.Match(w.DownloadString("https://api.github.com/repos/" + Depo + "/releases/latest"), "\"tag_name\"\\s*:\\s*\"v?(\\d+\\.\\d+\\.\\d+)\"");
            if (!m.Success) throw new InvalidDataException("GitHub");
            return m.Groups[1].Value;
        }
    }

    static string Masaustu(string ad) { return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory), ad + ".lnk"); }
    public static string TelsizKisayolu { get { return Masaustu("Quetra FR Telsiz"); } }
    public static string AyarKisayolu { get { return Masaustu("Quetra FR Ayarlar"); } }
    static object KisayolNesnesi(string lnk)
    {
        Type t = Type.GetTypeFromProgID("WScript.Shell");
        return t.InvokeMember("CreateShortcut", BindingFlags.InvokeMethod, null, Activator.CreateInstance(t), new object[] { lnk });
    }
    // Kisayol var ve bu dosyayi gosteriyor mu
    public static bool KisayolVar(string lnk, string hedef)
    {
        try
        {
            if (!File.Exists(lnk)) return false;
            object s = KisayolNesnesi(lnk);
            string h = (string)s.GetType().InvokeMember("TargetPath", BindingFlags.GetProperty, null, s, null);
            return string.Equals(h, hedef, StringComparison.OrdinalIgnoreCase);
        }
        catch { return false; }
    }
    public static void KisayolYap(string lnk, string hedef, string simge)
    {
        object s = KisayolNesnesi(lnk);
        Action<string, object> yaz = delegate(string ad, object v) { s.GetType().InvokeMember(ad, BindingFlags.SetProperty, null, s, new object[] { v }); };
        yaz("TargetPath", hedef);
        yaz("WorkingDirectory", Path.GetDirectoryName(hedef));
        yaz("IconLocation", simge + ",0");
        s.GetType().InvokeMember("Save", BindingFlags.InvokeMethod, null, s, null);
    }
    public static void KisayolSil(string lnk, string hedef) { if (KisayolVar(lnk, hedef)) File.Delete(lnk); }
    public static string TelsizCmd(string kok) { return Path.Combine(Path.GetFullPath(kok).TrimEnd('\\'), "QUETRA_TELSIZ.cmd"); }
    public static void TelsizKisayoluYap(string kok) { KisayolYap(TelsizKisayolu, TelsizCmd(kok), Path.Combine(kok, @"quetra_fr_telsiz\quetra-fr.ico")); }

    // Tek tikla: once telsiz (kucultulmus), sonra portun launcher'i
    public static string OynaKisayolu { get { return Masaustu("Quetra FR Oyna"); } }
    public static string OynaCmd(string kok) { return Path.Combine(Path.GetFullPath(kok).TrimEnd('\\'), "QUETRA_OYNA.cmd"); }
    const string OynaIsareti = "rem Quetra FR:";
    public static string OynaProgrami(string kok)
    {
        Port p = Port.Tani(kok);
        if (p == null || p.Launcher.Length == 0) return null;
        if (p.Program != null) return p.Program;
        foreach (string d in new string[] { Path.GetDirectoryName(Application.ExecutablePath), Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory), Indirilenler })
        {
            string f = Path.Combine(d, p.Launcher);
            if (File.Exists(f)) return f;
        }
        return null;
    }
    public static void OynaYaz(string kok, string program)
    {
        Port p = Port.Tani(kok);
        string e = program.Replace("%", "%%"), n = "\r\n";
        string s = "@echo off" + n + "chcp 65001 >nul" + n
            + OynaIsareti + " once sesli telsizi (kucultulmus), sonra oyunu baslatir." + n
            + "title Quetra FR Oyna" + n
            + "set \"PROGRAM=" + e + "\"" + n
            + "if not exist \"%PROGRAM%\" goto yok" + n
            + "start \"Quetra FR Telsiz\" /min /d \"%~dp0.\" cmd.exe /c .\\QUETRA_TELSIZ.cmd" + n
            + "start \"\" /d \"" + Path.GetDirectoryName(program).TrimEnd('\\').Replace("%", "%%") + "\\.\" \"%PROGRAM%\"" + (p != null ? p.Arg : "") + n
            + "exit /b 0" + n + ":yok" + n
            + "echo Program bulunamadi / Program not found: \"%PROGRAM%\"" + n + "pause" + n + "exit /b 1" + n;
        File.WriteAllText(OynaCmd(kok), s, new UTF8Encoding(false));
    }
    public static void OynaKisayoluYap(string kok, string program)
    {
        OynaYaz(kok, program);
        KisayolYap(OynaKisayolu, OynaCmd(kok), Path.Combine(kok, @"quetra_fr_telsiz\quetra-fr.ico"));
    }
    static void OynaSil(string kok)
    {
        KisayolSil(OynaKisayolu, OynaCmd(kok));
        string f = OynaCmd(kok);
        if (File.Exists(f) && File.ReadAllText(f).Contains(OynaIsareti)) File.Delete(f);
    }

    static bool Ayni(Stream a, Stream b)
    {
        byte[] x = new byte[81920], y = new byte[81920];
        while (true)
        {
            int n = Oku(a, x), m = Oku(b, y);
            if (n != m) return false;
            if (n == 0) return true;
            for (int i = 0; i < n; i++) if (x[i] != y[i]) return false;
        }
    }
    static int Oku(Stream s, byte[] b)
    {
        int n = 0, r;
        while (n < b.Length && (r = s.Read(b, n, b.Length - n)) > 0) n += r;
        return n;
    }
    // Her dosyayi paketle karsilastirir, eksik ya da bozuk olani yeniler; kac dosya duzeltildigini verir.
    public static int Onar(string kok, Action<int> ilerle)
    {
        kok = Path.GetFullPath(kok);
        string dil = Dil(kok);
        int n = 0, i = 0;
        using (ZipArchive z = new ZipArchive(Kaynak("paket"), ZipArchiveMode.Read))
        {
            List<ZipArchiveEntry> l = Dosyalar(z);
            foreach (ZipArchiveEntry e in l)
            {
                string h = Hedef(kok, e.FullName);
                bool iyi = File.Exists(h);
                if (iyi && e.FullName == DilDosyasi) iyi = PaketDili(kok) != null;
                else if (iyi)
                {
                    iyi = new FileInfo(h).Length == e.Length;
                    if (iyi) using (Stream a = e.Open()) using (FileStream b = File.OpenRead(h)) iyi = Ayni(a, b);
                }
                if (!iyi) { Cikar(e, h); n++; }
                i++;
                if (ilerle != null) ilerle(i * 100 / l.Count);
            }
        }
        if (PaketDili(kok) != dil) PaketDiliYaz(kok, dil);
        return n;
    }
    static void Cikar(ZipArchiveEntry e, string h)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(h));
        using (Stream a = e.Open())
        using (FileStream b = new FileStream(h, FileMode.Create, FileAccess.Write)) a.CopyTo(b);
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
        string dil = AyarOku(kok, "lang") ?? (eski != null ? PaketDili(kok) : null) ?? L("tr", "en"); // secilmemisse pencerenin dili
        if (eski != null) Yedekle(kok, eski);
        using (ZipArchive z = new ZipArchive(Kaynak("paket"), ZipArchiveMode.Read))
        {
            List<ZipArchiveEntry> l = Dosyalar(z);
            long top = 0, bitti = 0;
            foreach (ZipArchiveEntry e in l) top += e.Length;
            foreach (ZipArchiveEntry e in l)
            {
                Cikar(e, Hedef(kok, e.FullName));
                bitti += e.Length;
                if (ilerle != null) ilerle((int)(bitti * 100 / top));
            }
        }
        PaketDiliYaz(kok, dil);
        foreach (string e in Eski) File.Delete(Path.Combine(kok, e));
        if (kisayol) { try { TelsizKisayoluYap(kok); } catch { return false; } }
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
        foreach (string s in new string[] { ses, Path.Combine(ses, "en") }) // eski surumlerin urettigi sesler
            if (Directory.Exists(s)) foreach (string f in Directory.GetFiles(s, "*.wav")) if (Regex.IsMatch(Path.GetFileName(f), @"^[a-z]_[0-9a-f]{8}\.wav$")) File.Delete(f);
        foreach (string a in new string[] { "vosk", "model", "model_en" }) // telsizin ilk acilista indirdikleri
        {
            string d = Path.Combine(telsiz, a);
            if (Directory.Exists(d)) Directory.Delete(d, true);
        }
        KisayolSil(TelsizKisayolu, TelsizCmd(kok));
        OynaSil(kok);
        KisayolSil(AyarKisayolu, Application.ExecutablePath);
        BosSil(Path.Combine(ses, "en")); BosSil(ses); BosSil(Path.Combine(kok, @"scripts\quetra_fr_resim")); BosSil(telsiz); BosSil(Path.Combine(kok, "quetra_fr_lisans"));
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
    public bool Ana, Yalin, Tehlike;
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
            else if (Tehlike) yazi = Renk.Kirmizi;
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

public class Anahtar : CheckBox // acik/kapali dugmesi
{
    public Anahtar()
    {
        SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer, true);
        Cursor = Cursors.Hand;
    }
    protected override void OnPaint(PaintEventArgs e)
    {
        Graphics g = e.Graphics;
        g.Clear(Renk.Zemin);
        g.SmoothingMode = SmoothingMode.AntiAlias;
        float k = g.DpiX / 96f, w = 44 * k, h = 24 * k, x = Width - w - 2 * k, y = (Height - h) / 2, d = 18 * k;
        using (GraphicsPath p = Renk.Yuvarlak(new RectangleF(x, y, w, h), h / 2))
        {
            using (SolidBrush f = new SolidBrush(!Enabled ? Renk.Kart : Checked ? Renk.Pembe : Renk.Cizgi)) g.FillPath(f, p);
            if (Focused && ShowFocusCues) using (Pen c = new Pen(Renk.Krem, 1.6f * k)) g.DrawPath(c, p);
        }
        using (SolidBrush f = new SolidBrush(Enabled ? Renk.Krem : Renk.Kapali)) g.FillEllipse(f, Checked ? x + w - d - 3 * k : x + 3 * k, y + 3 * k, d, d);
        TextRenderer.DrawText(g, Text, Font, new Rectangle((int)(2 * k), 0, (int)x, Height), Enabled ? Renk.Krem : Renk.Kapali, TextFormatFlags.VerticalCenter | TextFormatFlags.Left | TextFormatFlags.NoPadding);
    }
}

public class Parcali : Control // yan yana secenekler; ok tuslariyla da degisir
{
    public string[] Secenek = new string[0];
    int secili = -1;
    public event EventHandler Secildi;
    public Parcali()
    {
        SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.Selectable, true);
        Cursor = Cursors.Hand;
        TabStop = true;
    }
    public int Secili { get { return secili; } set { secili = value; Invalidate(); } }
    void Sec(int i)
    {
        if (i < 0 || i >= Secenek.Length || i == secili) return;
        Secili = i;
        if (Secildi != null) Secildi(this, EventArgs.Empty);
    }
    protected override void OnMouseDown(MouseEventArgs e) { Focus(); if (e.Button == MouseButtons.Left && Secenek.Length > 0) Sec(e.X * Secenek.Length / Width); base.OnMouseDown(e); }
    protected override bool IsInputKey(Keys t) { return t == Keys.Left || t == Keys.Right || base.IsInputKey(t); }
    protected override void OnKeyDown(KeyEventArgs e)
    {
        if (e.KeyCode == Keys.Left) Sec(secili - 1); else if (e.KeyCode == Keys.Right) Sec(secili + 1);
        base.OnKeyDown(e);
    }
    protected override void OnGotFocus(EventArgs e) { Invalidate(); base.OnGotFocus(e); }
    protected override void OnLostFocus(EventArgs e) { Invalidate(); base.OnLostFocus(e); }
    protected override void OnEnabledChanged(EventArgs e) { Invalidate(); base.OnEnabledChanged(e); }
    protected override void OnPaint(PaintEventArgs e)
    {
        Graphics g = e.Graphics;
        g.Clear(Renk.Zemin);
        g.SmoothingMode = SmoothingMode.AntiAlias;
        float k = g.DpiX / 96f, w = (Width - 2 * k) / Math.Max(1, Secenek.Length);
        using (GraphicsPath p = Renk.Yuvarlak(new RectangleF(k, k, Width - 2 * k - 1, Height - 2 * k - 1), 8 * k))
        {
            using (SolidBrush f = new SolidBrush(Renk.Kart)) g.FillPath(f, p);
            if (Focused && ShowFocusCues) using (Pen c = new Pen(Renk.Krem, 1.4f * k)) g.DrawPath(c, p);
        }
        for (int i = 0; i < Secenek.Length; i++)
        {
            RectangleF r = new RectangleF(k + i * w, k, w - 1, Height - 2 * k - 1);
            bool s = i == secili;
            if (s) using (GraphicsPath p = Renk.Yuvarlak(new RectangleF(r.X + 2 * k, r.Y + 2 * k, r.Width - 4 * k, r.Height - 4 * k), 6 * k))
                using (SolidBrush f = new SolidBrush(Enabled ? Renk.Pembe : Renk.Cizgi)) g.FillPath(f, p);
            TextRenderer.DrawText(g, Secenek[i], Font, Rectangle.Round(r), !Enabled ? Renk.Kapali : s ? Renk.Zemin : Renk.Soluk, TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine);
        }
    }
}

public class Afis : Control
{
    // Kareler bir kez olceklenip saklanir. Zamanlayici cizimden once gelmez: animasyon pencerenin kalanini bekletmez.
    Image im;
    Bitmap[] kare;
    int[] sure;
    int no;
    System.Windows.Forms.Timer saat = new System.Windows.Forms.Timer();
    public Afis(Image i)
    {
        im = i;
        SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer, true);
        int n = im.GetFrameCount(FrameDimension.Time);
        kare = new Bitmap[n];
        sure = new int[n];
        byte[] b = n > 1 ? im.GetPropertyItem(0x5100).Value : null; // kare sureleri, 1/100 sn
        for (int a = 0; a < n; a++) sure[a] = b == null ? 1000 : Math.Max(20, BitConverter.ToInt32(b, a * 4) * 10);
        saat.Interval = sure[0];
        saat.Tick += delegate { no = (no + 1) % kare.Length; saat.Interval = sure[no]; Invalidate(); };
        saat.Enabled = n > 1;
    }
    protected override void Dispose(bool d) { if (d) saat.Dispose(); base.Dispose(d); }
    protected override void OnPaint(PaintEventArgs e)
    {
        if (kare[no] == null)
        {
            im.SelectActiveFrame(FrameDimension.Time, no);
            Bitmap b = new Bitmap(Width, Height, PixelFormat.Format32bppPArgb);
            using (Graphics g = Graphics.FromImage(b))
            {
                g.InterpolationMode = InterpolationMode.HighQualityBilinear;
                g.PixelOffsetMode = PixelOffsetMode.Half;
                g.DrawImage(im, new Rectangle(0, 0, Width, Height));
            }
            kare[no] = b;
        }
        e.Graphics.DrawImageUnscaled(kare[no], 0, 0);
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

    const int KurBoy = 540, AyarBoy = 684;
    float k = 1;
    string klasor, sonuc;
    bool calisiyor, ayarda, doluyor;
    Color isik;
    Dugme kur, kaldir, degistir, kapat, kucult, dil;
    Dugme onar, yedekle, yukle, telsiz, ac, guncel, baska, kaldir2;
    Secim kisayol, telsizKs, ayarKs, oynaKs;
    Anahtar ses, oto;
    Parcali oyunDili, siklik, zorluk;
    Cubuk cubuk;
    Label baslik, etiket, yol, durum, alt, bolum1, bolum2, y1, y2, y3;
    LinkLabel git;
    ToolTip ipucu = new ToolTip();
    List<Control> kurS = new List<Control>(), ayarS = new List<Control>();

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
    T Koy<T>(T c, float x, float y, float w, float h, float punto) where T : Control
    {
        c.SetBounds(S(x), S(y), S(w), S(h));
        c.Font = new Font("Segoe UI", punto);
        Controls.Add(c);
        return c;
    }
    void Surukle(object o, MouseEventArgs e)
    {
        if (e.Button == MouseButtons.Left) { ReleaseCapture(); SendMessage(Handle, 0xA1, (IntPtr)2, IntPtr.Zero); }
    }

    public Pencere() : this(Kurulum.Bul()) { }
    public Pencere(string baslangic)
    {
        using (Graphics g = Graphics.FromHwnd(IntPtr.Zero)) k = g.DpiX / 96f;
        Text = "Quetra FR " + Kurulum.Surum;
        FormBorderStyle = FormBorderStyle.None;
        StartPosition = FormStartPosition.CenterScreen;
        AutoScaleMode = AutoScaleMode.None;
        BackColor = Renk.Zemin;
        DoubleBuffered = true;
        using (Stream s = Kurulum.Kaynak("simge")) Icon = new Icon(s);

        // Kurulum sayfasi
        degistir = Tus(572, 295, 112, 38, 9.5f, delegate { Sec(); });
        kisayol = Koy(new Secim(), 36, 382, 648, 28, 9.5f);
        kisayol.Checked = true;
        kur = Tus(36, 444, 420, 48, 12, delegate { Basla(false); });
        kur.Ana = true;
        kaldir = Tus(468, 444, 216, 48, 10, delegate { Basla(true); });
        etiket = Yazi(36, 271, 300, 20, 9, FontStyle.Regular, Renk.Soluk);
        yol = Yazi(46, 299, 506, 30, 9.5f, FontStyle.Regular, Renk.Krem);
        yol.BackColor = Renk.Kart;
        kurS.AddRange(new Control[] { degistir, kisayol, kur, kaldir, etiket, yol });

        // Ayarlar sayfasi: solda oyun ayarlari, sagda araclar
        const float A = 330, B = 44, X = 376, YARIM = 150;
        bolum1 = Yazi(36, 302, 320, 22, 9, FontStyle.Bold, Renk.Soluk);
        bolum2 = Yazi(X, 302, 308, 22, 9, FontStyle.Bold, Renk.Soluk);
        y1 = Yazi(36, A, 120, 36, 9.5f, FontStyle.Regular, Renk.Krem);
        oyunDili = Koy(new Parcali(), 160, A, 192, 36, 9);
        oyunDili.Secenek = new string[] { "Türkçe", "English" };
        oyunDili.Secildi += delegate { Ayar(delegate { Kurulum.DilYaz(klasor, oyunDili.Secili == 1 ? "en" : "tr"); }); };
        ses = Koy(new Anahtar(), 36, A + B, 316, 36, 9.5f);
        ses.CheckedChanged += delegate { Yaz("voice", ses.Checked ? "true" : "false"); };
        oto = Koy(new Anahtar(), 36, A + 2 * B, 316, 36, 9.5f);
        oto.CheckedChanged += delegate { Yaz("auto", oto.Checked ? "true" : "false"); };
        y2 = Yazi(36, A + 3 * B, 120, 36, 9.5f, FontStyle.Regular, Renk.Krem);
        siklik = Koy(new Parcali(), 160, A + 3 * B, 192, 36, 9);
        siklik.Secildi += delegate { Yaz("rate", (siklik.Secili + 1).ToString(CultureInfo.InvariantCulture)); };
        y3 = Yazi(36, A + 4 * B, 120, 36, 9.5f, FontStyle.Regular, Renk.Krem);
        zorluk = Koy(new Parcali(), 160, A + 4 * B, 192, 36, 9);
        zorluk.Secildi += delegate { Yaz("level", (zorluk.Secili + 1).ToString(CultureInfo.InvariantCulture)); };
        onar = Tus(X, A, 308, 36, 10, delegate { Onar(); });
        onar.Ana = true;
        telsiz = Tus(X, A + B, YARIM, 36, 9, delegate { Ac(Kurulum.TelsizCmd(klasor)); });
        ac = Tus(X + 158, A + B, YARIM, 36, 9, delegate { Ac(klasor); });
        yedekle = Tus(X, A + 2 * B, YARIM, 36, 9, delegate { Yedekle(); });
        yukle = Tus(X + 158, A + 2 * B, YARIM, 36, 9, delegate { Yukle(); });
        guncel = Tus(X, A + 3 * B, YARIM, 36, 9, delegate { Guncel(); });
        baska = Tus(X + 158, A + 3 * B, YARIM, 36, 9, delegate { Sec(); });
        kaldir2 = Tus(X, A + 4 * B, 308, 36, 10, delegate { Basla(true); });
        kaldir2.Tehlike = true;
        telsizKs = Koy(new Secim(), 36, 560, 316, 28, 9.5f);
        telsizKs.CheckedChanged += delegate
        {
            Ks(telsizKs.Checked, Kurulum.TelsizKisayolu, Kurulum.TelsizCmd(klasor), delegate { Kurulum.TelsizKisayoluYap(klasor); });
        };
        oynaKs = Koy(new Secim(), X, 560, 308, 28, 9.5f);
        oynaKs.CheckedChanged += delegate { Oyna(); };
        ayarKs = Koy(new Secim(), 36, 590, 648, 28, 9.5f);
        ayarKs.CheckedChanged += delegate
        {
            Ks(ayarKs.Checked, Kurulum.AyarKisayolu, Application.ExecutablePath, delegate { Kurulum.KisayolYap(Kurulum.AyarKisayolu, Application.ExecutablePath, Application.ExecutablePath); });
        };
        ayarS.AddRange(new Control[] { bolum1, bolum2, y1, y2, y3, oyunDili, ses, oto, siklik, zorluk, onar, telsiz, ac, yedekle, yukle, guncel, baska, kaldir2, telsizKs, oynaKs, ayarKs });

        // Ortak
        dil = Tus(552, 8, 82, 30, 9, delegate { Kurulum.Ingilizce = !Kurulum.Ingilizce; sonuc = null; Tazele(); });
        dil.Yalin = true;
        kucult = Tus(638, 8, 36, 30, 10, delegate { WindowState = FormWindowState.Minimized; });
        kucult.Text = "\u2013"; kucult.Yalin = true;
        kapat = Tus(676, 8, 36, 30, 10, delegate { Close(); });
        kapat.Text = "\u2715"; kapat.Yalin = true;
        baslik = Yazi(36, 230, 648, 36, 15, FontStyle.Bold, Renk.Krem);
        durum = Yazi(54, 338, 630, 40, 9.5f, FontStyle.Regular, Renk.Krem);
        alt = Yazi(36, 504, 540, 22, 8.5f, FontStyle.Regular, Renk.Soluk);
        cubuk = new Cubuk();
        cubuk.Visible = false;
        Controls.Add(cubuk);
        git = new LinkLabel();
        git.SetBounds(S(584), S(504), S(100), S(22));
        git.Text = "GitHub";
        git.TextAlign = ContentAlignment.MiddleRight;
        git.Font = new Font("Segoe UI", 8.5f);
        git.LinkColor = Renk.Pembe; git.ActiveLinkColor = Renk.Turuncu; git.BackColor = Renk.Zemin;
        git.LinkClicked += delegate { Ac("https://github.com/" + Kurulum.Depo); };
        Controls.Add(git);
        Afis a = new Afis(Image.FromStream(Kurulum.Kaynak("afis")));
        a.SetBounds(0, 0, S(720), S(225));
        a.MouseDown += Surukle;
        Controls.Add(a);
        a.SendToBack();
        MouseDown += Surukle;
        baslik.MouseDown += Surukle;

        klasor = baslangic == null ? null : Kurulum.Coz(baslangic);
        Sayfa(Guncelmi());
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
    protected override void OnShown(EventArgs e) { base.OnShown(e); Odak(); }
    void Odak() { (ayarda ? (Control)oyunDili : kur.Enabled ? kur : degistir).Focus(); }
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
        if (!ayarda)
            using (GraphicsPath p = Renk.Yuvarlak(new RectangleF(S(36), S(295), S(526), S(38)), 9 * k))
            {
                using (SolidBrush f = new SolidBrush(Renk.Kart)) g.FillPath(f, p);
                using (Pen c = new Pen(Renk.Cizgi, k)) g.DrawPath(c, p);
            }
        using (SolidBrush f = new SolidBrush(isik)) g.FillEllipse(f, S(38), durum.Top + (durum.Height - S(10)) / 2, S(10), S(10));
    }

    bool Guncelmi() { return klasor != null && Kurulum.OyunKlasoru(klasor) && Kurulum.KuruluSurum(klasor) == Kurulum.Surum; }
    void Sayfa(bool a)
    {
        ayarda = a;
        SuspendLayout();
        foreach (Control c in kurS) c.Visible = !a;
        foreach (Control c in ayarS) c.Visible = a;
        int eskiBoy = Height;
        ClientSize = new Size(S(720), S(a ? AyarBoy : KurBoy));
        if (IsHandleCreated) // ortada kalsin, ekrandan tasmasin
        {
            Rectangle e = Screen.FromControl(this).WorkingArea;
            Top = Math.Max(e.Top, Math.Min(Top - (Height - eskiBoy) / 2, e.Bottom - Height));
        }
        durum.SetBounds(S(54), S(a ? 262 : 338), S(630), S(a ? 38 : 40));
        cubuk.SetBounds(S(36), S(a ? 632 : 422), S(648), S(8));
        cubuk.Visible = false;
        alt.Top = git.Top = S(a ? 650 : 504);
        AcceptButton = a ? null : kur;
        ResumeLayout();
        Tazele();
        if (IsHandleCreated) Odak();
    }
    void Tazele()
    {
        dil.Text = L("English", "Türkçe");
        alt.Text = Kurulum.Erken
            ? L("Erken erişim sürümüdür, lütfen dosyayı paylaşma. Sesler makineyle üretildi.", "Early access build, please do not share the file. Voices are machine generated.")
            : L("Ücretsizdir; değiştirmek ve yeniden yayınlamak yasaktır. Sesler makineyle üretildi.", "Free to use; no modification or re-uploading. Voices are machine generated.");
        kapat.AccessibleName = L("Kapat", "Close");
        kucult.AccessibleName = L("Küçült", "Minimise");
        dil.Enabled = kapat.Enabled = !calisiyor;
        if (ayarda) TazeleAyar(); else TazeleKur();
        if (sonuc != null) durum.Text = sonuc;
        Invalidate();
    }
    static string PortAdi(string d)
    {
        Port p = Port.Tani(d);
        return p == null ? "" : p.Ad + (p.Deneysel ? L(" (deneysel)", " (experimental)") : "");
    }
    // VISE ile ilgili bir sorun varsa anlatir, yoksa null
    static string ViseSorunu(string d)
    {
        Port p = Port.Tani(d);
        string en = p == null ? "0.9.10" : p.Vise, ad = p == null ? "" : PortAdi(d) + ": ";
        if (!Kurulum.ViseVar(d))
            return ad + L("VISE'ın tam paketi eksik görünüyor. Mod, VISE " + en + " ya da yenisi olmadan çalışmaz.", "the full VISE package seems to be missing. The mod will not run without VISE " + en + " or newer.");
        if (Kurulum.ViseEski(d))
            return ad + L("VISE " + Kurulum.ViseSurumu(d) + " bu port için eski. Önce VISE'ı " + en + " ya da yenisine güncelle.", "VISE " + Kurulum.ViseSurumu(d) + " is too old for this port. Update VISE to " + en + " or newer first.");
        return null;
    }
    static string Ad() { return "Quetra FR " + Kurulum.Surum + (Kurulum.Erken ? L(" erken erişim", " early access") : ""); }
    void TazeleKur()
    {
        string v = klasor == null ? null : Kurulum.KuruluSurum(klasor);
        bool tam = klasor != null && Kurulum.OyunKlasoru(klasor);
        baslik.Text = Ad() + L(" kurulumu", " setup");
        etiket.Text = L("Oyun klasörü", "Game folder");
        degistir.Text = L("Değiştir", "Change");
        yol.Text = klasor ?? L("Bulunamadı, klasörü sen seç", "Not found, please choose it");
        ipucu.SetToolTip(yol, klasor);
        kisayol.Text = L("Masaüstüne telsiz kısayolu ekle (kendi sesinle konuşmak için)", "Add a radio shortcut to the desktop (for talking with your own voice)");
        kaldir.Text = L("Modu kaldır", "Uninstall");
        kaldir.Visible = v != null;
        kur.Width = S(v != null ? 420 : 648);
        kur.Text = v == null ? L("Kur", "Install") : Yeni(v, Kurulum.Surum) ? L(Kurulum.Surum + " sürümüne dön", "Go back to " + Kurulum.Surum) : L("Güncelle", "Update");
        kur.Enabled = tam && !calisiyor;
        kaldir.Enabled = degistir.Enabled = kisayol.Enabled = !calisiyor;
        if (sonuc != null) return;
        if (!tam)
        {
            durum.Text = L("Oyunun klasörünü seç: Victory Bogdy, Vodka Continued, Larp More Better, Suspect ya da Darner.", "Choose the game folder: Victory Bogdy, Vodka Continued, Larp More Better, Suspect or Darner.");
            isik = Renk.Kirmizi;
        }
        else if (ViseSorunu(klasor) != null)
        {
            durum.Text = ViseSorunu(klasor);
            isik = Renk.Turuncu;
        }
        else
        {
            durum.Text = PortAdi(klasor) + ": " + (v == null ? L("VISE bulundu, kuruluma hazır.", "VISE found, ready to install.")
                : L("VISE bulundu. Kurulu sürüm: " + v + ". Kariyerin korunur, eski sürüm yedeklenir.", "VISE found. Installed version: " + v + ". Your career is kept and the old version is backed up."));
            isik = Renk.Yesil;
        }
    }
    static bool Yeni(string a, string b) // a, b'den yeni mi
    {
        Version x, y;
        return Version.TryParse(a, out x) && Version.TryParse(b, out y) && x > y;
    }
    void TazeleAyar()
    {
        baslik.Text = Ad() + L(" ayarları", " settings");
        bolum1.Text = L("OYUN AYARLARI", "GAME SETTINGS");
        bolum2.Text = L("ARAÇLAR", "TOOLS");
        y1.Text = L("Oyun dili", "Game language");
        ses.Text = L("Konuşma sesleri", "Spoken voices");
        oto.Text = L("Otomatik çağrılar", "Automatic callouts");
        y2.Text = L("Çağrı sıklığı", "Callout rate");
        y3.Text = L("Zorluk", "Difficulty");
        siklik.Secenek = new string[] { L("Seyrek", "Rare"), "Normal", L("Sık", "Often") };
        zorluk.Secenek = new string[] { L("Kolay", "Easy"), "Normal", L("Zor", "Hard") };
        oyunDili.AccessibleName = y1.Text; siklik.AccessibleName = y2.Text; zorluk.AccessibleName = y3.Text;
        siklik.Invalidate(); zorluk.Invalidate();
        onar.Text = L("Dosyaları denetle ve onar", "Check and repair files");
        telsiz.Text = L("Sesli telsizi aç", "Open voice radio");
        ac.Text = L("Oyun klasörünü aç", "Open game folder");
        yedekle.Text = L("Kariyeri yedekle", "Back up career");
        yukle.Text = L("Yedeği geri yükle", "Restore backup");
        guncel.Text = L("Güncelleme denetle", "Check for updates");
        baska.Text = L("Başka klasör seç", "Choose other folder");
        kaldir2.Text = L("Modu kaldır", "Uninstall the mod");
        telsizKs.Text = L("Masaüstünde telsiz kısayolu", "Radio shortcut on the desktop");
        oynaKs.Text = L("Tek tıkla oyna kısayolu (telsizle)", "One-click play shortcut (with radio)");
        ayarKs.Text = L("Masaüstünde bu ayarların kısayolu (exe'yi yerinden oynatma)", "Shortcut to these settings on the desktop (keep the exe where it is)");
        ipucu.SetToolTip(ac, klasor);
        doluyor = true;
        oyunDili.Secili = Kurulum.Dil(klasor) == "en" ? 1 : 0;
        ses.Checked = Kurulum.AyarOku(klasor, "voice") != "false";
        oto.Checked = Kurulum.AyarOku(klasor, "auto") != "false";
        siklik.Secili = Kademe("rate");
        zorluk.Secili = Kademe("level");
        telsizKs.Checked = Kurulum.KisayolVar(Kurulum.TelsizKisayolu, Kurulum.TelsizCmd(klasor));
        oynaKs.Checked = Kurulum.KisayolVar(Kurulum.OynaKisayolu, Kurulum.OynaCmd(klasor));
        ayarKs.Checked = Kurulum.KisayolVar(Kurulum.AyarKisayolu, Application.ExecutablePath);
        doluyor = false;
        foreach (Control c in ayarS) if (!(c is Label)) c.Enabled = !calisiyor;
        yedekle.Enabled = !calisiyor && File.Exists(Kurulum.KayitYolu(klasor));
        if (sonuc != null) return;
        string sorun = ViseSorunu(klasor);
        durum.Text = sorun ?? PortAdi(klasor) + ": " + L("mod kurulu. Ayarları değiştirmek için oyunu kapat; oyundaki menüden de değiştirebilirsin.", "the mod is installed. Close the game to change settings here; the in-game menu works too.");
        isik = sorun == null ? Renk.Yesil : Renk.Turuncu;
    }
    int Kademe(string ad)
    {
        double d;
        if (!double.TryParse(Kurulum.AyarOku(klasor, ad), NumberStyles.Float, CultureInfo.InvariantCulture, out d)) return 1;
        return Math.Max(1, Math.Min(3, (int)d)) - 1;
    }
    // Birden cok port bulunduysa once liste, yoksa dogrudan klasor penceresi
    void Sec()
    {
        List<string> l = Kurulum.BulHepsi();
        if (klasor != null) l.RemoveAll(delegate(string x) { return Kurulum.Ayni(x, klasor); });
        if (l.Count == 0) { SecKlasor(); return; }
        ContextMenuStrip m = new ContextMenuStrip();
        m.ShowImageMargin = false;
        m.Font = new Font("Segoe UI", 9.5f);
        foreach (string x in l)
        {
            string d = x;
            m.Items.Add((PortAdi(d) + "  \u2013  " + Kisa(d)).Replace("&", "&&"), null, delegate { Gec(d); });
        }
        m.Items.Add(new ToolStripSeparator());
        m.Items.Add(L("Başka bir klasör seç...", "Choose another folder..."), null, delegate { SecKlasor(); });
        m.Closed += delegate { BeginInvoke((MethodInvoker)delegate { m.Dispose(); }); };
        Control c = ayarda ? baska : degistir;
        m.Show(c, new Point(0, c.Height));
    }
    static string Kisa(string d) { return d.Length <= 70 ? d : d.Substring(0, 20) + "..." + d.Substring(d.Length - 47); }
    void Gec(string d) { klasor = Kurulum.Coz(d); sonuc = null; Sayfa(Guncelmi()); }
    void SecKlasor()
    {
        using (FolderBrowserDialog d = new FolderBrowserDialog())
        {
            d.Description = L("Oyunun ya da launcher'ının bulunduğu klasörü seç. Mod için doğru alt klasör kendiliğinden bulunur.", "Choose the folder of the game or its launcher. The right subfolder for the mod is found automatically.");
            d.ShowNewFolderButton = false;
            if (klasor != null) d.SelectedPath = klasor;
            if (d.ShowDialog(this) == DialogResult.OK) Gec(d.SelectedPath);
        }
    }
    void Oyna()
    {
        if (doluyor) return;
        string p = null;
        if (oynaKs.Checked && (p = Kurulum.OynaProgrami(klasor)) == null)
            using (OpenFileDialog d = new OpenFileDialog())
            {
                d.Title = L("Oyunu başlattığın launcher'ı seç", "Choose the launcher you start the game with");
                d.Filter = "Launcher (*.exe)|*.exe";
                if (d.ShowDialog(this) != DialogResult.OK) { Tazele(); return; }
                p = d.FileName;
            }
        Ks(oynaKs.Checked, Kurulum.OynaKisayolu, Kurulum.OynaCmd(klasor), delegate { Kurulum.OynaKisayoluYap(klasor, p); });
    }
    void Bitti(string s, Color c) { sonuc = s; isik = c; Tazele(); }
    bool Acik()
    {
        if (!Kurulum.OyunAcik()) return false;
        Bitti(L("Oyun açık. Önce oyunu kapat, sonra yeniden dene.", "The game is running. Close it first, then try again."), Renk.Turuncu);
        return true;
    }
    void Hata(Exception e)
    {
        if (e is UnauthorizedAccessException)
            Bitti(L("Bu klasöre yazılamadı. Telsiz açıksa kapat; olmazsa programı yönetici olarak çalıştır.", "Could not write to this folder. Close the radio window if it is open, or run this program as administrator."), Renk.Kirmizi);
        else Bitti(L("Tamamlanamadı: ", "Not completed: ") + e.Message, Renk.Kirmizi);
    }
    void Ac(string y) { try { ProcessStartInfo p = new ProcessStartInfo(y); if (File.Exists(y)) p.WorkingDirectory = Path.GetDirectoryName(y); Process.Start(p); } catch (Exception e) { Hata(e); } }

    // Oyun acikken yazilan ayari oyun kapanirken ezebilir; o yuzden once kapatilmali.
    void Ayar(MethodInvoker f)
    {
        if (doluyor || Acik()) return;
        try { f(); Bitti(L("Kaydedildi. Oyunu açtığında geçerli olur.", "Saved. It applies when you start the game."), Renk.Yesil); }
        catch (Exception e) { Hata(e); }
    }
    void Yaz(string ad, string deger) { Ayar(delegate { Kurulum.AyarYaz(klasor, ad, deger); }); }
    void Ks(bool olsun, string lnk, string hedef, MethodInvoker yap)
    {
        if (doluyor) return;
        try
        {
            if (olsun) yap(); else Kurulum.KisayolSil(lnk, hedef);
            Bitti(olsun ? L("Kısayol masaüstüne eklendi.", "Shortcut added to the desktop.") : L("Kısayol kaldırıldı.", "Shortcut removed."), Renk.Yesil);
        }
        catch (Exception e) { Hata(e); }
    }
    void Yedekle()
    {
        using (SaveFileDialog d = new SaveFileDialog())
        {
            d.Filter = "Quetra FR (*.json)|*.json";
            d.FileName = "quetra_fr-" + DateTime.Now.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture) + ".json";
            d.InitialDirectory = Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments);
            if (d.ShowDialog(this) != DialogResult.OK) return;
            try { Kurulum.KariyerYedekle(klasor, d.FileName); Bitti(L("Kariyer ve ayarlar yedeklendi: ", "Career and settings backed up: ") + Path.GetFileName(d.FileName), Renk.Yesil); }
            catch (Exception e) { Hata(e); }
        }
    }
    void Yukle()
    {
        if (Acik()) return;
        using (OpenFileDialog d = new OpenFileDialog())
        {
            d.Filter = "Quetra FR (*.json)|*.json";
            d.InitialDirectory = Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments);
            if (d.ShowDialog(this) != DialogResult.OK) return;
            if (MessageBox.Show(this, L("Şimdiki kariyerin ve ayarların bu yedekle değiştirilsin mi?\nŞimdiki kayıt quetra_fr_yedek\\kariyer klasörüne kopyalanır.", "Replace your current career and settings with this backup?\nThe current save is copied to quetra_fr_yedek\\kariyer."),
                "Quetra FR", MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes) return;
            try { Kurulum.KariyerYukle(klasor, d.FileName); Bitti(L("Yedek geri yüklendi.", "Backup restored."), Renk.Yesil); }
            catch (Exception e) { Hata(e); }
        }
    }
    void Guncel()
    {
        string son = null;
        Calis(L("GitHub'a bakılıyor...", "Checking GitHub..."), false, delegate { son = Kurulum.SonSurum(); }, delegate(Exception e)
        {
            if (e != null) { Bitti(L("Güncelleme denetlenemedi. İnternet bağlantını kontrol et.", "Could not check for updates. Check your internet connection."), Renk.Turuncu); return; }
            if (!Yeni(son, Kurulum.Surum)) { Bitti(L("Güncel sürümü kullanıyorsun: ", "You have the latest version: ") + Kurulum.Surum, Renk.Yesil); return; }
            Bitti(L("Yeni sürüm var: ", "A new version is available: ") + son, Renk.Mavi);
            if (MessageBox.Show(this, L("Quetra FR " + son + " yayınlanmış. İndirme sayfası açılsın mı?", "Quetra FR " + son + " is out. Open the download page?"), "Quetra FR", MessageBoxButtons.YesNo, MessageBoxIcon.Information) == DialogResult.Yes)
                Ac("https://github.com/" + Kurulum.Depo + "/releases/latest");
        });
    }
    void Onar()
    {
        if (Acik()) return;
        int n = 0;
        string d = klasor;
        Calis(L("Dosyalar denetleniyor...", "Checking files..."), true, delegate(Action<int> i) { n = Kurulum.Onar(d, i); }, delegate(Exception e)
        {
            if (e != null) Hata(e);
            else Bitti(n == 0 ? L("Bütün dosyalar sağlam, onarılacak bir şey yok.", "All files are fine, nothing to repair.") : L(n + " dosya onarıldı.", n == 1 ? "1 file repaired." : n + " files repaired."), Renk.Yesil);
        });
    }
    void Calis(string mesaj, bool cubukla, Action<Action<int>> isi, Action<Exception> son)
    {
        int onceki = -1;
        calisiyor = true;
        cubuk.Deger = 0;
        cubuk.Visible = cubukla;
        Bitti(mesaj, Renk.Mavi);
        BackgroundWorker w = new BackgroundWorker();
        w.WorkerReportsProgress = true;
        w.DoWork += delegate { isi(delegate(int p) { if (p != onceki) { onceki = p; w.ReportProgress(p); } }); };
        w.ProgressChanged += delegate(object o, ProgressChangedEventArgs e) { cubuk.Deger = e.ProgressPercentage; };
        w.RunWorkerCompleted += delegate(object o, RunWorkerCompletedEventArgs e) { calisiyor = false; son(e.Error); };
        w.RunWorkerAsync();
    }
    void Basla(bool sil)
    {
        if (Acik()) return;
        if (sil && MessageBox.Show(this, L("Quetra FR bu klasörden kaldırılsın mı?\nKariyer kaydın ve yedekler kalır.", "Remove Quetra FR from this folder?\nYour career and the backups are kept."),
            "Quetra FR", MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes) return;
        string d = klasor;
        bool ks = kisayol.Checked, ksOldu = true;
        Calis(sil ? L("Kaldırılıyor...", "Removing...") : L("Kuruluyor...", "Installing..."), !sil, delegate(Action<int> i)
        {
            if (sil) Kurulum.Kaldir(d); else ksOldu = Kurulum.Kur(d, ks, i);
        }, delegate(Exception e)
        {
            if (e != null) { Hata(e); return; }
            if (sil) Bitti(L("Mod kaldırıldı. Kariyer kaydın duruyor.", "The mod was removed. Your career file is still there."), Renk.Yesil);
            else Bitti(L("Kurulum tamam. Oyunu başlat, kaydını yükle ve B tuşuna bas.", "All done. Start the game, load your save and press B.")
                + (ksOldu ? "" : L(" Kısayol oluşturulamadı.", " The shortcut could not be created.")), Renk.Yesil);
            Sayfa(Guncelmi());
        });
    }
}

public static class Giris
{
    [STAThread]
    public static int Main(string[] a)
    {
        if (a.Length == 2 && (a[0] == "/kur" || a[0] == "/kaldir" || a[0] == "/onar")) // penceresiz: /kur "klasor"
        {
            try
            {
                a[1] = Kurulum.Coz(a[1]);
                if (!Kurulum.OyunKlasoru(a[1])) return 2;
                if (Kurulum.OyunAcik()) return 3;
                if (a[0] == "/kur") Kurulum.Kur(a[1], false, null); else if (a[0] == "/onar") Kurulum.Onar(a[1], null); else Kurulum.Kaldir(a[1]);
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
