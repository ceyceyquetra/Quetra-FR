-- Quetra FR: hareketler (kelepceleme, arama, makbuz yazma)
--
-- Her hareketin bir aday listesi var; oyunda bulunan ilk animasyon oynar. Adaylar
-- { sozluk, klip ya da klipler }. Sonuncusu oyunda oldugu bilinen "elleriyle is yapma" hareketi.

return function(K: any): any
    local nat, exists, vehicle_of, pos = K.nat, K.exists, K.vehicle_of, K.pos
    local M: { [string]: any } = { jobs = {}, timers = {}, told = {} }

    -- phase: klibin neresinden baslasin (0..1); once: dongusuz; filter: hareketin oynayacagi vucut bolumu;
    -- free: yurumeyi kesmeden, ikinci katmanda oynar.
    local STAND, COPS = "ambient@scenarios@stand@", "gameplay@gestures@common@gender@cops@standing"
    local PULLED = "scripted@non_interactive_events@vehicle@police_pulled_over@"
    -- iki el bel hizasinda, basi egik: onundekinin bileklerine takiyor
    M.CUFF = { { STAND .. "table@baggingpills@male_a@average@zip_bag@base", "base" }, { STAND .. "workbench@clean@carpart@male_a@average@base", "base" } }
    -- iki el arkada, kalca hizasinda; oyun bacaklari da bu kliple oynattigi icin iki ayagi yerde olmali
    M.BOUND = { { "scripted@businesses@bar@bartender@keep_busy@generic_actions_f@fridge", "fridge_base_ped_00" }, { STAND .. "wait@female_c@average@base", "base" } }
    -- ust arama: elleriyle karsisindakinin sirtini, kollarini yoklar
    M.SEARCH = { { "scripted@non_interactive_events@interaction@sunscreen@lotion@rub@2_male", "action_ped_00", phase = 0.36, once = true } }
    M.CAR = { { PULLED .. "window_flashlight@2_g", "loop_ped_01" } } -- camdan iceri egilip bakar
    M.TICKET = { { PULLED .. "ticket_sedan@1f_1m", "loop_ped_01" }, { STAND .. "write@notebook@male_a@average@base", "base" } }
    M.TABLET = { { STAND .. "tablet@male_a@average@base", "base" } } -- iki elle tutup ekrana bakar
    M.BREATH = { { PULLED .. "sobriety_test@breathalyzer_sober_g", "action_ped_00", phase = 0.33, once = true } }
    -- uniformalarda telsiz sol omuzda: sag el ona gider (COPS kliplerinin ayna hali).
    -- Sag el doluysa (silah, el radari) sol elle yapilan asil klip oynar.
    M.RADIO = { { COPS .. "@lt", { "po_radio_ang_stern_frontlow_r_001", "po_radio_ang_punct_frontlow_r_001" }, once = true, free = true } }
    M.RADIO_L = { { COPS, { "po_radio_ang_stern_frontlow_r_001", "po_radio_ang_punct_frontlow_r_001" }, once = true, free = true } }
    -- Oyunun ikinci bayrak alani: 1 = ikinci katman (SECONDARY), 16 = yurumeyi bastirma (DONT_SUPPRESS_LOCO).
    -- VISE'in upper_body secenegi bu surumde "klibin ilk yonune cevir" bitidir; burada kullanilmaz.
    local FREE = 1 + 16
    M.ORDER = { { COPS, "po_ann_point_fronthigh_r_001", once = true } } -- "araca" diye gosterir
    M.HALT = { { COPS, "special_surp_stop_fronthigh_r_001", once = true } } -- elini kaldirip durdurur
    -- el radari: sag kol one uzanir, yumruk omuz hizasinda; yururken de surer
    M.RADAR = { { "gameplay@combat@generic@normal@stand@loco@normal@neutral@melee@knife@1h_hip@rh@idle", "idle_fp", free = true } }
    -- yere egilip inceler; yerdekine kalp masaji ve ilk yardim
    local KNEEL = { "ambient@scenarios@kneel@inspect@ground@male_a@average@base", "base" }
    M.KNEEL = { KNEEL, { "ambient@scenarios@kneel@inspect@male_a@average@base", "base" } }
    M.CPR = { { "gameplay@interaction_ped@revive@buddy", "revive", once = true }, KNEEL }
    -- iki el havada ayakta bekler: oyunun kendi tutuklama durusu (erkek, kadin)
    local GIVE_UP = { "gameplay@interaction_ped@surrender@idle", "idle" }
    M.HANDS = { { "gameplay@locomotion@male_type@arrest@handsup@unarmed@normal", "loop" }, GIVE_UP }
    M.HANDS_F = { { "gameplay@locomotion@female_type@arrest@handsup@unarmed@normal", "loop" }, GIVE_UP }

    local function anim(): any
        return (vise :: any).anim
    end
    local function tell(key: string, text: string)
        if not M.told[key] then
            M.told[key] = true
            vise.log("quetra_fr: hareket " .. text)
        end
    end

    local function choose(list: any): any
        if list.checked == nil then
            list.checked = true
            for _, c in ipairs(list) do
                local ok, there = pcall(function() return anim().dict_exists(c[1]) end)
                if ok and there == true then
                    list.found = c
                    break
                end
            end
            tell(list[1][1], if list.found ~= nil then "secildi: " .. list.found[1] else "yok: " .. list[1][1])
        end
        return list.found
    end

    function M.has(list: any): boolean
        return choose(list) ~= nil
    end

    local function start(j: any): boolean
        local ok, res = pcall(function()
            if j.free then
                return anim().play(j.ped, j.dict, j.clip, {
                    blend_in = 0.25, blend_out = 0.25, secondary_flags = FREE, loop = not j.once, start_phase = j.phase, filter = j.filter,
                })
            end
            return anim().play(j.ped, j.dict, j.clip, {
                blend_in = 0.25, blend_out = 0.25, upper_body = true, secondary = true, loop = not j.once, start_phase = j.phase,
            })
        end)
        if ok and type(res) == "table" and res.status ~= "unavailable" then
            return true
        end
        tell("play" .. j.dict, "oynatilamadi: " .. tostring(if ok and type(res) == "table" then res.status else res))
        return false
    end
    local function playing(j: any): boolean
        local ok, on = pcall(function() return anim().is_playing(j.ped, j.dict, j.clip) end)
        return ok and on == true
    end
    local function halt(j: any)
        if exists(j.ped) and j.on then
            pcall(function() anim().stop(j.ped, j.dict, j.clip, 0.25) end)
        end
    end

    -- secs nil ise M.stop(ped) denene kadar surer.
    function M.play(ped: any, list: any, secs: number?)
        if not exists(ped) or vehicle_of(ped) ~= nil then
            return
        end
        local c = choose(list)
        if c == nil or (M.before ~= nil and not M.before(ped, list)) then
            return
        end
        M.stop(ped)
        pcall(function() anim().request_dict(c[1]) end)
        local clip = if type(c[2]) == "table" then c[2][math.random(#c[2])] else c[2]
        table.insert(M.jobs, {
            ped = ped, dict = c[1], clip = clip, once = c.once, phase = c.phase, filter = c.filter, free = c.free, secs = secs, since = K.now(), on = false,
        })
    end

    -- Hareketi onceden yukletir; sirasi gelince beklemeden baslar.
    function M.load(list: any)
        local c = choose(list)
        if c ~= nil then
            pcall(function() anim().request_dict(c[1]) end)
        end
    end

    function M.stop(ped: any)
        for i = #M.jobs, 1, -1 do
            if M.jobs[i].ped == ped then
                halt(M.jobs[i])
                table.remove(M.jobs, i)
            end
        end
    end

    -- Kisinin hareketi gercekten oynuyor mu?
    function M.active(ped: any): boolean
        for _, j in ipairs(M.jobs) do
            if j.ped == ped then
                return j.on and playing(j)
            end
        end
        return false
    end

    -- fn'i secs saniye sonra calistirir (sahne temizlenirse calismaz).
    function M.after(secs: number, fn: () -> ())
        table.insert(M.timers, { at = K.now() + secs, fn = fn })
    end

    -- Iki nokta arasindaki yon, oyunun aci birimiyle (radyan; 0 = kuzey).
    function M.bearing(ax: number, ay: number, bx: number, by: number): number
        return math.atan2(ax - bx, by - ay)
    end
    function M.turn(ped: any, heading: number)
        if exists(ped) and vehicle_of(ped) == nil then
            nat("TASK::TASK_ACHIEVE_HEADING", "h,f32,i32->", ped, heading, 900)
        end
    end
    -- a, b'ye doner. Donus acisini verir.
    function M.face(a: any, b: any): number
        local ax, ay = pos(a)
        local bx, by = pos(b)
        if ax == nil or bx == nil then
            return 0
        end
        local h = M.bearing(ax, ay, bx, by)
        M.turn(a, h)
        return h
    end

    function M.tick()
        local now = K.now()
        for i = #M.jobs, 1, -1 do
            local j = M.jobs[i]
            local age = now - j.since
            local wait = if j.secs == nil then 8 else 3 -- klibin yuklenmesi icin
            if not exists(j.ped) or vehicle_of(j.ped) ~= nil or (j.on and j.secs ~= nil and age > j.secs) or (not j.on and age > wait) then
                if not j.on and age > wait then
                    tell("yuk" .. j.dict, "yuklenmedi: " .. j.dict)
                end
                halt(j)
                table.remove(M.jobs, i)
            elseif not j.on then
                local ok, ready = pcall(function() return anim().has_dict_loaded(j.dict) end)
                if ok and ready == true then
                    j.on, j.since, j.look = true, now, now + 0.6
                    if not start(j) then
                        table.remove(M.jobs, i)
                    end
                end
            elseif now >= j.look then
                j.look = now + 3
                local on = playing(j)
                tell("gor" .. j.dict, (if on then "oynuyor: " else "oynamiyor: ") .. j.dict)
                if not on and j.secs == nil then
                    start(j) -- baska bir gorev kesmis olabilir
                end
            end
        end
        for i = #M.timers, 1, -1 do
            local t = M.timers[i]
            if t ~= nil and now >= t.at then
                table.remove(M.timers, i)
                t.fn()
            end
        end
    end

    function M.clear()
        for _, j in ipairs(M.jobs) do
            halt(j)
        end
        table.clear(M.jobs)
        table.clear(M.timers)
    end
    return M
end
