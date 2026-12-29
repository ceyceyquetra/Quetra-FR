-- Quetra FR: veri (isimler, araclar, bolgeler, suclar, diyaloglar)

local D = {}

D.RANKS = {
    { 0, "Stajyer" }, { 150, "Memur" }, { 450, "Kıdemli Memur" }, { 1000, "Dedektif" },
    { 1900, "Çavuş" }, { 3200, "Teğmen" }, { 5000, "Yüzbaşı" }, { 8000, "Binbaşı" }, { 12000, "Emniyet Müdürü" },
}

D.STAT_KEYS = { "xp", "arrests", "wrongful", "tickets", "warnings", "stops", "callouts", "killed", "escaped", "shifts",
    "pursuits", "convictions", "alpr", "seconds" }

D.MEDALS = {
    { "ilk", "İlk Kelepçe", "Bir tutuklama yap", function(s) return s.arrests >= 1 end },
    { "trafik", "Trafik Kurdu", "25 araç durdur", function(s) return s.stops >= 25 end },
    { "cagri", "Göreve Hazır", "15 çağrı tamamla", function(s) return s.callouts >= 15 end },
    { "takip", "Kaçış Yok", "10 takip kazan", function(s) return s.pursuits >= 10 end },
    { "mahkeme", "Sağlam Dosya", "15 mahkumiyet al", function(s) return s.convictions >= 15 end },
    { "alpr", "Keskin Göz", "Plaka okuyucuyla 10 isabet", function(s) return s.alpr >= 10 end },
    { "temiz", "Temiz Sicil", "Haksız gözaltı olmadan 20 tutuklama", function(s) return s.arrests >= 20 and s.wrongful == 0 end },
    { "usta", "Şehrin Muhafızı", "100 tutuklama yap", function(s) return s.arrests >= 100 end },
}

-- Arac: { ad, model, polis kaplamalari } ; kaplama yoksa sivil gorunur.
D.CARS = {
    buffalo = { "Buffalo", "0x006FB8715D528CAE", { 0x845C4327, 0x84F29776, 0x6FCFC207 } },
    classic = { "Buffalo Classic", "0x4A107770FE63D53A", { 0x1FD2CC6C } },
    stanier = { "Stanier", "0xBF0A70C52349C98F", { 0x8BDE041C, 0x2CA274DE, 0x7F8AE636, 0xD75192A7 } },
    granger = { "Granger", "0x1226EFAFEE3CCE80", { 0xF6263CCA } },
    landstalker = { "Landstalker", "0x0969E976D376E60B", { 0x82D4A58C } },
    montagne = { "Montagne", "0xAB8A9425D879B1C4", { 0xB6213FB3 } },
    gauntlet = { "Gauntlet", "0x1E4C5B339626C217", { 0x087D0BC4, 0x829DF565 } },
    coquette = { "Coquette", "0x96F79E5E3405B7E9", { 0x5E3E0034 } },
    riot = { "Riot (zırhlı)", "0x0BB9FDEFC4BDE3DB", { 0x0948AC66, 0x178648E1, 0x07EC61DC } },
}
D.CIVIL_CARS = { "0x0969E976D376E60B", "0xBF0A70C52349C98F", "0x1226EFAFEE3CCE80", "0xAB8A9425D879B1C4" }
D.FAST_CARS = { "0x1E4C5B339626C217", "0x006FB8715D528CAE", "0x96F79E5E3405B7E9", "0x4A107770FE63D53A" }

D.DEPARTMENTS = {
    { name = "Vice City Polisi", short = "VCPD", cars = { "stanier", "buffalo", "granger", "landstalker" } },
    { name = "Vice Beach Polisi", short = "VBPD", cars = { "buffalo", "montagne", "stanier", "coquette" } },
    { name = "Leonard İlçe Şerifi", short = "LCSO", cars = { "granger", "landstalker", "stanier", "classic" } },
    { name = "Otoyol Devriyesi", short = "LHP", cars = { "gauntlet", "coquette", "buffalo", "classic" } },
}

