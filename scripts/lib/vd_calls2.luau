-- Quetra FR: telsiz cagrilari, ikinci grup
--
-- Yazim kurallari vd_calls ile ayni. Cogu cagrinin birden fazla sonu var: ayni anons
-- her seferinde baska bir olaya cikabilir. Yardimcilar vd_calls'tan gelir (K.tools).
-- Ses listesini cikaran program satir satir okur: say("Sen", ...) kendi satirinda durmali.

return function(K: any): { any }
    local D, Sub, Task = K.D, K.Sub, K.Task
    local say, note, chance, pick = K.say, K.note, K.chance, K.pick
    local U = K.tools
    local every, stay, stroll, driving, gunman, witness = U.every, U.stay, U.stroll, U.driving, U.gunman, U.witness
    local THUG, CIVIL = D.PEDS.thug, D.PEDS.civil
    local CLEAN = { wanted = false, illegal = false, alcohol = 0 }
    local NEED_MEDIC = "Önce ambulans çağır (Telsiz menüsü)"

    -- Yaklasinca bir kez karar verir: kacar, saldirir ya da bekler.
    local function nerves(range: number, flee: number, fight: number, walk: boolean?): (any, number) -> ()
        return function(s, d)
            if d < range and not s.decided then
                s.decided = true
                local r = math.random()
                if r < flee then
                    Sub.flee(s)
                    return
                elseif r < flee + fight then
                    Sub.hostile(s)
                    return
                end
            end
            if walk then
                stroll(s)
            else
                stay(s, d)
            end
        end
    end
    -- Sopali saldirgan: sopa elinde bekler, yaklasana yurur. Konusulursa biraz sakin kalir.
    local function clubber(s: any, d: number)
        K.squad.club(s)
        local hp = K.health(s.ped)
        local hurt = s.hp ~= nil and hp < s.hp - 0.01
        s.hp = hp
        if hurt then
            Sub.hostile(s)
            return
        end
        s.near = if d < 16 then (s.near or 0) + 0.2 else 0
        if s.near > 1.2 and K.now() > (s.judge_at or 0) then
            s.judge_at = K.now() + 5
            local r = math.random()
            if not s.warned_us then -- once bagirir, sonra ustune gelir
                s.warned_us = true
                s.judge_at = K.now() + 2.5
                say(s.id.name, "Geri çekil, seni uyarıyorum!")
            elseif r < (if s.talked then 0.3 else 0.75) then
                Sub.hostile(s)
                return
            elseif r > 0.94 then
                Sub.flee(s)
                return
            end
        end
        stay(s, d, true)
    end
    -- Kisi dinlendikten sonra cikan satirlar.
    local function once_heard(rows: (any) -> { any }): (any) -> { any }
        return function(s)
            return if s.talked then rows(s) else {}
        end
    end
    local function count(c: any): () -> ()
        return function()
            c.heard = (c.heard or 0) + 1
        end
    end
    -- Reddeden kisi suclu duruma duser; ikinci reddedisinde saldirabilir.
    local function refuse(s: any, crime: string)
        s.guilty = true
        s.valid.public = true
        Sub.offence(s, crime, true)
        if s.asked and chance(0.35) then
            Sub.hostile(s)
        end
        s.asked = true
    end

    return {
        -- Trafik -------------------------------------------------------------------------------
        { name = "Vur-kaç", text = "Bir araç yayaya çarpıp kaçtı. Yaralı olay yerinde.", kind = "trafik", xp = 60, spawn = function(c)
            K.driver(c, pick(D.CIVIL_CARS), { guilty = true, crime = "vur-kaç", force_id = { alcohol = if chance(0.5) then 1.6 else 0 },
                force_car = { stolen = false }, valid = { reckless = true }, will_flee = chance(0.7), pace = 24.0, trigger = driving(35) }, 26, 0)
            K.ped(c, CIVIL, { extra = true, hurt = true, role = "Yaralı", force_id = CLEAN, trigger = stay,
                talk = { "Bacağım... bana çarptı ve hiç durmadı.", "Ön farı kırıldı, çok hızlı gidiyordu." } }, -5, 0)
            witness(c, { "Yavaşlamadı bile, doğruca devam etti!", "Şu yöne kaçtı, yakalayın onu!" }, -8, 2)
        end },

        { name = "Direksiyonda uyuyan sürücü", text = "Yolda duran bir araçta sürücü hareketsiz. Durumunu kontrol et.", kind = "trafik", xp = 35, spawn = function(c)
            local r = math.random()
            local o: { [string]: any } = { parked = true, force_car = { stolen = false }, trigger = stay }
            if r < 0.4 then
                o.guilty, o.crime, o.valid = true, "alkollü araç kullanma", { reckless = true }
                o.force_id = { alcohol = math.random(130, 230) / 100 }
                o.talk = { "Hı? Ne oldu? Neredeyim ben?", "Sadece gözlerimi dinlendiriyordum." }
            elseif r < 0.7 then
                o.hurt, o.force_id = true, CLEAN
                o.talk = { "Başım dönüyor, sanırım şekerim düştü.", "Ellerim titriyor, hiç iyi değilim." }
            else
                o.force_id = CLEAN
                o.talk = { "Affedersiniz, iki vardiya üst üste çalıştım.", "Bir an gözlerim kapanmış." }
                o.options = once_heard(function()
                    return { { "Dinlenmeye gönder", function()
                        say("Sen", "Bu halde araç kullanma. Kenarda dinlen, sonra evine git.")
                        c.done = true
                    end, 20 } }
                end)
            end
            K.driver(c, pick(D.CIVIL_CARS), o, 0, 0)
        end },

        { name = "Çalıntı polis aracı", text = "Bir devriye aracı çalındı. Tepe lambaları açık, hızla uzaklaşıyor.", kind = "trafik", xp = 75, spawn = function(c)
            local car = pick({ D.CARS.stanier, D.CARS.buffalo, D.CARS.granger })
            K.driver(c, car[2], { guilty = true, armed = chance(0.4), crime = "polis aracı çalma", force_car = { stolen = true }, paint = car,
                will_flee = true, pace = 28.0, trigger = driving(60) }, 14, 0)
            K.officer(c, -7, 0)
            witness(c, { "Memur bana yardım ederken arabasına atladı!", "Sireni bile açtı, inanamıyorum!" }, -9, 2)
        end },

        { name = "Taksi ücreti kavgası", text = "Taksici ve yolcusu ücret yüzünden tartışıyor.", kind = "trafik", xp = 25, spawn = function(c)
            local cheat = chance(0.5) -- yolcu odemek istemiyor; yoksa sofor fazla istiyor
            local function rows(s: any): { any }
                if (c.heard or 0) < 2 then
                    return {}
                end
                return { { "Ücret konusunda uzlaştır", function()
                    say("Sen", "Taksimetrede yazan ücret ödenecek, fazlası değil.")
                    if cheat and chance(0.4) then
                        say(s.id.name, "Tek kuruş bile vermem!")
                        Sub.flee(c.rider or s)
                    else
                        say(s.id.name, "Peki, uzatmayalım artık.")
                        c.done = true
                    end
                end, 21 } }
            end
            K.ped(c, CIVIL, { role = "Taksici", force_id = CLEAN, on_talk = count(c), options = rows, trigger = stay,
                talk = if cheat then { "Yirmi dakika sürdüm, parasını vermiyor!", "Taksimetre ortada, bakabilirsiniz." }
                    else { "Yol uzundu, ben de biraz fazla istedim.", "Gece tarifesi diye bir şey var." } }, 0, 0)
            K.ped(c, CIVIL, { role = "Yolcu", guilty = cheat, crime = "ücret ödememe", valid = { theft = cheat }, on_talk = count(c), options = rows,
                force_id = { wanted = false, illegal = false }, trigger = function(s, d)
                    c.rider = s
                    stay(s, d)
                end, talk = if cheat then { "Bilerek uzun yoldan gitti, ödemem!", "Cüzdanım da yanımda değil zaten." }
                    else { "Taksimetrede yazanın iki katını istiyor!", "Doğru ücreti hemen öderim." } }, 2.5, 0)
        end },

        { name = "Şüpheli park halindeki araç", text = "Saatlerdir bekleyen bir araç var. İçindekini kontrol et.", kind = "dedektif", xp = 35, spawn = function(c)
            local bad = chance(0.55)
            K.driver(c, pick(D.CIVIL_CARS), { wait = true, walkup = true, guilty = bad, crime = "hırsızlık hazırlığı", armed = bad and chance(0.25),
                force_id = if bad then { illegal = "maymuncuk takımı", wanted = if chance(0.4) then pick(D.WANTED) else nil } else CLEAN,
                force_car = { stolen = bad and chance(0.4) }, calm = not bad, will_flee = bad and chance(0.4),
                talk = if bad then { "Arkadaşımı bekliyorum, bu da mı suç?", "Hayır, hangi arkadaş olduğunu söylemem." }
                    else { "Kayboldum memur bey, telefonumun şarjı bitti.", "Otelimi bulmaya çalışıyorum." },
                trigger = nerves(12, if bad then 0.35 else 0, 0) }, 0, 0)
        end },

        { name = "Yolda yürüyen şahıs", text = "Bir kişi trafiğin ortasında yürüyor. Kaza olmadan müdahale et.", kind = "trafik", xp = 30, spawn = function(c)
            local r = math.random()
            local high, stuck = r < 0.35, r > 0.65
            K.ped(c, if high then D.PEDS.junkie else CIVIL, {
                guilty = r <= 0.65, crime = "trafiği tehlikeye atma", valid = { public = true },
                force_id = if stuck then CLEAN elseif high then { drugs = true } else { alcohol = math.random(150, 260) / 100 },
                talk = if stuck then { "Arabam ileride kaldı, benzin arıyorum.", "Kaldırım yoktu, mecbur kaldım." }
                    elseif high then { "Arabalar benimle konuşuyor, duyuyor musun?", "Onları ben durdurabilirim!" }
                    else { "Yol benim yolum memur bey!", "Eve gidiyorum, ev... şu taraftaydı." },
                options = once_heard(function(s)
                    return { { "Yoldan çekilmesini iste", function()
                        say("Sen", "Burası çok tehlikeli, hemen kaldırıma geç.")
                        if stuck or chance(0.55) then
                            say(s.id.name, "Haklısınız, hemen çekiliyorum.")
                            c.done = true
                        else
                            say(s.id.name, "Kimse bana ne yapacağımı söyleyemez!")
                            refuse(s, "trafiği tehlikeye atma")
                        end
                    end, 20 } }
                end), trigger = nerves(5, 0, if high then 0.3 else 0, true) }, 0, 0)
        end },

        { name = "Trafik durdurmaya destek", text = "Bir memur durdurduğu araç için destek istiyor.", kind = "trafik", xp = 40, spawn = function(c)
            local bad = chance(0.65)
            K.officer(c, -7, 0)
            K.driver(c, pick(D.CIVIL_CARS), { wait = true, walkup = true, armed = bad and chance(0.35), force_car = { stolen = false },
                force_id = if bad then { wanted = pick(D.WANTED) } else CLEAN, calm = not bad,
                talk = if bad then { "Neden ikinci bir ekip geldi?", "Bakın, benim acilen gitmem lazım." }
                    else { "Memur bey, ben sadece işime gidiyordum.", "Belgelerimin hepsi yanımda." },
                trigger = function(s, d)
                    if bad and d < 22 and not s.decided then
                        s.decided = true
                        local r = math.random()
                        if r < 0.45 then
                            Sub.flee(s)
                            return
                        elseif r < 0.65 then
                            Sub.order_out(s)
                            s.next_state = "hostile"
                            return
                        end
                    end
                    stay(s, d)
                end }, 0, 0)
        end },

        -- Siddet -------------------------------------------------------------------------------
        { name = "Sopalı şahıs", text = "Bir kişi elinde sopayla çevredekileri tehdit ediyor.", kind = "siddet", xp = 45, spawn = function(c)
            K.ped(c, if chance(0.5) then D.PEDS.junkie else THUG, { club = true, guilty = true, crime = "silahla tehdit",
                talk = { "Kimse bana yaklaşmasın!", "Hepiniz bana karşısınız, biliyorum!" },
                options = function(s)
                    return { { "Sopayı bırakmasını iste", function()
                        say("Sen", "Sopayı yere bırak ve benimle konuş.")
                        if chance(if s.talked then 0.75 else 0.35) then
                            Sub.surrender(s)
                        else
                            say(s.id.name, "Geri çekil, seni uyarıyorum!")
                            Sub.hostile(s)
                        end
                    end, 21 } }
                end, trigger = clubber }, 0, 0)
            witness(c, { "Durup dururken bağırmaya başladı!", "Sopayla bir arabanın camını kırdı!" }, 12, 3)
        end },

        { name = "Çete çatışması", text = "İki çete sokakta çatışıyor. Destek almadan yaklaşma.", kind = "siddet", xp = 90, spawn = function(c)
            local SIDES = {
                K.usable({ "g_m_m_m7mara_00", "g_m_m_m7mara_01" }, THUG),
                K.usable({ "g_m_m_san4san_00", "g_m_m_san4san_grd_00" }, THUG),
            }
            local function rival(s: any): any -- en yakin karsi taraf
                local best, best_d = nil, math.huge
                for _, o in ipairs(c.subs) do
                    if o.side ~= nil and o.side ~= s.side and o.result == nil then
                        local d = K.gap(s.ped, o.ped)
                        if best == nil or d < best_d then
                            best, best_d = o, d
                        end
                    end
                end
                return best
            end
            for i = 0, 5 + K.level() do
                local side = i % 2 + 1
                K.ped(c, SIDES[side], { side = side, clash = true, armed = true, guilty = true, crime = "silahlı çatışma", trigger = function(s, d)
                    local o = rival(s)
                    if d < 32 or (o == nil and d < 60) then
                        Sub.hostile(s)
                    elseif o ~= nil and d < 110 then
                        s.clash_at = s.clash_at or K.now()
                        local ready = K.arm(s) -- once silah ele gelir, sonra catisma baslar
                        if (ready or K.now() - s.clash_at > 6) and (every(s, 7) or (ready and not s.shooting)) then
                            s.shooting = ready
                            Task.fight(s.ped, o.ped)
                        end
                    elseif o == nil then
                        stay(s, d)
                    end
                end }, if side == 1 then -9 - i else 9 + i, i % 3 - 1)
            end
        end },

        { name = "Araç gaspı", text = "Silahlı bir kişi sürücüyü indirip aracı aldı.", kind = "siddet", xp = 70, spawn = function(c)
            K.driver(c, pick(D.FAST_CARS), { guilty = true, armed = true, crime = "araç gaspı", force_car = { stolen = true }, will_flee = true,
                pace = 26.0, trigger = driving(55) }, 18, 0)
            witness(c, { "Silahı kafama dayadı ve arabamı aldı!", "Arabada telefonum da kaldı!" }, -4, 0)
        end },

        { name = "Adam kaçırma", text = "Bir kişi zorla araca bindirildi. Araçtaki rehineye dikkat et.", kind = "siddet", xp = 95, spawn = function(c)
            K.driver(c, pick(D.CIVIL_CARS), { guilty = true, armed = chance(0.5), crime = "adam kaçırma", will_flee = true, pace = 24.0, force_car = { stolen = chance(0.5) },
                hostage = { role = "Kaçırılan kişi", talk = { "Teşekkür ederim, beni öldüreceğini söyledi!", "Beni otoparkta zorla arabaya bindirdi." } },
                trigger = driving(45) }, 14, 0)
            witness(c, { "Kolundan tutup arabaya itti, çığlık atıyordu!", "Lütfen çabuk olun, uzaklaşmasınlar!" }, -8, 0)
        end },

        { name = "Firari mahkum", text = "Nakil sırasında bir mahkum kaçtı. Yakınlarda saklanıyor olabilir.", kind = "siddet", xp = 65, spawn = function(c)
            K.officer(c, -8, 0)
            K.ped(c, THUG, { guilty = true, crime = "cezaevinden kaçma", armed = chance(0.3), force_id = { wanted = "şartlı tahliye ihlali" },
                trigger = nerves(28, 0.75, 0.25) }, 16, 2)
            witness(c, { "Memuru itip kaçtı, şu tarafa gitti!", "Üstünü değiştirmeye çalışıyordu." }, -6, 2)
        end },

        -- Asayis -------------------------------------------------------------------------------
        { name = "Gürültülü parti", text = "Komşular yüksek müzikten şikayetçi. Ev sahibiyle konuş.", kind = "asayis", xp = 25, spawn = function(c)
            local rude = chance(0.4)
            K.ped(c, CIVIL, { role = "Ev sahibi", valid = { public = true }, crime = "kamu düzenini bozma", force_id = { alcohol = 0.6, wanted = false },
                talk = { "Bu gece doğum günüm, biraz eğleniyoruz.", "Müzik o kadar da yüksek değil bence." },
                options = once_heard(function(s)
                    return { { "Müziği kapatmasını iste", function()
                        say("Sen", "Komşular uyuyamıyor. Müziği kapat ve partiyi bitir.")
                        if rude and chance(0.7) then
                            say(s.id.name, "Kendi evimde istediğimi yaparım!")
                            refuse(s, "kamu düzenini bozma")
                        else
                            say(s.id.name, "Tamam, hemen kapatıyorum. Özür dilerim.")
                            c.done = true
                        end
                    end, 21 } }
                end), trigger = stay }, 0, 0)
            K.ped(c, CIVIL, { extra = true, role = "Misafir", force_id = { alcohol = 1.4 }, talk = { "Parti yeni başladı, siz de katılın!" }, trigger = stay }, 3, 1)
            K.ped(c, CIVIL, { extra = true, role = "Komşu", talk = { "Saat kaç oldu, çocuğum hâlâ uyuyamadı!" }, trigger = stay }, -9, 1)
        end },

        { name = "Hesabı ödemeyen müşteri", text = "Restoran, hesabı ödemeyen bir müşteri bildirdi.", kind = "asayis", xp = 25, spawn = function(c)
            local did = chance(0.7)
            K.ped(c, CIVIL, { guilty = did, crime = "hesabı ödememe", valid = { theft = did }, force_id = { wanted = false, illegal = false },
                talk = if did then { "Yemek soğuktu, neden ödeyeyim?", "Beni zorla tutamazsınız!" }
                    else { "Kartım çalışmadı, nakit çekmeye gidiyordum.", "Ödemeyeceğim demedim ki!" },
                options = once_heard(function(s)
                    return { { "Hesabı ödemesini iste", function()
                        say("Sen", "Hesabı şimdi öde, bu iş burada kapansın.")
                        if not did or chance(0.5) then
                            say(s.id.name, "Peki, ödüyorum. Büyütmeyelim.")
                            c.done = true
                        else
                            say(s.id.name, "Hayır, o paraya değmezdi!")
                            refuse(s, "hesabı ödememe")
                        end
                    end, 21 } }
                end), trigger = nerves(9, if did then 0.3 else 0, 0) }, 0, 0)
            witness(c, { "Üç tabak yedi, sonra kapıya yürüdü!", "Hesabı götürdüğümde bana bağırdı." }, 4, 1)
        end },

        { name = "Sağlık kontrolü", text = "Birinden günlerdir haber alınamıyor. Yakınları endişeli.", kind = "asayis", xp = 35, spawn = function(c)
            local r = math.random()
            if r < 0.25 then -- cok gec
                K.body(c, D.PEDS.old, 0, 0)
                K.ped(c, CIVIL, { role = "Komşu", force_id = CLEAN, trigger = stay,
                    talk = { "Kapıyı açmayınca merak ettim, sonra onu gördüm.", "Çok yaşlıydı, yalnız yaşıyordu." },
                    options = once_heard(function()
                        return { { "Olay yerini ekiplere devret", function()
                            if not c.medic then
                                note(NEED_MEDIC)
                                return
                            end
                            say("Sen", "Merkez, olay yeri güvende. Ekiplere devrediyorum.")
                            c.done = true
                        end, 22 } }
                    end) }, 4, 1)
            elseif r < 0.6 then
                K.ped(c, D.PEDS.old, { hurt = true, force_id = CLEAN, trigger = stay,
                    talk = { "Göğsüm sıkışıyor, telefona uzanamadım.", "İki gündür kimse gelmedi." } }, 0, 0)
            else
                K.ped(c, D.PEDS.old, { force_id = CLEAN, trigger = stay, talk = { "Telefonum bozuldu, hepsi bu evladım.", "Oğlum hemen polisi mi aramış?" },
                    options = once_heard(function()
                        return { { "Ailesine haber ver", function()
                            say("Sen", "Merkez, kişi iyi durumda. Ailesine haber verin.")
                            say("Merkez", "Anlaşıldı, ailesine bilgi veriyoruz.")
                            c.done = true
                        end, 24 } }
                    end) }, 0, 0)
            end
        end },

        { name = "İzinsiz sokak satıcısı", text = "Esnaf, kaldırımda izinsiz satış yapıldığını bildirdi.", kind = "asayis", xp = 25, spawn = function(c)
            local r = math.random()
            local crook = r < 0.35
            K.ped(c, CIVIL, { role = "Satıcı", guilty = crook, crime = "kaçak mal satışı", valid = { public = r < 0.7 },
                force_id = { wanted = false, illegal = if crook then "kaçak sigara" else false },
                talk = { "Ekmek parası memur bey, kimseye zararım yok.", "İstediğinizi seçin, size indirim yaparım." },
                options = once_heard(function(s)
                    return { { "İzin belgesine bak", function()
                        say("Sen", "Satış izin belgeni göster lütfen.")
                        if r >= 0.7 then
                            say(s.id.name, "Buyurun, belediyeden yeni aldım.")
                            c.done = true
                        elseif s.shown then
                            note("Belgesi yok. Ceza yazabilir ya da üstünü arayabilirsin.")
                        else
                            s.shown = true
                            say(s.id.name, "Belge mi? Şey, evde unutmuşum.")
                        end
                    end } }
                end), trigger = nerves(8, if crook then 0.35 else 0, 0) }, 0, 0)
        end },

        { name = "Israrlı takip", text = "Bir kişi takip edildiğini söylüyor. Şüpheli hâlâ yakında.", kind = "asayis", xp = 35, spawn = function(c)
            K.ped(c, THUG, { crime = "ısrarlı takip", valid = { public = true },
                talk = { "Sadece konuşmak istiyorum, hepsi bu.", "Sokakta yürümek yasak mı?" },
                options = once_heard(function(s)
                    return { { "Uzak durmasını iste", function()
                        say("Sen", "Ondan uzak duracaksın. Bir daha yaklaşma.")
                        if chance(0.55) then
                            say(s.id.name, "Tamam, bir daha görmeyecek beni.")
                            c.done = true
                        else
                            say(s.id.name, "Bizim aramıza giremezsin!")
                            refuse(s, "ısrarlı takip")
                        end
                    end, 20 } }
                end), trigger = nerves(10, 0.3, 0.1) }, 10, 0)
            witness(c, { "Üç gündür her yerde karşıma çıkıyor.", "Lütfen onu benden uzak tutun." }, -4, 0, nil, D.PEDS.civil)
        end },

        -- Dedektif ----------------------------------------------------------------------------
        { name = "Ev hırsızlığı", text = "Birinin pencereden eve girmeye çalıştığı görüldü.", kind = "dedektif", xp = 45, spawn = function(c)
            if chance(0.3) then -- kapida kalan ev sahibi
                K.ped(c, CIVIL, { force_id = CLEAN, trigger = stay, talk = { "Burası benim evim, anahtarı içeride unuttum!", "İsterseniz adresimi kontrol edin." },
                    options = once_heard(function()
                        return { { "Adresini doğrulat", function()
                            say("Sen", "Merkez, bir adres kaydı doğrulatmak istiyorum.")
                            say("Merkez", "Kayıt doğru, ev o kişiye ait.")
                            c.done = true
                        end } }
                    end) }, 0, 0)
                return
            end
            for i = 1, if chance(0.35) then 2 else 1 do
                K.ped(c, THUG, { guilty = true, armed = chance(0.25), crime = "ev hırsızlığı", force_id = { illegal = "çalıntı mücevher" },
                    trigger = nerves(20, 0.65, 0.2) }, i * 4, 0)
            end
            witness(c, { "Camın kırıldığını duydum, içeride biri vardı!", "Ev sahipleri tatilde, orada kimse olmamalı." }, -9, 1)
        end },

        { name = "ATM başında şüpheli", text = "Bir kişi bankamatikle uzun süredir uğraşıyor.", kind = "dedektif", xp = 40, spawn = function(c)
            local bad = chance(0.65)
            K.ped(c, if bad then THUG else CIVIL, { guilty = bad, crime = "kart kopyalama", force_id = if bad then { illegal = "kart kopyalama cihazı" } else CLEAN,
                talk = if bad then { "Kartım sıkıştı, onu çıkarmaya çalışıyorum.", "Hangi banka mı? Şey, hatırlamıyorum." }
                    else { "Ben teknisyenim, makineyi onarıyorum.", "İş emrim burada, bakabilirsiniz." },
                options = once_heard(function(s)
                    return { { "Bankaya doğrulat", function()
                        say("Sen", "Merkez, bankada kayıtlı bir teknisyen var mı?")
                        if bad then
                            say("Merkez", "Olumsuz, banka kimseyi göndermemiş.")
                            Sub.offence(s, "kart kopyalama", true)
                        else
                            say("Merkez", "Olumlu, banka bir teknisyen göndermiş.")
                            c.done = true
                        end
                    end } }
                end), trigger = nerves(11, if bad then 0.45 else 0, 0) }, 0, 0)
        end },

        { name = "Cinayet soruşturması", text = "Bir ceset bulundu. Çevredekileri dinle, çelişkiyi yakala.", kind = "dedektif", xp = 85, spawn = function(c)
            K.body(c, CIVIL, 0, 0)
            local first = chance(0.5)
            for i = 1, 2 do
                local killer = first == (i == 1)
                K.ped(c, if chance(0.5) then CIVIL else THUG, { guilty = killer, crime = "cinayet",
                    force_id = if killer then { illegal = "kanlı bıçak", wanted = false } else CLEAN,
                    talk = if killer then { "Ben yeni geldim, hiçbir şey görmedim.", "Bıçağı kim yapmıştır bilmiyorum. Yani, bıçaksa tabii." }
                        else { "Bir bağırış duydum, geldiğimde yerdeydi.", "Yanımdaki kişi benden önce buradaydı." },
                    trigger = nerves(5, if killer then 0.25 else 0, 0) }, i * 5 - 2, 1)
            end
            K.officer(c, -6, 0)
        end },

        { name = "Yaşlı dolandırıcılığı", text = "Yaşlı birinden para istendi. Dolandırıcı hâlâ orada.", kind = "dedektif", xp = 40, spawn = function(c)
            K.ped(c, THUG, { guilty = true, crime = "dolandırıcılık", force_id = { illegal = "sahte belgeler" },
                talk = { "Ben sigorta temsilcisiyim, her şey yasal.", "Kartvizitim mi? Az önce bitti." }, trigger = nerves(9, 0.4, 0) }, 3, 0)
            K.ped(c, D.PEDS.old, { extra = true, role = "Mağdur", force_id = CLEAN, trigger = stay,
                talk = { "Hesabım tehlikedeymiş, parayı ona vermeliymişim.", "Oğlum olmasa az kalsın veriyordum." } }, -2, 0)
        end },

        { name = "Muhbirle buluşma", text = "Bir muhbir bilgi vermek istiyor. Onu dinle.", kind = "dedektif", xp = 65, spawn = function(c)
            K.ped(c, D.PEDS.junkie, { role = "Muhbir", force_id = { wanted = false, illegal = false }, trigger = stay,
                talk = { "Beni burada görmesinler, hızlı konuşacağım.", "Aradığın satıcı hemen ileride, yanında mal var." },
                on_talk = function(s)
                    if s.told then
                        return
                    end
                    s.told = true
                    if chance(0.4) then
                        K.driver(c, pick(D.FAST_CARS), { guilty = true, armed = chance(0.4), crime = "uyuşturucu ticareti", will_flee = true, wait = true,
                            force_id = { illegal = "paketlenmiş uyuşturucu" }, trigger = nerves(24, 0.7, 0) }, 48, 0)
                    else
                        K.ped(c, THUG, { guilty = true, armed = chance(0.4), crime = "uyuşturucu ticareti",
                            force_id = { illegal = "paketlenmiş uyuşturucu" }, trigger = nerves(18, 0.5, 0.3) }, 42, 0)
                    end
                    note("Satıcı haritada kırmızı işaretli", "Muhbir", "radio")
                    Sub.finish(s, "released")
                end }, 0, 0)
        end },
    }
end
