# Quetra FR telsiz: oyunda konusma tusunu basili tutup kendi sesinle destek istemek ve
# karsindaki kisiye komut vermek icin. Dil, oyundaki Ayarlar > Dil secimidir.
# Her sey bu bilgisayarda calisir; ses kaydedilmez ve internete gonderilmez.
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$kok = $PSScriptRoot
$ustu = Split-Path $kok -Parent
function L([string]$tr, [string]$en) { if ([QuetraTelsiz]::English) { $en } else { $tr } }
function Stop-With([string]$metin) { Write-Host ''; Write-Host $metin -ForegroundColor Yellow; exit 1 }

if (-not [Environment]::Is64BitProcess) { Stop-With 'Bu program 64 bit Windows ister. / This program needs 64-bit Windows.' }
Add-Type -Path (Join-Path $kok 'telsiz.cs')
$ilk = Join-Path $ustu 'scripts\lib\vd_dil.luau' # ayarlardan hic secilmediyse
if ((Test-Path -LiteralPath $ilk) -and [IO.File]::ReadAllText($ilk) -match 'lang = "en"') { [QuetraTelsiz]::English = $true }
[QuetraTelsiz]::SettingsFile = Join-Path $ustu 'scripts\.data\quetra_fr.json'
[void][QuetraTelsiz]::LanguageChanged()
$tek = New-Object Threading.Mutex($false, 'QuetraFrTelsiz')
if (-not $tek.WaitOne(0)) { Stop-With (L 'Quetra FR telsiz zaten açık.' 'The Quetra FR radio is already open.') }

# Ilk calistirmada konusma tanima dosyalari resmi yerlerinden indirilir (Vosk, Apache 2.0).
function Get-Paket($p) {
    $hedef = Join-Path $kok $p.Klasor
    if (Test-Path -LiteralPath (Join-Path $hedef $p.Dosya)) { return }
    Write-Host (L "$($p.Ad) indiriliyor ($($p.Mb) MB, yalnızca ilk sefer)..." "Downloading $($p.En) ($($p.Mb) MB, first time only)...")
    $zip = Join-Path $kok "$($p.Klasor).zip"; $gecici = Join-Path $kok "$($p.Klasor)_yeni"
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        (New-Object Net.WebClient).DownloadFile($p.Url, $zip)
    } catch { Stop-With (L "İndirilemedi: $($_.Exception.InnerException.Message) İnternet bağlantını kontrol edip yeniden dene." "Download failed: $($_.Exception.InnerException.Message) Check your internet connection and try again.") }
    if ((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ne $p.Ozet) { Remove-Item -LiteralPath $zip; Stop-With (L "$($p.Ad) beklenen dosya değil, kullanılmadı. Daha sonra yeniden dene." "$($p.En) is not the expected file, so it was not used. Try again later.") }
    if (Test-Path -LiteralPath $gecici) { Remove-Item -LiteralPath $gecici -Recurse -Force }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::ExtractToDirectory($zip, $gecici)
    Move-Item -LiteralPath (Get-ChildItem -LiteralPath $gecici -Directory | Select-Object -First 1).FullName -Destination $hedef
    Remove-Item -LiteralPath $gecici, $zip -Recurse -Force
}
$vosk = @{ Ad = 'Vosk 0.3.45'; En = 'Vosk 0.3.45'; Klasor = 'vosk'; Dosya = 'libvosk.dll'; Mb = 14
    Url = 'https://github.com/alphacep/vosk-api/releases/download/v0.3.45/vosk-win64-0.3.45.zip'
    Ozet = 'F1DCC9CCA460630F81EA8F71794F69C80BED6556D2A4E6237B5785E1D2DFF34B' }
$turkce = @{ Ad = 'Türkçe konuşma modeli 0.3'; En = 'Turkish speech model 0.3'; Klasor = 'model'; Dosya = 'final.mdl'; Mb = 35
    Url = 'https://alphacephei.com/vosk/models/vosk-model-small-tr-0.3.zip'
    Ozet = '8C8D07CEC1BCE31ADD14967C16891C84152CDF76D391E33C08278119B9EA96E5' }
$ingilizce = @{ Ad = 'İngilizce konuşma modeli 0.15'; En = 'English speech model 0.15'; Klasor = 'model_en'; Dosya = 'am\final.mdl'; Mb = 40
    Url = 'https://alphacephei.com/vosk/models/vosk-model-small-en-us-0.15.zip'
    Ozet = '30F26242C4EB449F948E42CB302DD7A686CB29A3423A8367F99FF41780942498' }

# Konusma tuslari moddaki ayarla ayni olsun
$tus = 'T'; $kisi = 'N'
$mod = Join-Path $ustu 'scripts\quetra_fr.luau'
if (Test-Path -LiteralPath $mod) {
    $yazi = [IO.File]::ReadAllText($mod)
    $m = [regex]::Match($yazi, 'key_ptt = "([A-Z0-9])"')
    if ($m.Success) { $tus = $m.Groups[1].Value }
    $m = [regex]::Match($yazi, 'key_people = "([A-Z0-9])"')
    if ($m.Success) { $kisi = $m.Groups[1].Value }
}
try {
    do {
        $en = [QuetraTelsiz]::English
        $ek = if ($en) { '_en' } else { '' }
        Get-Paket $vosk
        Get-Paket $(if ($en) { $ingilizce } else { $turkce })
        Write-Host ''
        Write-Host (L 'QUETRA FR TELSİZ (Türkçe)' 'QUETRA FR RADIO (English)') -ForegroundColor Cyan
        Write-Host (L 'Bu pencere açık kaldığı sürece çalışır, küçültebilirsin. Oyun kapanınca kendisi kapanır.' 'It works while this window is open; you can minimise it. It closes by itself after the game.')
        Write-Host (L "$tus basılı, telsize: `"destek istiyorum`", `"ambulans gönderin`", `"barikat kurun`", `"plaka sorgula`", `"kod dört`"" "Hold $tus for the radio: `"I need backup`", `"send an ambulance`", `"set up a road block`", `"run a plate check`", `"code four`"")
        Write-Host (L "$kisi basılı, karşındaki kişiye: `"kimliğini göster`", `"ellerini kaldır`", `"seni tutukluyorum`", `"beni takip et`"" "Hold $kisi for the person in front of you: `"show me your ID`", `"hands up`", `"you're under arrest`", `"follow me`"")
        Write-Host (L "Bütün sözler: quetra_fr_telsiz\komutlar.txt ve komutlar_kisi.txt" 'All phrases: quetra_fr_telsiz\komutlar_en.txt and komutlar_kisi_en.txt')
        Write-Host (L 'Dil, oyunda Ayarlar > Dil ile değişir. For English press L in this window.' 'The language follows Settings > Language in the game. Türkçe için bu pencerede L tuşuna bas.')
        Write-Host ''
        [QuetraTelsiz]::Load((Join-Path $kok 'vosk'), (Join-Path $kok "model$ek"), (Join-Path $kok "komutlar$ek.txt"), $false)
        [QuetraTelsiz]::LoadPeople((Join-Path $kok "komutlar_kisi$ek.txt"))
        $yeniden = [QuetraTelsiz]::Run([int][char]$tus, $tus, [int][char]$kisi, $kisi)
    } while ($yeniden)
} catch { Stop-With ((L 'Açılamadı: ' 'Could not start: ') + $(if ($_.Exception.InnerException) { $_.Exception.InnerException.Message } else { $_.Exception.Message })) }