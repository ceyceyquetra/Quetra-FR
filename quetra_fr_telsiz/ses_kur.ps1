# Quetra FR: konusma seslerini bu bilgisayardaki Turkce Windows sesiyle uretir.
# Uretilen dosyalar yalnizca senin bilgisayarinda kalir; internete bir sey gonderilmez.
param([string]$Hedef = '', [switch]$Hepsi, [int]$Parca = 0, [int]$Toplam = 1)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
if (-not $Hedef) { $Hedef = Join-Path (Split-Path $PSScriptRoot -Parent) 'scripts\quetra_fr_ses' }
$liste = Join-Path $Hedef 'sozler.txt'
if (-not (Test-Path -LiteralPath $liste)) { Write-Host "Söz listesi bulunamadı: $liste"; Write-Host 'Bu dosyalar oyun sürümünün klasöründe durmalı (scripts klasörünün yanında).'; exit 1 }

Add-Type -Path (Join-Path $PSScriptRoot 'ses.cs')
Add-Type -AssemblyName System.Runtime.WindowsRuntime
[void][Windows.Media.SpeechSynthesis.SpeechSynthesizer, Windows.Media.SpeechSynthesis, ContentType = WindowsRuntime]
[void][Windows.Storage.Streams.DataReader, Windows.Storage.Streams, ContentType = WindowsRuntime]
$asTask = [WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' } | Select-Object -First 1
function Wait-Op($op, [type]$type) { $t = $asTask.MakeGenericMethod($type).Invoke($null, @($op)); [void]$t.Wait(); return $t.Result }

$voice = [Windows.Media.SpeechSynthesis.SpeechSynthesizer]::AllVoices | Where-Object { $_.Language -like 'tr*' } | Select-Object -First 1
if ($null -eq $voice) {
    Write-Host 'Bu bilgisayarda Türkçe Windows sesi yok. Mod sessiz (yalnızca yazıyla) çalışır.'
    Write-Host 'Eklemek için: Ayarlar > Zaman ve dil > Konuşma > Ses ekle > Türkçe. Sonra bunu yeniden çalıştır.'
    exit 2
}
$synth = New-Object Windows.Media.SpeechSynthesis.SpeechSynthesizer
$synth.Voice = $voice

# ses: girtlak boyu, ton, hiz, telsiz mi
$SES = @{
    m = @(0.89, '-6%', '+14%', $false)   # sen, erkek (kalin)
    n = @(1.16, '+16%', '-8%', $false)   # sen, kadin
    e = @(1.00, '+8%', '+4%', $false)    # erkek
    d = @(0.93, '-8%', '+6%', $false)    # erkek, kalin
    k = @(1.18, '+22%', '-10%', $false)  # kadin
    t = @(0.96, '+0%', '+12%', $true)    # telsiz
}
if ($Parca -eq 0) {
    Write-Host "Ses: $($voice.DisplayName)"
    foreach ($s in @(@('t_ac.wav', $true), @('t_kapa.wav', $false))) { [QuetraSes]::Squelch((Join-Path $Hedef $s[0]), $s[1]) }
}
$i = 0; $yeni = 0; $bozuk = 0
foreach ($satir in [IO.File]::ReadAllLines($liste, [Text.Encoding]::UTF8)) {
    $p = $satir.Split("`t")
    if ($p.Count -lt 3) { continue }
    $i++
    if ($i % $Toplam -ne $Parca) { continue }
    $metin = if ($p.Count -gt 3 -and $p[3]) { $p[3] } else { $p[2] }
    foreach ($c in $p[0].ToCharArray()) {
        $v = $SES[[string]$c]
        $yol = Join-Path $Hedef "$($c)_$($p[1]).wav"
        if (-not $Hepsi -and (Test-Path -LiteralPath $yol)) { continue }
        $ssml = "<speak version='1.0' xmlns='http://www.w3.org/2001/10/synthesis' xml:lang='tr-TR'><prosody pitch='$($v[1])' rate='$($v[2])'>$([Security.SecurityElement]::Escape($metin))</prosody></speak>"
        try {
            $st = Wait-Op ($synth.SynthesizeSsmlToStreamAsync($ssml)) ([Windows.Media.SpeechSynthesis.SpeechSynthesisStream])
            $rd = New-Object Windows.Storage.Streams.DataReader ($st.GetInputStreamAt(0))
            [void](Wait-Op ($rd.LoadAsync([uint32]$st.Size)) ([uint32]))
            $b = New-Object byte[] ([int]$st.Size); $rd.ReadBytes($b); $rd.Dispose(); $st.Dispose()
            [QuetraSes]::Run($b, $yol, $v[0], $v[3], ($metin -notmatch '[.!?]$'))
            $yeni++
        } catch { $bozuk++; Write-Host "Olmadı: $($p[2]) - $($_.Exception.Message)" }
    }
    if ($Parca -eq 0 -and $i % 40 -lt $Toplam) { Write-Host "  $i söz hazır" }
}
if ($Toplam -eq 1 -or $bozuk -gt 0) { Write-Host "Bitti: $yeni ses üretildi, $bozuk hata." }
if ($bozuk -gt 0) { exit 3 }
