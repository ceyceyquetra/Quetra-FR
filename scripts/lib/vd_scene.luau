-- Quetra FR: olay yeri
--
-- Trafigi durdurma ve yavaslatma, duba / fisek / bariyer, ceset inceleme, ilk yardim, bos
-- arac kontrolu ve el radari. M tusu bu sayfayi acar.

return function(K: any): any
    local nat, exists, pos, P, S = K.nat, K.exists, K.pos, K.P, K.S
    local Task, Props, Motion = K.Task, K.Props, K.Motion
    local say, note, chance = K.say, K.note, K.chance
    local M: { [string]: any } = { zone = nil, props = {}, jobs = {}, seen = {}, tried = {}, gun = nil }

    -- Trafik ------------------------------------------------------------------------------

    local RANGE, LEAVE, LONGEST = 45, 130, 420 -- metre, metre, saniye

    local function flat(ax: number, ay: number, bx: number, by: number): number
        return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)
    end
    -- Surucuye her zaman bir gorev birakilir: gorevsiz kalan surucu oyunu bozuyor.
    local function go_on(veh: any, drv: any)
        if K.alive(drv) and K.vehicle_of(drv) == veh and K.subject(drv) == nil and not K.is_ours(drv) then
            Task.drive(drv, veh, 13.0, K.NORMAL)
        end
    end
    -- Araci yerinde tutar. Fren gorevi sik yenilenince surucu her seferinde bir an gaza
    -- basiyordu; oyunun kendi durdurma komutu araci birakilana kadar kipirdatmaz.
    local HOLD = 30 -- saniye
    local function hold(v: any, h: any, now: number)
        local kmh = K.speed(v) * 3.6
        if h.halt == nil then
            h.halt, h.since = now + HOLD - 8, now
            nat("VEHICLE::BRING_VEHICLE_TO_HALT", "h,f32,i32,b,b->", v, math.clamp(kmh * kmh / 250 + 1.5, 2, 16), HOLD, false, false)
            Task.brake(h.drv, v, LONGEST * 1000)
        elseif now >= h.halt or (kmh > 2 and now - h.since > 6 and nat("VEHICLE::IS_VEHICLE_BEING_BROUGHT_TO_HALT", "h->b", v) ~= true) then
            h.halt, h.since = now + HOLD - 8, now
            nat("VEHICLE::BRING_VEHICLE_TO_HALT", "h,f32,i32,b,b->", v, 2.0, HOLD, false, false)
        end
    end
    local function let_go(v: any, h: any)
        if h.halt ~= nil then
            h.halt = nil
            if exists(v) then
                nat("VEHICLE::STOP_BRINGING_VEHICLE_TO_HALT", "h->", v)
            end
        end
    end
    local function reopen()
        local z = M.zone
        M.zone = nil
        if z ~= nil then
            K.Map.unring(z.ring)
            for veh, h in pairs(z.held) do
                let_go(veh, h)
                go_on(veh, h.drv)
            end
        end
    end

    -- mode: "stop", "slow" ya da nil (ac)
    function M.traffic(mode: string?)
        if mode == nil then
            if M.zone == nil then
                say("Merkez", "Trafik zaten açık.")
                return
            end
            reopen()
            say("Merkez", "Anlaşıldı, trafik normale döndü.")
            return
        end
        local z = M.zone
        if z == nil then
            z = { held = {} }
            M.zone = z
        end
        z.x, z.y, z.z, z.mode, z.since, z.act = P.x, P.y, P.z, mode, K.now(), 0
        K.Map.unring(z.ring)
        z.ring = K.Map.ring(z.x, z.y, z.z, RANGE, if mode == "stop" then "halka_dur" else "halka_yavas")
        for v, h in pairs(z.held) do
            h.told = nil
            if mode == "slow" then
                let_go(v, h)
            end
        end
        if P.veh == nil then
            Motion.play(P.ped, Motion.HALT, 2.4)
        end
        say("Merkez", if mode == "stop" then "Anlaşıldı, bulunduğun yerde trafik durduruluyor." else "Anlaşıldı, bulunduğun yerde trafik yavaşlatılıyor.")
    end
    -- Alt + M
    function M.toggle_traffic()
        if M.zone ~= nil then
            say("Sen", "Merkez, trafiği açın.")
            M.traffic(nil)
        else
            say("Sen", "Merkez, trafiği durduruyorum.")
            M.traffic("stop")
        end
    end

    local function tick_traffic(now: number)
        local z = M.zone
        if z == nil or now < z.act then
            return
        end
        z.act = now + 0.6
        if flat(P.x, P.y, z.x, z.y) > LEAVE or now - z.since > LONGEST then
            reopen()
            note("Olay yerinden uzaklaştın, trafik açıldı", "Trafik", "radio")
            return
        end
        for _, v in ipairs(K.vehicles_around()) do
            if z.held[v] == nil and v ~= P.veh and v ~= S.patrol then
                local x, y, vz = pos(v)
                if x ~= nil and math.abs(vz - z.z) < 6 and flat(x, y, z.x, z.y) < RANGE then
                    local drv = K.seat_ped(v, -1)
                    if drv ~= nil and K.subject(drv) == nil and not K.is_ours(drv) and not K.is_cop(drv) then
                        z.held[v] = { drv = drv }
                    end
                end
            end
        end
        for v, h in pairs(z.held) do
            local x, y = pos(v)
            if x == nil or not K.alive(h.drv) or K.vehicle_of(h.drv) ~= v or K.subject(h.drv) ~= nil then
                z.held[v] = nil -- gitti, indi ya da biz durdurduk
                let_go(v, h)
            elseif flat(x, y, z.x, z.y) > RANGE + 12 then
                z.held[v] = nil
                let_go(v, h)
                go_on(v, h.drv)
            elseif z.mode == "stop" then
                hold(v, h, now)
            elseif h.told ~= "slow" then
                h.told = "slow"
                Task.drive(h.drv, v, 5.0, K.NORMAL)
            end
        end
    end

    -- Duba, fisek, bariyer -------------------------------------------------------------------

    local KINDS = {
        { "Duba koy", { "prop_am_roadcone_01a", "prop_am_roadcone_light_01a", "prop_am_roadcone_02a" }, 1.6, true },
        { "İşaret fişeği yak", { "prop_am_ped_flare_01a" }, 1.4, false },
        { "Bariyer koy", { "prop_am_trafficbarricade_01a", "prop_am_trafficbarricade_02a", "prop_am_barrier_metal_01a" }, 2.4, true },
    }
    local MOST = 24

    function M.put(kind: any)
        if P.veh ~= nil then
            note("Önce araçtan in")
            return
        elseif #M.props + #M.jobs >= MOST then
            note("Daha fazla koyamazsın, önce birkaçını topla", "Olay yeri", "bad")
            return
        end
        local model = Props.model(kind[2])
        if model == nil then
            note("Bu malzeme oyunda bulunamadı", "Olay yeri", "bad")
            return
        end
        local x, y = P.x + P.fx * kind[3], P.y + P.fy * kind[3]
        local z = K.ground_at(x, y, P.z)
        if z == nil or math.abs(z - P.z) > 2.5 then
            note("Burası uygun değil", "Olay yeri", "bad")
            return
        end
        local h = Motion.bearing(P.x, P.y, x, y)
        local job: any = nil
        job = Props.make(model, x, y, P.z, function(o)
            local i = table.find(M.jobs, job)
            if i ~= nil then
                table.remove(M.jobs, i)
            end
            table.insert(M.props, { h = o, x = x, y = y })
            nat("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", o, x, y, z + 0.03, false, false, false, 0.0)
            nat("ENTITY::SET_ENTITY_HEADING", "h,f32->", o, h)
            nat("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", o, true)
            nat("ENTITY::SET_ENTITY_VISIBLE", "h,b->", o, true)
            if not kind[4] then
                nat("ENTITY::SET_ENTITY_COLLISION", "h,b,b,b->", o, false, false, false)
            end
        end)
        job.born = K.now()
        table.insert(M.jobs, job)
    end
    function M.take(all: boolean)
        local best, best_d = nil, 4.0
        for i, p in ipairs(M.props) do
            local d = flat(P.x, P.y, p.x, p.y)
            if d < best_d then
                best, best_d = i, d
            end
        end
        if all then
            for _, p in ipairs(M.props) do
                Props.drop(p.h)
            end
            for _, j in ipairs(M.jobs) do
                j.cancelled = true
            end
            table.clear(M.props)
            table.clear(M.jobs)
            note("Olay yeri malzemeleri toplandı", "Olay yeri")
        elseif best ~= nil then
            Props.drop(M.props[best].h)
            table.remove(M.props, best)
        else
            note("Yakınında toplanacak bir şey yok", "Olay yeri")
        end
    end

    -- Yerde yatanlar --------------------------------------------------------------------------

    -- Oyuncunun yanindaki yarali ya da olu: kisi, durumu
    function M.casualty(): (any, string?)
        local now = K.now()
        if now < (M.look or 0) then
            if M.down ~= nil and exists(M.down) then
                return M.down, M.down_state
            end
            return nil, nil
        end
        M.look = now + 0.6 -- butun kisileri taramak pahali; menu bunu her karede sorar
        local best, best_d, state = nil, 3.6, nil
        for _, h in ipairs(K.everyone()) do
            local d = K.dist_to(h)
            if d < best_d and K.vehicle_of(h) == nil and nat("PED::IS_PED_HUMAN", "h->b", h) == true and not K.with_medics(h) then
                local st = K.state(h)
                if st == nil and K.health(h) < 0.5 then
                    st = "yarali"
                end
                if st ~= nil then
                    best, best_d, state = h, d, st
                end
            end
        end
        M.down, M.down_state = best, state
        return best, state
    end
    local function dead(state: string?): boolean
        return state == "olu"
    end

    local GUNS = { [0x5875B5DC] = true, [0xF238661C] = true, [0x298D4E30] = true } -- D.WEAPONS: tabanca, pompali, karabina

    -- Olum nedeni. Silah listesi eksik olabilir: bilinmeyenler adli tibba birakilir.
    local function cause_of(h: any): string
        local c = nat("PED::GET_PED_CAUSE_OF_DEATH", "h->u32", h)
        vise.log("quetra_fr: olum nedeni " .. tostring(c))
        if type(c) ~= "number" or c == 0 then
            return "belirsiz, adli tıp bakacak"
        elseif GUNS[c] then
            return "ateşli silah yarası"
        end
        return "ağır yaralanma"
    end

    function M.examine(h: any)
        if M.busy then
            return
        end
        M.busy = true
        say("Sen", "Merkez, bir ceset inceliyorum.")
        K.busy(5, h, function()
            M.busy = nil
            if not exists(h) then
                return
            end
            local id = K.identity(h)
            note(id.name .. ", " .. id.born, "Kimlik")
            note("Ölüm nedeni: " .. cause_of(h), "Ceset incelemesi")
            if not M.seen[h] then
                M.seen[h] = true
                if id.illegal ~= nil then
                    note("Delil bulundu: " .. id.illegal, "Ceset incelemesi", "warn")
                end
                K.report("Ceset incelendi: " .. id.name)
                K.award(if id.illegal ~= nil then 10 else 6, "Ölüm yeri incelendi")
            end
        end, Motion.KNEEL)
    end

    -- Ayakta ya da yerde yaraliya ilk yardim; olmus kisiye kalp masaji (nadiren tutar).
    function M.aid(h: any, state: string)
        if M.busy then
            return
        end
        M.busy = true
        local cpr = dead(state)
        say("Sen", if cpr then "Nefes almıyor, kalp masajına başlıyorum." else "Sakin ol, sana yardım ediyorum.")
        K.busy(if cpr then 7 else 5.5, h, function()
            M.busy = nil
            if not exists(h) or K.with_medics(h) then
                return
            elseif cpr and not K.dead(h) then
                return
            elseif cpr and (M.tried[h] == "cpr" or not chance(0.3)) then
                M.tried[h] = "cpr"
                note("Geri dönmedi. Ambulans çağır.", "Kalp masajı", "bad")
                return
            end
            K.heal(h, cpr)
            M.look = 0
            note(if cpr then "Nabız geri geldi! Ambulans çağır." else "Yaralı kendine geldi", if cpr then "Kalp masajı" else "İlk yardım", "ok")
            if M.tried[h] ~= "aid" then
                M.tried[h] = "aid"
                K.award(if cpr then 25 else 12, "Hayat kurtardın")
            end
        end, Motion.CPR)
    end

    -- Bos arac ---------------------------------------------------------------------------------

    function M.empty_car(): any
        local now = K.now()
        if P.veh ~= nil then
            return nil
        elseif now < (M.car_look or 0) then
            return if M.car ~= nil and exists(M.car) and K.dist_to(M.car) < 6 then M.car else nil
        end
        M.car_look = now + 0.6
        local best, best_d = nil, 4.5
        for _, v in ipairs(K.vehicles_around()) do
            local d = K.dist_to(v)
            if d < best_d and v ~= S.patrol and v ~= P.last_veh and not K.unit_car(v) and K.seat_ped(v, -1) == nil then
                best, best_d = v, d
            end
        end
        M.car = best
        return best
    end

    local function car_page(v: any): () -> (string, { any })
        return function()
            local r = K.car_record(v)
            local rows = {
                K.row("Plakayı sorgula", function()
                    r.asked = true
                    K.radio()
                    say("Sen", "Merkez, bir plaka sorgusu istiyorum.")
                    K.tell_plate(r)
                end, r.plate, true),
                K.row("Camdan içeri bak", function()
                    K.busy(3, v, function()
                        note(if r.illegal ~= nil then "Koltuğun altında şüpheli bir paket var" else "Şüpheli bir şey görünmüyor", "Araç içi", if r.illegal ~= nil then "warn" else nil)
                        if r.illegal ~= nil and not r.spotted then
                            r.spotted = true
                            K.report("Boş araçta delil: " .. r.plate)
                            K.award(6, "Şüpheli araç tespit edildi")
                        end
                    end, Motion.CAR)
                end),
                K.row("Park cezası yaz", function()
                    if r.parked then
                        return
                    end
                    r.parked = true
                    K.busy(4, v, function()
                        K.ticketed(r)
                    end, Motion.TICKET)
                end, if r.parked then "yazıldı" else "$60"),
            }
            if K.k9.active() then
                table.insert(rows, K.row("Köpek koklasın", function() K.k9.sniff_car(v, r, nil) end))
            end
            table.insert(rows, K.row("Çekici çağır", function()
                say("Sen", "Merkez, bir çekiciye ihtiyacım var.")
                K.radio()
                K.tow(v)
            end))
            return "Boş araç", rows
        end
    end

    -- El radari -----------------------------------------------------------------------------------

    -- Oyunda polis radari modeli yok. Tabanca tutamakli, ekranli el terminali modern lazer radarlara
    -- (LTI TruCAM gibi) en cok benzeyendir; o yoksa eski alet kullanilir.
    local MODERN, OLD = { "prop_am_rfidscanner_01a" }, { "prop_am_tool_heatgun_01a", "prop_am_hairdryer_01a" }
    -- Yon durus klibinden hesaplandi, avuctaki yer eski aletin oyunda dogrulanan tutusundan alindi.
    local FIT = {
        name = "radar",
        { "SKEL_R_Hand", { 0.128, 0.043, -0.02 }, { -0.026, 1.27, 1.441 } },
        body = { { 0.183, 0.499, 0.547 }, { 0.0, 0.0, 3.141 } },
    }
    local FIT_OLD = {
        name = "radar",
        { "SKEL_R_Hand", { 0.128, 0.094, -0.004 }, { 1.269, -0.053, 2.929 } },
        body = { { 0.183, 0.496, 0.586 }, { 0.0, 0.0, -1.571 } },
    }
    local MASKS = { "bonemask_armonly_r", "bonemask_upperonly" }
    local mask = 1
    local function set_mask()
        local h = if MASKS[mask] ~= nil then vise.joaat(MASKS[mask]) else nil
        Motion.RADAR[1].filter = if h ~= nil and h < 0 then h + 4294967296 else h
    end
    set_mask()

    local function posing(): any
        for _, j in ipairs(Motion.jobs) do
            if j.ped == P.ped then
                return j
            end
        end
        return nil
    end
    local function put_away()
        local g = M.gun
        M.gun = nil
        if g == nil then
            return
        end
        if g.job ~= nil then
            g.job.cancelled = true
        end
        Props.drop(g.obj)
        local j = posing()
        if j ~= nil and j.dict == Motion.RADAR[1][1] then
            Motion.stop(P.ped)
        end
    end
    local function take_out()
        local g: { [string]: any } = { kmh = 0, left = 0, push = 0, pose_at = 0 }
        M.gun = g
        K.empty_hands()
        local model, fit = Props.model(MODERN), FIT
        if model == nil then
            model, fit = Props.model(OLD), FIT_OLD
        end
        if model ~= nil then
            g.job = Props.make(model, P.x, P.y, P.z, function(h)
                g.job, g.obj = nil, h
                K.Attach.pin(h, P.ped, fit)
            end)
        end
    end
    -- Nisan: sag fare tusu (ya da radar tusunu basili tutmak) kolu kaldirir, radar kameranin baktigi yone olcer.
    local AIM = vise.joaat("INPUT_AIM")
    AIM = if AIM < 0 then AIM + 4294967296 else AIM
    local mouse_ok = true
    local function aim_input(held: boolean): string?
        if held then
            return "radar tusu"
        elseif nat("PAD::IS_CONTROL_PRESSED", "i32,u32->b", 0, AIM) == true then
            return "nisan tusu"
        elseif mouse_ok then
            local ok, on = pcall(vise.input.is_down, "MouseRight")
            mouse_ok = ok
            return if ok and on == true then "sag fare" else nil
        end
        return nil
    end
    -- Kameranin yonu (radyan) ve o yone bakan vektor. Oyun derece verirse deger pi'yi asar, oradan anlasilir.
    local degrees = false
    local function look(): (number?, number, number)
        local rx, ry, rz = nat("CAMERA::GET_GAMEPLAY_CAM_ROT", "i32->v3", 2)
        if type(rz) ~= "number" then
            return nil, P.fx, P.fy
        end
        degrees = degrees or math.max(math.abs(rx), math.abs(ry), math.abs(rz)) > 6.4
        local h = if degrees then math.rad(rz) else rz
        return h, -math.sin(h), math.cos(h)
    end
    -- Her karede. down: radar tusu basili; blocked: menu acik
    function M.aim(dt: number, down: boolean, blocked: boolean)
        local g = M.gun
        if g == nil then
            return
        end
        if g.press ~= nil then
            if down then
                g.press += dt
            elseif g.press < 0.35 then -- kisa basis: kaldir
                put_away()
                note("El radarı kapandı", "El radarı")
                return
            else
                g.press = nil
            end
        end
        local how = if blocked or P.veh ~= nil then nil else aim_input(g.press ~= nil and g.press >= 0.35)
        if how ~= nil and not g.aim then
            g.pose_at, g.turn_at = 0, 0
            if not M.told_aim then
                M.told_aim = true
                local h = look()
                vise.log("quetra_fr: radar nisani: " .. how .. ", kamera yonu " .. tostring(h))
            end
        end
        g.aim = how ~= nil
        if not g.aim then
            return
        end
        local h, x, y = look()
        g.x, g.y = x, y
        if h ~= nil and K.speed(P.ped) < 0.5 then -- dururken govde de nisan alinan yere doner
            nat("PED::SET_PED_DESIRED_HEADING", "h,f32->", P.ped, h)
            if x * P.fx + y * P.fy < 0.88 and K.now() >= g.turn_at then
                g.turn_at = K.now() + 0.9
                Motion.turn(P.ped, math.atan2(-x, y))
            end
        end
    end

    -- Kol radari dogrultur; baska bir hareket (telsiz, ceza yazma) bitince yeniden. Nisan birakilinca iner.
    local function pose(g: any, dt: number)
        if MASKS[mask] == nil then
            return -- hicbir maske yurumeye izin vermedi: radar yalnizca elde durur
        end
        local j = posing()
        if not g.aim then
            if j ~= nil and j.dict == Motion.RADAR[1][1] then
                Motion.stop(P.ped)
            end
            return
        end
        if j == nil then
            if K.now() >= g.pose_at then
                g.pose_at = K.now() + 1
                Motion.play(P.ped, Motion.RADAR)
            end
        elseif j.on and j.dict == Motion.RADAR[1][1] then
            local ok, on = pcall(vise.input.is_down, "W")
            g.push = if ok and on == true and K.speed(P.ped) < 0.3 then g.push + dt else 0
            if g.push > 1.2 then -- duvara dayanmis da olabilir; en kotusu radar yalnizca elde durur
                vise.log("quetra_fr: radar durusu yurumeyi kesiyor: " .. MASKS[mask])
                Motion.stop(P.ped)
                mask += 1
                g.push = 0
                set_mask()
            end
        end
    end

    M.put_away = put_away
    function M.toggle_gun()
        if M.gun ~= nil then
            M.gun.press = 0 -- kisa basis kaldirir, basili tutmak nisan alir (M.aim)
        elseif P.veh ~= nil then
            note("El radarı araç dışında kullanılır", "El radarı")
        else
            take_out()
            note("Sağ fareyle nişan al. Hızlı gideni " .. K.key_stop .. " ile durdur.", "El radarı")
        end
    end
    local function tick_gun(dt: number)
        local g = M.gun
        if g == nil then
            return
        end
        -- Araca bindi ya da silahini cekti. Radar cikarken silah hemen inmez: once elin bosaldigi gorulmeli.
        local armed = nat("WEAPON::IS_PED_ARMED", "h,i32->b", P.ped, 7) == true
        g.bare = g.bare or not armed
        if P.veh ~= nil or (g.bare and armed) then
            put_away()
            return
        end
        pose(g, dt)
        local v, drv = nil, nil
        if g.aim then
            v, drv = K.vehicle_ahead(150, 0.985, 1, g.x, g.y)
        end
        g.car, g.drv = v, drv
        g.kmh, g.far = if v ~= nil then K.speed(v) * 3.6 else 0, if v ~= nil then K.dist_to(v) else nil
        g.left = math.max(0, g.left - dt)
        if v ~= nil and g.kmh > K.limit and (g.lock == nil or g.locked == v or g.left <= 0) then
            if g.locked ~= v then
                g.lock = 0
            end
            g.locked, g.locked_drv, g.lock, g.left = v, drv, math.max(g.lock or 0, g.kmh), 12
            g.plate = K.car_record(v, K.identity(drv).name).plate
        elseif g.left <= 0 then
            g.locked, g.locked_drv, g.lock, g.plate = nil, nil, nil, nil
        end
    end
    -- Radarda kilitli arac: arac, surucu, hiz (yoksa nil)
    function M.clocked(): (any, any, number)
        local g = M.gun
        if g ~= nil and g.locked ~= nil and exists(g.locked) and K.alive(g.locked_drv) and K.vehicle_of(g.locked_drv) == g.locked and K.dist_to(g.locked) < 130 then
            return g.locked, g.locked_drv, g.lock
        end
        return nil, nil, 0
    end

    local UI, Hud = K.UI, K.Hud
    function M.draw()
        local Draw = UI.draw
        if M.gun ~= nil and M.gun.aim then -- nisan isareti: dort cizgi, ortasi bos
            local x, y = Draw.width() / 2, Draw.height() / 2
            local c = if M.gun.car == nil then { 255, 255, 255, 0.75 } elseif M.gun.kmh > K.limit then { 255, 82, 74 } else { 126, 226, 255 }
            Draw.rect(x - 17, y - 1, 10, 2, c)
            Draw.rect(x + 7, y - 1, 10, 2, c)
            Draw.rect(x - 1, y - 17, 2, 10, c)
            Draw.rect(x - 1, y + 7, 2, 10, c)
        end
        if M.gun ~= nil and Hud.room(80) then
            local g = M.gun
            -- lazer radar ekrani: nisan halkasi, buyuk hiz, mesafe, kilit
            local w, h = 300, 186
            local x, y = Draw.width() - 40 - w, 1040 - h
            local pic = Draw.picture("quetra_fr_resim/el_radari.png")
            if pic ~= nil then
                Draw.image(pic, x, y, w, h)
            else
                Hud.card(x, y, w, h)
            end
            local function text(s: string, tx: number, ty: number, cap: number, color: any, align: string?)
                UI.text(s, tx, ty, { size = Draw.cap_size(cap, "bold"), face = "bold", capline = true, color = color, align = align })
            end
            local CYAN, DIM, RED, AMBER = { 126, 226, 255 }, { 92, 122, 138 }, { 255, 82, 74 }, { 255, 188, 66 }
            local fast = g.kmh > K.limit
            text(tostring(math.floor(g.kmh + 0.5)), x + 150, y + 62, 36, if fast then RED else CYAN, "center")
            text(K.T("km/s"), x + 150, y + 108, 9, DIM, "center")
            text(if g.far ~= nil then string.format("%d m", g.far) else "-- m", x + 28, y + 30, 11, CYAN)
            text(K.T("KILIT"), x + w - 28, y + 60, 8, DIM, "right")
            text(if g.lock ~= nil then tostring(math.floor(g.lock + 0.5)) else "---", x + w - 28, y + 78, 17, if g.lock ~= nil then AMBER else DIM, "right")
            text(g.plate or "---", x + 28, y + 143, 12, if g.plate ~= nil then CYAN else DIM)
            text("LIMIT " .. K.limit, x + w - 28, y + 143, 9, DIM, "right")
        end
        if K.cam() and Hud.room(64) then -- kayit damgasi: iki satir, sol ustte
            local top, low = K.cam_text()
            Draw.rect(36, 22, 372, 50, { 0, 0, 0, 0.32 })
            UI.text(top, 46, 32, { size = Draw.cap_size(11, "plain"), face = "plain", capline = true, color = { 255, 255, 255 } })
            UI.text(low, 46, 53, { size = Draw.cap_size(11, "plain"), face = "plain", capline = true, color = { 255, 255, 255 } })
            if math.floor(K.now() * 1.4) % 2 == 0 then
                Draw.shape("circle", 386, 33, 11, 11, { 255, 48, 40 })
            end
        end
    end

    -- Sayfa ve dongu -------------------------------------------------------------------------------

    function M.page(): (string, { any })
        local rows = {}
        local function add(label: string, fn: any, value: any, keep: boolean?)
            table.insert(rows, K.row(label, fn, value, keep))
        end
        local h, state = M.casualty()
        if h ~= nil and P.veh == nil then
            if dead(state) then
                add("Cesedi incele", function() M.examine(h) end, if M.seen[h] ~= nil then "incelendi" else nil)
                add("Kalp masajı yap", function() M.aid(h, state :: string) end)
            else
                add("İlk yardım yap", function() M.aid(h, state :: string) end, "yaralı")
            end
        end
        local v = M.empty_car()
        if v ~= nil then
            table.insert(rows, K.page_row("Yanındaki boş araç", car_page(v), K.car_record(v).plate))
        end
        local z = M.zone
        if z == nil or z.mode ~= "stop" then
            add("Trafiği durdur", function()
                say("Sen", "Merkez, trafiği durduruyorum.")
                M.traffic("stop")
            end, "ALT+" .. K.key_of("key_scene"))
        end
        if z == nil or z.mode ~= "slow" then
            add("Trafiği yavaşlat", function()
                say("Sen", "Merkez, trafiği yavaşlatın.")
                M.traffic("slow")
            end)
        end
        if z ~= nil then
            add("Trafiği aç", function()
                say("Sen", "Merkez, trafiği açın.")
                M.traffic(nil)
            end, if z.mode == "stop" then "durduruldu" else "yavaşlatıldı")
        end
        if P.veh == nil then
            for _, k in ipairs(KINDS) do
                add(k[1], function() M.put(k) end, nil, true)
            end
        end
        if #M.props > 0 then
            add("Yakındakini kaldır", function() M.take(false) end, nil, true)
            add("Hepsini topla", function() M.take(true) end, tostring(#M.props), true)
        end
        if K.k9.active() then
            table.insert(rows, K.page_row("K-9 komutları", function()
                local list, order = {}, K.k9.team.order
                for _, c in ipairs({ { "Otur", "sit" }, { "Yat", "lie" }, { "Bekle", "stay" }, { "Takip et", "heel" }, { "Yakala", "catch" }, { "Havla", "bark" } }) do
                    table.insert(list, K.row(c[1], function() K.k9.order(c[2]) end, if order == c[2] then "yapıyor" else nil, true))
                end
                return "K-9", list
            end))
            add("K-9 ekibini gönder", K.k9.dismiss)
        else
            add("K-9 ekibi çağır", function()
                say("Sen", "Merkez, K-9 ekibi istiyorum.")
                K.radio()
                K.k9.call()
            end)
        end
        add("El radarı", M.toggle_gun, if M.gun ~= nil then "açık" else K.key_of("key_gun"))
        add("Acil yardım çağrısı", K.panic, K.key_of("key_panic") .. " basılı")
        return "Olay yeri", rows
    end

    function M.tick(dt: number)
        local now = K.now()
        tick_traffic(now)
        tick_gun(dt)
        for i = #M.jobs, 1, -1 do -- olusamayan nesne yer tutmasin
            if now - M.jobs[i].born > 18 then
                table.remove(M.jobs, i)
            end
        end
    end

    function M.clear()
        reopen()
        put_away()
        M.busy, M.down, M.look, M.car, M.car_look = nil, nil, 0, nil, 0
        for _, p in ipairs(M.props) do
            Props.drop(p.h)
        end
        for _, j in ipairs(M.jobs) do
            j.cancelled = true
        end
        table.clear(M.props)
        table.clear(M.jobs)
        table.clear(M.seen)
        table.clear(M.tried)
    end
    return M
end
