-- Quetra FR: kisilerle ve ortaklarla sohbet
--
-- Cevaplari yandaki QUETRA_TELSIZ programindaki yapay zeka verir (bu bilgisayarda calisir).
-- N basilinca karsidaki kisinin bilgileri kayit dosyasina ("sohbet") yazilir; program sozu
-- dinler ve su numaralardan birini bildirir (vd_mic):
--   30: dusunuyor   29: cevap hazir   digerleri: bilinen bir komut
-- Cevabin yazisi vise.menu.poll_cmd ile okunur, sesi quetra_fr_ses/canli klasorundedir.

return function(K: any): any
    local nat, S, P, Sub, Task, Voice, D = K.nat, K.S, K.P, K.Sub, K.Task, K.Voice, K.D
    local M: { [string]: any } = { no = 0, on = false, THINKING = 30, ANSWER = 29 }
    local REACH, STAY = 7, 25 -- metre; son sozden sonra kac saniye bekler

    -- Yayanin tipi model adindan: a_<cins>_<yas>_aa_<tur>_<giyim>_<..>_<varlik>_00. Ozetler azar azar hesaplanir.
    local KINDS = {
        zengin = "sugardaddy bigshot golfer entrepreneurbohemianrefined artbuyer corporate boatowner yachtwear wealthymansion wealthyoldmoney daywearelegant daywearcountryclubelegant daywearcountryclubcasual rydemepremiumdriver plasticsurgery touristhigh touristglamrefined localrefined",
        turist = "tourist touristinternational touristdaywear touristglam touristsnowbird touristgeneral touristhipster touristeuro touristvacationshopping genpopsnowbird vicecityphony",
        sokak = "hiphop streetwear hypebeast townersstreet genpoptowners rising streetartist skatewear basketball",
        suclu = "criminalcity criminalcitycrime criminalinnercity criminalrural criminalscammer",
        evsiz = "vagrant vagrantshirtless homelesseccentric homelessbeachbum junkie tweaker unstablepop unstablecity unstablerural genpopshabby",
        plaj = "beachpop touristbeachpop localbeachpop touristbeachrefined touristbeachwear nudist retireebeachlocal watersportslocals",
        spor = "activewear activeweartennis fitness genpopfitness cyclist mountainbiker yoga activewearmature",
        kirsal = "genpoprural genpoppoorrural genpopcountryrural genpoppatriots trailerpark trailerparkcity mudpark urbanredneck partyredneck swampfolk gladesmen ruralhippie fishing genpopfishing genpopfishingrural",
        emekli = "retiree retireeparty genpopretireecasual genpopruralretiree",
        parti = "nightlife localnightlife raver eccentricraver touristsexy localsexy promotergirl",
    }
    local LOOKS = { "casual_mixed_mid", "mixed_mixed_mid", "swim_mixed_mid", "mixed_mixed_high", "mixed_mixed_low", "sport_mixed_mid", "casual_mixed_low",
        "nightlife_mixed_mid", "swim_mixed_high", "casual_mixed_high", "formal_mixed_high", "sexy_mixed_mid", "beachpop_mixed_high" }
    local kinds: { [string]: string } = {}
    -- VISE'da coroutine yok: her karede bir adin yarisi (39 ozet) hesaplanir.
    local WHO = { "m_x", "f_x", "m_o", "f_o", "m_y", "f_y" }
    local names: { any } = {}
    for kind, list in pairs(KINDS) do
        for name in string.gmatch(list, "%a+") do
            table.insert(names, { name, kind, 1 })
            table.insert(names, { name, kind, 4 })
        end
    end
    local learned = 0
    if not K.ai then
        pcall(vise.storage.remove, "sohbet")
    end
    local function learn()
        learned += 1
        local job = names[learned]
        for i = job[3], job[3] + 2 do
            for _, look in ipairs(LOOKS) do
                kinds[string.upper(tostring(vise.mm3_64(string.format("a_%s_aa_%s_%s_00", WHO[i], job[1], look))))] = job[2]
            end
        end
    end
    local function kind_of(ped: any): string?
        local model = nat("ENTITY::GET_ENTITY_MODEL", "h->u64", ped)
        return if model ~= nil then kinds[string.upper(tostring(model))] else nil
    end

    -- Karsidaki kisi: { ped, s = supheli kaydi, o = ortak }. Isi olan kisi once gelir.
    local function find(): any
        local s = K.Contact.facing(REACH + 2, true)
        if s ~= nil and (s.state == "fleeing" or s.state == "hostile") then
            s = nil
        end
        local best, best_v = nil, math.huge
        for _, o in ipairs(K.Partner.list()) do
            if K.alive(o.ped) then
                local d = K.dist_to(o.ped)
                if P.veh ~= nil then
                    if K.vehicle_of(o.ped) == P.veh and best == nil then
                        best, best_v = o, 0
                    end
                elseif d < REACH then
                    local x, y = K.pos(o.ped)
                    local c = if d < 0.5 then 1 else ((x - P.x) * P.fx + (y - P.y) * P.fy) / d
                    local v = d * (if c > 0.8 then 1 else 1.8)
                    if c > 0.5 and v < best_v then
                        best, best_v = o, v
                    end
                end
            end
        end
        if s ~= nil and (best == nil or K.dist_to(s.ped) * 0.6 < best_v) then
            return { ped = s.ped, s = s }
        elseif best ~= nil then
            return { ped = best.ped, o = best }
        elseif P.veh ~= nil then
            return nil
        end
        local h = K.ped_ahead()
        if h ~= nil and K.dist_to(h) < REACH and not K.is_cop(h) then
            return { ped = h }
        end
        return nil
    end

    local function face(ped: any)
        if K.vehicle_of(ped) == nil then
            nat("TASK::TASK_TURN_PED_TO_FACE_COORD", "h,v3,i32->", ped, P.x, P.y, P.z, 1500)
            K.after(1.6, function()
                if M.held == ped and K.alive(ped) then
                    Task.stand(ped, (STAY + 10) * 1000)
                end
            end)
        end
    end

    -- Sokaktaki kisi sohbet bitince yoluna gider.
    local function part()
        local w = M.held
        M.held = nil
        if w ~= nil and Sub.find(w) == nil and not K.is_ours(w) then
            K.let_go(w, nil)
        end
    end
    local function stop_for(t: any)
        if M.held ~= nil and M.held ~= t.ped then
            part()
        end
        if t.s == nil and t.o == nil and M.held == nil then
            K.claim(t.ped)
            Task.block(t.ped, true)
            Task.clear(t.ped)
            M.held = t.ped
            face(t.ped)
        elseif t.o ~= nil and P.veh == nil and not t.o.fighting then
            face(t.ped)
        end
        M.until_at = K.now() + STAY
    end

    -- Suphelinin bildikleri ve sakladiklari: cevaplari olayla uyussun.
    local function facts(t: any, out: any)
        local s = t.s
        out.durum = s.state
        out.rol = s.role
        out.anlat = s.talk
        out.gergin = s.id.nervous == true
        out.suc = if s.guilty and s.crime ~= nil then s.crime elseif s.id.wanted ~= nil then s.id.wanted else nil
        out.esya = s.id.illegal
        out.sarhos = s.id.alcohol > 0.5
        local c = S.callout
        if c ~= nil and c.state ~= "offered" and c.def ~= nil and c.subs ~= nil and table.find(c.subs, s) ~= nil then
            out.cagri = c.def.name .. ". " .. (c.def.text or "")
        end
    end

    -- N basildi: kime soylendigi program icin yazilir.
    function M.begin()
        local t = find()
        M.target = t
        if not K.ai then
            return -- yalniz bilinen komutlar ve hazir sesler
        end
        M.no += 1
        local out: { [string]: any } = { no = M.no, dil = Voice.lang or "tr", kim = "yok" }
        if t ~= nil then
            local id = K.identity(t.ped)
            local voice = K.voice_of(id.name, t.ped)
            out.kim = if t.o ~= nil then "ortak" elseif t.s ~= nil then "kisi" else "yaya"
            -- tutamac ikili veridir; kayit dosyasi boyle yazi kabul etmez
            out.id = string.gsub(tostring(t.ped), ".", function(b) return string.format("%02x", string.byte(b)) end)
            out.ad, out.meslek, out.dogum = id.name, id.job, id.born
            out.ses, out.kadin = voice, voice == "k" or voice == "l" or voice == "p"
            out.tip = kind_of(t.ped)
            out.oyuncu_kadin = nat("PED::IS_PED_MALE", "h->b", P.ped) == false
            out.yer, out.saat, out.arac = K.area_name(P.x, P.y), K.clock(), P.veh ~= nil
            if t.s ~= nil then
                facts(t, out)
            elseif t.o ~= nil then
                out.birim = t.o.kind
                local c = S.callout
                if c ~= nil and c.state ~= "offered" and c.def ~= nil then
                    out.cagri = c.def.name
                end
            end
            if M.on then
                stop_for(t)
            end
        end
        local ok, err = pcall(vise.storage.set, "sohbet", out)
        if (not ok or err == false) and not M.unsaved then
            M.unsaved = true
            vise.log("quetra_fr: sohbet bilgisi yazilamadi: " .. tostring(err))
        elseif ok and not M.saved then
            M.saved = true
            vise.log("quetra_fr: sohbet bilgisi yazildi: " .. out.kim)
        end
    end

    local function thinking()
        M.on = true
        local t = M.target
        if t ~= nil and K.alive(t.ped) then
            stop_for(t)
            M.dots = K.show({ who = K.identity(t.ped).name, text = "..." }, 25)
        end
    end
    local function undot()
        if M.dots ~= nil then
            M.dots.secs = 0
            M.dots = nil
        end
    end

    local function answer()
        undot()
        local t = M.target
        local ok, raw = pcall(function() return (vise :: any).menu.poll_cmd() end)
        local text, file, more = nil, nil, false
        if ok and type(raw) == "string" and string.find(raw, '"menu_id":"quetra_fr"', 1, true) ~= nil and string.match(raw, '"no":(%d+)') == tostring(M.no) then
            text = string.match(raw, '"text":"([^"]*)"')
            file = string.match(raw, '"file":"([%w_]+)"')
            more = string.find(raw, '"more":1', 1, true) ~= nil
        end
        if not M.told then
            M.told = true
            vise.log("quetra_fr: sohbet cevabi " .. (if text ~= nil then "alindi" else "okunamadi: " .. tostring(ok) .. " " .. string.sub(tostring(raw), 1, 120)))
        end
        if t == nil or text == nil or not K.alive(t.ped) then
            return
        end
        M.until_at = K.now() + STAY + #text * 0.06
        if t.o == nil and Sub.find(t.ped) == nil and M.held ~= t.ped then
            return -- bu arada gitti
        end
        K.say(K.identity(t.ped).name, text, nil, { ped = t.ped, v = if file == nil then false elseif more then { "@" .. file, "@" .. file .. "_b" } else { "@" .. file } })
    end

    -- Ortaga soylenen komut
    local function to_partner(o: any, code: number): boolean
        if code == 8 or code == 9 then
            o.stay = code == 9
            Task.clear(o.ped)
            K.say(K.identity(o.ped).name, if o.stay then "Tamam, burada bekliyorum." else "Tamam, arkandayım.", nil, { ped = o.ped })
        elseif code == 11 then
            K.Partner.dismiss(o)
        else
            return false
        end
        return true
    end

    function M.command(code: number)
        if code == M.THINKING then
            thinking()
            return
        elseif code == M.ANSWER then
            answer()
            return
        end
        undot()
        local t = M.target
        if t ~= nil and t.o ~= nil and t.o.partner then
            if not to_partner(t.o, code) then
                K.note("Bunu ortağından isteyemezsin", "Konuşma")
            end
            return
        end
        K.Orders.command(code)
        if M.held ~= nil and Sub.find(M.held) ~= nil then
            M.held = nil -- artik supheli kaydi yonetiyor
        end
    end
    function M.unknown()
        undot()
        local t = M.target
        if t ~= nil and t.s == nil and K.alive(t.ped) then
            K.say(K.identity(t.ped).name, K.pick(D.SAY.what), nil, { ped = t.ped })
        else
            K.Orders.unknown()
        end
    end

    function M.tick()
        if K.ai and learned < #names then
            learn()
        end
        local w = M.held
        if w ~= nil then
            if Sub.find(w) ~= nil then
                M.held = nil
            elseif not K.alive(w) or K.now() > M.until_at or K.dist_to(w) > 14 then
                part()
            end
        end
    end
    function M.stop()
        undot()
        part()
        M.target = nil
    end
    return M
end
