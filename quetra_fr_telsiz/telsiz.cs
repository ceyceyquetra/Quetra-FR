// Quetra FR telsiz: konusma tusu basiliyken mikrofonu dinler, Vosk ile (internetsiz) yaziya
// cevirir ve istegin numarasini F13-F20 tuslariyla oyundaki moda bildirir. Ses kaydedilmez.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;

public class QuetraKural
{
    public int Code; public string Name; public List<string[]> Groups = new List<string[]>();
    public bool Fits(string said)
    {
        foreach (string[] any in Groups)
        {
            bool hit = false;
            foreach (string w in any) if (said.IndexOf(" " + w, StringComparison.Ordinal) >= 0) { hit = true; break; }
            if (!hit) return false;
        }
        return true;
    }
}

public static class QuetraTelsiz
{
    const int RATE = 16000;

    [DllImport("libvosk", CallingConvention = CallingConvention.Cdecl)] static extern void vosk_set_log_level(int level);
    [DllImport("libvosk", CallingConvention = CallingConvention.Cdecl)] static extern IntPtr vosk_model_new(byte[] path);
    [DllImport("libvosk", CallingConvention = CallingConvention.Cdecl)] static extern IntPtr vosk_recognizer_new(IntPtr model, float rate);
    [DllImport("libvosk", CallingConvention = CallingConvention.Cdecl)] static extern IntPtr vosk_recognizer_new_grm(IntPtr model, float rate, byte[] grammar);
    [DllImport("libvosk", CallingConvention = CallingConvention.Cdecl)] static extern int vosk_recognizer_accept_waveform(IntPtr rec, byte[] data, int length);
    [DllImport("libvosk", CallingConvention = CallingConvention.Cdecl)] static extern IntPtr vosk_recognizer_result(IntPtr rec);
    [DllImport("libvosk", CallingConvention = CallingConvention.Cdecl)] static extern IntPtr vosk_recognizer_final_result(IntPtr rec);
    [DllImport("libvosk", CallingConvention = CallingConvention.Cdecl)] static extern void vosk_recognizer_set_words(IntPtr rec, int on);
    [DllImport("libvosk", CallingConvention = CallingConvention.Cdecl)] static extern void vosk_recognizer_reset(IntPtr rec);
    [DllImport("libvosk", CallingConvention = CallingConvention.Cdecl)] static extern void vosk_recognizer_free(IntPtr rec);
    [DllImport("libvosk", CallingConvention = CallingConvention.Cdecl)] static extern void vosk_model_free(IntPtr model);
    [DllImport("kernel32", CharSet = CharSet.Unicode, SetLastError = true)] static extern IntPtr LoadLibraryEx(string path, IntPtr zero, uint flags);

    [StructLayout(LayoutKind.Sequential, Pack = 1)]
    struct WaveFormat { public short tag, channels; public int rate, bytes; public short align, bits, extra; }
    [StructLayout(LayoutKind.Sequential)]
    struct WaveHeader { public IntPtr data; public int length, recorded; public IntPtr user; public int flags, loops; public IntPtr next, reserved; }
    [DllImport("winmm")] static extern int waveInOpen(out IntPtr h, int device, ref WaveFormat f, IntPtr cb, IntPtr inst, int flags);
    [DllImport("winmm")] static extern int waveInPrepareHeader(IntPtr h, IntPtr hdr, int size);
    [DllImport("winmm")] static extern int waveInUnprepareHeader(IntPtr h, IntPtr hdr, int size);
    [DllImport("winmm")] static extern int waveInAddBuffer(IntPtr h, IntPtr hdr, int size);
    [DllImport("winmm")] static extern int waveInStart(IntPtr h);
    [DllImport("winmm")] static extern int waveInReset(IntPtr h);
    [DllImport("winmm")] static extern int waveInClose(IntPtr h);

    [DllImport("user32")] static extern short GetAsyncKeyState(int vk);
    [DllImport("user32")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32")] static extern uint GetWindowThreadProcessId(IntPtr w, out uint pid);
    [DllImport("user32")] static extern uint MapVirtualKey(uint code, uint type);
    [DllImport("user32")] static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);

