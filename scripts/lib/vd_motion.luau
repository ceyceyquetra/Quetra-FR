-- Quetra FR: hareketler (kelepceleme, arama, makbuz yazma)
--
-- Her hareketin bir aday listesi var; oyunda bulunan ilk animasyon oynar. Adaylar
-- { sozluk, klip ya da klipler }. Sonuncusu oyunda oldugu bilinen "elleriyle is yapma" hareketi.

return function(K: any): any
    local nat, exists, vehicle_of, pos = K.nat, K.exists, K.vehicle_of, K.pos
    local M: { [string]: any } = { jobs = {}, timers = {}, told = {} }

    local HANDS = { "scripted@businesses@bar@bartender@keep_busy@generic_actions_m@tap", { 0x5BA71876, 0x8FE7C6C4, 0x77337D2E } }
    M.CUFF = { { "mp_arrest_paired", "cop_p2_back_right" }, { "mp_arresting", "a_uncuff" }, HANDS }
    M.WORK = { HANDS }
    M.BOUND = { { "mp_arresting", "idle" }, { "anim@move_m@prisoner_cuffed", "idle" } } -- eller arkada, dongu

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

    local function start(j: any): boolean
        local ok, res = pcall(function()
            return anim().play(j.ped, j.dict, j.clip, {
                blend_in = 0.25, blend_out = 0.25, upper_body = true, secondary = true, loop = true,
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
        if c == nil then
            return
        end
        M.stop(ped)
        pcall(function() anim().request_dict(c[1]) end)
        table.insert(M.jobs, {
            ped = ped, dict = c[1], clip = if type(c[2]) == "table" then c[2][math.random(#c[2])] else c[2], secs = secs, since = K.now(), on = false,
        })
    end

    function M.stop(ped: any)
        for i = #M.jobs, 1, -1 do
            if M.jobs[i].ped == ped then
                halt(M.jobs[i])
                table.remove(M.jobs, i)
            end
        end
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
            if not exists(j.ped) or vehicle_of(j.ped) ~= nil or (j.on and j.secs ~= nil and age > j.secs) or (not j.on and age > 3) then
                if not j.on and age > 3 then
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
