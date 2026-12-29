<p align="center">
  <img src="docs/quetra-fr-banner.gif" alt="Quetra FR" width="100%">
</p>

# Quetra FR

**Victory Bogdy / VISE için LSPDFR tarzı polis modu** · *An LSPDFR-style police mod for Victory Bogdy / VISE*

Sürüm / Version: **2.7.0** · Oyun / Game build: **1.0.2.1** · VISE: **0.9.10**

[Türkçe](#türkçe) · [English](#english)

---

## Türkçe

<img src="docs/quetra-fr-logo.gif" alt="Quetra FR logosu" width="200" align="right">

Göreve başla, telsizden ihbar al, araç durdur, şüphelileri sorgula, kovala, kelepçele ve karakola götür. Tek oyunculu mod içindir. Menüler ve konuşmalar Türkçedir.

### Özellikler

- **27 ihbar türü:** silahlı soygun, çalıntı araç, sokak yarışı, trafik kazası, kavga, kapkaç, kayıp yaşlı ve diğerleri
- **Trafik durdurma:** kimlik ve plaka sorgusu, alkolmetre, uyuşturucu ve denge testi, arama, ceza, gözaltı
- **SWAT baskınları:** çete sığınağı, imalathane, kaçak sevkiyat, araç atölyesi, rehine krizi, banka soygunu; 50'den fazla gerçek mekân
- **Takip:** yola kurulan çivili şerit ve barikat, hava desteği
- **Destek:** devriye ekibi, yaya destek, özel harekat, ambulans, çekici, nakil aracı
- **Kendi sesinle telsiz:** **T** tuşunu basılı tut, "destek istiyorum" de; merkez isteğini yerine getirsin
- **Kendi sesinle komut:** **N** tuşunu basılı tut, karşındakine "kimliğini göster" ya da "seni tutukluyorum" de; söyleneni yapsın ve sesli cevap versin
- **Sesli konuşmalar:** sen, şüpheliler, tanıklar ve merkez konuşur (sesler kendi bilgisayarında üretilir)
- **Ortaklar:** aynı anda 6 kişiye kadar; devriye, şerif, motorize, plaj, havalimanı polisi, dedektif, SWAT ya da yanındaki normal polis
- **Araç radarı ve plaka okuyucu:** ayrı bir cihaz, üç radar görünümü, hız kilidi, çalıntı ve aranan araçlar
- **Haritada işaretler:** kırmızı şüpheli, beyaz yakalanan, sarı tanık ve yolcu
- **Araç düzenleme:** polis kaplamaları, renk, tepe lambası, siren, jant ve diğer parçalar; görünümü kaydetme
- **Kıyafetler:** polis üniformaları ve 21 SWAT takımı
- **Kariyer:** rütbe, puan, madalya, mahkeme sonuçları, 4 teşkilat, 4 birim

### Gereksinimler

- Victory Bogdy, oyun sürümü 1.0.2.1
- VISE 0.9.10 (Luau eklentisi ve kendi `scripts/lib` dosyalarıyla)

### Kurulum

1. [Releases](../../releases) sayfasından `Quetra-FR-v2.7.0.zip` dosyasını indir.
2. İçindekilerin hepsini oyunun klasörüne kopyala ve eski dosyaların üzerine yaz. Sonuç şöyle olmalı:
   - `scripts/quetra_fr.luau`
   - `scripts/lib/vd_*.luau`
   - `scripts/quetra_fr_ses/sozler.txt`
   - `quetra_fr_telsiz` klasörü, `QUETRA_SES_KUR.cmd` ve `QUETRA_TELSIZ.cmd`
3. Sesli konuşmalar için `QUETRA_SES_KUR.cmd` dosyasını bir kez çalıştır.
4. Oyunu başlat ve bir kayıt yükle.

**Sesler:** Pakette ses dosyası yoktur. `QUETRA_SES_KUR.cmd`, Windows'un kendi Türkçe sesiyle yaklaşık 700 kısa ses üretir (36 MB). Eski sürümden geçiyorsan yeniden çalıştır; yalnızca eksik sesleri ekler. Türkçe ses yüklü değilse Ayarlar > Zaman ve dil > Konuşma bölümünden ekleyebilirsin. Bunu yapmazsan mod yalnızca yazıyla çalışır.

Kaldırmak için bu dosyaları sil. Kariyer kaydı `scripts/.data/quetra_fr.json` dosyasındadır.

### Tuşlar

| Tuş | İşlev |
| --- | --- |
| **B** (kolda LB + D-pad aşağı) | Polis menüsü |
| **Alt + B** | Telsiz ve destek ekranı |
| **U** | Aracı durdur / şüpheliye teslim olmasını söyle |
| **Y** | İhbarı kabul et; ihbardayken iki kez basınca ihbarı bitirir |
| **O** | Siren |
| **E** iki kez | Önündeki kişiyle konuş |
| **E** basılı + nişan | Sesli ikaz: teslim olmasını iste |
| **T** basılı | Telsize kendi sesinle konuş |
| **N** basılı | Karşındaki kişiye kendi sesinle komut ver |

### Kendi sesinle telsiz ve komut

1. `QUETRA_TELSIZ.cmd` dosyasını aç ve pencereyi açık bırak (küçültebilirsin). İlk açılışta Türkçe konuşma tanıma dosyalarını indirir (yaklaşık 50 MB).
2. Oyunda göreve başla. Telsiz için **T**, karşındaki kişi için **N** tuşunu basılı tut, sözünü söyle ve tuşu bırak.

**Kişiye komut (N):** "kimliğini göster", "ellerini kaldır", "seni tutukluyorum", "dur polis", "üstünü arayacağım", "aracını arayabilir miyim", "araçtan in", "beni takip et", "araca bin", "alkol testi", "nereden geliyorsun", "ne oldu burada", "ceza yazıyorum", "gidebilirsin". Kişi en fazla 9 metre uzağında ve önünde olmalı; kaçan birine daha uzaktan da "dur" diyebilirsin. Tam liste: `quetra_fr_telsiz/komutlar_kisi.txt`.

**Telsiz (T):** "destek istiyorum", "yaya destek gönderin", "özel harekat istiyorum", "helikopter gönderin", "ambulans gönderin", "çekici istiyorum", "şüpheliyi alın" (nakil), "çivili şerit istiyorum", "barikat kurun", "takibi sonlandır", "yeni çağrı var mı", "çağrıyı kabul ediyorum", "kod dört", "kimlik sorgula", "plaka sorgula", "en yakın karakol". Tam liste: `quetra_fr_telsiz/komutlar.txt`.

Tanıma bilgisayarında, internetsiz yapılır; sesin kaydedilmez ve hiçbir yere gönderilmez. Mikrofon yalnızca oyun açıkken dinlenir ve ses yalnızca **T** ya da **N** basılıyken yazıya çevrilir. Program oyuna isteği klavyelerde bulunmayan F13-F19 tuşlarıyla bildirir; bu tuşları başka bir programda kullanıyorsan çakışabilir.

### Bilinen sorunlar

- Oyunu yönetici olarak açıyorsan `QUETRA_TELSIZ.cmd` dosyasını da yönetici olarak aç. Yoksa Windows sesli komutların oyuna ulaşmasını engelleyebilir.
- Windows, internetten indirilen `.cmd` dosyaları için güvenlik uyarısı gösterebilir.
- Gürültülü ortamda bazı sözler anlaşılmayabilir; tekrar söyle ya da menüleri kullan (telsiz için **Alt + B**, kişi için iki kez **E**).
- "Nakil" sözcüğü konuşma modelinde yok; nakil aracı için "şüpheliyi alın" de.
- Baskın yerleri yaklaşıktır; bir şüpheli ulaşılmaz bir yerde kalırsa ihbarı **Y** tuşuna iki kez basarak bitir.
- Bazı araç parçaları ve renkler her polis kaplamasında görünmeyebilir.
- Oyunda yalnızca erkek SWAT modelleri var; kadın karakterde düzgün durmayabilir.

### Lisans

Modu ücretsiz indirip kullanabilirsin. Dosyalarını değiştirmek, değiştirilmiş sürümünü paylaşmak, kodunu başka projede kullanmak ve modu başka yerde yeniden yayınlamak yasaktır. Bu, 2.2.0 ve sonraki bütün sürümler için geçerlidir. Tam metin: [LICENSE](LICENSE).

---

## English

Go on duty, take radio calls, pull cars over, question, chase, cuff and transport suspects. For single player. Menus and dialogue are in Turkish.

### Features

- **27 callout types:** armed robbery, stolen car, street race, traffic accident, fight, mugging, missing elderly person and more
- **Traffic stops:** ID and plate checks, breathalyser, drug and balance tests, searches, tickets, arrests
- **SWAT raids:** gang hideouts, drug labs, smuggling, chop shops, hostage situations, bank robberies, at more than 50 real places
- **Pursuits:** spike strips and roadblocks set up on the road, air support
- **Backup:** patrol units, officers on foot, SWAT, ambulance, tow truck, prisoner transport
- **Talk on the radio yourself:** hold **T** and ask for backup in Turkish; dispatch carries it out
- **Give orders yourself:** hold **N** and tell the person in front of you, in Turkish, to show ID or that they are under arrest; they do it and answer out loud
- **Spoken dialogue:** you, suspects, witnesses and dispatch all speak (voices are generated on your own PC)
- **Partners:** up to 6 at once; patrol, sheriff, motor, beach or airport officers, a detective, SWAT, or a regular officer standing nearby
- **In-car radar and plate reader:** its own unit with three radar looks, speed lock, stolen and wanted vehicles
- **Map markers:** red for suspects, white for people in custody, yellow for witnesses and passengers
- **Vehicle editor:** police liveries, paint, light bars, sirens, rims and other parts, with saved looks
- **Outfits:** police uniforms and 21 SWAT outfits
- **Career:** ranks, points, medals, court results, 4 departments, 4 divisions

### Requirements

- Victory Bogdy, game build 1.0.2.1
- VISE 0.9.10 (with its Luau plugin and its own `scripts/lib` files)

### Installation

1. Download `Quetra-FR-v2.7.0.zip` from [Releases](../../releases).
2. Copy everything inside it into the game folder and overwrite the old files. You should end up with:
   - `scripts/quetra_fr.luau`
   - `scripts/lib/vd_*.luau`
   - `scripts/quetra_fr_ses/sozler.txt`
   - the `quetra_fr_telsiz` folder, `QUETRA_SES_KUR.cmd` and `QUETRA_TELSIZ.cmd`
3. For spoken dialogue, run `QUETRA_SES_KUR.cmd` once.
4. Start the game and load a save.

**Voices:** The package contains no sound files. `QUETRA_SES_KUR.cmd` generates about 700 short clips (36 MB) with the Turkish voice that comes with Windows. If you are updating, run it again; it only adds the missing ones. If you do not have it, add it in Settings > Time & language > Speech. Without this step the mod works with text only.

To uninstall, delete those files. Career progress is stored in `scripts/.data/quetra_fr.json`.

### Controls

| Key | Action |
| --- | --- |
| **B** (LB + D-pad down on a controller) | Police menu |
| **Alt + B** | Radio and backup screen |
| **U** | Pull a car over / order a suspect to surrender |
| **Y** | Accept a callout; press twice during a callout to end it |
| **O** | Siren |
| **E** twice | Talk to the person in front of you |
| Hold **E** while aiming | Shout a warning: order them to surrender |
| Hold **T** | Talk on the radio with your own voice |
| Hold **N** | Give orders to the person in front of you with your own voice |

### Talking on the radio and to people

1. Open `QUETRA_TELSIZ.cmd` and leave its window open (you can minimise it). The first time, it downloads the Turkish speech recognition files (about 50 MB).
2. Go on duty, hold **T** for the radio or **N** for the person in front of you, speak in Turkish and release the key.

**Orders to a person (N):** "kimliğini göster" (show ID), "ellerini kaldır" (hands up), "seni tutukluyorum" (you are under arrest), "dur polis" (stop, police), "üstünü arayacağım" (I will search you), "araçtan in" (get out of the car), "beni takip et" (follow me), "araca bin" (get in the car), "alkol testi" (breath test), "ceza yazıyorum" (I am writing a ticket), "gidebilirsin" (you can go). The person must be in front of you and within 9 metres; you can shout "dur" (stop) at someone running away from further off. The full list is in `quetra_fr_telsiz/komutlar_kisi.txt`.

**Radio (T):** "destek istiyorum" (backup), "ambulans gönderin" (ambulance), "barikat kurun" (roadblock), "plaka sorgula" (plate check), "kod dört" (end the callout). The full list is in `quetra_fr_telsiz/komutlar.txt`.

Recognition runs offline on your PC; your voice is not recorded or sent anywhere. The microphone is only open while the game is running, and speech is only turned into text while **T** or **N** is held. The program passes requests to the game with the F13-F19 keys, which keyboards do not have; it may clash with another program that uses them.

### Known issues

- If you run the game as administrator, run `QUETRA_TELSIZ.cmd` as administrator too. Otherwise Windows may stop your voice commands from reaching the game.
- Windows may show a security warning for `.cmd` files downloaded from the internet.
- Some words may be missed in a noisy room; repeat them or use the menus (**Alt + B** for the radio, **E** twice for a person).
- The speech model does not know the word "nakil"; say "şüpheliyi alın" for prisoner transport.
- Raid locations are approximate; if a suspect ends up somewhere unreachable, press **Y** twice to end the callout.
- Some vehicle parts and paints may not show on every police livery.
- The game only has male SWAT models; they may not fit a female character.

### Licence

You may download and use the mod for free. You may not modify its files, share modified versions, use its code in other projects or re-upload it elsewhere. This covers 2.2.0 and every later version. Full text: [LICENSE](LICENSE).

---

## Teşekkürler / Credits

- [VISE](https://github.com/letilav0/VISE): betik altyapısı ve kütüphaneler / scripting platform and libraries
- Bogdy Menu: araç parçası adları ve kaplama listeleri (`vd_parts.luau`) onun veri dosyalarından üretildi / vehicle part names and livery lists (`vd_parts.luau`) were generated from its data files
- [gtadb.org](https://gtadb.org) katkıcıları (CC BY 4.0): baskın yerlerinin bir kısmı / contributors, some raid locations
- [Vosk](https://alphacephei.com/vosk/) (Apache 2.0): konuşma tanıma; pakette yok, ilk açılışta indirilir / speech recognition; not included, downloaded on first use
- [leonidapedia.wiki](https://leonidapedia.wiki): hareketlerin seçilmesinde kullanılan animasyon listesi / animation list used to choose the gestures

Rockstar Games veya Take-Two ile bağlantısı yoktur. / Not affiliated with Rockstar Games or Take-Two.