    static byte[] Utf8(string s) { return Encoding.UTF8.GetBytes(s + "\0"); }
    static string Text(IntPtr p)
    {
        if (p == IntPtr.Zero) return "";
        int n = 0; while (Marshal.ReadByte(p, n) != 0) n++;
        byte[] b = new byte[n]; Marshal.Copy(p, b, 0, n);
        string s = Encoding.UTF8.GetString(b);
        MatchCollection words = Regex.Matches(s, "\"conf\"\\s*:\\s*([0-9.]+)[^}]*?\"word\"\\s*:\\s*\"([^\"]*)\"");
        if (words.Count == 0)
        {
            Match m = Regex.Match(s, "\"text\"\\s*:\\s*\"([^\"]*)\"");
            return m.Success ? m.Groups[1].Value : "";
        }
        StringBuilder o = new StringBuilder();
        foreach (Match w in words)
        {
            double conf = double.Parse(w.Groups[1].Value, System.Globalization.CultureInfo.InvariantCulture);
            Trace.Append(w.Groups[2].Value).Append('=').Append(conf.ToString("0.00")).Append(' ');
            if (conf >= SURE) o.Append(w.Groups[2].Value).Append(' '); // emin olunmayan kelime sayilmaz
        }
        return o.ToString().Trim();
    }

    // Oyundaki dil ayari. Modun kayit dosyasindan okunur; pencerede L tusu da degistirir.
    public static bool English;
    public static string SettingsFile = "";
    static int inFile = -1; // dosyada en son gorulen: 0 tr, 1 en
    static string L(string tr, string en) { return English ? en : tr; }
    // Dil degistiyse true.
    public static bool LanguageChanged()
    {
        bool old = English;
        try
        {
            if (File.Exists(SettingsFile))
            {
                string s;
                using (StreamReader r = new StreamReader(new FileStream(SettingsFile, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete), Encoding.UTF8)) s = r.ReadToEnd();
                Match m = Regex.Match(s, "\"lang\"\\s*:\\s*\"(tr|en)\"");
                int now = m.Success ? (m.Groups[1].Value == "en" ? 1 : 0) : inFile;
                if (now != inFile) { inFile = now; English = now == 1; }
            }
        }
        catch (IOException) { } catch (UnauthorizedAccessException) { } // mod o an yaziyor olabilir
        try { while (Console.KeyAvailable) if (Console.ReadKey(true).Key == ConsoleKey.L) English = !English; } catch (InvalidOperationException) { }
        return English != old;
    }

    public static double SURE = 0.57;
    public static readonly StringBuilder Trace = new StringBuilder();
    // 0: telsiz, 1: karsidaki kisi. Her birinin kendi kelimeleri ve taniyicisi var.
    static IntPtr model;
    static readonly IntPtr[] Recs = new IntPtr[2];
    static readonly List<QuetraKural>[] Books = { new List<QuetraKural>(), new List<QuetraKural>() };

    // Kurallar: "numara | ad | kelime,kelime + kelime,kelime"; "> " ile baslayan satirlar ornek cumleler.
    static string ReadRules(string file, List<QuetraKural> rules)
    {
        List<string> phrases = new List<string>();
        foreach (string raw in File.ReadAllLines(file, Encoding.UTF8))
        {
            string l = raw.Trim();
            if (l.Length == 0 || l[0] == '#') continue;
            if (l[0] == '>') { foreach (string p in l.Substring(1).Split('/')) if (p.Trim().Length > 0) phrases.Add("\"" + p.Trim() + "\""); continue; }
            string[] c = l.Split('|');
            QuetraKural k = new QuetraKural(); k.Code = int.Parse(c[0].Trim()); k.Name = c[1].Trim();
            foreach (string g in c[2].Split('+'))
            {
                string[] w = g.Split(','); for (int i = 0; i < w.Length; i++) w[i] = w[i].Trim();
                k.Groups.Add(w);
            }
            rules.Add(k);
        }
        phrases.Add("\"[unk]\"");
        return "[" + string.Join(", ", phrases.ToArray()) + "]";
    }

