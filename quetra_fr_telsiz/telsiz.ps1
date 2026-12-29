# Quetra FR telsiz: oyunda konusma tusunu basili tutup kendi sesinle destek istemek ve
# karsindaki kisiye komut vermek icin.
# Her sey bu bilgisayarda calisir; ses kaydedilmez ve internete gonderilmez.
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$kok = $PSScriptRoot
function Stop-With([string]$metin) { Write-Host ''; Write-Host $metin -ForegroundColor Yellow; exit 1 }

if (-not [Environment]::Is64BitProcess) { Stop-With 'Bu program 64 bit Windows ister.' }
$tek = New-Object Threading.Mutex($false, 'QuetraFrTelsiz')
if (-not $tek.WaitOne(0)) { Stop-With 'Quetra FR telsiz zaten açık.' }

# Ilk calistirmada konusma tanima dosyalari resmi yerlerinden indirilir (Vosk, Apache 2.0).
$paketler = @(
    @{ Ad = 'Vosk 0.3.45'; Klasor = 'vosk'; Dosya = 'libvosk.dll'; Mb = 14
        Url = 'https://github.com/alphacep/vosk-api/releases/download/v0.3.45/vosk-win64-0.3.45.zip'
        Ozet = 'F1DCC9CCA460630F81EA8F71794F69C80BED6556D2A4E6237B5785E1D2DFF34B' },
    @{ Ad = 'Türkçe konuşma modeli 0.3'; Klasor = 'model'; Dosya = 'final.mdl'; Mb = 35
        Url = 'https://alphacephei.com/vosk/models/vosk-model-small-tr-0.3.zip'
        Ozet = '8C8D07CEC1BCE31ADD14967C16891C84152CDF76D391E33C08278119B9EA96E5' }
)
foreach ($p in $paketler) {
    $hedef = Join-Path $kok $p.Klasor
    if (Test-Path -LiteralPath (Join-Path $hedef $p.Dosya)) { continue }
    Write-Host "$($p.Ad) indiriliyor ($($p.Mb) MB, yalnızca ilk sefer)..."
    $zip = Join-Path $kok "$($p.Klasor).zip"; $gecici = Join-Path $kok "$($p.Klasor)_yeni"
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        (New-Object Net.WebClient).DownloadFile($p.Url, $zip)
    } catch { Stop-With "İndirilemedi: $($_.Exception.InnerException.Message) İnternet bağlantını kontrol edip yeniden dene." }
    if ((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ne $p.Ozet) { Remove-Item -LiteralPath $zip; Stop-With "$($p.Ad) beklenen dosya değil, kullanılmadı. Daha sonra yeniden dene." }
    if (Test-Path -LiteralPath $gecici) { Remove-Item -LiteralPath $gecici -Recurse -Force }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::ExtractToDirectory($zip, $gecici)
    Move-Item -LiteralPath (Get-ChildItem -LiteralPath $gecici -Directory | Select-Object -First 1).FullName -Destination $hedef
    Remove-Item -LiteralPath $gecici, $zip -Recurse -Force
}

# Konusma tuslari moddaki ayarla ayni olsun
$tus = 'T'; $kisi = 'N'
$mod = Join-Path (Split-Path $kok -Parent) 'scripts\quetra_fr.luau'
if (Test-Path -LiteralPath $mod) {
    $yazi = [IO.File]::ReadAllText($mod)
    $m = [regex]::Match($yazi, 'key_ptt = "([A-Z0-9])"')
    if ($m.Success) { $tus = $m.Groups[1].Value }
    $m = [regex]::Match($yazi, 'key_people = "([A-Z0-9])"')
    if ($m.Success) { $kisi = $m.Groups[1].Value }
}
Add-Type -Path (Join-Path $kok 'telsiz.cs')
Write-Host 'QUETRA FR TELSİZ' -ForegroundColor Cyan
Write-Host 'Bu pencere açık kaldığı sürece çalışır, küçültebilirsin. Oyun kapanınca kendisi kapanır.'
Write-Host "$tus basılı, telsize: `"destek istiyorum`", `"ambulans gönderin`", `"barikat kurun`", `"plaka sorgula`", `"kod dört`""
Write-Host "$kisi basılı, karşındaki kişiye: `"kimliğini göster`", `"ellerini kaldır`", `"seni tutukluyorum`", `"beni takip et`""
Write-Host 'Bütün sözler: quetra_fr_telsiz\komutlar.txt ve komutlar_kisi.txt'
Write-Host ''
try {
    [QuetraTelsiz]::Load((Join-Path $kok 'vosk'), (Join-Path $kok 'model'), (Join-Path $kok 'komutlar.txt'), $false)
    [QuetraTelsiz]::LoadPeople((Join-Path $kok 'komutlar_kisi.txt'))
    [QuetraTelsiz]::Run([int][char]$tus, $tus, [int][char]$kisi, $kisi)
} catch { Stop-With "Açılamadı: $($_.Exception.InnerException.Message)" }