-- Birimin memurlari ve bilinen kaplamalari. 0x7F8AE636 adiyla dogrulandi (stanierg2_police_leonardcounty);
-- Vice City icin 0xD75192A7 listedeki yerinden cikarildi, adi dogrulanamadi.
D.DEPARTMENTS[1].crew, D.DEPARTMENTS[1].paint = "vcpd", { stanier = { 0xD75192A7 } }
D.DEPARTMENTS[2].crew, D.DEPARTMENTS[2].paint = "vbpd", { stanier = { 0x8BDE041C, 0x2CA274DE } }
D.DEPARTMENTS[3].crew, D.DEPARTMENTS[3].paint = "lcso", { stanier = { 0x7F8AE636 } }
D.DEPARTMENTS[4].paint = { stanier = { 0x8BDE041C, 0x2CA274DE } }

-- weight: cagri turlerinin bu birimde ne kadar sik geldigi
D.DIVISIONS = {
    { name = "Devriye", tag = "ADAM", weight = { baskin = 0.4 } },
    { name = "Trafik", tag = "MARY", weight = { trafik = 4, siddet = 0.4, baskin = 0.1 } },
    { name = "Dedektif (sivil araç)", tag = "WILLIAM", weight = { dedektif = 4, asayis = 0.5, baskin = 1 }, plain = true },
    { name = "Özel Harekat", tag = "DAVID", weight = { baskin = 6, siddet = 4, asayis = 0.1, trafik = 0.1, dedektif = 0.3 }, cars = { "riot", "granger" } },
}

D.WEAPONS = {
    { "Tabanca (Klose K17)", 0x5875B5DC }, { "Şok tabancası", 0xF591E1D5 }, { "Cop", 0x304358ED },
    { "El feneri", 0xEBA4BBDE }, { "Pompalı tüfek", 0xF238661C }, { "Karabina (Duke 556)", 0x298D4E30 },
}

-- Tam SWAT setiyle gelen silahlar: karabina, pompali, tabanca, sok tabancasi
D.SWAT_KIT = { 0x298D4E30, 0xF238661C, 0x5875B5DC, 0xF591E1D5 }

D.STATIONS = {
    { "Vice City Polis Merkezi", -1252.6, -1412.4 }, { "Vice Beach Polis Merkezi", 1494.9, 400.2 },
    { "Washington Beach Karakolu", 1383.1, 2579.0 }, { "Ambrosia Karakolu", -2838.8, 4266.2 },
    { "Belville Karakolu", -1451.8, 2860.5 }, { "Capri Karakolu", -7041.9, 192.6 },
    { "Hamlet Karakolu", -2645.9, -3531.3 }, { "Waning Sands Karakolu", 144.2, 4109.0 },
    { "Watson Bay Karakolu", -4989.0, -3375.9 },
}

D.AREAS = {
    { "Ocean Beach", 1494, 400 }, { "Washington Beach", 1383, 2579 }, { "Downtown", -540, 380 }, { "Crosstown", -699, 1067 },
    { "La Perle", -782, 1739 }, { "Rockridge", -1420, 1085 }, { "Salton", -1530, -100 }, { "Tequesta", -900, -1010 },
    { "Peacock Bay", -1253, -1506 }, { "Havalimanı", -1884, -1524 }, { "Ambrosia", -2838, 4266 }, { "Belville", -1451, 2860 },
    { "Waning Sands", 0, 4150 }, { "Hamlet", -2700, -3400 }, { "Watson Bay", -4900, -3380 }, { "Capri", -6700, 100 },
    { "Key Lento", -2151, -5219 }, { "Port Gellhorn", -6500, 3550 }, { "Grayson", -5600, 6700 }, { "Buckskin", -3634, 746 },
    { "Millport", -756, 6196 }, { "Buck Creek", -3315, 7999 }, { "Southwind", -6378, -6399 }, { "Draper Island", -7318, 4847 },
}