    public static QuetraKural Understand(string text) { return Understand(text, 0); }
    public static QuetraKural Understand(string text, int side)
    {
        string said = " " + text.Replace("[unk]", " ").Trim();
        foreach (QuetraKural k in Books[side]) if (k.Fits(said)) return k;
        return null;
    }

    public static void Load(string dll, string modelDir, string rules, bool log)
    {
        // bagimli DLL'ler de ayni klasorden yuklensin
        if (LoadLibraryEx(Path.Combine(dll, "libvosk.dll"), IntPtr.Zero, 8) == IntPtr.Zero) throw new Exception("libvosk.dll yuklenemedi (" + Marshal.GetLastWin32Error() + ")");
        vosk_set_log_level(log ? 0 : -1);
        for (int i = 0; i < 2; i++) { if (Recs[i] != IntPtr.Zero) vosk_recognizer_free(Recs[i]); Recs[i] = IntPtr.Zero; Books[i].Clear(); }
        if (model != IntPtr.Zero) { vosk_model_free(model); model = IntPtr.Zero; }
        // Vosk yolu ANSI okur; Turkce harfli klasorler sorun olmasin diye goreli yol verilir
        Directory.SetCurrentDirectory(Path.GetDirectoryName(modelDir));
        model = vosk_model_new(Utf8(Path.GetFileName(modelDir)));
        if (model == IntPtr.Zero) throw new Exception("konusma modeli acilamadi");
        Open(rules, 0);
    }
    static void Open(string rules, int side)
    {
        Recs[side] = vosk_recognizer_new_grm(model, RATE, Utf8(ReadRules(rules, Books[side])));
        if (Recs[side] == IntPtr.Zero) throw new Exception("taniyici acilamadi");
        vosk_recognizer_set_words(Recs[side], 1);
    }
    public static void LoadPeople(string rules) { Open(rules, 1); }

    // Deneme: 16 kHz 16 bit WAV dosyasini tanir. free: komut listesi olmadan, serbest yaziya cevirir.
    public static string Hear(byte[] pcm, bool free) { return Hear(pcm, free, 0); }
    public static string Hear(byte[] pcm, bool free, int side)
    {
        IntPtr r = free ? vosk_recognizer_new(model, RATE) : Recs[side];
        StringBuilder all = new StringBuilder();
        for (int i = 0; i < pcm.Length; i += 3200)
        {
            byte[] part = new byte[Math.Min(3200, pcm.Length - i)]; Array.Copy(pcm, i, part, 0, part.Length);
            if (vosk_recognizer_accept_waveform(r, part, part.Length) == 1) all.Append(Text(vosk_recognizer_result(r))).Append(' ');
        }
        all.Append(Text(vosk_recognizer_final_result(r)));
        if (free) vosk_recognizer_free(r); else vosk_recognizer_reset(r);
        return all.ToString().Trim();
    }

    static bool GameInFront()
    {
        uint pid; GetWindowThreadProcessId(GetForegroundWindow(), out pid);
        try { using (Process p = Process.GetProcessById((int)pid)) return IsGame(p.ProcessName); } catch { return false; }
    }
    static bool IsGame(string name) { return System.Text.RegularExpressions.Regex.IsMatch(name, "^(victory-.+|vodka|vodka-continued|larp|larp-znver5|darner|suspect-(classic|native).*)$", System.Text.RegularExpressions.RegexOptions.IgnoreCase) && name.IndexOf("launcher", StringComparison.OrdinalIgnoreCase) < 0 && !name.EndsWith("-maker", StringComparison.OrdinalIgnoreCase); }
    static bool GameRuns()
    {
        bool on = false;
        foreach (Process p in Process.GetProcesses()) { if (IsGame(p.ProcessName)) on = true; p.Dispose(); }
        return on;
    }

