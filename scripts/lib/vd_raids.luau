-- Quetra FR: ozel harekat baskinlari
--
-- Yerler oyunun kendi cete siginaklari, depolari, motelleri ve bankalari.
-- Koordinatlar topluluk haritalarindan (gtadb.org, CC BY 4.0) alinmis yaklasik degerlerdir.
-- Yer: { ad, x, y, turler, cete }

return function(K: any): ({ any }, (string, number, number, any) -> any)
    local D, Sub, Task = K.D, K.Sub, K.Task
    local say, chance, pick = K.say, K.chance, K.pick

    local GANG = {
        kolt = { "Kolt & Associates", { "g_m_m_koltandassoc_00", "g_m_m_koltandassoc_grd_00" }, "g_m_m_koltandassoc_ldr_00" },
        king = { "Kingfishers", { "g_m_m_kingfishers_00", "g_m_m_kingfishers_grd_00" }, "g_m_m_kingfishers_ldr_00" },
        m7 = { "M7", { "g_m_m_m7mara_00", "g_m_m_m7mara_01", "g_m_m_m7mara_grd_00" }, "g_m_m_m7mara_ldr_00" },
        moth = { "La Polilla Negra", { "g_m_m_polillanegra_00", "g_m_m_polillanegra_01", "g_m_m_polillanegra_grd_00" }, "g_m_m_polillanegra_ldr_00" },
        final = { "Final Chapter", { "g_m_m_finalchapter_00", "g_m_m_finalchapter_grd_00" }, "g_m_m_finalchapter_ldr_00" },
        san = { "San4San", { "g_m_m_san4san_00", "g_m_m_san4san_grd_00" }, "g_m_m_san4san_ldr_00" },
        guardia = { "Guardia Kardeşler", { "g_m_m_guardia_00", "g_m_m_guardia_grd_00" }, "g_m_m_guardia_ldr_00" },
        ptt = { "PTT Youngin$", { "g_m_m_cashcity_00" }, nil },
        weed = { "Kaçak üreticiler", { "g_m_m_cmp_indwg_00", "g_m_m_cmp_indwg_grd_00" }, nil },
        gun = { "Silah kaçakçıları", { "g_m_m_cmp_wpnex_00", "g_m_m_cmp_wpnex_grd_00" }, nil },
        meth = { "Metamfetamin şebekesi", { "g_m_m_fro_gasme_00", "g_m_m_cmp_drgkp_grd_00" }, nil },
        chop = { "Oto hırsızlık şebekesi", { "g_m_m_cmp_chop_00", "g_m_m_cmp_chop_grd_00" }, nil },
        exotic = { "Hayvan kaçakçıları", { "g_m_m_fro_exotc_00" }, nil },
        cigar = { "Kaçakçılar", { "g_m_m_fro_cigar_00" }, nil },
        coast = { "Kartel", { "g_m_m_coa_cartel_00" }, nil },
        rob = { "Banka soyguncuları", { "ie_bnkrg_m_00", "ie_bnkrg_m_01" }, nil },
    }

    local SITES = {
        { "Sunrise RV Park", -3477, -4498, "siginak", "king" }, { "Manatee Motel", -3011, -4124, "siginak ev", "king" },
        { "Brooks Boatworks", -6559, 4338, "siginak depo", "kolt" }, { "Kingpin Bowling", -6389, 3215, "siginak", "kolt" },
        { "La Cascara Motel", -6866, 3960, "siginak ev", "kolt" }, { "Port Gellhorn hücre evi", -6367, 4328, "siginak ev", "kolt" },
        { "June Warehouse", -6502, 3562, "siginak depo", "kolt" }, { "Nova Auto Junkyard", -2480, -3415, "siginak parca", "m7" },
        { "St. Joseph kenevir tarlası", -1362, 7121, "imalat", "m7" }, { "Palmer Balık Deposu", -5361, -3145, "siginak depo", "moth" },
        { "Watson Bay hücre evi", -4576, -2943, "siginak ev", "moth" }, { "Hog Stars Garage", -2771, 4066, "siginak parca", "final" },
        { "Irons Building Supply", -3021, 3968, "siginak depo", "final" }, { "Farm Fix laboratuvarı", -1197, 3721, "imalat", "final" },
        { "Motorcu sığınağı", -2014, 3919, "siginak", "final" }, { "La Perle hücre evi", -784, 1708, "siginak ev", "san" },
        { "Janjak's Garage", -1269, 1201, "siginak parca", "san" }, { "Sound4Sound Studio", -393, 1922, "siginak", "san" },
        { "Parlor Apartments", -1336, 695, "siginak ev", "san" }, { "Kaçak ayakkabı deposu", -999, 1492, "siginak depo", "san" },
        { "Kamar Devon Merkezi", -1684, -1978, "siginak", "ptt" }, { "Southside hücre evi", -1714, -2165, "siginak ev", "ptt" },
        { "Saber Shipping Yard", -1418, 178, "siginak depo", "guardia" }, { "Saber Shipping Tesisi", -1539, 576, "siginak depo", "guardia" },
        { "Casa Guardia", -1129, 386, "siginak ev", "guardia" }, { "Slator Towing", -1428, -1350, "parca", "chop" },
        { "Vespucci Malikanesi", 497, 1214, "siginak ev", "coast" }, { "Goliath kenevir tesisi", -5342, -1170, "imalat", "weed" },
        { "Leonida Carrier Deposu", -2343, 691, "depo", "gun" }, { "Port Gellhorn dükkan arkası", -6340, 3287, "imalat", "weed" },
        { "Benzinlik laboratuvarı", -3379, 2820, "imalat", "meth" }, { "Chatfield Lojistik", 126, 360, "depo", "gun" },
        { "Mill Station Radar Üssü", -4947, -2552, "siginak depo", "gun" }, { "Kaçak hayvan deposu", -2457, -5994, "depo", "exotic" },
        { "Carter Mining Kayıkhanesi", -3894, 8605, "depo", "gun" }, { "Walker Çiftliği", -4714, 4154, "imalat", "weed" },
        { "Puro ithalat dükkanı", -1071, 1257, "depo", "cigar" }, { "Ocean Beach laboratuvarı", 1813, 597, "imalat", "meth" },
        { "Buddy's Auto Scrap", -2526, 610, "parca", "chop" }, { "Cash For Scrap Hurdalığı", -1969, -1929, "parca", "chop" },
        { "Emmanuel's Auto Body", -1126, 1266, "parca", "chop" }, { "Donnie's Auto Repair", -4954, -3460, "parca", "chop" },
        { "DJB Tersanesi", -1511, 155, "depo", "coast" }, { "Vanaro Nakliye Terminali", -1420, 590, "depo", "coast" },
        { "Velvet Palm Motel", -1153, -929, "ev", "coast" }, { "Paradise Motel", -3983, -3062, "ev", "king" },
        { "Big Day Motel", -2782, 4527, "ev", "final" }, { "Genesis Motel", -1571, 2836, "ev", "final" }, { "Watson Bay Motel", -5033, -3321, "ev", "moth" },
        { "Terk edilmiş benzinlik", -3275, -2937, "siginak imalat", "m7" }, { "Terk edilmiş kilise", -5509, 6867, "siginak", "gun" },
        { "Lombank Vice Beach", 1751, 1309, "banka", "rob" }, { "Lombank Ocean Beach", 1630, 37, "banka", "rob" },
        { "Leonida National Bank", -526, -293, "banka", "rob" }, { "Gibson Brothers Bank", -6935, 282, "banka", "rob" },
        { "Fleeca Bank", -2694, -6148, "banka", "rob" },
    }

    -- Oyuncuya yakin yerlerden biri. last: arka arkaya ayni yer gelmesin
    local function site_for(kind: string, x: number, y: number, last: any): any
        local near = {}
        for _, s in ipairs(SITES) do
            local d = math.sqrt((s[2] - x) ^ 2 + (s[3] - y) ^ 2)
            if s ~= last and d > 130 and d < 4500 and string.find(s[4], kind, 1, true) ~= nil then
                table.insert(near, { d = d, s = s })
            end
        end
        table.sort(near, function(a, b) return a.d < b.d end)
        return if #near > 0 then near[math.random(math.min(3, #near))].s else nil
    end

    local function stay(s: any)
        if K.now() >= s.act then
            s.act = K.now() + 25
            Task.stand(s.ped, 30000)
        end
    end
    local function models(c: any): { string }
        return K.usable(GANG[c.site[5]][2], D.PEDS.thug)
    end

    -- Biri polisi fark edince hepsi harekete gecer. soft: savasmak yerine kacan ya da teslim olan
    local function guard(c: any, range: number, crime: string, soft: number?): { [string]: any }
        return { armed = true, guilty = true, crime = crime, trigger = function(s, d)
            if d < range and not c.alarm then
                c.alarm = true
                say("Ekip lideri", pick({ "Bizi gördüler! Temas!", "Polis! Silahını bırak!", "Temas var, dağılın!" }))
            end
            if c.alarm and chance(0.45) then
                local r = math.random()
                if r < (soft or 0) * 0.5 then
                    Sub.surrender(s)
                elseif r < (soft or 0) then
                    Sub.flee(s)
                else
                    Sub.hostile(s)
                end
            else
                stay(s)
            end
        end }
    end
    local function crew(c: any, n: number, range: number, crime: string, soft: number?)
        for _ = 1, n do
            K.at(c, models(c), guard(c, range, crime, soft))
        end
    end
    local function leader(c: any, range: number, crime: string)
        local boss = GANG[c.site[5]][3]
        local o = guard(c, range, crime, 0.15)
        o.force_id = { wanted = pick(D.WANTED) }
        K.at(c, if boss ~= nil then K.usable({ boss }, models(c)) else models(c), o)
    end
    local function getaway(c: any, crime: string)
        K.driver(c, pick(D.FAST_CARS), { guilty = true, armed = true, crime = crime, will_flee = true, wait = true, trigger = function(s, d)
            if c.alarm or d < 45 then
                Sub.flee(s)
            else
                stay(s)
            end
        end }, 16, 0)
    end

    local CALLS = {
        { name = "Çete sığınağı baskını", site = "siginak", xp = 130, text = "%s üyeleri burada toplanmış. Lideri aranıyor, hepsi silahlı.", voice = "Çete üyeleri burada toplanmış. Lideri aranıyor, hepsi silahlı.", spawn = function(c)
            K.swat(c, 3)
            leader(c, 34, "suç örgütü yöneticiliği")
            crew(c, K.level() + 1, 34, "suç örgütü üyeliği", 0.15)
        end },
        { name = "Uyuşturucu imalathanesi", site = "imalat", xp = 120, text = "%s burada üretim yapıyor. Nöbetçiler silahlı, içeride işçiler var.", voice = "Burada üretim yapıyorlar. Nöbetçiler silahlı, içeride işçiler var.", spawn = function(c)
            K.swat(c, 3)
            crew(c, K.level(), 32, "uyuşturucu imalatı")
            for _ = 1, 2 do
                local o = guard(c, 16, "uyuşturucu imalatı", 1)
                o.armed, o.force_id = false, { illegal = "paketlenmiş uyuşturucu" }
                K.at(c, models(c), o)
            end
        end },
        { name = "Kaçak sevkiyat baskını", site = "depo", xp = 130, text = "%s bir sevkiyat yapıyor. Bir araç kaçmaya hazır bekliyor.", voice = "Silahlı bir sevkiyat var. Bir araç kaçmaya hazır bekliyor.", spawn = function(c)
            K.swat(c, 3)
            crew(c, K.level() + 1, 36, "silahlı kaçakçılık", 0.1)
            getaway(c, "silahlı kaçakçılık")
        end },
        { name = "Çalıntı araç atölyesi", site = "parca", xp = 100, text = "%s çalıntı araçları burada parçalıyor. Çevreyi sar.", voice = "Çalıntı araçları burada parçalıyorlar. Çevreyi sar.", spawn = function(c)
            K.swat(c, 2)
            crew(c, K.level() + 1, 28, "araç hırsızlığı şebekesi", 0.55)
            getaway(c, "araç hırsızlığı")
        end },
        { name = "Yüksek riskli yakalama", site = "ev", xp = 110, text = "%s bağlantılı aranan biri burada saklanıyor. Korumaları var.", voice = "Aranan biri burada saklanıyor. Korumaları var.", spawn = function(c)
            K.swat(c, 3)
            leader(c, 24, "tehlikeli firari")
            crew(c, math.max(1, K.level() - 1), 24, "suçluyu gizleme", 0.35)
        end },
        { name = "Rehine krizi", site = "ev", xp = 140, text = "Rehineler var. 15 metreden fazla yaklaşma, uzaktan pazarlık et.", spawn = function(c)
            K.swat(c, 2, 34)
            c.trust = 0
            local LINES = { "Geri durun yoksa kötü olur!", "Sadece buradan gitmek istiyorum!", "Tamam... belki konuşabiliriz.", "Ateş etmeyeceğinize söz verin!" }
            for _ = 1, math.random(1, 2) do
                K.at(c, models(c), { armed = true, guilty = true, crime = "rehin alma", trigger = function(s, d)
                    if c.alarm or d < 15 then
                        if not c.alarm then
                            c.alarm = true
                            say(s.id.name, "Yaklaşma demiştim!")
                        end
                        Sub.hostile(s)
                        return
                    end
                    stay(s)
                    if c.peace then
                        Sub.surrender(s)
                    elseif d < 45 and K.now() >= (c.talk_at or 0) then
                        c.talk_at = K.now() + 7
                        c.trust += 1
                        if c.trust <= #LINES then
                            say(s.id.name, LINES[c.trust])
                        elseif chance(0.75) then
                            c.peace = true
                        else
                            c.alarm = true
                        end
                    end
                end })
            end
            for _ = 1, 2 do
                K.at(c, D.PEDS.civil, { extra = true, role = "Rehine", talk = { "Çok korktum... teşekkür ederim.", "Bizi saatlerdir burada tutuyordu." }, trigger = stay })
            end
        end },
        { name = "Banka soygunu", site = "banka", xp = 140, text = "Sessiz alarm çaldı. Maskeli ve silahlı bir ekip görüldü.", spawn = function(c)
            K.swat(c, 3)
            crew(c, K.level() + 1, 42, "banka soygunu", 0.1)
            getaway(c, "banka soygunu")
            K.at(c, D.PEDS.civil, { extra = true, role = "Banka görevlisi", talk = { "Kasayı açtırdılar, sonra sizi gördüler!", "Kapıda bekleyen bir araba vardı." }, trigger = stay })
        end },
    }
    for _, def in ipairs(CALLS) do
        def.kind = "baskin"
    end
    -- Cagrinin ekranda gorunen aciklamasi
    local function describe(def: any, site: any): string
        return if string.find(def.text, "%%s") ~= nil then string.format(def.text, GANG[site[5]][1]) else def.text
    end
    K.describe = describe
    return CALLS, site_for
end