D.PEDS = {
    thug = { "a_m_x_aa_criminalcity_casual_mixed_mid_00", "a_m_x_aa_criminalcitycrime_casual_mixed_mid_00",
        "a_m_y_aa_criminalinnercity_casual_mixed_low_00", "a_f_x_aa_criminalcity_mixed_mixed_mid_00", "a_m_x_aa_criminalrural_casual_mixed_mid_00" },
    civil = { "a_m_x_aa_genpop_casual_mixed_mid_00", "a_m_x_aa_daywear_casual_mixed_mid_00", "a_m_x_aa_localdaywear_casual_mixed_mid_00",
        "a_m_x_aa_genpop_casual_mixed_low_00", "a_m_m_aa_corporate_formal_mixed_high_00", "a_m_x_aa_shopping_mixed_mixed_high_00" },
    old = { "a_m_o_aa_genpopretireecasual_mixed_mixed_mid_00", "a_m_o_aa_genpopcuban_mixed_mixed_mid_00", "a_m_o_aa_tourist_mixed_mixed_high_00" },
    junkie = { "a_m_x_aa_junkie_mixed_mixed_low_00", "a_m_x_aa_homelesseccentric_mixed_mixed_low_00", "a_m_x_aa_genpopshabby_casual_mixed_low_00" },
    officer = { "s_m_x_vb_policeambient_00", "s_f_x_vb_policeambient_00", "s_m_x_lc_policeambient_00", "s_f_x_lc_policeambient_00", "s_m_x_vb_policedispatch_00" },
    vcpd = { "s_m_x_vc_policedispatch_00", "s_f_x_vc_policedispatch_00" },
    vbpd = { "s_m_x_vb_policeambient_00", "s_f_x_vb_policeambient_00" },
    lcso = { "s_m_x_lc_policeambient_00", "s_f_x_lc_policeambient_00" },
    heavy = { "s_m_x_aa_armoredswat_00" },
    swat = { "s_m_x_vc_tacticallight_00", "s_m_x_vb_tacticallight_00", "s_m_x_aa_lightarmoredswat_00", "s_m_x_aa_armoredswat_00" },
    medic = { "s_m_x_aa_emt_00", "s_f_x_aa_emt_00" },
    fallback = "a_m_y_skater_01",
}

D.NAMES = {
    male = { "Marcus", "Diego", "Tyler", "Luis", "Andre", "Kevin", "Hector", "Brandon", "Rafael", "Dwayne", "Cody", "Ernesto", "Shawn", "Victor", "Isaac", "Trent", "Mateo", "Jerome", "Wade", "Nestor" },
    female = { "Marisol", "Ashley", "Camila", "Tasha", "Brianna", "Elena", "Kayla", "Yolanda", "Denise", "Valeria", "Monique", "Rosa", "Courtney", "Ines", "Paige", "Dana", "Jasmine", "Lourdes" },
    last = { "Alvarez", "Whitfield", "Moreno", "Jenkins", "Castillo", "Boyd", "Delgado", "Harmon", "Pierre", "Ortega", "Sutton", "Vega", "Mcallister", "Baptiste", "Navarro", "Coleman", "Rizzo", "Fuentes", "Tillman", "Espinoza", "Hobbs", "Guerrero" },
}
D.WANTED = { "silahlı soygun", "darp", "uyuşturucu ticareti", "mahkemeye gelmemek", "araç hırsızlığı", "dolandırıcılık", "şartlı tahliye ihlali", "vur-kaç" }
D.ITEMS = { "cüzdan", "telefon", "ev anahtarı", "sakız", "güneş gözlüğü", "market fişi", "kulaklık", "çakmak", "kartvizitler", "ilaç kutusu" }
D.ILLEGAL = { "ruhsatsız tabanca", "paketlenmiş uyuşturucu", "çalıntı kredi kartları", "maymuncuk takımı", "sahte kimlik", "yüklü miktarda nakit ve hassas terazi" }
D.BOOT = { "spor çantası", "yedek lastik", "soğutucu", "balık oltası", "alet kutusu", "çocuk koltuğu", "boş kutular" }
D.JOBS = { "garson", "inşaat işçisi", "kurye", "emlakçı", "öğrenci", "barmen", "işsiz", "hemşire", "tekne kaptanı", "satış danışmanı" }