    // Deneme icin degistirilebilir
    public static Func<int, bool> IsDown = delegate(int vk) { return (GetAsyncKeyState(vk) & 0x8000) != 0; };
    public static Func<bool> InFront = GameInFront, Runs = GameRuns;
    public static Action<int, int> Report = Send;

    static void Key(int vk, bool down) { keybd_event((byte)vk, (byte)MapVirtualKey((uint)vk, 0), down ? 0u : 2u, UIntPtr.Zero); }

    // F19: numara telsize degil, karsidaki kisiye soylenen soze ait
    public static void Send(int code, int side)
    {
        if (side == 1) Key(0x82, true);
        for (int i = 0; i < 6; i++) if ((code >> i & 1) == 1) Key(i == 5 ? 0x83 : 0x7C + i, true); // altinci bit F20
        Thread.Sleep(40);
        Key(0x81, true); // F18: numara hazir
        Thread.Sleep(170);
        Key(0x81, false);
        for (int i = 0; i < 6; i++) if ((code >> i & 1) == 1) Key(i == 5 ? 0x83 : 0x7C + i, false); // altinci bit F20
        if (side == 1) Key(0x82, false);
    }

    static IntPtr mic = IntPtr.Zero;
    static readonly IntPtr[] Heads = new IntPtr[12];
    static readonly int HeadSize = Marshal.SizeOf(typeof(WaveHeader));
    const int CHUNK = RATE / 20 * 2; // 50 ms

    static bool OpenMic()
    {
        WaveFormat f = new WaveFormat(); f.tag = 1; f.channels = 1; f.rate = RATE; f.bits = 16; f.align = 2; f.bytes = RATE * 2;
        if (waveInOpen(out mic, -1, ref f, IntPtr.Zero, IntPtr.Zero, 0) != 0) { mic = IntPtr.Zero; return false; }
        for (int i = 0; i < Heads.Length; i++)
        {
            WaveHeader h = new WaveHeader(); h.data = Marshal.AllocHGlobal(CHUNK); h.length = CHUNK;
            Heads[i] = Marshal.AllocHGlobal(HeadSize); Marshal.StructureToPtr(h, Heads[i], false);
            waveInPrepareHeader(mic, Heads[i], HeadSize); waveInAddBuffer(mic, Heads[i], HeadSize);
        }
        next = 0;
        return waveInStart(mic) == 0;
    }
    static void CloseMic()
    {
        if (mic == IntPtr.Zero) return;
        waveInReset(mic);
        foreach (IntPtr p in Heads)
        {
            WaveHeader h = (WaveHeader)Marshal.PtrToStructure(p, typeof(WaveHeader));
            waveInUnprepareHeader(mic, p, HeadSize); Marshal.FreeHGlobal(h.data); Marshal.FreeHGlobal(p);
        }
        waveInClose(mic); mic = IntPtr.Zero;
    }
    static int next;
    static byte[] Poll()
    {
        WaveHeader h = (WaveHeader)Marshal.PtrToStructure(Heads[next], typeof(WaveHeader));
        if ((h.flags & 1) == 0) return null;
        byte[] b = new byte[h.recorded]; Marshal.Copy(h.data, b, 0, b.Length);
        h.flags &= ~1; h.recorded = 0; Marshal.StructureToPtr(h, Heads[next], false);
        waveInAddBuffer(mic, Heads[next], HeadSize);
        next = (next + 1) % Heads.Length;
        return b;
    }

    // Mikrofonu birkac saniye dinleyip en yuksek sesi verir (0..1); -1: acilamadi.
    public static double MicTest(int ms)
    {
        if (!OpenMic()) return -1;
        double top = 0; Stopwatch t = Stopwatch.StartNew();
        while (t.ElapsedMilliseconds < ms)
        {
            byte[] b = Poll(); if (b == null) { Thread.Sleep(5); continue; }
            for (int i = 0; i + 1 < b.Length; i += 2) top = Math.Max(top, Math.Abs(BitConverter.ToInt16(b, i) / 32768.0));
        }
        CloseMic(); return top;
    }

