-- Quetra FR: olay yerindeki memurlar (destek, ozel harekat, ortak, K-9 egitmeni)
--
-- Tehlike varken silah elde durur, silahli supheliye ates edilir, silahsiz olan kovalanip
-- yakalanir; ortalik sakinken supheliyi cevreleyip beklerler. Catisma emri oyunda kendiliginden
-- dusebildigi icin bir kez verilip birakilmaz: catismayan memura yeniden verilir.

return function(K: any): any
    local nat, S, P, Task = K.nat, K.S, K.P, K.Task
    local M: { [string]: any } = { told = 0 }

    local PISTOL, TASER, CARBINE, NAKED = 0x5875B5DC, 0xF591E1D5, 0x298D4E30, 0x5595784F
    local ALWAYS_FIGHT, FIGHT_ARMED, ENDLESS_CLIPS = 7, 23, 107 -- oyunun catisma ozellikleri
    local CAUGHT = { cuffing = true, cuffed = true, follow = true, boarding = true, in_car = true, convoy = true }

    -- Silah -------------------------------------------------------------------------------

    local function held(ped: any): number
        local out = buffer.create(16)
        nat("WEAPON::GET_CURRENT_PED_WEAPON", "h,buf,i32,b->b", ped, out, 0, false)
        local w = buffer.readu32(out, 0)
        return if w == 0 then NAKED else w
    end
    local function has(ped: any, w: number): boolean
        return nat("WEAPON::HAS_PED_GOT_WEAPON", "h,u32,i32,b->b", ped, w, 0, false) == true
    end
    local function hold(o: any, w: number)
        o.tries = (o.tries or 0) + 1
        nat("WEAPON::SET_CURRENT_PED_WEAPON", "h,u32,b,i32,b,b,i32->", o.ped, w, true, 0, false, false, if o.tries % 2 == 1 then 4 else 0)
        o.drawn = true
    end
    -- lethal: tabanca ya da karabina; degilse sok tabancasi. Verilen silah birkac kare sonra gelir.
    local function draw(o: any, lethal: boolean)
        local now = K.now()
        if now < (o.gun_at or 0) then
            return
        end
        o.gun_at = now + 0.8
        local want = if not lethal then TASER elseif has(o.ped, CARBINE) then CARBINE else PISTOL
        local cur = held(o.ped)
        if cur == want or (lethal and cur ~= NAKED and cur ~= TASER) then
            o.tries = 0
            return
        elseif has(o.ped, want) then
            hold(o, want)
            return
        end
        o.asked = (o.asked or 0) + 1
        if o.asked <= 3 then
            nat("VISE::_GIVE_ITEM_TO_PED", "h,u32,i32->i32", o.ped, want, 1)
        end
        local best = nat("WEAPON::GET_BEST_PED_WEAPON", "h,b,b->u32", o.ped, false, true)
        if lethal and type(best) == "number" and best ~= 0 and best ~= NAKED and has(o.ped, best) then
            hold(o, best)
        end
    end
    local function lower(o: any)
        if o.drawn then
            o.drawn, o.tries, o.asked = nil, 0, 0
            nat("WEAPON::SET_CURRENT_PED_WEAPON", "h,u32,b,i32,b,b,i32->", o.ped, NAKED, false, 0, false, false, 4)
        end
    end

    -- Catisma -----------------------------------------------------------------------------

    local function train(o: any)
        if o.trained then
            return
        end
        o.trained = true
        for _, a in ipairs({ ALWAYS_FIGHT, FIGHT_ARMED, ENDLESS_CLIPS }) do
            nat("PED::SET_PED_COMBAT_ATTRIBUTES", "h,i32,b->", o.ped, a, true)
        end
        nat("PED::SET_PED_COMBAT_ABILITY", "h,i32->", o.ped, 2)
        nat("PED::SET_PED_COMBAT_MOVEMENT", "h,i32->", o.ped, 2) -- ilerler
        nat("PED::SET_PED_ACCURACY", "h,i32->", o.ped, 45)
        nat("WEAPON::_SET_PED_INFINITE_AMMO_ALL", "h,b->", o.ped, true)
    end
    -- Yumruk yumruga kavga. Kendi saatini kullanir: bekleme hareketleri s.act'i 25 saniye tutuyordu.
    function M.brawl(s: any, o: any)
        local now = K.now()
        if now < (s.brawl_at or 0) then
            return
        end
        s.brawl_at = now + 2
        if not s.brawler then
            s.brawler = true
            nat("PED::SET_PED_COMBAT_ATTRIBUTES", "h,i32,b->", s.ped, ALWAYS_FIGHT, true)
            nat("PED::SET_PED_COMBAT_ATTRIBUTES", "h,i32,b->", s.ped, FIGHT_ARMED, true)
            nat("PED::SET_PED_COMBAT_ABILITY", "h,i32->", s.ped, 1)
            nat("PED::SET_PED_COMBAT_MOVEMENT", "h,i32->", s.ped, 2)
        elseif nat("PED::IS_PED_IN_COMBAT", "h,h->b", s.ped, o.ped) == true and (K.gap(s.ped, o.ped) < 3 or now - (s.brawl_from or now) < 8) then
            return
        end
        s.brawl_from = now
        Task.clear(s.ped)
        Task.fight(s.ped, o.ped)
    end
    -- Sopali kisi: sopa eline gelir. Oyunda verilemeyen sopa yerine siradaki denenir.
    local CLUBS = { 0x29E48687, 0xA856495A, 0x2EDAFB4B, 0x304358ED } -- beyzbol sopasi, aluminyum sopa, boru, cop
    function M.club(s: any): boolean
        local now = K.now()
        local o = s.arms
        if o == nil or o.ped ~= s.ped then
            o = { ped = s.ped, pick = 1 }
            s.arms = o
            for _, a in ipairs({ ALWAYS_FIGHT, FIGHT_ARMED }) do
                nat("PED::SET_PED_COMBAT_ATTRIBUTES", "h,i32,b->", s.ped, a, true)
            end
            nat("PED::SET_PED_COMBAT_ABILITY", "h,i32->", s.ped, 1)
            nat("PED::SET_PED_COMBAT_MOVEMENT", "h,i32->", s.ped, 2)
        end
        if now < (o.gun_at or 0) or K.vehicle_of(s.ped) ~= nil then
            return o.ready == true
        end
        o.gun_at = now + 0.8
        local want = CLUBS[o.pick]
        o.ready = held(s.ped) == want
        if o.ready then
            o.tries = 0
            if not M.told_club then
                M.told_club = true
                vise.log(string.format("quetra_fr: sopa elde: %08X", want))
            end
        elseif has(s.ped, want) then
            hold(o, want)
        else
            o.asked = (o.asked or 0) + 1
            if o.asked % 4 == 0 and o.pick < #CLUBS then
                vise.log(string.format("quetra_fr: sopa verilemedi: %08X", want))
                o.pick += 1
                want = CLUBS[o.pick]
            end
            if o.asked <= 16 then
                nat("VISE::_GIVE_ITEM_TO_PED", "h,u32,i32->i32", s.ped, want, 1)
            end
        end
        return o.ready == true
    end
    -- Teslim olan sopayi birakir
    function M.drop_club(s: any)
        if s.arms ~= nil and s.club then
            s.arms.drawn = true
            lower(s.arms)
            s.club_down = true
        end
    end
    -- Silahli suphelinin silahi eline gelir ve onunla catisir. Silah eldeyse true.
    local AIM = { 14, 22, 32 } -- isabet, zorluga gore
    function M.suspect(s: any, level: number): boolean
        local o = s.arms
        if o == nil or o.ped ~= s.ped then
            o = { ped = s.ped }
            s.arms = o
            for _, a in ipairs({ ALWAYS_FIGHT, FIGHT_ARMED, ENDLESS_CLIPS }) do
                nat("PED::SET_PED_COMBAT_ATTRIBUTES", "h,i32,b->", s.ped, a, true)
            end
            nat("PED::SET_PED_COMBAT_ABILITY", "h,i32->", s.ped, 1)
            nat("PED::SET_PED_COMBAT_MOVEMENT", "h,i32->", s.ped, 1)
            nat("PED::SET_PED_ACCURACY", "h,i32->", s.ped, AIM[level] or 22)
        end
        if K.vehicle_of(s.ped) == nil then
            draw(o, true)
        end
        if K.now() >= (o.look_at or 0) then
            o.look_at = K.now() + 0.4
            local w = held(s.ped)
            o.ready = w ~= NAKED and w ~= TASER
        end
        return o.ready == true
    end
    local function calm_down(o: any)
        if o.fighting ~= nil then
            o.fighting, o.orders = nil, 0
            Task.block(o.ped, true)
            Task.clear(o.ped)
        end
    end
    local function fight(o: any, s: any)
        local now = K.now()
        s.shot_at = now
        if o.fighting ~= s then
            o.fighting, o.orders, o.order_at = s, 0, 0
        end
        if now < o.order_at then
            return
        end
        local on = nat("PED::IS_PED_IN_COMBAT", "h,h->b", o.ped, s.ped) == true
        if o.orders > 0 and M.told < 6 then
            M.told += 1
            vise.log(string.format("quetra_fr: destek memuru: catisma %s, silah %08X, emir %d", if on then "suruyor" else "yok", held(o.ped), o.orders))
        end
        o.order_at = now + 3
        if on then
            o.orders = math.max(1, o.orders)
            return
        end
        o.orders += 1
        if o.orders == 3 then -- iki emir tutmadi: memur kendi tepkisini de verebilsin
            Task.block(o.ped, false)
        end
        Task.fight(o.ped, s.ped)
    end

    -- Kime bakiyor -------------------------------------------------------------------------

    -- En yakin saldirgan ya da yaya kacan; ayni kisiye yigilmazlar.
    local function job_for(o: any): (any, number)
        local best, best_d, best_score = nil, 90, math.huge
        for _, s in ipairs(S.subs) do
            if (s.state == "hostile" or s.state == "fleeing") and s.falling == nil and K.vehicle_of(s.ped) == nil then
                local d = K.gap(o.ped, s.ped)
                if d < 90 then
                    local score = d + (if s.state == "hostile" then 0 else 25)
                    for _, p in ipairs(S.officers) do
                        score += if p ~= o and p.job == s then 12 else 0
                    end
                    if score < best_score then
                        best, best_d, best_score = s, d, score
                    end
                end
            end
        end
        return best, best_d
    end
    -- Basinda beklenecek supheli
    local function suspect_near(o: any): any
        local best, best_d = nil, 40
        for _, s in ipairs(S.subs) do
            if not s.extra and not CAUGHT[s.state] and (s.state == "hands" or s.state == "stopped" or s.state == "talk") then
                local d = K.gap(o.ped, s.ped)
                if d < best_d then
                    best, best_d = s, d
                end
            end
        end
        return best
    end
    -- Ortada silah var mi: baskin ya da siddet ihbari, silahli supheli
    local function danger(): boolean
        local c = S.callout
        local hot = c ~= nil and c.state == "active" and (c.def.kind == "baskin" or c.def.kind == "siddet")
        for _, s in ipairs(S.subs) do
            if not s.extra and not CAUGHT[s.state] and (hot or s.state == "hostile" or (s.state == "hands" and (s.gun or s.ran))) and K.dist_to(s.ped) < 120 then
                return true
            end
        end
        return false
    end

    -- Her tur --------------------------------------------------------------------------------

    -- Ayni yere giderken emir yinelenmez; her yeni emir memuru duraksatiyordu.
    local function move(o: any, to: any, near: number, pace: number)
        local now = K.now()
        if o.to ~= to or o.pace ~= pace or now >= (o.to_at or 0) or K.speed(o.ped) < 0.5 then
            o.to, o.pace, o.to_at = to, pace, now + 5
            Task.go_to(o.ped, to, near, pace)
        end
    end
    local function idle(o: any, i: number, s: any)
        if s ~= nil then -- supheliye kosar, cevreler, yuzu ona donuk bekler
            local d = K.gap(o.ped, s.ped)
            if d > 6.5 + i % 3 * 0.8 then
                move(o, s.ped, 3.6 + i % 3 * 0.8, if d > 9 then 3.0 else 1.5)
                o.faced = nil
            elseif o.faced ~= s or K.now() > (o.face_at or 0) then
                o.faced, o.face_at = s, K.now() + 6
                K.face(o.ped, s.ped)
            end
        elseif o.partner then
            K.Partner.follow(o)
        elseif o.post ~= nil and S.callout == o.post and K.dist_to(o.ped) > 30 then
            return -- olay yerindeki memur oyuncu gelene kadar yerinde kalir
        elseif K.dist_to(o.ped) > 11 then
            move(o, P.ped, 4.5 + i % 4, if K.dist_to(o.ped) > 14 then 3.0 else 1.5)
        end
    end

    function M.tick()
        local now, hot = K.now(), nil
        for i = #S.officers, 1, -1 do
            local o = S.officers[i]
            local f = o.fighting
            if o.safe and (K.dist_to(o.ped) < 45 or S.callout ~= o.post or now - o.since > 240) then
                o.safe = nil
                nat("ENTITY::SET_ENTITY_INVINCIBLE", "h,b->", o.ped, false)
            end
            if f ~= nil and (f.result ~= nil or f.falling ~= nil or f.state ~= "hostile") then
                o.act = 0 -- teslim oldu ya da dustu: ates hemen kesilir
            end
            if not K.alive(o.ped) then
                table.remove(S.officers, i)
                if K.exists(o.ped) then
                    K.release(o.ped)
                end
                if o.partner then
                    K.say("Merkez", "Ortağın düştü! Ambulans çağır!")
                end
            elseif now >= o.act then
                o.act = now + 1
                if hot == nil then
                    hot = danger()
                end
                local job, job_d = job_for(o)
                o.job = job
                if job ~= nil and K.vehicle_of(o.ped) ~= nil then
                    if P.veh == nil or K.speed(P.veh) < 2 then
                        Task.leave_car(o.ped)
                    end
                    o.act = now + 2.5
                elseif job ~= nil then
                    o.since, o.faced = now, nil
                    train(o)
                    if job.state == "hostile" and job.armed then
                        draw(o, true)
                        fight(o, job)
                    else
                        calm_down(o)
                        draw(o, hot and job.gun == true)
                        if now >= (o.run_at or 0) then
                            o.run_at = now + 2.5
                            Task.go_to(o.ped, job.ped, 1.0, 3.0)
                        end
                        if job_d < 3.5 and K.chance(0.35) then
                            K.surrender(job)
                        end
                    end
                elseif not o.partner and (o.off or (now - o.since > 90 and (S.callout == nil or S.callout.state == "offered"))) then
                    calm_down(o)
                    lower(o)
                    table.remove(S.officers, i)
                    if not K.go_back(o) then -- geldigi araca biner; araci yoksa yuruyup gider
                        K.Partner.send_off(o.ped)
                    end
                    if not o.off and now >= (S.told_off or 0) then
                        S.told_off = now + 20
                        K.note("Destek ekibi işini bitirdi, bölgeden ayrılıyor", "Destek", "radio")
                    end
                else
                    calm_down(o)
                    if K.vehicle_of(o.ped) == nil then
                        if hot then
                            draw(o, true)
                        else
                            lower(o)
                        end
                    end
                    if now >= (o.walk_at or 0) then
                        o.walk_at = now + 1
                        idle(o, i, if o.stay or (o.partner and P.veh ~= nil) then nil else suspect_near(o))
                    end
                end
            end
        end
    end
    return M
end