-- Ceza kalemleri: { anahtar, ad, tutar }. Gecerliligini ana dosyadaki kontroller belirler.
D.CITES = {
    { "speed", "Hız ihlali", 180 }, { "reckless", "Tehlikeli sürüş", 350 }, { "licence", "Ehliyet ihlali", 240 },
    { "registration", "Ruhsat süresi dolmuş", 120 }, { "insurance", "Sigortasız araç", 200 },
    { "public", "Kamu düzenini bozma", 150 }, { "damage", "Mala zarar verme", 260 }, { "theft", "Küçük hırsızlık", 300 },
}

D.SAY = {
    greet_calm = { "İyi günler memur bey, bir sorun mu var?", "Merhaba, neden durdurdunuz?", "Buyurun memur bey.", "Lütfen çabuk olalım, işe geç kaldım." },
    greet_nervous = { "Ş-şey... ben bir şey yapmadım.", "Bu kadarına gerek var mı? Acelem var.", "Neden beni durdurdunuz? Neden ben?", "Bakın, hemen gitmem lazım." },
    papers = { "Buyurun, kimliğim burada.", "Tabii, bir saniye...", "Al bakalım." },
    surrender = { "Tamam, tamam! Ateş etme!", "Teslim oluyorum!", "Ellerim havada, sakin ol!", "Pes ediyorum!" },
    from_ok = { "İşten eve dönüyorum.", "Arkadaşımdan geliyorum.", "Plajdaydım, eve gidiyorum.", "Marketten çıktım." },
    from_bad = { "Şey... bir yerden. Yani, evden.", "Bunu söylemek zorunda mıyım?", "Hiçbir yerden. Dolaşıyordum işte." },
    drink_ok = { "Hayır, direksiyondayken içmem.", "Tek damla bile almadım.", "Hayır memur bey." },
    drink_bad = { "Sadece bir... belki iki bira.", "Ben gayet iyiyim, bakın düz duruyorum!", "Öğlen biraz içmiş olabilirim." },
    hide_ok = { "Hayır, istediğiniz gibi bakın.", "Temizim memur bey.", "Saklayacak bir şeyim yok." },
    hide_bad = { "Neden sordunuz ki? Yok tabii!", "Hayır! Yani... hayır.", "Bu araç benim değil, içinde ne var bilmem." },
    consent_yes = { "Tamam, bakabilirsiniz.", "Buyurun, arayın.", "Saklayacak bir şeyim yok, arayın." },
    consent_no = { "Hayır, izin vermiyorum.", "Arama emriniz var mı?", "Avukatımla konuşmadan olmaz." },
    obey = { "Tamam, sakin ol.", "Peki, dediğini yapıyorum.", "Tamam tamam, sorun yok." },
    arrest = { "Ne? Ben ne yaptım ki?", "Avukatımı istiyorum.", "Tamam, direnmiyorum." },
    free = { "Sağ olun, iyi günler.", "Teşekkürler, bir daha olmaz." },
    nothing = { "Anlatacak başka bir şeyim yok.", "Bildiğim her şeyi söyledim." },
    rights = { "Evet, anladım.", "Anladım, konuşmayacağım.", "Haklarımı biliyorum." },
    innocent = { "Yanlış kişiyi yakaladınız!", "Ben hiçbir şey yapmadım, yemin ederim.", "Bana inanmıyorsanız kameralara bakın." },
    confess = { "Tamam, ben yaptım. Paraya ihtiyacım vardı.", "Evet, bendim. Özür dilerim.", "Bir anlık hataydı, kabul ediyorum." },
    deny = { "Neden bahsettiğinizi bilmiyorum.", "Bunu kanıtlayamazsınız.", "Ben değildim, başkasıydı." },
    lawyer = { "Avukatım gelmeden konuşmam.", "Başka bir şey söylemiyorum." },
    permit_yes = { "Evet, silahım var. Ruhsatı da burada.", "Ruhsatlı silahım var, buyurun bakın." },
    permit_no = { "Hayır, silahım yok.", "Ben silah taşımam." },
    permit_bad = { "Silah mı? Şey... yok, yani hayır.", "Neden soruyorsunuz? Silah falan yok!" },
    what = { "Ne dediniz? Anlamadım.", "Efendim? Tekrar söyler misiniz?" },
    stop = { "Polis! Sağa çek!", "Aracı durdur ve kontağı kapat!", "Kenara çek lütfen!" },
}

return D
