-- Quetra FR: telsiz cagrilari
--
-- Her cagri { name, text, kind, xp, spawn(c) }. kind birim agirliklarini belirler
-- (trafik, siddet, asayis, dedektif). spawn icinde:
--   K.ped(c, modeller, secenekler, dx, dy)      yaya olusturur
--   K.driver(c, model, secenekler, dx, dy)      surucusuyle arac olusturur
-- Secenekler dogrudan supheli kaydina yazilir: trigger(s, d) her adimda calisir,
-- extra = true olan kisi (tanik, magdur) cagriyi acik tutmaz, talk satirlari sirayla
-- okunur, options(s) menuye satir ekler.

return function(K: any): { any }
    local D, Sub, Task, S = K.D, K.Sub, K.Task, K.S
    local say, note, chance, pick = K.say, K.note, K.chance, K.pick
    local THUG, CIVIL = D.PEDS.thug, D.PEDS.civil

    local function every(s: any, secs: number): boolean
        if K.now() >= s.act then
            s.act = K.now() + secs
            return true
        end
        return false
    end
    local function stroll(s: any)
        if every(s, 20) then
            Task.wander(s.ped)
        end
    end
    -- Bekler ama heykel gibi durmaz (vd_life). angry: ofkeli
    local function stay(s: any, d: number?, angry: boolean?)
        K.life.stay(s, d or 99, angry)
    end
    -- Ayni cagridaki baska biri.
    local function other(c: any, s: any): any
        for _, o in ipairs(c.subs) do
            if o ~= s and not o.extra and o.result == nil then
                return o
            end
        end
        return nil
    end
    local function driving(bolt_at: number?): (any, number) -> ()
        return function(s, d)
            if bolt_at ~= nil and d < bolt_at then
                Sub.flee(s)
            elseif every(s, 0.4) then -- onundeki araci zamaninda gorsun; surus emri yinelenmez
                local v = K.vehicle_of(s.ped)
                if v ~= nil then
                    K.cruise(s, v, s.pace or 22.0, s.flags or K.DRIVE_WILD)
                end
            end
        end
    end
    -- Silahli kisi: yaklasinca ates eder.
    local function gunman(range: number): { [string]: any }
        return { armed = true, guilty = true, crime = "silahlı saldırı", trigger = function(s, d)
            if d < range then
                Sub.hostile(s)
            else
                stay(s, d)
            end
        end }
    end
    local function witness(c: any, lines: { string }, dx: number, dy: number, done: ((any) -> ())?, models: any)
        K.ped(c, models or CIVIL, { extra = true, role = "Tanık", talk = lines, on_talk = done, trigger = stay }, dx, dy)
    end

    K.tools = { every = every, stay = stay, stroll = stroll, driving = driving, gunman = gunman, witness = witness } -- vd_calls2

    return {
        { name = "Silahlı şüpheli", text = "Görgü tanıkları silah gördü. Dikkatli yaklaş.", kind = "siddet", xp = 45, spawn = function(c)
            for i = 1, (if chance(0.4) then 2 else 1) do
                K.ped(c, THUG, gunman(32), i * 3, 0)
            end
        end },

        { name = "Silah sesleri", text = "Bölgeden silah sesleri geliyor. Kaynağı bilinmiyor.", kind = "siddet", xp = 50, spawn = function(c)
            if chance(0.3) then
                witness(c, { "Silah değildi memur bey, çocuklar havai fişek patlattı.", "Korkuttuysak kusura bakmayın." }, 0, 0, function()
                    c.done = true
                end)
                return
            end
            for i = 1, math.random(2, 3) do
                K.ped(c, THUG, gunman(40), i * 4 - 6, i * 2)
            end
        end },

        { name = "Memur yardım istiyor", text = "Bir memur ateş altında! Tüm birimler, kod 3!", kind = "siddet", xp = 70, spawn = function(c)
            K.officer(c, -8, 0)
            K.officer(c, -8, 3)
            for i = 1, math.random(2, 3) do
                local o = gunman(60)
                o.trigger = function(s, d) -- catisma oyuncu gelmeden baslamistir
                    s.foe = if c.cops ~= nil then c.cops[(i - 1) % #c.cops + 1] else nil
                    if s.foe ~= nil or d < 60 then
                        Sub.hostile(s)
                    else
                        stay(s, d)
                    end
                end
                K.ped(c, THUG, o, 10 + i, i * 3)
            end
        end },

        { name = "Silahlı soygun", text = "Dükkan soyuldu, şüpheliler araçla kaçıyor. Silahlılar.", kind = "siddet", xp = 80, spawn = function(c)
            K.driver(c, pick(D.FAST_CARS), { guilty = true, armed = true, crime = "silahlı soygun", will_flee = true,
                force_id = { illegal = "soygundan çalınan nakit" }, trigger = driving(70) }, 12, 0)
            -- geride kalan soyguncu yaya kacar; ates edilir ya da sikistirilirsa silahina davranir
            K.ped(c, THUG, { armed = true, guilty = true, grudge = true, crime = "silahlı soygun", trigger = function(s, d)
                if d < 70 then
                    Sub.flee(s)
                else
                    stay(s, d)
                end
            end }, 0, 4)
            witness(c, { "İçeri maskeyle girdiler, kasadaki her şeyi aldılar!", "Biri hâlâ buralarda, diğeri arabaya atladı!" }, -9, 0)
        end },

        { name = "Kavga ihbarı", text = "İki kişi sokakta kavga ediyor.", kind = "asayis", xp = 30, spawn = function(c)
            local function brawl(s: any, d: number)
                local o = other(c, s)
                if o ~= nil and o.state == "idle" then
                    if d < 140 then
                        K.squad.brawl(s, o)
                    end
                else -- kavga bitti: ofkeyle soylenir
                    stay(s, d, true)
                end
            end
            for i = 0, 1 do
                K.ped(c, if i == 0 then THUG else CIVIL, { guilty = i == 0, crime = "darp", valid = { public = true }, trigger = brawl }, i * 2.5, 0)
            end
            witness(c, { "Soldaki başlattı, öbürü kendini savunuyordu.", "Durduk yere yumruk attı adama." }, 7, 5)
        end },

        { name = "Aile içi tartışma", text = "Komşular bağrışma duymuş. Tarafları ayır ve dinle.", kind = "asayis", xp = 40, spawn = function(c)
            local violent = chance(0.4)
            local function settle(s: any): { any }
                if (c.heard or 0) < 2 then
                    return {}
                end
                return { { "Tarafları uzlaştır", function()
                    say("Sen", "Sakin olun, bunu konuşarak çözelim.")
                    if violent and chance(0.6) then
                        say(s.id.name, "Bana ne yapacağımı söyleyemezsin!")
                        Sub.hostile(s.aggressor or s)
                    else
                        say("Sen", "Bu akşam ayrı kalın, sakinleşince konuşursunuz.")
                        c.done = true
                    end
                end, 21 } }
            end
            local function heard()
                c.heard = (c.heard or 0) + 1
            end
            K.ped(c, CIVIL, { guilty = violent, crime = "aile içi şiddet", talk = if violent
                then { "Bu bizim aramızda, karışmayın!", "Biraz ittim o kadar. Abartıyor." }
                else { "Sadece yüksek sesle konuştuk, hepsi bu.", "Faturalar yüzünden tartışıyorduk." },
                on_talk = heard, options = settle, trigger = function(s, d) stay(s, d, not s.talked) end }, 0, 0)
            K.ped(c, CIVIL, { talk = if violent
                then { "Bana vurdu memur bey. İlk değil.", "Lütfen onu buradan götürün." }
                else { "Kimse kimseye dokunmadı, gerçekten.", "Komşular her şeye polis çağırıyor." },
                on_talk = heard, options = settle, trigger = function(s, d) stay(s, d, not s.talked) end }, 3, 0)
        end },

        { name = "Mülkten çıkmayan şahıs", text = "İşletme sahibi bir kişinin ayrılmayı reddettiğini bildirdi.", kind = "asayis", xp = 25, spawn = function(c)
            K.ped(c, D.PEDS.junkie, { crime = "haneye tecavüz", valid = { public = true },
                talk = { "Burası halka açık değil mi? Oturuyorum işte.", "Gidecek yerim yok." },
                options = function(s)
                    return { { "Ayrılmasını iste", function()
                        say("Sen", "Burayı hemen terk etmeni istiyorum.")
                        if s.asked then
                            say(s.id.name, "Dedim ya, gitmiyorum!")
                            return
                        end
                        s.asked = true
                        if chance(0.6) then
                            say(s.id.name, "Tamam tamam, gidiyorum.")
                            Sub.finish(s, "released")
                        else
                            s.guilty = true
                            Sub.offence(s, "ayrılmayı reddetme", true)
                            say(s.id.name, "Zorla çıkar o zaman!")
                        end
                    end, 20 } }
                end, trigger = stay }, 0, 0)
            witness(c, { "Üç saattir burada, müşterileri rahatsız ediyor.", "Defalarca çıkmasını söyledim." }, 5, 2)
        end },

        { name = "Mağaza hırsızı", text = "Güvenlik bir şüpheliyi tuttu, devriye bekleniyor.", kind = "asayis", xp = 25, spawn = function(c)
            local did = chance(0.8)
            K.ped(c, CIVIL, { guilty = did, crime = "mağaza hırsızlığı", valid = { theft = did },
                force_id = { illegal = if did then "etiketi üstünde kol saati" else false },
                talk = if did then { "Ödeyecektim, unutmuşum!" } else { "Fişim cebimde, bakın isterseniz." }, trigger = function(s, d)
                    if did and d < 9 and not s.decided then
                        s.decided = true
                        if chance(0.25) then
                            Sub.flee(s)
                            return
                        end
                    end
                    stay(s, d)
                end }, 0, 0)
            witness(c, { "Kameradan izledim, cebine bir şey attı.", "Üstünü ararsanız bulursunuz." }, 3, 1)
        end },

        { name = "Şüpheli şahıs", text = "Birinin park halindeki araçların kapılarını yokladığı bildirildi.", kind = "dedektif", xp = 25, spawn = function(c)
            local bad = chance(0.55)
            K.ped(c, THUG, {
                force_id = if bad then { wanted = pick(D.WANTED), illegal = "maymuncuk takımı" } else nil,
                trigger = function(s, d)
                    if bad and d < 14 and not s.decided then
                        s.decided = true
                        if chance(0.5) then
                            Sub.flee(s)
                            return
                        end
                    end
                    stroll(s)
                end,
            })
        end },

        { name = "Araca zarar verme", text = "Bir kişi park halindeki araca saldırıyor.", kind = "asayis", xp = 30, spawn = function(c)
            K.ped(c, THUG, { guilty = true, crime = "mala zarar verme", valid = { damage = true }, trigger = function(s, d)
                if d < 16 and not s.decided then
                    s.decided = true
                    if chance(0.45) then
                        Sub.flee(s)
                    elseif chance(0.3) then
                        Sub.hostile(s)
                    end
                else
                    stay(s, d)
                end
            end }, 2, 0)
            witness(c, { "Arabama tekme atıyordu, aynayı kırdı!", "Onu hiç tanımıyorum, deli gibi bağırıyordu." }, 9, 3)
        end },

        { name = "Kapkaç", text = "Hırsız yaya kaçıyor, mağdur olay yerinde.", kind = "asayis", xp = 35, spawn = function(c)
            K.ped(c, THUG, { force_id = { illegal = "mağdurun çantası" }, crime = "kapkaç", guilty = true, trigger = function(s, d)
                if d < 60 then
                    Sub.flee(s)
                end
            end }, 5, 0)
            witness(c, { "Çantamı aldı! Şu tarafa koştu!", "İçinde telefonum ve kartlarım vardı." }, -4, 0)
        end },

        { name = "Uyuşturucu satışı", text = "Muhbir bir alışveriş bildirdi. İki kişi görüldü.", kind = "dedektif", xp = 55, spawn = function(c)
            K.ped(c, THUG, { guilty = true, armed = chance(0.35), crime = "uyuşturucu ticareti",
                force_id = { illegal = "paketlenmiş uyuşturucu" }, trigger = function(s, d)
                    if d < 20 then
                        if s.armed and chance(0.5) then
                            Sub.hostile(s)
                        else
                            Sub.flee(s)
                        end
                    else
                        stay(s, d)
                    end
                end }, 0, 0)
            K.ped(c, D.PEDS.junkie, { crime = "uyuşturucu bulundurma", force_id = { illegal = if chance(0.7) then "küçük paket uyuşturucu" else false }, trigger = stay }, 1.5, 0)
        end },

        { name = "Aranan şahıs görüldü", text = "Yüz tanıma aranan biriyle eşleşti. Teyit et.", kind = "dedektif", xp = 45, spawn = function(c)
            local match = chance(0.75)
            K.ped(c, if match then THUG else CIVIL, { armed = match and chance(0.3),
                force_id = { wanted = if match then pick(D.WANTED) else nil }, trigger = function(s, d)
                    if match and d < 10 and not s.decided then
                        s.decided = true
                        if s.armed then
                            Sub.hostile(s)
                            return
                        elseif chance(0.6) then
                            Sub.flee(s)
                            return
                        end
                    end
                    stroll(s)
                end })
        end },

        { name = "Çalıntı araç", text = "Çalıntı araç bölgede görüldü. Takibe hazır ol.", kind = "trafik", xp = 50, spawn = function(c)
            K.driver(c, pick(D.FAST_CARS), {
                guilty = true, armed = chance(0.3), crime = "araç hırsızlığı", force_car = { stolen = true }, will_flee = true, trigger = driving(45),
            })
        end },

        { name = "Tehlikeli sürücü", text = "Zikzak çizen bir araç var. Durdur ve kontrol et.", kind = "trafik", xp = 30, spawn = function(c)
            K.driver(c, pick(D.CIVIL_CARS), {
                force_id = { alcohol = math.random(80, 240) / 100 }, force_car = { stolen = false },
                valid = { reckless = true }, calm = chance(0.75), trigger = driving(nil),
            })
        end },

        { name = "Sokak yarışı", text = "İki araç trafikte yarışıyor. En az birini durdur.", kind = "trafik", xp = 60, spawn = function(c)
            for i = 0, 1 do
                K.driver(c, D.FAST_CARS[i + 1], {
                    guilty = true, crime = "yasadışı yarış", pace = 27.0, force_car = { stolen = false }, valid = { reckless = true, speed = true },
                    will_flee = chance(0.6), optional = true, trigger = driving(35),
                }, i * 9, 0)
            end
        end },

        { name = "Trafik kazası", text = "İki araç çarpışmış. Yaralı olabilir.", kind = "trafik", xp = 45, spawn = function(c)
            local drunk = math.random(3) -- 3: ikisi de ayik
            local hurt = if chance(0.5) then (if drunk == 1 then 2 else 1) else nil -- yaralanan surucu
            local function wrap(s: any): { any }
                if (c.heard or 0) < 2 then
                    return {}
                end
                return { { "Kaza tutanağını kapat", function()
                    if hurt and not c.medic then
                        note("Önce yaralı için ambulans çağır (Telsiz menüsü)")
                        return
                    end
                    say("Sen", "Tutanak tamam, sigortalarınıza iletilecek.")
                    c.done = true
                end, 22 } }
            end
            for i = 1, 2 do
                K.driver(c, D.CIVIL_CARS[i], { parked = true, force_id = { alcohol = if drunk == i then 1.4 else 0 }, force_car = { stolen = false },
                    valid = { reckless = drunk == i }, hurt = hurt == i,
                    talk = if drunk == i then { "Birden önüme çıktı... galiba.", "Ben iyiyim, siz ona bakın." }
                        elseif hurt == i then { "Kırmızıda geçti ve bana çarptı!", "Boynum çok ağrıyor, ambulans lazım." }
                        elseif hurt then { "Bir anda fren yaptı, duramadım.", "Ben iyiyim, siz ona bakın." }
                        else { "Bir anda fren yaptı, duramadım.", "Kimsede bir şey yok, sadece tampon." },
                    on_talk = function()
                        c.heard = (c.heard or 0) + 1
                    end, options = wrap, trigger = stay }, i * 6, 0)
            end
        end },

        { name = "Yolda kalan araç", text = "Bir araç trafiği aksatıyor. Sürücüye yardım et.", kind = "trafik", xp = 20, spawn = function(c)
            K.driver(c, pick(D.CIVIL_CARS), { parked = true, force_id = { alcohol = 0 }, force_car = { stolen = false },
                talk = { "Motor birden sustu, bir türlü çalışmıyor.", "Çekici çağırabilir misiniz?" }, trigger = stay, options = function(s)
                    return { { "Aracı çalıştırmayı dene", function()
                        if s.tried then
                            note("Motor çalışmıyor, çekici çağır")
                            return
                        end
                        s.tried = true
                        say("Sen", "Kontağı bir daha çevir bakalım.")
                        if chance(0.4) then
                            say(s.id.name, "Çalıştı! Çok teşekkür ederim memur bey!")
                            c.done = true
                        else
                            note("Olmadı. Telsizden çekici çağır.")
                        end
                    end, 23 } }
                end }, 0, 0)
        end },

        { name = "Kayıp yaşlı", text = "Ailesi, bilinci bulanık bir yakınını arıyor.", kind = "asayis", xp = 30, spawn = function(c)
            K.ped(c, D.PEDS.old, { force_id = { wanted = false, illegal = false }, talk = { "Burası... burası benim sokağım değil mi?", "Kızım beni alacaktı. Adını... hatırlayamadım." },
                options = function(s)
                    if not s.talked then
                        return {}
                    end
                    return { { "Ailesine haber ver", function()
                        say("Sen", "Merkez, kayıp yaşlıyı buldum. Ailesine haber verin.")
                        say("Merkez", "Ailesi yolda, birkaç dakikaya orada olur.")
                        c.done = true
                    end, 24 } }
                end, trigger = stroll })
        end },

        { name = "Sarhoş şahıs", text = "Sarhoş biri çevreyi rahatsız ediyor.", kind = "asayis", xp = 20, spawn = function(c)
            K.ped(c, CIVIL, {
                force_id = { alcohol = math.random(160, 280) / 100 }, valid = { public = true }, crime = "aşırı alkol ve taşkınlık", guilty = true,
                talk = { "Ben... ben gayet iyiyim memur bey.", "Siz de bir tane için, benden!" },
                trigger = function(s, d)
                    if d < 5 and not s.decided then
                        s.decided = true
                        if chance(0.3) then
                            say(s.id.name, "Bana kimse karışamaz!")
                            Sub.hostile(s)
                            return
                        end
                    end
                    stroll(s)
                end,
            })
        end },
    }
end
