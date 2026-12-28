# Quetra FR

**Victory Bogdy / VISE için LSPDFR tarzı polis modu** · *An LSPDFR-style police mod for Victory Bogdy / VISE*

Sürüm / Version: **2.3.0** · Oyun / Game build: **1.0.2.1** · VISE: **0.9.10**

[Türkçe](#türkçe) · [English](#english)

---

## Türkçe

Göreve başla, telsizden ihbar al, araç durdur, şüphelileri sorgula, kovala, kelepçele ve karakola götür. Tek oyunculu mod içindir. Menüler ve konuşmalar Türkçedir.

### Özellikler

- **20 ihbar türü:** silahlı soygun, çalıntı araç, sokak yarışı, trafik kazası, kavga, kapkaç, kayıp yaşlı ve diğerleri
- **Trafik durdurma:** kimlik ve plaka sorgusu, alkolmetre, uyuşturucu ve denge testi, arama, ceza, gözaltı
- **Takip:** çivili şerit, barikat, hava desteği
- **Destek:** devriye ekibi, yaya destek, özel harekat, ambulans, çekici, nakil aracı
- **Ortak seçimi:** devriye, şerif, motorize, plaj, havalimanı polisi, dedektif, SWAT ya da yanındaki normal polis
- **Araç radarı ve plaka okuyucu:** ayrı bir cihaz, üç radar görünümü, hız kilidi, çalıntı ve aranan araçlar
- **Haritada işaretler:** kırmızı şüpheli, beyaz yakalanan, sarı tanık ve yolcu
- **Araç düzenleme:** polis kaplamaları, renk, tepe lambası, siren, jant ve diğer parçalar; görünümü kaydetme
- **Kıyafetler:** polis üniformaları ve 21 SWAT takımı
- **Kariyer:** rütbe, puan, madalya, mahkeme sonuçları, 4 teşkilat, 4 birim

### Gereksinimler

- Victory Bogdy, oyun sürümü 1.0.2.1
- VISE 0.9.10 (Luau eklentisi ve kendi `scripts/lib` dosyalarıyla)

### Kurulum

1. [Releases](../../releases) sayfasından `Quetra-FR-v2.3.0.zip` dosyasını indir.
2. İçindeki `scripts` klasörünü oyunun klasörüne kopyala. Sonuç şöyle olmalı:
   - `scripts/quetra_fr.luau`
   - `scripts/lib/vd_*.luau`
3. Oyunu başlat ve bir kayıt yükle.

Kaldırmak için bu dosyaları sil. Kariyer kaydı `scripts/.data/quetra_fr.json` dosyasındadır.

### Tuşlar

| Tuş | İşlev |
| --- | --- |
| **B** (kolda LB + D-pad aşağı) | Polis menüsü |
| **U** | Aracı durdur / şüpheliye teslim olmasını söyle |
| **Y** | İhbarı kabul et; ihbardayken iki kez basınca ihbarı bitirir |
| **O** | Siren |

### Bilinen sorunlar

- Bazı araç parçaları ve renkler her polis kaplamasında görünmeyebilir.
- Oyunda yalnızca erkek SWAT modelleri var; kadın karakterde düzgün durmayabilir.

### Lisans

Modu ücretsiz indirip kullanabilirsin. Dosyalarını değiştirmek, değiştirilmiş sürümünü paylaşmak, kodunu başka projede kullanmak ve modu başka yerde yeniden yayınlamak yasaktır. Bu, 2.2.0 ve sonraki bütün sürümler için geçerlidir. Tam metin: [LICENSE](LICENSE).

---

## English

Go on duty, take radio calls, pull cars over, question, chase, cuff and transport suspects. For single player. Menus and dialogue are in Turkish.

### Features

- **20 callout types:** armed robbery, stolen car, street race, traffic accident, fight, mugging, missing elderly person and more
- **Traffic stops:** ID and plate checks, breathalyser, drug and balance tests, searches, tickets, arrests
- **Pursuits:** spike strips, roadblocks, air support
- **Backup:** patrol units, officers on foot, SWAT, ambulance, tow truck, prisoner transport
- **Choose your partner:** patrol, sheriff, motor, beach or airport officers, a detective, SWAT, or a regular officer standing nearby
- **In-car radar and plate reader:** its own unit with three radar looks, speed lock, stolen and wanted vehicles
- **Map markers:** red for suspects, white for people in custody, yellow for witnesses and passengers
- **Vehicle editor:** police liveries, paint, light bars, sirens, rims and other parts, with saved looks
- **Outfits:** police uniforms and 21 SWAT outfits
- **Career:** ranks, points, medals, court results, 4 departments, 4 divisions

### Requirements

- Victory Bogdy, game build 1.0.2.1
- VISE 0.9.10 (with its Luau plugin and its own `scripts/lib` files)

### Installation

1. Download `Quetra-FR-v2.3.0.zip` from [Releases](../../releases).
2. Copy the `scripts` folder inside it into the game folder. You should end up with:
   - `scripts/quetra_fr.luau`
   - `scripts/lib/vd_*.luau`
3. Start the game and load a save.

To uninstall, delete those files. Career progress is stored in `scripts/.data/quetra_fr.json`.

### Controls

| Key | Action |
| --- | --- |
| **B** (LB + D-pad down on a controller) | Police menu |
| **U** | Pull a car over / order a suspect to surrender |
| **Y** | Accept a callout; press twice during a callout to end it |
| **O** | Siren |

### Known issues

- Some vehicle parts and paints may not show on every police livery.
- The game only has male SWAT models; they may not fit a female character.

### Licence

You may download and use the mod for free. You may not modify its files, share modified versions, use its code in other projects or re-upload it elsewhere. This covers 2.2.0 and every later version. Full text: [LICENSE](LICENSE).

---

## Teşekkürler / Credits

- [VISE](https://github.com/letilav0/VISE): betik altyapısı ve kütüphaneler / scripting platform and libraries
- Bogdy Menu: araç parçası adları ve kaplama listeleri (`vd_parts.luau`) onun veri dosyalarından üretildi / vehicle part names and livery lists (`vd_parts.luau`) were generated from its data files

Rockstar Games veya Take-Two ile bağlantısı yoktur. / Not affiliated with Rockstar Games or Take-Two.