    // people: karsidaki kisiyle konusma tusu (0: yok)
    // true: dil degisti, yeni dille yeniden yuklenmeli. false: oyun kapandi.
    public static bool Run(int key, string keyName, int people, string peopleName)
    {
        int side = 0; int[] keys = { key, people };
        bool seen = false; DateTime check = DateTime.MinValue, gone = DateTime.MaxValue;
        Queue<byte[]> before = new Queue<byte[]>(); // tusa basmadan onceki ceyrek saniye: ilk hece kaybolmasin
        bool talking = false; int tail = 0, sent = 0; double top = 0;
        if (!Runs()) Console.WriteLine(L("Oyun bekleniyor...", "Waiting for the game..."));
        try
        {
            while (true)
            {
                if ((DateTime.Now - check).TotalSeconds > 2 && !talking)
                {
                    check = DateTime.Now; bool on = Runs();
                    if (LanguageChanged()) return true;
                    if (on && mic == IntPtr.Zero)
                    {
                        if (OpenMic()) Console.WriteLine(L("Hazır. Oyunda, görevdeyken basılı tut ve konuş: " + keyName + " telsiz" + (people != 0 ? ", " + peopleName + " karşındaki kişi." : "."),
                            "Ready. On duty, hold and speak: " + keyName + " radio" + (people != 0 ? ", " + peopleName + " person in front of you." : ".")));
                        else if (!seen) Console.WriteLine(L("Mikrofon açılamadı. Windows Ayarlar > Gizlilik > Mikrofon bölümünden masaüstü uygulamalarına izin ver.",
                            "Could not open the microphone. Allow desktop apps in Windows Settings > Privacy > Microphone."));
                        seen = true; gone = DateTime.MaxValue;
                    }
                    else if (!on && seen)
                    {
                        CloseMic(); before.Clear();
                        if (gone == DateTime.MaxValue) gone = DateTime.Now;
                        if ((DateTime.Now - gone).TotalSeconds > 20) { Console.WriteLine(L("Oyun kapandı.", "The game was closed.")); return false; }
                    }
                }
                if (mic == IntPtr.Zero) { Thread.Sleep(200); continue; }
                if (!talking) side = IsDown(key) || people == 0 || Recs[1] == IntPtr.Zero ? 0 : 1;
                bool down = IsDown(keys[side]) && (talking || InFront());
                IntPtr rec = Recs[side];
                if (down && !talking) { talking = true; sent = 0; top = 0; while (before.Count > 0) { byte[] p = before.Dequeue(); vosk_recognizer_accept_waveform(rec, p, p.Length); } }
                if (down) tail = 6; // birakinca 300 ms daha dinle
                byte[] b = Poll();
                if (b == null) { Thread.Sleep(5); continue; }
                if (!talking) { before.Enqueue(b); while (before.Count > 5) before.Dequeue(); continue; }
                for (int i = 0; i + 1 < b.Length; i += 2) top = Math.Max(top, Math.Abs(BitConverter.ToInt16(b, i) / 32768.0));
                vosk_recognizer_accept_waveform(rec, b, b.Length); sent++;
                if (!down && --tail <= 0)
                {
                    talking = false;
                    string text = Text(vosk_recognizer_final_result(rec)); vosk_recognizer_reset(rec);
                    if (sent < 10) continue; // yanlislikla dokunma
                    QuetraKural k = Understand(text, side);
                    string words = text.Replace("[unk]", "...").Trim();
                    if (top < 0.01) Console.WriteLine(L("Mikrofondan ses gelmedi. Windows'ta doğru mikrofonun seçili olduğuna bak.", "No sound from the microphone. Check that the right one is selected in Windows."));
                    else Console.WriteLine((side == 1 ? L("  kişiye: \"", "  person: \"") : L("  telsize: \"", "  radio: \"")) + words + "\"  ->  " + (k != null ? k.Name : L("anlaşılmadı", "not understood")));
                    if (InFront()) Report(k != null ? k.Code : 31, side);
                }
            }
        }
        finally { CloseMic(); }
    }
}
